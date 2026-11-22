#!/usr/bin/env python3
"""Verify tracked ASS decoder receipt correlation through the real callback boundary."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

arg=argparse.ArgumentParser(description=__doc__)
arg.add_argument('--vlc',required=True,type=Path)
arg.add_argument('--repo',default=Path(__file__).resolve().parents[1],type=Path)
arg.add_argument('--provenance',type=Path)
args=arg.parse_args()
r=args.repo.resolve(); v=args.vlc.resolve()
p=r/'prototypes/modern-compositor/provenance'; patches=(args.provenance or p).resolve()
oreplay=r/'build/ass-tracked-seek-check'; supplier=r/'build/direct-vout-ass-supplier'
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def meta(path):return json.loads(path.read_text())
def run(a,**kw):return subprocess.run(a,check=True,timeout=90,**kw)
def section(s,a,b):
    i=s.index(a);return s[i:s.index(b,i+len(a))]
with tempfile.TemporaryDirectory(prefix='orvex-ass-tracked-apply.') as td:
    o=Path(td);d=o/'src/input';d.mkdir(parents=True)
    rec=meta(p/'opaque-seek-receipt-manifest.json');reset=meta(p/'tracked-reset-manifest.json')
    m=meta(patches/'tracked-decoder-apply-manifest.json')
    def apply(path,digest):
        assert sha(path)==digest
        run(['patch','--batch','-p1','-i',str(path)],cwd=o)
    for n,x in rec['files'].items():
        assert sha(oreplay/n)==x['base'],n
        (o/n).write_bytes((oreplay/n).read_bytes())
    apply(p/'0030-core-opaque-seek-receipt.patch',rec['patch'])
    for n,x in reset['files'].items():
        if x['stage']!='receipt':
            b={'pinned':v,'supplier':supplier}[x['stage']]
            (o/n).write_bytes((b/n).read_bytes())
        assert sha(o/n)==x['base'], n
    apply(p/'0031-exact-tracked-esout-reset.patch',reset['patch'])
    for n,x in m['files'].items():
        if x['stage']=='supplier': (o/n).write_bytes((supplier/n).read_bytes())
        assert sha(o/n)==x['base'],n
    apply(patches/'0032-tracked-ass-decoder-apply.patch',m['patch'])
    for n,x in m['files'].items():assert sha(o/n)==x['patched'],n
    sub='src/misc/subpicture.h'
    assert sha(supplier/sub)==meta(p/'vout-supplier-manifest.json')['patchedSHA256'][sub]
    (o/sub).parent.mkdir()
    (o/sub).write_bytes((supplier/sub).read_bytes())
    dec=(d/'decoder.c').read_text();es=(d/'es_out.c').read_text()
    lease=section(dec,'static void OrvexClearTrackedASSFlush(', '\n#endif\n\nstatic int DecoderThread_Reload')
    flush=section(dec,'static bool DecoderThread_Flush(', 'static void Decoder_VideoDrained(')
    select=section(es,'    vlc_input_decoder_t *selected = NULL;','\n#else\n    VLC_UNUSED(receipt);')
    source=section(dec,'const bool module_flushed = DecoderThread_Flush(p_owner);','/* Reset flushing')
    assert source.index('DecoderThread_Flush')<source.index('orvex_AssLeasePublish')<source.index('OrvexFinishTrackedASSFlush')
    assert 'OrvexBeginTrackedASSFlush(p_owner, receipt);' in dec
    host=o/'host.c'
    host.write_text('''
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
typedef struct decoder_t { void (*pf_flush)(struct decoder_t *); } decoder_t;
struct orvex_seek_receipt { int refs; bool applied; };
struct orvex_ass_owner {uint64_t decoder,applied_epoch;};
typedef struct vlc_input_decoder_t {
  decoder_t dec,*p_packetizer;bool error;
  struct orvex_ass_owner *orvex_ass_lease;
  bool orvex_ass_selected,orvex_ass_retired,aborting,flushing,sync,orvex_ass_preflight_pause;
  unsigned *p_fifo;
  struct orvex_seek_receipt *orvex_ass_pending_seek,*orvex_ass_flushed_seek;
  uint64_t orvex_ass_flushed_epoch;
} vlc_input_decoder_t;
static void vlc_fifo_Lock(unsigned *x){assert(!(*x)++);}
static void vlc_fifo_Unlock(unsigned *x){assert((*x)--==1);}
static bool vlc_input_decoder_IsSynchronous(vlc_input_decoder_t *d){return d->sync;}
static struct orvex_seek_receipt *orvex_SeekReceiptHold(struct orvex_seek_receipt *r){assert(r && r->refs++);return r;}
static void orvex_SeekReceiptRelease(struct orvex_seek_receipt *r){if(r)assert(r->refs-->0);}
static bool orvex_SeekReceiptDirectResetAndApplied(const struct orvex_seek_receipt *r){return r->applied;}
static struct orvex_ass_owner orvex_AssLeaseCurrent(struct orvex_ass_owner *r){return r ? *r : (struct orvex_ass_owner){0};}
'''+lease+'\n'+flush+'''
typedef struct es_out_id_t {vlc_input_decoder_t *p_dec;struct{int i_cat;}fmt;void *p_master,*p_pgrm;} es_out_id_t;
typedef struct {void *p_pgrm;es_out_id_t es[2][3];int count[2];} es_out_sys_t;
enum {SPU_ES=1};
#define foreach_es_then_es_slaves(p) for(int bucket=0;bucket<2;bucket++) \\
  for(int index=0; index<p_sys->count[bucket] && ((p=&p_sys->es[bucket][index]),true);index++)
static vlc_input_decoder_t *unique(es_out_sys_t *p_sys,es_out_id_t *p_next_frame_es,
                                   struct orvex_seek_receipt *receipt){
 es_out_id_t *p_es;
'''+select+'''
 return selected;
}
static unsigned calls;
static void flush_now(decoder_t *d){assert(d); calls++;}
int main(void){
 unsigned fifo=0;
 struct orvex_ass_owner live={1,1};
 struct orvex_seek_receipt a={1,true},b={1,true},unapplied={1,false};
 vlc_input_decoder_t d={.orvex_ass_lease=&live,.orvex_ass_selected=true,.p_fifo=&fifo,.dec={flush_now}};
 for(int n=0;n<9;n++){
  struct orvex_seek_receipt *chosen=n==7?&unapplied:&a;
  d.sync=n==3;d.aborting=false;d.orvex_ass_retired=false;d.orvex_ass_preflight_pause=false;
  d.orvex_ass_selected=n!=4;d.flushing=false;live.applied_epoch=4;
  d.dec.pf_flush=n==5?NULL:flush_now;
  OrvexBeginTrackedASSFlush(&d,chosen);d.flushing=true;
  if(n==1)OrvexBeginTrackedASSFlush(&d,NULL); // ordinary overlap
  if(n==2)OrvexBeginTrackedASSFlush(&d,&b);   // tracked overlap
  if(n==6)d.orvex_ass_retired=true;
  if(n==8)d.orvex_ass_preflight_pause=true;
  assert(!orvex_AssAppliedTrackedSeekEpoch(&d,chosen));
  bool module=DecoderThread_Flush(&d);
  OrvexFinishTrackedASSFlush(&d,module,4);
  d.flushing=false;
  assert(orvex_AssAppliedTrackedSeekEpoch(&d,chosen)==(n==0?4:0));
  assert(!orvex_AssAppliedTrackedSeekEpoch(&d,&b));
  live.applied_epoch=5;assert(!orvex_AssAppliedTrackedSeekEpoch(&d,chosen));
  OrvexClearTrackedASSFlush(&d);
  assert(a.refs==1&&b.refs==1&&unapplied.refs==1);
 }
 assert(calls==8);
 es_out_sys_t es={.p_pgrm=&fifo,.count={2,2}};
 es.es[0][0]=(es_out_id_t){&d,{SPU_ES},NULL,&fifo};
 es.es[0][1]=(es_out_id_t){&d,{SPU_ES},&fifo,&fifo};
 es.es[1][0]=(es_out_id_t){&d,{SPU_ES},NULL,&live};
 es.es[1][1]=(es_out_id_t){&d,{9},NULL,&fifo};
 assert(unique(&es,NULL,&a)==&d && !unique(&es,&es.es[0][0],&a) && !unique(&es,NULL,NULL));
 es.es[0][1].p_master=NULL;es.es[1][0].p_pgrm=&fifo;
 assert(!unique(&es,NULL,&a));
 puts("PASS actual decoder apply/lease comparison and EsOut single decoder selection with stale/overlap cases");
}
''')
    run(['xcrun','clang','-std=gnu11','-Wall','-Wextra','-Werror','-fsanitize=address,undefined',
         str(host),'-o',str(o/'host')])
    run([str(o/'host')])
    sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    cfg=v/'build-iphoneos-arm64/build'
    incs=[d,o/'src',cfg,cfg/'include',v/'include',v/'src',v/'src/input',
          v/'src/player',v/'contrib/arm64-iphoneos27.2/include',v/'compat/stdbit']
    for flag in (0,1):
        for f in ('decoder.c','es_out.c'):
            run(['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11','-DHAVE_CONFIG_H',
                 f'-DORVEX_ASS_TRACKED_SEEK={flag}',f'-DORVEX_ASS_SPU_PROVENANCE={flag}','-fsyntax-only',
                 *('-I'+str(x) for x in incs),str(d/f)])
print('PASS 0032 exact replay and real iPhoneOS arm64 decoder/EsOut gates 0/1; no link/device')
