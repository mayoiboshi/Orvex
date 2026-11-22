#!/usr/bin/env python3
"""Replay 0031 and exercise its actual private routes with isolated host stubs."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

arg=argparse.ArgumentParser(description=__doc__)
arg.add_argument('--vlc', required=True,type=Path)
arg.add_argument('--repo',default=Path(__file__).resolve().parents[1],type=Path)
arg.add_argument('--provenance',type=Path)
ns=arg.parse_args()
r=ns.repo.resolve(); v=ns.vlc.resolve()
p=r/'prototypes/modern-compositor/provenance'
here=(ns.provenance or p).resolve()
def run(a,**kw):subprocess.run(a,check=True,timeout=90,**kw)
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def info(f):return json.loads(f.read_text())
def section(s,a,b):
    i=s.index(a)
    return s[i:s.index(b,i+len(a))]
run(['python3',str(r/'scripts/test-ass-opaque-seek-receipt.py'),'--vlc',str(v)])
with tempfile.TemporaryDirectory(prefix='orvex-tracked-reset-check.') as td:
    o=Path(td); d=o/'src/input';d.mkdir(parents=True)
    m=info(here/'tracked-reset-manifest.json')
    pp=here/'0031-exact-tracked-esout-reset.patch'
    pred=info(p/'opaque-seek-receipt-manifest.json')
    old=p/'0030-core-opaque-seek-receipt.patch'
    original=r/'build/ass-tracked-seek-check'; supplier=r/'build/direct-vout-ass-supplier'
    assert sha(pp)==m['patch'] and sha(old)==pred['patch']
    for n,h in pred['files'].items():
        assert sha(original/n)==h['base']
        (o/n).write_bytes((original/n).read_bytes())
    run(['patch','--batch','-p1','-i',str(old)],cwd=o)
    for n,h in m['files'].items():
        if h['stage']!='receipt':
            base={'pinned':v,'supplier':supplier}[h['stage']]
            (o/n).write_bytes((base/n).read_bytes())
        assert sha(o/n)==h['base'],n
    run(['patch','--batch','-p1','-i',str(pp)],cwd=o)
    for n,h in m['files'].items():
        assert sha(o/n)==h['patched'],n
    sub='src/misc/subpicture.h'
    assert sha(supplier/sub)==info(p/'vout-supplier-manifest.json')['patchedSHA256'][sub]
    (o/sub).parent.mkdir()
    (o/sub).write_bytes((supplier/sub).read_bytes())
    dec='src/input/decoder.h'
    assert sha(supplier/dec)==info(p/'vout-supplier-manifest.json')['patchedSHA256'][dec]
    (o/dec).write_bytes((supplier/dec).read_bytes())
    i=(d/'input.c').read_text();e=(d/'es_out.c').read_text(); t=(d/'es_out_timeshift.c').read_text()
    tag='#if ORVEX_ASS_TRACKED_SEEK\n    case ES_OUT_PRIV_ORVEX_TRACKED_RESET:'
    direct=section(e,tag,'    case ES_OUT_PRIV_SET_MODE:')
    timeshift=section(t,tag,'    /* Pass-through control */')
    life=section(i,'enum orvex_seek_receipt_state','#endif\n\n/**\n * Request')
    record=section(i,'static void OrvexRecordAppliedSeek(','\n#endif\n\nstatic inline int ControlPop(')
    seek=section(i,'#if ORVEX_ASS_TRACKED_SEEK\n        case INPUT_CONTROL_ORVEX_TRACKED_TIME:',
                 '        case INPUT_CONTROL_SET_STATE:')
    assert 'EsOutStopNextFrame(p_sys);\n        EsOutChangePosition(p_sys, NULL);' in direct
    assert 'orvex_Seek' not in section(e,'    case ES_OUT_RESET_PCR:','    case ES_OUT_SET_GROUP:')
    host=o/'host.c'
    host.write_text('''
#include <assert.h>
#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <stdio.h>
#include <inttypes.h>
#define ORVEX_ASS_TRACKED_SEEK 1
#define VLC_SUCCESS 0
#define VLC_EGENERIC -1
#define msg_Err(...) ((void)0)
#define msg_Warn(...) ((void)0)
enum { ES_OUT_PRIV_ORVEX_TRACKED_RESET=1,ES_OUT_RESET_PCR,INPUT_CONTROL_SET_TIME,INPUT_CONTROL_ORVEX_TRACKED_TIME };
typedef int input_source_t;
struct orvex_seek_receipt;
typedef atomic_uint vlc_atomic_rc_t;
static void vlc_atomic_rc_inc(vlc_atomic_rc_t *r){assert(atomic_fetch_add(r,1)>0);}
static bool vlc_atomic_rc_dec(vlc_atomic_rc_t *r){return atomic_fetch_sub(r,1)==1;}
static void vlc_mutex_lock(unsigned *l){assert((*l)++==0);}
static void vlc_mutex_unlock(unsigned *l){assert((*l)--==1);}
struct direct{input_source_t *main_source;bool b_active;unsigned stops,changes;};
struct es_out_timeshift{bool b_delayed;struct direct *p_out;};
struct out {struct es_out_timeshift *ts;int out;};
typedef struct input {
 bool is_stopped,orvex_seek_ending,b_recording,next_frame_need_data;
 unsigned lock_control;uint64_t orvex_seek_pending,orvex_seek_applied;
 struct orvex_seek_receipt *orvex_seek_receipt;struct out *p_es_out;
} input_thread_t,input_thread_private_t;
typedef struct {struct {int64_t i_val;uint64_t orvex_generation;bool b_fast_seek;} time;} input_control_param_t;
static input_thread_private_t *input_priv(input_thread_t *p){return p;}
'''+life+record+'''
static input_thread_t *retire_during_reset;
static void EsOutStopNextFrame(struct direct *d){d->stops++;}
static void EsOutChangePosition(struct direct *d,void *ptr){
 assert(!ptr && d->stops==d->changes+1);d->changes++;
 if(retire_during_reset){OrvexEndSeek(retire_during_reset);retire_during_reset=NULL;}
}
static int es_out_in_vaPrivControl(struct direct *p_sys,input_source_t *source,int query,va_list args) {
 if(!source)source=p_sys->main_source;
 switch(query){
'''+direct+'''
 default:return VLC_EGENERIC;
 }
}
static int private_route(struct out *o,input_source_t *in,int i_query,va_list args){
 struct es_out_timeshift *p_sys=o->ts;
 switch(i_query){
'''+timeshift+'''
 default:return VLC_EGENERIC;
 }
}
static int with_source(struct out *o,input_source_t *in,int query,...){
 va_list a;va_start(a,query);int result=private_route(o,in,query,a);va_end(a);return result;
}
static int es_out_PrivControl(struct out *o,int query,...){
 va_list a;va_start(a,query);int result=private_route(o,NULL,query,a);va_end(a);return result;
}
static void es_out_Control(int *out,int cmd){assert(cmd==ES_OUT_RESET_PCR);++*out;}
static void ResetFramePrevious(input_thread_t *p){(void)p;}
static int demux_result;
static int ControlSetTime(input_thread_t *p,int64_t t,bool fast){
 assert(t==50 && !fast && !orvex_SeekReceiptDirectResetAndApplied(p->orvex_seek_receipt));return demux_result;
}
static bool consume(input_thread_t *p_input,int i_type,input_control_param_t param){
 input_thread_private_t *priv=p_input;bool b_force_update=false;
 switch(i_type){
'''+seek+'''
 default:break;
 }
 return b_force_update;
}
int main(void){
 input_source_t main=1,other=2;struct direct d={&main,true,0,0};
 struct es_out_timeshift ts={false,&d};struct out o={&ts,0};
 for(int n=0;n<8;n++){
  input_thread_t in={.p_es_out=&o,.orvex_seek_pending=4};
  struct orvex_seek_receipt *h=malloc(sizeof(*h));assert(h);
  atomic_init(&h->refs,1);atomic_init(&h->state,ORVEX_SEEK_QUEUED);
  in.orvex_seek_receipt=orvex_SeekReceiptHold(h);
  unsigned before=d.changes;int generic=o.out;
  ts.b_delayed=n==2;d.b_active=n!=4;demux_result=n==5?VLC_EGENERIC:VLC_SUCCESS;
  retire_during_reset=n==6?&in:NULL;in.b_recording=n==7;
  bool direct=n==0||n==5||n==6;
  assert(consume(&in,n==1?INPUT_CONTROL_SET_TIME:INPUT_CONTROL_ORVEX_TRACKED_TIME,
                 (input_control_param_t){.time={50,n==3?3:4,false}})==(n!=5&&n!=7));
  assert(d.changes-before==direct && o.out-generic==(!direct&&n!=7));
  assert(orvex_SeekReceiptDirectResetAndApplied(h)==(n==0));
  OrvexEndSeek(&in);assert(!orvex_SeekReceiptDirectResetAndApplied(h));
  orvex_SeekReceiptRelease(h);
 }
 assert(with_source(&o,&other,ES_OUT_PRIV_ORVEX_TRACKED_RESET,NULL)==VLC_EGENERIC);
 puts("PASS actual private direct/delayed reset branches with same-request, stale, and demux-failure outcomes");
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
        for f in ('input.c','es_out.c','es_out_timeshift.c'):
            run(['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11','-DHAVE_CONFIG_H',
                 f'-DORVEX_ASS_TRACKED_SEEK={flag}',f'-DORVEX_ASS_SPU_PROVENANCE={flag}','-fsyntax-only',
                 *('-I'+str(x) for x in incs),str(d/f)])
print('PASS 0031 exact replay, actual private reset host boundaries and real iPhoneOS arm64 gates 0/1; no link/device')
