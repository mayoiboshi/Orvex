#!/usr/bin/env python3
"""Replay the actual 0028 SPU selection/callback path; no playback or link."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--vlc', required=True, type=Path)
p.add_argument('--replay-0023', type=Path)
p.add_argument('--patch-dir', type=Path)
a = p.parse_args()
vlc = a.vlc.resolve()
repo = Path(__file__).resolve().parents[1]
base = (a.replay_0023 or repo / 'build/direct-vout-ass-supplier').resolve()
patches = (a.patch_dir or repo / 'prototypes/modern-compositor/provenance').resolve()
manifest = json.loads((patches / 'gap-witness-manifest.json').read_text())
patch = patches / '0028-ass-direct-gap-witness.patch'
sha = lambda f: hashlib.sha256(f.read_bytes()).hexdigest()
assert sha(patch) == manifest['patchSHA256']

def exact(source, start):
    a = source.index(start)
    b = source.index('{', a)
    i, depth = b + 1, 1
    while depth:
        depth += (source[i] == '{') - (source[i] == '}')
        i += 1
    return source[a:i]

host_head = r'''
#include <assert.h>
#include <limits.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define ORVEX_ASS_SPU_PROVENANCE 1
#define VOUT_SPU_CHANNEL_OSD_COUNT 1
#define VLC_TICK_MAX INT64_MAX
#define VLC_TICK_INVALID INT64_MIN
#define __MAX(a,b) ((a)>(b)?(a):(b))
#define container_of(p,t,m) ((t*)((char*)(p)-offsetof(t,m)))
#define vlc_vector_foreach_ref(p,v) for((p)=(v)->data;(p)<(v)->data+(v)->size;++(p))
#define vlc_vector_remove(v,i) do { --(v)->size;memmove(&(v)->data[i],&(v)->data[(i)+1],((v)->size-(i))*sizeof(*(v)->data)); }while(0)
typedef int64_t vlc_tick_t;
typedef int spu_t, picture_t, vout_thread_t, vlc_render_subpicture;
enum vlc_vout_order {VLC_VOUT_ORDER_PRIMARY=1};
struct orvex_ass_owner {uint64_t decoder,applied_epoch;};
struct orvex_ass_lease {struct orvex_ass_owner owner; int refs;};
struct orvex_ass_gap {struct orvex_ass_lease *lease;struct orvex_ass_owner owner;};
static struct orvex_ass_lease *orvex_AssLeaseHold(struct orvex_ass_lease *l){if(l)++l->refs;return l;}
static bool orvex_AssProofMatches(const struct orvex_ass_lease *l, struct orvex_ass_owner o){
    return l && o.decoder && o.applied_epoch && l->owner.decoder==o.decoder && l->owner.applied_epoch==o.applied_epoch;
}
typedef struct {vlc_tick_t i_start,i_stop;int64_t i_order,i_channel;bool b_ephemer,b_subtitle;} subpicture_t;
typedef struct {subpicture_t *subpic;vlc_tick_t orgstart,orgstop,start,stop;bool is_late;enum vlc_vout_order channel_order;} spu_render_entry_t;
struct spu_channel {
    struct {size_t size;spu_render_entry_t data[4];} entries;
    struct orvex_ass_lease *orvex_lease; size_t id;
    enum vlc_vout_order order; void *clock;
};
typedef struct {
    spu_t spu;
    struct {size_t size;struct spu_channel data[3];} channels;
    vlc_tick_t last_sort_date;
} spu_private_t;
static size_t spu_channel_UpdateDates(struct spu_channel *c,vlc_tick_t now){(void)now;return c->entries.size;}
static void spu_Channel_CleanEntry(spu_private_t*s,spu_render_entry_t*e){(void)s;(void)e;}
static bool fail_alloc;
static void *vlc_alloc(size_t n,size_t size){return fail_alloc?NULL:calloc(n,size);}
typedef struct vout_display_t vout_display_t;
struct vout_display_t {
    struct {void(*viewpoint_moved)(void);void *sys;} owner;
    const struct {void(*prepare)(vout_display_t*,picture_t*,const vlc_render_subpicture*,vlc_tick_t);} *ops;
};
static void VoutViewpointMoved(void){}
'''
host_tail = r'''
static struct orvex_ass_lease live={{21,4},1};
static picture_t wrong;
static vout_thread_t vo,foreign;
static bool nested;
static void prepare(vout_display_t *d,picture_t *p,const vlc_render_subpicture *s,vlc_tick_t t){
    assert(!s && t==75);
    assert(!orvex_AssGapForDisplay(d,&wrong).lease);
    assert(!vout_AssGap(&foreign,d,p).lease);
    assert(!orvex_AssGapForDisplay(NULL,p).lease);
    if(nested){assert(!orvex_AssGapForDisplay(d,p).lease);return;}
    struct orvex_ass_gap actual=orvex_AssGapForDisplay(d,p);
    assert(actual.lease==&live && actual.owner.applied_epoch==4);
    --actual.lease->refs;
    nested=true;
    OrvexPrepareWithAssGap(&vo,d,p,NULL,t,(struct orvex_ass_gap){0});
    nested=false;
    actual=orvex_AssGapForDisplay(d,p);
    assert(actual.lease==&live);
    --actual.lease->refs;
    live.owner.applied_epoch++;
    assert(!orvex_AssGapForDisplay(d,p).lease);
    live.owner.applied_epoch--;
}
int main(void){
    spu_private_t sys={.channels={.size=2}};
    struct spu_channel *osd=&sys.channels.data[0],*a=&sys.channels.data[1];
    a->id=1;a->clock=&vo;a->order=VLC_VOUT_ORDER_PRIMARY;a->orvex_lease=&live;
    size_t count=99; bool gap=false;
    assert(SpuSelectedAssLeaseLocked(&sys)==&live);
    assert(!spu_SelectSubpictures(&sys.spu,100,105,false,&count,&gap)&&!count&&gap);
    assert(!spu_SelectSubpictures(&sys.spu,100,105,true,&count,&gap)&&!gap);
    assert(!spu_SelectSubpictures(&sys.spu,100,VLC_TICK_MAX,false,&count,&gap)&&!gap);
    assert(!spu_SelectSubpictures(&sys.spu,100,VLC_TICK_INVALID,false,&count,&gap)&&!gap);
    subpicture_t cue={.i_start=120,.i_stop=130,.i_channel=1,.b_subtitle=true};
    a->entries.size=1;
    a->entries.data[0]=(spu_render_entry_t){.subpic=&cue,.orgstart=120,.orgstop=130,.start=120,.stop=130};
    assert(!spu_SelectSubpictures(&sys.spu,100,105,false,&count,&gap)&&!count&&gap);
    fail_alloc=true;
    assert(!spu_SelectSubpictures(&sys.spu,100,105,false,&count,&gap)&&!gap);
    fail_alloc=false;
    a->entries.data[0].start=VLC_TICK_MAX;
    assert(!spu_SelectSubpictures(&sys.spu,100,105,false,&count,&gap)&&!gap);
    a->entries.data[0].start=120;a->entries.data[0].stop=VLC_TICK_INVALID;
    assert(!spu_SelectSubpictures(&sys.spu,100,105,false,&count,&gap)&&!gap);
    a->entries.data[0].stop=130;
    spu_render_entry_t *arr=spu_SelectSubpictures(&sys.spu,121,125,false,&count,&gap);
    assert(arr&&count==1&&!gap); free(arr);
    assert(!spu_SelectSubpictures(&sys.spu,131,135,false,&count,&gap)&&!count&&gap);
    subpicture_t osd_entry={.i_start=95,.i_stop=200};
    osd->entries.size=1;
    osd->entries.data[0]=(spu_render_entry_t){.subpic=&osd_entry,.orgstart=95,.orgstop=200,.start=95,.stop=200};
    arr=spu_SelectSubpictures(&sys.spu,135,140,false,&count,&gap);
    assert(arr&&count==1&&!gap);free(arr);
    sys.channels.size=3;sys.channels.data[2].clock=&vo;
    assert(!SpuSelectedAssLeaseLocked(&sys));
    a->clock=NULL;sys.channels.size=2;
    assert(!SpuSelectedAssLeaseLocked(&sys));
    assert(!OrvexCaptureAssGap(&live,(struct orvex_ass_owner){21,3},true).lease);
    assert(!OrvexCaptureAssGap(&live,live.owner,false).lease);
    struct orvex_ass_gap saved=OrvexCaptureAssGap(&live,live.owner,true);
    assert(saved.lease==&live && live.refs==2);
    vout_display_t d={.owner={VoutViewpointMoved,&vo}};
    typeof(*d.ops) ops={.prepare=prepare};d.ops=&ops;
    picture_t pic=0;
    assert(!orvex_AssGapForDisplay(&d,&pic).lease);
    OrvexPrepareWithAssGap(&vo,&d,&pic,NULL,75,saved);
    assert(!orvex_AssGapForDisplay(&d,&pic).lease);
    --saved.lease->refs;
    assert(live.refs==1);
    puts("PASS real selector and exact callback; empty/not-due/expired vs alloc failure/invalid clock/OSD/ambiguous/old lease/nested wrong prepare");
}
'''

with tempfile.TemporaryDirectory(prefix='orvex-gap-test.') as scratch:
    out = Path(scratch)
    for n, h in manifest['baseSHA256'].items():
        src, dest = base/n, out/n
        assert sha(src) == h, (n, 'expected exact 0023 replay')
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(src.read_bytes())
    subprocess.run(['patch', '--batch', '-p1', '-i', str(patch)], cwd=out, check=True)
    for n, h in manifest['patchedSHA256'].items():
        assert sha(out/n) == h, n
    spu = (out/'src/video_output/vout_subpictures.c').read_text()
    vout = (out/'src/video_output/video_output.c').read_text()
    wrap = (out/'src/video_output/vout_wrapper.c').read_text()
    assert spu.index('if (!subpicture_array)') < spu.index('OrvexCaptureAssGap(lease, owner, healthy_empty)') < spu.index('/* Updates the subpictures */')
    assert 'render_type == RENDER_PICTURE_NORMAL ? &gap : NULL' in vout
    assert 'gap && sys->spu && !sys->pause.is_on' in vout
    assert 'OrvexPrepareWithAssGap(&sys->obj, vd, todisplay, subpic, system_pts, gap)' in vout
    snippets = [
        (spu, 'static struct orvex_ass_lease *SpuSelectedAssLeaseLocked'),
        (spu, 'static bool OrvexAssRenderDateValid'),
        (spu, 'static struct orvex_ass_gap OrvexCaptureAssGap'),
        (spu, 'static bool\nspu_render_entry_IsSelected'),
        (spu, 'static spu_render_entry_t *\nspu_SelectSubpictures'),
        (vout, 'struct orvex_ass_prepare {'),
        (vout, 'static void OrvexPrepareWithAssGap'),
        (vout, 'struct orvex_ass_gap vout_AssGap'),
        (wrap, 'struct orvex_ass_gap orvex_AssGapForDisplay'),
    ]
    pieces = [exact(s, f) for s, f in snippets]
    pieces[5] += ';\nstatic _Thread_local const struct orvex_ass_prepare *orvex_ass_prepare;'
    (out/'host.c').write_text(host_head + '\n'.join(pieces) + host_tail)
    subprocess.run(['xcrun','clang','-std=gnu11','-Wall','-Wextra','-Werror','-fsanitize=address,undefined',
        str(out/'host.c'),'-o',str(out/'host')], check=True)
    subprocess.run([str(out/'host')], check=True)
    sdk = subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    cfg = vlc/'build-iphoneos-arm64/build'
    incs = [cfg,cfg/'include',vlc/'include',out/'src',vlc/'src',vlc/'contrib/arm64-iphoneos27.2/include',vlc/'compat/stdbit']
    for gate in (0,1):
        for n in manifest['patchedSHA256']:
            if n.endswith('.c'):
                cmd = ['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11',
                       '-DHAVE_CONFIG_H','-DORVEX_ASS_SPU_PROVENANCE='+str(gate),'-fsyntax-only']
                subprocess.run(cmd + [x for d in incs+[vlc/Path(n).parent] for x in ('-I',str(d))]
                               + [str(out/n)], check=True, timeout=45)
    assert all(sha(base/n)==h for n,h in manifest['baseSHA256'].items())
print('PASS exact replay + host ASan/UBSan + actual three iPhoneOS arm64 units gates 0/1; no link, app or device')
