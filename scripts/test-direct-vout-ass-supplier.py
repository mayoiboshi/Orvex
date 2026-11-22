#!/usr/bin/env python3
"""Actual direct vout expected-ASS source replay + host policy/SDK checks."""
import argparse,hashlib,json,pathlib,subprocess
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--vlc',required=True,type=pathlib.Path);vlc=p.parse_args().vlc.resolve()
r=pathlib.Path(__file__).resolve().parents[1]; d=r/'prototypes/modern-compositor/provenance'
out=r/'build/direct-vout-ass-supplier'; out.mkdir(parents=True,exist_ok=True)
m=json.loads((d/'vout-supplier-manifest.json').read_text())
patch=d/'0023-direct-vout-ass-supplier.patch'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(patch)==m['patchSHA256']
bases={'pub':r/'build/retained-ass-publication','sel':r/'build/ass-live-selected-lease',
       'producer':r/'build/ass-producer-provenance','pinned':vlc}
for name,h in m['baseSHA256'].items():
    src=bases[m['baseFor'][name]]/name
    assert sha(src)==h,(name,'unexpected baseline; replay 0020,0021,0022 first')
    (out/name).parent.mkdir(parents=True,exist_ok=True)
    (out/name).write_bytes(src.read_bytes())
subprocess.run(['patch','--batch','-p1','-i',str(patch)],cwd=out,check=True,timeout=15)
for name,h in m['patchedSHA256'].items(): assert sha(out/name)==h,name

def exact(src,start):
    a=src.index(start); b=src.index('{',a); i=b+1; depth=1
    while depth:
        depth+=(src[i]=='{')-(src[i]=='}');i+=1
    return src[a:i]

