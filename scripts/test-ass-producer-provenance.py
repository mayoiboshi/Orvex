#!/usr/bin/env python3
"""Replay the pinned core-private provenance patch without touching frozen VLC."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--vlc', required=True, type=Path)
args = parser.parse_args()
vlc = args.vlc.resolve()
root = Path(__file__).resolve().parents[1]
proto = root / 'prototypes/modern-compositor/provenance'
manifest = json.loads((proto / 'manifest.json').read_text())
patch = proto / '0020-ass-producer-provenance.patch'
out = root / 'build/ass-producer-provenance'
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(patch) == manifest['patchSHA256']
for name, expected in manifest['sourceSHA256'].items():
    src, dst = vlc / name, out / name
    assert sha(src) == expected, src
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes(src.read_bytes())
subprocess.run(['patch','--batch','-p1','-i',str(patch)],cwd=out,check=True,timeout=15)
for name, expected in manifest['patchedSHA256'].items():
    assert sha(out/name) == expected, name

decoder = (out/'src/input/decoder.c').read_text()
spu = (out/'src/misc/subpicture.c').read_text()
render = (out/'src/video_output/vout_subpictures.c').read_text()
assert decoder.count('OrvexAdvanceAssEpoch(epoch), memory_order_relaxed);') == 2
assert decoder.index('orvex_AssStamp(p_subpic,') > decoder.index('p_subpic = subpicture_New( p_updater );')
assert render.index('orvex_AssRecordRendered(output, subpic, appended);') > render.index('SpuRenderRegion(spu, &area')
policy = decoder[decoder.index('static atomic_uint_fast64_t orvex_next_ass_decoder'):decoder.index('#endif', decoder.index('static uint64_t OrvexAdvanceAssEpoch'))]
start = spu.index('void orvex_AssStamp(')
end = spu.index('void vlc_render_subpicture_Delete(')
source = spu[start:end]
# Initial #if from original source is immediately before the extracted function.
preamble = '''
#include <assert.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <pthread.h>
#define ORVEX_ASS_SPU_PROVENANCE 1
#define unlikely(x) (x)
struct orvex_ass_owner {uint64_t decoder,applied_epoch;};
typedef int video_format_t;
static void video_format_Init(int *dest,int value){ *dest=value; }
typedef struct subpicture_private_t {
  video_format_t src,dst;
  unsigned display_width,display_height;
  struct orvex_ass_owner orvex_owner;
} subpicture_private_t;
struct subpicture_t;
struct host_updater_ops {void (*destroy)(struct subpicture_t *);};
static void video_format_Clean(int *value){ assert(*value==0); }
typedef struct subpicture_t {
  int i_order, i_alpha;
  bool b_fade, b_subtitle;
  struct {struct host_updater_ops *ops;void *sys;} updater;
  struct {size_t size;} regions;
  subpicture_private_t *p_private;
} subpicture_t;
typedef __typeof__(((subpicture_t *)0)->updater) subpicture_updater_t;
typedef struct {struct {size_t size;} regions; int64_t i_order;} vlc_render_subpicture;
#define vlc_vector_init(v) ((void)((v)->size=0))
#define vlc_spu_regions_init(v) vlc_vector_init(v)
#define vlc_spu_regions_Clear(v) vlc_vector_init(v)
'''
tests = '''
static void equal(struct orvex_ass_owner got, uint64_t id, uint64_t epoch) {
    assert(got.decoder==id && got.applied_epoch==epoch);
}
static void *next(void *out) {
    *(uint64_t*)out=OrvexNewAssDecoder();
    return NULL;
}
int main(void) {
    enum { count = 16 };
    pthread_t threads[count];
    uint64_t ids[count]={0};
    for (size_t i=0;i<count;i++) assert(pthread_create(&threads[i],NULL,next,&ids[i])==0);
    for (size_t i=0;i<count;i++) assert(pthread_join(threads[i],NULL)==0);
    for (size_t i=0;i<count;i++) {
        assert(ids[i]!=0);
        for(size_t j=0;j<i;j++) assert(ids[j]!=ids[i]);
    }
    struct orvex_ass_owner a={ids[0],1}, b={ids[1],1};
    subpicture_updater_t updater={0};
    subpicture_t *old=subpicture_New(NULL),*fresh=subpicture_New(&updater),
                *other=subpicture_New(NULL),*osd=subpicture_New(NULL),*unknown=subpicture_New(NULL);
    assert(old && fresh && other && osd && unknown);
    equal(orvex_AssOwner(old),0,0);
    equal(orvex_AssOwner(fresh),0,0);
    orvex_AssStamp(old,(struct orvex_ass_owner){a.decoder,0});
    assert(!old->p_private);
    orvex_AssStamp(old,a);
    orvex_AssStamp(old,b); // never relabel an already-owned output
    orvex_AssStamp(fresh,(struct orvex_ass_owner){a.decoder,OrvexAdvanceAssEpoch(a.applied_epoch)});
    orvex_AssStamp(other,b);
    orvex_AssStamp(osd,a); // even a stamped non-subtitle is rejected
    old->b_subtitle=fresh->b_subtitle=other->b_subtitle=unknown->b_subtitle=true;
    equal(orvex_AssOwner(old),a.decoder,1);
    equal(orvex_AssOwner(fresh),a.decoder,2);
    const subpicture_t *invalid[]={fresh,other,osd,unknown};
    for(size_t i=0;i<sizeof(invalid)/sizeof(*invalid);i++) {
        vlc_render_subpicture *r=vlc_render_subpicture_New();
        assert(r);
        equal(orvex_AssRenderedOwner(r),0,0);
        r->regions.size++;
        orvex_AssRecordRendered(r,old,true);
        r->regions.size++;
        orvex_AssRecordRendered(r,old,true);
        equal(orvex_AssRenderedOwner(r),a.decoder,1);
        r->regions.size++;
        orvex_AssRecordRendered(r,invalid[i],true);
        equal(orvex_AssRenderedOwner(r),0,0);
        orvex_AssRecordRendered(r,old,true); // sticky after bad region
        equal(orvex_AssRenderedOwner(r),0,0);
        free(r);
    }
    vlc_render_subpicture *r=vlc_render_subpicture_New();
    r->regions.size=1;
    orvex_AssRecordRendered(r,old,true);
    orvex_AssRecordRendered(r,old,false); // output insertion failed
    equal(orvex_AssRenderedOwner(r),0,0);
    free(r);
    assert(OrvexAdvanceAssEpoch(UINT64_MAX)==0 && OrvexAdvanceAssEpoch(0)==0);
    atomic_store(&orvex_next_ass_decoder,UINT64_MAX);
    assert(OrvexNewAssDecoder()==UINT64_MAX && OrvexNewAssDecoder()==0 && OrvexNewAssDecoder()==0);
    subpicture_t *inputs[]={old,fresh,other,osd,unknown};
    for(size_t i=0;i<sizeof(inputs)/sizeof(*inputs);i++)subpicture_Delete(inputs[i]);
    puts("PASS actual producer stamp/batch provenance: concurrent IDs, no updater, mixed, OSD, unknown, OOM, old epoch");
}
'''
# Rendered-batch Delete is beyond the extraction; producer Delete runs unchanged.
host = out/'host.c'
host.write_text(preamble + policy + '#if ORVEX_ASS_SPU_PROVENANCE\n' + source + tests)
subprocess.run(['xcrun','clang','-std=gnu11','-Wall','-Werror','-Wextra',str(host),'-o',str(out/'host')],check=True,timeout=30)
subprocess.run([str(out/'host')],check=True,timeout=15)

sdk = subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
build = vlc/'build-iphoneos-arm64/build'
inc = [build,build/'include',vlc/'include',out/'src',vlc/'src',
       vlc/'contrib/arm64-iphoneos27.2/include',vlc/'compat/stdbit']
for gate in (0,1):
    for name in manifest['sourceSHA256']:
        if not name.endswith('.c'):
            continue
        path = out/name
        subprocess.run(['xcrun','--sdk','iphoneos','clang','-target','arm64-apple-ios26.0',
                        '-isysroot',sdk,'-std=gnu11','-DHAVE_CONFIG_H',
                        f'-DORVEX_ASS_SPU_PROVENANCE={gate}',
                        *[arg for d in inc+[vlc/Path(name).parent] for arg in ('-I',str(d))],
                        '-fsyntax-only',str(path)],check=True,timeout=60)
for name, expected in manifest['sourceSHA256'].items():
    assert sha(vlc/name) == expected, name
print('PASS frozen VLC core replay, actual host policy, and iOS arm64 syntax at gates 0/1; no link or device')
