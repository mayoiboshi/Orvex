#!/usr/bin/env python3
"""Replay and verify exact direct prepare's selected-lease tracked-seek join."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

arg = argparse.ArgumentParser(description=__doc__)
arg.add_argument('--vlc', required=True, type=Path)
arg.add_argument('--repo', default=Path(__file__).resolve().parents[1], type=Path)
arg.add_argument('--patch-dir', type=Path)
args = arg.parse_args()
repo, vlc = args.repo.resolve(), args.vlc.resolve()
pinned_patches = repo / 'prototypes/modern-compositor/provenance'
patches = (args.patch_dir or pinned_patches).resolve()


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load(directory, name):
    return json.loads((directory / name).read_text())


def run(command, **kwargs):
    return subprocess.run(command, check=True, timeout=90, **kwargs)


def extract(source, start):
    a = source.index(start)
    b = source.index('{', a)
    depth, i = 1, b + 1
    while depth:
        depth += (source[i] == '{') - (source[i] == '}')
        i += 1
    return source[a:i]


with tempfile.TemporaryDirectory(prefix='orvex-applied-direct.') as td:
    tree = Path(td)
    supplier = repo / 'build/direct-vout-ass-supplier'
    seek = repo / 'build/ass-tracked-seek-check'

    def copy(name, source):
        (tree / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / name, tree / name)

    def apply(directory, name, digest):
        assert sha(directory / name) == digest
        run(['patch', '--batch', '-p1', '-i', directory / name], cwd=tree)

    for patch, manifest in (
        ('0030-core-opaque-seek-receipt.patch', 'opaque-seek-receipt-manifest.json'),
        ('0031-exact-tracked-esout-reset.patch', 'tracked-reset-manifest.json'),
        ('0032-tracked-ass-decoder-apply.patch', 'tracked-decoder-apply-manifest.json'),
    ):
        data = load(pinned_patches, manifest)
        for name, row in data['files'].items():
            source = {'pinned': vlc, 'supplier': supplier}.get(
                row.get('stage'), seek if manifest == 'opaque-seek-receipt-manifest.json' else None)
            if source:
                copy(name, source)
            assert sha(tree / name) == row['base'], name
        apply(pinned_patches, patch, data['patch'])
        for name, row in data['files'].items():
            assert sha(tree / name) == row['patched'], name

    data = load(pinned_patches, 'gap-witness-manifest.json')
    for name, digest in data['baseSHA256'].items():
        copy(name, supplier)
        assert sha(tree / name) == digest, name
    apply(pinned_patches, '0028-ass-direct-gap-witness.patch', data['patchSHA256'])
    for name, digest in data['patchedSHA256'].items():
        assert sha(tree / name) == digest, name

    misc = 'src/misc/subpicture.c'
    copy(misc, supplier)
    assert sha(tree / misc) == load(pinned_patches, 'vout-supplier-manifest.json')['patchedSHA256'][misc]
    data = load(patches, 'applied-seek-direct-output-manifest.json')
    for name, row in data['files'].items():
        assert sha(tree / name) == row['base'], name
    apply(patches, '0035-applied-seek-direct-output.patch', data['patchSHA256'])
    for name, row in data['files'].items():
        assert sha(tree / name) == row['patched'], name

    inp = (tree / 'src/input/input.c').read_text()
    lease = (tree / misc).read_text()
    dec = (tree / 'src/input/decoder.c').read_text()
    spu = (tree / 'src/video_output/vout_subpictures.c').read_text()
    output = (tree / 'src/video_output/video_output.c').read_text()
    wrap = (tree / 'src/video_output/vout_wrapper.c').read_text()
    decoder_finish = extract(dec, 'static void OrvexFinishTrackedASSFlush(')
    assert decoder_finish.index('module_flushed') < decoder_finish.index('orvex_AssLeaseRecordSeek')
    apply_region = dec[dec.index('const bool module_flushed = DecoderThread_Flush(p_owner);'):]
    assert apply_region.index('orvex_AssLeasePublish') < apply_region.index('OrvexFinishTrackedASSFlush')
    host = tree / 'actual-host.c'
    host.write_text(r'''
#include <assert.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#define ORVEX_ASS_TRACKED_SEEK 1
typedef atomic_uint vlc_atomic_rc_t;
static void vlc_atomic_rc_init(vlc_atomic_rc_t *r) { atomic_init(r,1); }
static void vlc_atomic_rc_inc(vlc_atomic_rc_t *r) { assert(atomic_fetch_add(r,1)); }
static bool vlc_atomic_rc_dec(vlc_atomic_rc_t *r) { unsigned x=atomic_fetch_sub(r,1); assert(x); return x==1; }
typedef unsigned vlc_mutex_t;
static void vlc_mutex_init(vlc_mutex_t *m) { *m=0; }
static void vlc_mutex_lock(vlc_mutex_t *m) { assert(!(*m)++); }
static void vlc_mutex_unlock(vlc_mutex_t *m) { assert((*m)--==1); }
struct orvex_ass_owner { uint64_t decoder,applied_epoch; };
struct orvex_ass_lease;
struct orvex_ass_gap { struct orvex_ass_lease *lease;struct orvex_ass_owner owner; };
typedef int spu_t,picture_t,vlc_render_subpicture,vlc_tick_t,vlc_viewpoint_t;
typedef struct vout_display_t vout_display_t;
typedef struct vout_thread_t vout_thread_t;
typedef vout_thread_t vout_thread_sys_t;
#define VOUT_THREAD_TO_SYS(x) (x)
#define container_of(p,t,m) ((t*)((char*)(p)-offsetof(t,m)))
enum { VLC_VOUT_ORDER_PRIMARY=1 };
struct spu_channel { void *clock; int order; struct orvex_ass_lease *orvex_lease; };
typedef struct { spu_t spu; vlc_mutex_t lock;
  struct { size_t size; struct spu_channel data[2]; } channels; } spu_private_t;
struct vout_display_t {
    struct {void(*viewpoint_moved)(void*,const vlc_viewpoint_t*);void *sys;} owner;
    const struct {void(*prepare)(vout_display_t*,picture_t*,const vlc_render_subpicture*,vlc_tick_t);} *ops;
};
struct vout_thread_t { bool dummy; spu_t *spu; vout_display_t *display; };
static void var_SetAddress(vout_thread_t *v,const char*s,void*p){(void)v;(void)s;(void)p;}
typedef struct vlc_input_decoder_t {
    struct orvex_seek_receipt *orvex_ass_pending_seek,*orvex_ass_flushed_seek;
    struct orvex_ass_lease *orvex_ass_lease;
    bool orvex_ass_selected,orvex_ass_retired,aborting,orvex_ass_preflight_pause;
    uint64_t orvex_ass_flushed_epoch;
} vlc_input_decoder_t;
''' + inp[inp.index('enum orvex_seek_receipt_state {'):
              inp.index('static struct orvex_seek_receipt *OrvexHoldPendingSeek(')]
    + lease[lease.index('struct orvex_ass_lease {'):lease.index('void orvex_AssStamp(')]
    + extract(dec, "static void OrvexClearTrackedASSFlush(") + "\n"
    + decoder_finish + '\n'
    + extract(spu, 'static struct orvex_ass_lease *SpuSelectedAssLeaseLocked(') + '\n'
    + extract(spu, 'bool spu_AssAppliedSeekMatches(') + '\n'
    + output[output.index('struct orvex_ass_prepare {'):output.index('struct orvex_ass_gap vout_AssGap(')]
    + extract(wrap, 'static void VoutViewpointMoved(') + '\n'
    + extract(wrap, 'bool orvex_AssAppliedSeekForDisplay(') + r'''

static struct orvex_ass_lease *lease_a,*lease_b;
static struct orvex_seek_receipt *receipt_a,*receipt_b;
static const struct orvex_ass_owner expect={19,7};
static picture_t other;
static vout_display_t *original;
static spu_private_t selected;
static bool allow;
static void other_callback(void *a,const vlc_viewpoint_t*b){ (void)a;(void)b; }
static void prepare(vout_display_t *d,picture_t *p,const vlc_render_subpicture *s,vlc_tick_t t)
{
    (void)s;(void)t;
    assert(orvex_AssAppliedSeekForDisplay(d,p,lease_a,expect,receipt_a)==allow);
    assert(!orvex_AssAppliedSeekForDisplay(d,&other,lease_a,expect,receipt_a));
    assert(!orvex_AssAppliedSeekForDisplay(d,p,lease_b,expect,receipt_a));
    assert(!orvex_AssAppliedSeekForDisplay(d,p,lease_a,expect,receipt_b));
    assert(!orvex_AssAppliedSeekForDisplay(d,p,lease_a,(struct orvex_ass_owner){19,8},receipt_a));
    if (d!=original) assert(!orvex_AssAppliedSeekForDisplay(original,p,lease_a,expect,receipt_a));
}
static struct orvex_seek_receipt *receipt(int state)
{
    struct orvex_seek_receipt *r=malloc(sizeof(*r));assert(r);
    vlc_atomic_rc_init(&r->refs);atomic_init(&r->state,state);
    return r;
}
int main(void)
{
    lease_a=orvex_AssLeaseNew(19); lease_b=orvex_AssLeaseNew(19); assert(lease_a&&lease_b);
    receipt_a=receipt(ORVEX_SEEK_DIRECT_RESET);
    receipt_b=receipt(ORVEX_SEEK_DIRECT_RESET|ORVEX_SEEK_APPLIED);
    vlc_input_decoder_t d={.orvex_ass_lease=lease_a,.orvex_ass_selected=true,
       .orvex_ass_pending_seek=orvex_SeekReceiptHold(receipt_a)};
    orvex_AssLeasePublish(lease_a,7); orvex_AssLeasePublish(lease_b,7);
    OrvexFinishTrackedASSFlush(&d,true,7);
    assert(atomic_load(&receipt_a->refs)==3);
    selected.channels.size=1;
    selected.channels.data[0]=(struct spu_channel){&selected,VLC_VOUT_ORDER_PRIMARY,lease_a};
    vout_thread_t v={.spu=&selected.spu};
    const typeof(*v.display->ops) ops={prepare};
    vout_display_t yes={.owner={VoutViewpointMoved,&v},.ops=&ops};
    vout_display_t foreign={.owner={other_callback,&v},.ops=&ops};
    vout_display_t replacement=yes;
    original=&yes; v.display=&yes;
    picture_t pic=1;
    assert(!orvex_AssAppliedSeekForDisplay(&yes,&pic,lease_a,expect,receipt_a));
    OrvexPrepareWithAssGap(&v,&yes,&pic,NULL,1,(struct orvex_ass_gap){0});
    atomic_fetch_or(&receipt_a->state,ORVEX_SEEK_APPLIED);
    allow=true;
    OrvexPrepareWithAssGap(&v,&yes,&pic,NULL,1,(struct orvex_ass_gap){0});
    /* No borrowed decoder required once the fresh epoch was published.
       Release its independent reference before trying invalidations. */
    orvex_SeekReceiptRelease(d.orvex_ass_flushed_seek);
    assert(atomic_load(&receipt_a->refs)==2);
    allow=false;
    OrvexPrepareWithAssGap(&v,&foreign,&pic,NULL,1,(struct orvex_ass_gap){0});
    OrvexPrepareWithAssGap(&v,&replacement,&pic,NULL,1,(struct orvex_ass_gap){0});
    v.display=&replacement; /* exact later callback on old output */
    OrvexPrepareWithAssGap(&v,&yes,&pic,NULL,1,(struct orvex_ass_gap){0});
    v.display=&yes;
    selected.channels.data[1]=selected.channels.data[0];selected.channels.size=2;
    OrvexPrepareWithAssGap(&v,&yes,&pic,NULL,1,(struct orvex_ass_gap){0});
    selected.channels.size=1;
    atomic_fetch_or(&receipt_a->state,ORVEX_SEEK_RETIRED);
    OrvexPrepareWithAssGap(&v,&yes,&pic,NULL,1,(struct orvex_ass_gap){0});
    orvex_AssLeasePublish(lease_a,8); assert(atomic_load(&receipt_a->refs)==1);
    orvex_AssLeaseRecordSeek(lease_a,7,receipt_b); assert(atomic_load(&receipt_b->refs)==1);
    orvex_AssLeaseRecordSeek(lease_a,8,receipt_b);
    assert(orvex_AssLeaseAppliedSeekMatches(lease_a,(struct orvex_ass_owner){19,8},receipt_b));
    d.orvex_ass_flushed_seek=orvex_SeekReceiptHold(receipt_b);
    OrvexClearTrackedASSFlush(&d);
    assert(atomic_load(&receipt_b->refs)==1);
    assert(!orvex_AssLeaseAppliedSeekMatches(lease_a,(struct orvex_ass_owner){19,8},receipt_b));
    orvex_AssLeaseRecordSeek(lease_a,8,receipt_b);
    orvex_AssLeaseRetire(lease_a);assert(atomic_load(&receipt_b->refs)==1);
    orvex_AssLeaseRecordSeek(lease_a,8,receipt_b);assert(atomic_load(&receipt_b->refs)==1);
    orvex_AssLeaseRecordSeek(lease_b,7,receipt_b);assert(atomic_load(&receipt_b->refs)==2);
    orvex_AssLeaseRelease(lease_b);assert(atomic_load(&receipt_b->refs)==1);
    orvex_AssLeaseRelease(lease_a);
    orvex_SeekReceiptRelease(receipt_a);orvex_SeekReceiptRelease(receipt_b);
    puts("PASS extracted actual receipt/lease/decoder apply and chosen direct display/frame callback");
}
''')
    run(['xcrun', 'clang', '-std=gnu11', '-Werror', '-fsanitize=address,undefined',
         str(host), '-o', str(tree / 'host')])
    run([str(tree / 'host')])
    sdk = subprocess.check_output(['xcrun', '--sdk', 'iphoneos', '--show-sdk-path'], text=True).strip()
    cfg = vlc / 'build-iphoneos-arm64/build'
    includes = [tree / 'src/input', tree / 'src', cfg, cfg / 'include', vlc / 'include', vlc / 'src',
        vlc / 'src/input', vlc / 'src/player', vlc / 'src/video_output',
        vlc / 'contrib/arm64-iphoneos27.2/include', vlc / 'compat/stdbit']
    for provenance, tracked in ((0, 0), (0, 1), (1, 0), (1, 1)):
        for name in data['files']:
            if name.endswith('.c'):
                run(['xcrun', 'clang', '-target', 'arm64-apple-ios26.0', '-isysroot', sdk, '-std=gnu11',
                     '-DHAVE_CONFIG_H', f'-DORVEX_ASS_SPU_PROVENANCE={provenance}',
                     f'-DORVEX_ASS_TRACKED_SEEK={tracked}', '-fsyntax-only', '-Wno-deprecated-declarations',
                     *('-I' + str(x) for x in includes), str(tree / name)])
print('PASS 0035 exact replay and five actual arm64 iPhoneOS units, all four gate pairs; no link/device')