spu=(out/'src/video_output/vout_subpictures.c').read_text()
sub=(out/'src/misc/subpicture.c').read_text()
vout=(out/'src/video_output/video_output.c').read_text()
wrapper=(out/'src/video_output/vout_wrapper.c').read_text()
dec=(out/'src/input/decoder.c').read_text()
es=(out/'src/input/es_out.c').read_text()
renderer=(out/'modules/video_output/apple/VLCSampleBufferDisplay.m').read_text()
assert 'orvex_AssPauseDecoderProof(p_es->p_dec);\n#endif\n\n    input_SendEventCache' in es
assert 'vout_AssBindChannel(p_vout, p_owner->spu.channel, p_owner->orvex_ass_lease);' in dec
assert 'orvex_AssExpectedForDisplay(vd);' in renderer and 'expectedAssDecoder' not in renderer
assert dec.count('!p_owner->orvex_ass_preflight_pause && p_owner->orvex_ass_selected ?')==2
assert 'orvex_AssLeaseRetire(sys->channels.data[i].orvex_lease);' in spu
host='''
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdio.h>
#define ORVEX_ASS_SPU_PROVENANCE 1
#define container_of(p,type,member) ((type*)((char*)(p)-offsetof(type,member)))
#define VOUT_THREAD_TO_SYS(p) container_of(p,vout_thread_sys_t,obj)
struct orvex_ass_lease {uint64_t decoder; atomic_uint_fast64_t eligible_epoch;atomic_bool retired;};
struct orvex_ass_owner {uint64_t decoder,applied_epoch;};
typedef int spu_t, vout_thread_t;
enum {VLC_VOUT_ORDER_PRIMARY=1};
struct spu_channel {int order; void *clock; struct orvex_ass_lease *orvex_lease;};
typedef struct {spu_t spu;unsigned lock;struct {size_t size;struct spu_channel data[3];} channels;} spu_private_t;
static void vlc_mutex_lock(unsigned *l){assert((*l)++==0);}
static void vlc_mutex_unlock(unsigned *l){assert((*l)--==1);}
typedef struct {struct {void(*viewpoint_moved)(void);void *sys;} owner;} vout_display_t;
typedef struct {vout_thread_t obj;bool dummy;spu_t *spu;vout_display_t *display;} vout_thread_sys_t;
typedef struct {
 unsigned *p_fifo;bool orvex_ass_preflight_pause;struct orvex_ass_lease *orvex_ass_lease;
} vlc_input_decoder_t;
static void vlc_fifo_Lock(unsigned *lock){vlc_mutex_lock(lock);}
static void vlc_fifo_Unlock(unsigned *lock){vlc_mutex_unlock(lock);}
static void orvex_AssLeasePublish(struct orvex_ass_lease *lease,uint64_t e){atomic_store(&lease->eligible_epoch,e);}
static void VoutViewpointMoved(void){}
static void Foreign(void){}
'''+ '\n'.join(exact(s,a) for s,a in [
(sub,'struct orvex_ass_owner orvex_AssLeaseCurrent('),
(sub,'void orvex_AssLeaseRetire('),
(spu,'struct orvex_ass_owner spu_AssExpected('),
(vout,'struct orvex_ass_owner vout_AssExpected('),
(wrapper,'struct orvex_ass_owner orvex_AssExpectedForDisplay('),
(dec,'void orvex_AssPauseDecoderProof(')])+'''
static void expect(struct orvex_ass_owner actual,uint64_t id,uint64_t epoch){
    assert(actual.decoder==id&&actual.applied_epoch==epoch);
}
int main(void){
 struct orvex_ass_lease a={77,2,false};
 int clock;
 spu_private_t spu={0};
 vout_thread_sys_t vout={.spu=&spu.spu};vout_display_t vd={.owner={VoutViewpointMoved,&vout.obj}};
 vout.display=&vd;
 expect(orvex_AssExpectedForDisplay(NULL),0,0);
 expect(orvex_AssExpectedForDisplay(&vd),0,0);
 spu.channels.size=1;
 spu.channels.data[0]=(struct spu_channel){VLC_VOUT_ORDER_PRIMARY,NULL,&a};
 expect(orvex_AssExpectedForDisplay(&vd),0,0); // OSD is not runtime selection
 spu.channels.data[0].clock=&clock;
 expect(orvex_AssExpectedForDisplay(&vd),77,2);
 vd.owner.viewpoint_moved=Foreign;
 expect(orvex_AssExpectedForDisplay(&vd),0,0);
 vd.owner.viewpoint_moved=VoutViewpointMoved;
 vout.display=NULL;
 expect(orvex_AssExpectedForDisplay(&vd),0,0); // superseded display
 vout.display=&vd;
 spu.channels.size=2;
 spu.channels.data[1]=(struct spu_channel){VLC_VOUT_ORDER_PRIMARY,&clock,NULL};
 expect(orvex_AssExpectedForDisplay(&vd),0,0); // no-proof competing channel still blocks
 spu.channels.data[1].clock=NULL;
 expect(orvex_AssExpectedForDisplay(&vd),77,2);
 unsigned fifo=0;vlc_input_decoder_t decoder={.p_fifo=&fifo,.orvex_ass_lease=&a};
 orvex_AssPauseDecoderProof(&decoder);
 assert(decoder.orvex_ass_preflight_pause);
 expect(orvex_AssExpectedForDisplay(&vd),0,0);
 atomic_store(&a.eligible_epoch,3);
 expect(orvex_AssExpectedForDisplay(&vd),77,3);
 orvex_AssLeaseRetire(&a);
 atomic_store(&a.eligible_epoch,4);
 expect(orvex_AssExpectedForDisplay(&vd),0,0); // competing channel cannot be revived by old flush
 assert(!fifo&&!spu.lock);
 puts("PASS actual direct vout ASS supplier: exact owner, pending seek, OSD, ambiguity, replacement");
}
'''
(out/'host.c').write_text(host)
subprocess.run(['xcrun','clang','-std=gnu11','-Wall','-Wextra','-Werror',str(out/'host.c'),'-o',str(out/'host')],check=True,timeout=30)
subprocess.run([str(out/'host')],check=True,timeout=15)
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
cfg=vlc/'build-iphoneos-arm64/build'
incs=[cfg,cfg/'include',vlc/'include',out/'src',vlc/'src',vlc/'contrib/arm64-iphoneos27.2/include',vlc/'compat/stdbit']
for gate in (0,1):
    for name in m['patchedSHA256']:
        if name.endswith('.c'):
            cmd=['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11','-DHAVE_CONFIG_H',
                 '-DORVEX_ASS_SPU_PROVENANCE='+str(gate),'-fsyntax-only']
            subprocess.run(cmd+[a for d in incs+[vlc/pathlib.Path(name).parent] for a in ('-I',str(d))]+[str(out/name)],check=True,timeout=45)
compile_receipt=json.loads((r/'build/stock-evidence/compile-receipt.json').read_text())
base=next(c for c in compile_receipt['commands'] if '-fsyntax-only' in c and 'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c)
replay=r/'build/retained-ass-publication/prototypes/modern-compositor'
incs=[replay/'publisher',replay/'owned-publication',out/'src',r/'prototypes/modern-rn-adapter',
      r/'prototypes/modern-rn-adapter/renderer',r/'prototypes/modern-compositor']
for gate in (0,1):
    cmd=base[:-1]+['-I'+str(x) for x in incs]+['-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=1',
       '-DORVEX_OWNED_COMPOSITION_PREPARATION=1','-DORVEX_COMPOSED_PUBLISHER=1','-DORVEX_ASS_SPU_PROVENANCE=1',
       '-DORVEX_LIVE_ASS_PUBLICATION='+str(gate)]
    subprocess.run(cmd+[str(out/'modules/video_output/apple/VLCSampleBufferDisplay.m')],check=True,timeout=45)
print('PASS exact source replay and six core units plus actual renderer iPhoneOS arm64 gates 0/1; no link or device')
