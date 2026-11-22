#!/usr/bin/env python3
"""Replay the opaque tracked-input receipt and exercise actual queue/lifecycle paths."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--vlc', required=True, type=Path)
parser.add_argument('--repo', default=Path(__file__).resolve().parents[1], type=Path)
parser.add_argument('--provenance', type=Path)
args = parser.parse_args()
root, vlc = args.repo.resolve(), args.vlc.resolve()
p = args.provenance or root/'prototypes/modern-compositor/provenance'
previous = root/'build/ass-tracked-seek-check'
def run(args, **kw):
    return subprocess.run(args,check=True,timeout=90,**kw)
run(['python3',str(root/'scripts/test-ass-tracked-seek.py'),'--vlc',str(vlc)],cwd=root)
sha = lambda f: hashlib.sha256(f.read_bytes()).hexdigest()
patch = p/'0030-core-opaque-seek-receipt.patch'
m = json.loads((p/'opaque-seek-receipt-manifest.json').read_text())
assert sha(patch)==m['patch']
with tempfile.TemporaryDirectory(prefix='orvex-opaque-seek-check.') as temp:
    out=Path(temp)
    for name, values in m['files'].items():
        f=out/name
        f.parent.mkdir(parents=True,exist_ok=True)
        assert sha(previous/name)==values['base']
        f.write_bytes((previous/name).read_bytes())
    run(['patch','--batch','-p1','-i',str(patch.resolve())],cwd=out)
    for name, values in m['files'].items():
        assert sha(out/name)==values['patched']
    source=(out/'src/input/input.c').read_text()
    base=(previous/'host.c').read_text()
    base=base.replace('#include <assert.h>', '''#include <assert.h>
#include <stdlib.h>
#include <stdatomic.h>
typedef atomic_uint vlc_atomic_rc_t;
static void vlc_atomic_rc_init(vlc_atomic_rc_t *r){atomic_init(r,1);}
static void vlc_atomic_rc_inc(vlc_atomic_rc_t *r){assert(atomic_fetch_add(r,1)>0);}
static _Bool vlc_atomic_rc_dec(vlc_atomic_rc_t *r){return atomic_fetch_sub(r,1)==1;}''')
    base=base.replace(' uint64_t orvex_seek_counter,orvex_seek_pending,orvex_seek_applied;', ''' uint64_t orvex_seek_counter,orvex_seek_pending,orvex_seek_applied;
 struct orvex_seek_receipt *orvex_seek_receipt;
 bool orvex_seek_ending;''')
    a=base.index('#if ORVEX_ASS_TRACKED_SEEK\nstatic bool OrvexControlInvalidatesSeek')
    b=base.index('static bool consume(',a)
    life=source[source.index('#if ORVEX_ASS_TRACKED_SEEK\nenum orvex_seek_receipt_state'):
                source.index('/**\n * Request a running input thread to stop and die')]
    stop=source[source.index('void input_Stop('):source.index(' * Close an input')]
    assert 'sys->orvex_seek_ending = true;\n    OrvexInvalidateSeek(sys);' in stop
    assert 'OrvexEndSeek(p_input);\n#endif\n    /* We are at the end */' in source
    assert 'OrvexEndSeek(input);\n#endif\n    if (priv->p_renderer' in source
    first=source.index('#if ORVEX_ASS_TRACKED_SEEK\nstatic bool OrvexControlInvalidatesSeek')
    last=source.index('static inline int ControlPop(',first)
    base=base[:a]+life+source[first:last]+base[b:]
    branch='        case INPUT_CONTROL_ORVEX_TRACKED_TIME:'
    a=base.index(branch,base.index('static bool consume('))
    b=base.index(' default:break;',a)
    first=source.index(branch)
    last=source.index('        case INPUT_CONTROL_SET_STATE:',first)
    base=base[:a]+source[first:last]+base[b:]
    base=base[:base.index('int main(void)')]+'''
int main(void) {
 input_thread_t a={0}, b={0};a.p_es_out=&a.sink;b.p_es_out=&b.sink;
 struct orvex_seek_receipt *r1=input_OrvexQueueTrackedSeekReceipt(&a,42,false);
 struct orvex_seek_receipt *other=input_OrvexQueueTrackedSeekReceipt(&b,42,false);
 assert(r1 && other && r1!=other && !orvex_SeekReceiptApplied(r1) && !orvex_SeekReceiptApplied(other));
 assert(a.orvex_seek_pending==b.orvex_seek_pending);
 input_control_t staged=pop(&a);
 struct orvex_seek_receipt *r2=input_OrvexQueueTrackedSeekReceipt(&a,42,false);
 assert(r2 && r2!=r1 && consume(&a,staged) && !orvex_SeekReceiptApplied(r1) && !orvex_SeekReceiptApplied(r2));
 assert(consume(&a,pop(&a)) && orvex_SeekReceiptApplied(r2) && !orvex_SeekReceiptApplied(other));
 assert(consume(&b,pop(&b)) && orvex_SeekReceiptApplied(other));
 struct orvex_seek_receipt *held=orvex_SeekReceiptHold(r2);
 orvex_SeekReceiptRelease(r2);
 assert(input_ControlPush(&a,INPUT_CONTROL_SET_ES,NULL)==VLC_SUCCESS);
 assert(!orvex_SeekReceiptApplied(held) && orvex_SeekReceiptApplied(other));pop(&a);
 OrvexEndSeek(&b);assert(!orvex_SeekReceiptApplied(other) && !input_OrvexQueueTrackedSeekReceipt(&b,42,false));
 struct orvex_seek_receipt *bad=input_OrvexQueueTrackedSeekReceipt(&a,42,false);
 demux_result=VLC_EGENERIC;assert(bad && !consume(&a,pop(&a)) && !orvex_SeekReceiptApplied(bad));
 demux_result=0;a.b_recording=true;
 struct orvex_seek_receipt *record=input_OrvexQueueTrackedSeekReceipt(&a,42,false);
 assert(record && !consume(&a,pop(&a)) && !orvex_SeekReceiptApplied(record));a.b_recording=false;
 struct orvex_seek_receipt *coalesced=input_OrvexQueueTrackedSeekReceipt(&a,42,false);
 struct orvex_seek_receipt *latest=input_OrvexQueueTrackedSeekReceipt(&a,42,false);
 assert(coalesced && latest && a.i_control==1);
 assert(consume(&a,pop(&a)) && !orvex_SeekReceiptApplied(coalesced) && orvex_SeekReceiptApplied(latest));
 assert(input_ControlPush(&a,INPUT_CONTROL_SET_RATE,NULL)==VLC_SUCCESS);
 assert(input_ControlPush(&a,INPUT_CONTROL_SET_STATE,NULL)==VLC_SUCCESS);
 assert(!input_OrvexQueueTrackedSeekReceipt(&a,42,false) && !orvex_SeekReceiptApplied(latest));
 pop(&a);pop(&a);
 struct orvex_seek_receipt *last=input_OrvexQueueTrackedSeekReceipt(&a,42,false);
 assert(last && consume(&a,pop(&a)) && orvex_SeekReceiptApplied(last));
 OrvexEndSeek(&a);assert(!orvex_SeekReceiptApplied(last) && !a.orvex_seek_receipt);
 orvex_SeekReceiptRelease(r1);orvex_SeekReceiptRelease(other);orvex_SeekReceiptRelease(held);
 orvex_SeekReceiptRelease(bad);orvex_SeekReceiptRelease(record);orvex_SeekReceiptRelease(coalesced);
 orvex_SeekReceiptRelease(latest);orvex_SeekReceiptRelease(last);
 assert(!orvex_SeekReceiptApplied(NULL));orvex_SeekReceiptRelease(NULL);
 puts("PASS opaque local identity, stale/same timestamp/cross-input, coalescing, failed/retired and retained lifetime");
}
'''
    host=out/'host.c'
    host.write_text(base)
    run(['xcrun','clang','-std=gnu11','-Wall','-Wextra','-Werror','-Wno-unused-variable',
         '-fsanitize=address,undefined',str(host),'-o',str(out/'host')])
    run([str(out/'host')])
    sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    cfg=vlc/'build-iphoneos-arm64/build'
    incs=[out/'src/input',out/'src',cfg,cfg/'include',vlc/'include',vlc/'src',vlc/'src/input',
          vlc/'src/player',vlc/'contrib/arm64-iphoneos27.2/include',vlc/'compat/stdbit']
    player=out/'src/player/input.c'
    player.parent.mkdir(parents=True,exist_ok=True)
    player.write_bytes((vlc/'src/player/input.c').read_bytes())
    for gate in (0,1):
        for f in (out/'src/input/input.c',player):
            run(['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11','-DHAVE_CONFIG_H',
                 f'-DORVEX_ASS_TRACKED_SEEK={gate}','-fsyntax-only',*('-I'+str(x) for x in incs),str(f)])
print('PASS 0030 pinned replay and real iPhoneOS arm64 input/player syntax gates 0/1; no link/device')
