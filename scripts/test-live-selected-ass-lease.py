#!/usr/bin/env python3
"""Replay producer + selected-ES lease; host lifetime/race boundary and arm64 syntax."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

pr = argparse.ArgumentParser(description=__doc__)
pr.add_argument('--vlc', required=True, type=Path)
vlc = pr.parse_args().vlc.resolve()
root = Path(__file__).resolve().parents[1]
prior = root/'build/ass-producer-provenance'
out = root/'build/ass-live-selected-lease'
proto = root/'prototypes/modern-compositor/provenance'
patch = proto/'0021-live-selected-ass-lease.patch'
m = json.loads((proto/'selection-manifest.json').read_text())
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
subprocess.run([sys.executable,str(root/'scripts/test-ass-producer-provenance.py'),'--vlc',str(vlc)],check=True,timeout=60)
assert sha(patch) == m['patchSHA256']
for name, expected in m['baseSHA256'].items():
    source = vlc/name if name.endswith(('es_out.c','decoder.h')) else prior/name
    assert sha(source) == expected, name
    dest = out/name
    dest.parent.mkdir(parents=True,exist_ok=True)
    dest.write_bytes(source.read_bytes())
subprocess.run(['patch','--batch','-p1','-i',str(patch)],cwd=out,check=True,timeout=15)
for name, expected in m['patchedSHA256'].items():
    assert sha(out/name) == expected, name

def excerpt(text,start,stop):
    a=text.index(start)
    return text[a:text.index(stop,a)]

dec=(out/'src/input/decoder.c').read_text()
spu=(out/'src/misc/subpicture.c').read_text()
es=(out/'src/input/es_out.c').read_text()
assert 'orvex_AssSelectDecoder(es->p_dec, true);\n    EsOutSendEsEvent' in es
assert 'orvex_AssSelectDecoder(p_es->p_dec, false);\n    EsOutDeleteSubESes' in es
assert 'orvex_AssLeasePublish(p_owner->orvex_ass_lease, 0);\n#endif\n    enum es_format_category_e cat' in dec
assert dec.count('p_owner->orvex_ass_selected ? OrvexAdvanceAssEpoch(epoch) : 0);') == 2
preamble=excerpt((prior/'host.c').read_text(),'\n#include <assert.h>','static atomic_uint_fast64_t orvex_next_ass_decoder')
preamble=preamble.replace('  struct orvex_ass_owner orvex_owner;',
 '  struct orvex_ass_owner orvex_owner;\n  struct orvex_ass_lease *orvex_lease;')
preamble+='''
typedef struct {atomic_uint refs;} vlc_atomic_rc_t;
static void vlc_atomic_rc_init(vlc_atomic_rc_t *rc){atomic_init(&rc->refs,1);}
static void vlc_atomic_rc_inc(vlc_atomic_rc_t *rc){atomic_fetch_add(&rc->refs,1);}
static bool vlc_atomic_rc_dec(vlc_atomic_rc_t *rc){return atomic_fetch_sub(&rc->refs,1)==1;}
typedef struct {int number;} picture_t;
struct subpicture_region_rendered {picture_t *p_picture;};
static void picture_Release(picture_t *p){free(p);}
#define vlc_vector_foreach(p,v) for ((void)(v), (p)=NULL; (p)!=NULL; (p)=NULL)
#define vlc_vector_clear(v) vlc_vector_init(v)
typedef struct {
 struct orvex_ass_lease *orvex_ass_lease;
 atomic_uint_fast64_t orvex_ass_applied_epoch;
 bool orvex_ass_selected,orvex_ass_retired,aborting,flushing;
 unsigned *p_fifo;
} vlc_input_decoder_t;
static void vlc_fifo_Lock(unsigned *p){assert((*p)++==0);}
static void vlc_fifo_Unlock(unsigned *p){assert((*p)--==1);}
'''
src=excerpt(spu,'#if ORVEX_ASS_SPU_PROVENANCE\n/* Retained by real subtitles','subpicture_t *subpicture_NewFromPicture')
selection=excerpt(dec,'void orvex_AssSelectDecoder','void vlc_input_decoder_Flush')
tests='''
static void expect(struct orvex_ass_owner got, uint64_t id, uint64_t epoch) {
 assert(got.decoder==id && got.applied_epoch==epoch);
}
int main(void) {
 unsigned locked=0;
 vlc_input_decoder_t owner={.p_fifo=&locked,.orvex_ass_lease=orvex_AssLeaseNew(4)};
 atomic_init(&owner.orvex_ass_applied_epoch,1);
 assert(owner.orvex_ass_lease);
 subpicture_t *old=subpicture_New(NULL),*fresh=subpicture_New(NULL);
 assert(old && fresh);
 old->b_subtitle=fresh->b_subtitle=true;
 orvex_AssStamp(old,owner.orvex_ass_lease,1); // pre-selection
 assert(old->p_private==NULL);
 orvex_AssSelectDecoder(&owner,true);
 orvex_AssStamp(old,owner.orvex_ass_lease,1);
 expect(orvex_AssOwner(old),4,1);
 vlc_render_subpicture *queued=vlc_render_subpicture_New();
 assert(queued);
 queued->regions.size=1;
 orvex_AssRecordRendered(queued,old,true);
 expect(orvex_AssRenderedOwner(queued),4,1);
 orvex_AssLeasePublish(owner.orvex_ass_lease,0); // original request revokes before flush
 owner.flushing=true;
 expect(orvex_AssRenderedOwner(queued),0,0);
 orvex_AssSelectDecoder(&owner,true);
 expect(orvex_AssRenderedOwner(queued),0,0); // cannot reopen while flushing
 orvex_AssStamp(fresh,owner.orvex_ass_lease,1);
 assert(fresh->p_private==NULL); // late producer cannot relabel old packet
 owner.flushing=false;
 atomic_store(&owner.orvex_ass_applied_epoch,2);
 orvex_AssLeasePublish(owner.orvex_ass_lease,2);
 expect(orvex_AssOwner(old),0,0);
 expect(orvex_AssRenderedOwner(queued),0,0);
 orvex_AssStamp(fresh,owner.orvex_ass_lease,2);
 expect(orvex_AssOwner(fresh),4,2);
 vlc_render_subpicture *live=vlc_render_subpicture_New();
 assert(live);
 live->regions.size=1;
 orvex_AssRecordRendered(live,fresh,true);
 expect(orvex_AssRenderedOwner(live),4,2);
 orvex_AssSelectDecoder(&owner,false); // actual ES removal
 orvex_AssSelectDecoder(&owner,true); // cannot reactivate a retired ID
 expect(orvex_AssRenderedOwner(live),0,0);
 expect(orvex_AssOwner(fresh),0,0);
 orvex_AssLeaseRelease(owner.orvex_ass_lease);
 subpicture_Delete(old);
 subpicture_Delete(fresh); // batches outlive decoder owner and original SPU
 expect(orvex_AssRenderedOwner(queued),0,0);
 expect(orvex_AssRenderedOwner(live),0,0);
 vlc_render_subpicture_Delete(queued);
 vlc_render_subpicture_Delete(live);
 assert(locked==0);
 puts("PASS live ES lease host: unselected, flush pending, stale retained batch, fresh epoch, permanent retire, retained lifetime");
}
'''
host=out/'host.c'
host.write_text(preamble+src+selection+tests)
subprocess.run(['xcrun','clang','-std=gnu11','-Wall','-Werror','-Wextra','-fsanitize=address',
                str(host),'-o',str(out/'host')],check=True,timeout=30)
subprocess.run([str(out/'host')],check=True,timeout=15)

sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
cfg=vlc/'build-iphoneos-arm64/build'
inc=[cfg,cfg/'include',vlc/'include',out/'src',vlc/'src',
     vlc/'contrib/arm64-iphoneos27.2/include',vlc/'compat/stdbit']
for gate in (0,1):
    for name in m['patchedSHA256']:
        if name.endswith('.c'):
            subprocess.run(['xcrun','--sdk','iphoneos','clang','-target','arm64-apple-ios26.0',
                '-isysroot',sdk,'-std=gnu11','-DHAVE_CONFIG_H',f'-DORVEX_ASS_SPU_PROVENANCE={gate}',
                *[arg for d in inc+[vlc/Path(name).parent] for arg in ('-I',str(d))],
                '-fsyntax-only',str(out/name)],check=True,timeout=45)
print('PASS hashed selected-ES lease replay, host/ASan, iOS arm64 gates 0/1; no package/device')
