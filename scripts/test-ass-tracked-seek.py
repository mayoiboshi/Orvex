#!/usr/bin/env python3
"""Verify real tracked seek queue/control branch and pinned iPhoneOS core syntax."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--vlc',required=True,type=Path)
vlc=parser.parse_args().vlc.resolve()
r=Path(__file__).resolve().parents[1]
d=r/'prototypes/modern-compositor/provenance'
out=r/'build/ass-tracked-seek-check'
m=json.loads((d/'tracked-seek-manifest.json').read_text())
patch=d/'0026-core-tracked-seek.patch'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(patch)==m['patch']
for name, paths in m['files'].items():
    f=out/name; f.parent.mkdir(parents=True,exist_ok=True)
    assert sha(vlc/name)==paths['base']
    f.write_bytes((vlc/name).read_bytes())
def run(args,**kw):subprocess.run(args,check=True,timeout=60,**kw)
run(['patch','--batch','-p1','-i',str(patch)],cwd=out)
for name, paths in m['files'].items():assert sha(out/name)==paths['patched']
orig=(out/'src/input/input.c').read_text()
header=(out/'src/input/input_internal.h').read_text()
def extract(s,anchor):
    a=s.index(anchor); b=s.index('{',a); e=b+1; depth=1
    while depth:
        depth+=(s[e]=='{')-(s[e]=='}');e+=1
    return s[a:e]
enum=header[header.index('enum input_control_e\n'):header.index('/* Internal helpers */',header.index('enum input_control_e\n'))]
seekcase=orig[orig.index('        case INPUT_CONTROL_ORVEX_TRACKED_TIME:'):orig.index('        case INPUT_CONTROL_SET_STATE:',orig.index('        case INPUT_CONTROL_ORVEX_TRACKED_TIME:'))]
push=orig.index('#if ORVEX_ASS_TRACKED_SEEK\nstatic bool OrvexControlInvalidatesSeek')
shift=orig.index('static inline int ControlPop(', push)
host=out/'host.c'
host.write_text('''
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <stdio.h>
#include <inttypes.h>
#define ORVEX_ASS_TRACKED_SEEK 1
#define VLC_SUCCESS 0
#define VLC_EGENERIC (-1)
#define INPUT_CONTROL_FIFO_SIZE 2
#define ES_OUT_RESET_PCR 7
#define msg_Err(...) ((void)0)
#define msg_Dbg(...) ((void)0)
#define msg_Warn(...) ((void)0)
typedef int64_t vlc_tick_t;
typedef union {
 struct { bool b_fast_seek; vlc_tick_t i_val; uint64_t orvex_generation; } time;
 struct { float fov; } viewpoint;
} input_control_param_t;
typedef struct { int i_type; input_control_param_t param; } input_control_t;
typedef struct input_thread_private_t {
 bool is_stopped,b_recording,next_frame_need_data;
 struct { int out; } sink, *p_es_out;
 unsigned lock_control,wait_control;
 size_t i_control;
 input_control_t control[INPUT_CONTROL_FIFO_SIZE];
 uint64_t orvex_seek_counter,orvex_seek_pending,orvex_seek_applied;
} input_thread_private_t,input_thread_t;
static input_thread_private_t *input_priv(input_thread_t *i){return i;}
static void vlc_mutex_lock(unsigned *l){assert((*l)++==0);}
static void vlc_mutex_unlock(unsigned *l){assert((*l)--==1);}
static void vlc_cond_signal(unsigned *p){(void)p;}
static void ControlRelease(int t,const input_control_param_t *p){(void)t;(void)p;}
#define vlc_viewpoint_to_euler(...) ((void)0)
#define vlc_viewpoint_from_euler(...) ((void)0)
static void ResetFramePrevious(input_thread_t *i){(void)i;}
static void es_out_Control(int *s,int w){assert(w==ES_OUT_RESET_PCR);++*s;}
static int demux_result;
static uint64_t push_during_demux;
static uint64_t input_OrvexQueueTrackedSeek(input_thread_t *,vlc_tick_t,bool);
static int ControlSetTime(input_thread_t *i,vlc_tick_t t,bool fast){
 (void)t;(void)fast; assert(i->sink.out>0);
 if(push_during_demux){push_during_demux=0;push_during_demux=input_OrvexQueueTrackedSeek(i,1,false);}
 return demux_result;
}
'''+enum+
extract(orig,'static bool ControlIsSeekRequest( int i_type )')+'\n'+
extract(orig,'static size_t ControlGetReducedIndexLocked(')+'\n'+
orig[push:shift]+'''
static bool consume(input_thread_t *p_input,input_control_t entry) {
 input_thread_private_t *priv=p_input;int i_type=entry.i_type;input_control_param_t param=entry.param;
 bool b_force_update=false;
 switch(i_type) {
#if ORVEX_ASS_TRACKED_SEEK
'''+seekcase+'''
 default:break;
 }
 return b_force_update;
}
static input_control_t pop(input_thread_t *i) {
 assert(i->i_control);input_control_t c=i->control[0];
 --i->i_control;
 memmove(i->control,i->control+1,i->i_control*sizeof(c));return c;
}
int main(void) {
 input_thread_t a={0},b={0};a.p_es_out=&a.sink;b.p_es_out=&b.sink;
 uint64_t first=input_OrvexQueueTrackedSeek(&a,10,false);
 assert(first && a.i_control==1 && input_OrvexAppliedSeek(&a)==0 && input_OrvexAppliedSeek(&b)==0);
 input_control_t older=pop(&a);
 uint64_t second=input_OrvexQueueTrackedSeek(&a,10,false);
 assert(second>first && consume(&a,older) && !input_OrvexAppliedSeek(&a));
 assert(consume(&a,pop(&a)) && input_OrvexAppliedSeek(&a)==second);
 assert(input_ControlPush(&a,INPUT_CONTROL_SET_RATE,NULL)==VLC_SUCCESS);
 assert(input_OrvexAppliedSeek(&a)==second);pop(&a);
 assert(input_ControlPush(&a,INPUT_CONTROL_SET_ES,NULL)==VLC_SUCCESS && !input_OrvexAppliedSeek(&a));pop(&a);
 first=input_OrvexQueueTrackedSeek(&a,30,false);
 second=input_OrvexQueueTrackedSeek(&a,30,false);
 assert(first<second && a.i_control==1);
 demux_result=VLC_EGENERIC;
 assert(!consume(&a,pop(&a)) && !input_OrvexAppliedSeek(&a));
 demux_result=0;
 first=input_OrvexQueueTrackedSeek(&a,40,false);
 push_during_demux=1;assert(consume(&a,pop(&a)) && push_during_demux>first && !input_OrvexAppliedSeek(&a));
 second=push_during_demux;push_during_demux=0;
 assert(consume(&a,pop(&a)) && input_OrvexAppliedSeek(&a)==second);
 a.b_recording=true;assert(input_OrvexQueueTrackedSeek(&a,50,false)>second);
 assert(!consume(&a,pop(&a)) && !input_OrvexAppliedSeek(&a));a.b_recording=false;
 assert(input_ControlPush(&a,INPUT_CONTROL_SET_RATE,NULL)==VLC_SUCCESS);
 assert(input_ControlPush(&a,INPUT_CONTROL_SET_STATE,NULL)==VLC_SUCCESS);
 assert(!input_OrvexQueueTrackedSeek(&a,60,false) && !input_OrvexAppliedSeek(&a));
 pop(&a);pop(&a);
 assert(input_ControlPush(&a,INPUT_CONTROL_ORVEX_TRACKED_TIME,NULL)==VLC_EGENERIC);
 assert(!a.i_control && !input_OrvexAppliedSeek(&a));
 assert(input_OrvexQueueTrackedSeek(&a,65,false));assert(consume(&a,pop(&a)));
 a.orvex_seek_counter=UINT64_MAX;
 assert(!input_OrvexQueueTrackedSeek(&a,70,false) && !input_OrvexAppliedSeek(&a));
 b.is_stopped=true;
 assert(!input_OrvexQueueTrackedSeek(&b,99,false) && !input_OrvexAppliedSeek(&b));
 puts("PASS exact tracked FIFO, supersession, coalescing, demux success/failure, rejected, stopped, overflow and generation exhaustion");
}
''')
assert 'sys->orvex_seek_pending = sys->orvex_seek_applied = 0;\n#endif\n    sys->is_stopped = true;' in orig
assert seekcase.index('es_out_Control') < seekcase.index('ControlSetTime') < seekcase.index('OrvexRecordAppliedSeek')
run(['xcrun','clang','-std=gnu11','-Wall','-Wextra','-Werror','-Wno-unused-variable','-fsanitize=address,undefined',
     str(host),'-o',str(out/'host')])
run([str(out/'host')])
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
cfg=vlc/'build-iphoneos-arm64/build'
incs=[out/'src/input',out/'src',cfg,cfg/'include',vlc/'include',vlc/'src',vlc/'src/input',vlc/'src/player',vlc/'contrib/arm64-iphoneos27.2/include',vlc/'compat/stdbit']
player=out/'src/player/input.c';player.parent.mkdir(parents=True,exist_ok=True)
player.write_bytes((vlc/'src/player/input.c').read_bytes())
for gate in (0,1):
    # The copied, unchanged player input sees the changed private header.
    for f in (out/'src/input/input.c',player):
        run(['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11','-DHAVE_CONFIG_H',
            f'-DORVEX_ASS_TRACKED_SEEK={gate}','-fsyntax-only',
            *('-I'+str(x) for x in incs),str(f)])
print('PASS pinned replay and iPhoneOS arm64 input/player syntax gates 0/1; no linked app/device')
