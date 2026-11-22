#!/usr/bin/env python3
"""Pinned 0029 live gap renderer/queue replay, targeted host and arm64 syntax."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

ap = argparse.ArgumentParser(description=__doc__)
ap.add_argument('--vlc', required=True, type=Path)
ap.add_argument('--repo', type=Path)
ap.add_argument('--patch-dir', type=Path)
args = ap.parse_args()
vlc = args.vlc.resolve()
repo = (args.repo or Path(__file__).resolve().parents[1]).resolve()
pd = (args.patch_dir or repo/'prototypes/modern-compositor/provenance').resolve()
prod = repo/'prototypes/modern-compositor/provenance'
rbase = 'modules/video_output/apple/VLCSampleBufferDisplay.m'
owned = 'prototypes/modern-compositor/owned-publication'
pub = 'prototypes/modern-compositor/publisher'
adapter = repo/'prototypes/modern-rn-adapter'
sha = lambda f: hashlib.sha256(f.read_bytes()).hexdigest()

def run(cmd, **kw):
    subprocess.run(cmd, check=True, timeout=55, **kw)

def exact(src, start, end):
    return src[src.index(start):src.index(end, src.index(start))]

with tempfile.TemporaryDirectory(prefix='orvex-live-gap-test.') as scratch:
    out = Path(scratch)
    manifest = json.loads((pd/'live-gap-publication-manifest.json').read_text())
    patch = pd/'0029-live-ass-gap-publication.patch'
    assert sha(patch)==manifest['patchSHA256']
    for n, meta in manifest['files'].items():
        src, dest = repo/meta['base'], out/n
        assert sha(src)==meta['baseSHA256'], (n,'replay 0022/0025 first')
        dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(src.read_bytes())
    run(['patch','--batch','-p1','-i',str(patch)],cwd=out)
    assert all(sha(out/n)==m['patchedSHA256'] for n,m in manifest['files'].items())
    core_manifest=json.loads((prod/'gap-witness-manifest.json').read_text())
    core_patch=prod/'0028-ass-direct-gap-witness.patch'
    assert sha(core_patch)==core_manifest['patchSHA256']
    for n,h in core_manifest['baseSHA256'].items():
        src, dst = repo/'build/direct-vout-ass-supplier'/n,out/n
        assert sha(src)==h,(n,'replay 0023 first')
        dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(src.read_bytes())
    run(['patch','--batch','-p1','-i',str(core_patch)],cwd=out)
    assert all(sha(out/n)==h for n,h in core_manifest['patchedSHA256'].items())
    v=(out/rbase).read_text()
    capture=exact(v,'@interface OrvexAssProofBox','#endif')
    submit=v.split('// ORVEX_PUBLISHER_SUBMIT_BEGIN')[1].split('// ORVEX_PUBLISHER_SUBMIT_END')[0]
    assert 'picture:pic subpicture:fixtureSpu original:sampleBuffer' in v
    assert 'if(composedIntent) { CFRelease(sampleBuffer); return; }' in v

    fake=(repo/pub/'PublisherFakeAV.h').read_text()
    fake=fake.replace('@property NSUInteger enqueues;', '''@property NSUInteger enqueues,clears;
@property int64_t lastPTS;
- (void)flushAndRemoveImage;''')
    fake=fake.replace('@property(strong)AVPictureInPictureControllerContentSource*contentSource;', '''@property(strong)AVPictureInPictureControllerContentSource*contentSource;
@property(getter=isPictureInPictureActive) BOOL pictureInPictureActive;''')
    (out/pub/'PublisherFakeAV.h').write_text(fake)
    host = r'''
#import "OrvexComposedPublisher.h"
#import "OrvexPiPDrainBinding.inc"
#import <CoreVideo/CoreVideo.h>
#include <vlc_common.h>
#include <vlc_subpicture.h>
#include <vlc_vout_display.h>
#include "misc/subpicture.h"
@implementation UIView
- (void)drawSubpicture:(id)cue {(void)cue;}
@end
@implementation AVSampleBufferDisplayLayer
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample {
 assert(sample && CMSampleBufferGetImageBuffer(sample));
 ++self.enqueues;self.lastPTS=CMSampleBufferGetPresentationTimeStamp(sample).value;
}
- (void)flushAndRemoveImage {++self.clears;}
@end
@implementation AVPictureInPictureControllerContentSource @end
@implementation AVPictureInPictureController @end
struct orvex_ass_lease {unsigned refs=1; uint64_t epoch=1;};
static orvex_ass_lease core;
static BOOL cueProof,commandOK;
static const vout_display_t *currentDisplay;
static const picture_t *currentPicture;
static uint64_t declaredGapEpoch;
struct orvex_ass_owner orvex_AssExpectedForDisplay(vout_display_t *vd) {
 return vd==currentDisplay && core.epoch ? orvex_ass_owner{6,core.epoch} : orvex_ass_owner{};
}
struct orvex_ass_lease *orvex_AssProofHold(const vlc_render_subpicture *r,struct orvex_ass_owner o) {
 if(!cueProof || !r || !r->regions.size || o.decoder!=6 || o.applied_epoch!=core.epoch)return nullptr;
 ++core.refs;return &core;
}
struct orvex_ass_gap orvex_AssGapForDisplay(vout_display_t *vd, const picture_t *pic) {
 if(!declaredGapEpoch || vd!=currentDisplay || pic!=currentPicture)return {};
 ++core.refs;return {&core,{6,declaredGapEpoch}};
}
bool orvex_AssProofMatches(const orvex_ass_lease *p,struct orvex_ass_owner o) {
 return p==&core && o.decoder==6 && o.applied_epoch && o.applied_epoch==core.epoch;
}
void orvex_AssLeaseRelease(orvex_ass_lease *p) {if(p){assert(p==&core && p->refs>1);--p->refs;}}
''' + capture + r'''
@interface HostRenderer:NSObject<OrvexComposedPublisherRenderer>{
@public BOOL (^_orvexASSCommandProof)(void);
}
@property(nonatomic,weak) OrvexComposedPublisher *current;
@end
@implementation HostRenderer
- (BOOL)orvexOwnsComposedPublisher:(OrvexComposedPublisher *)p{return self.current==p;}
@end
@interface ProofSibling:UIView
@property BOOL invalidateOnHide;
@property(nonatomic,weak) HostRenderer *retireOnHide;
@end
@implementation ProofSibling
- (void)setHidden:(BOOL)value {
 [super setHidden:value];
 if(value && self.invalidateOnHide)core.epoch=0;
 if(value && self.retireOnHide)self.retireOnHide.current=nil;
}
@end
enum {OrvexComposeOK=0};
static void submit(HostRenderer *sys,OrvexComposedPublisher *framePublisher,
 vout_display_t *vd,const picture_t *pic,const vlc_render_subpicture *fixtureSpu,
 CMSampleBufferRef sampleBuffer,bool composeOK=true) {
 BOOL composedIntent=YES,composedSubmitted=NO;
 CMSampleBufferRef candidate=composeOK?sampleBuffer:nullptr;
 int status=composeOK?OrvexComposeOK:1;
''' + submit + r'''
 if(!composedSubmitted)[framePublisher revoke];
}
static CMSampleBufferRef video(int64_t n) {
 CVPixelBufferRef image=nullptr;
 assert(!CVPixelBufferCreate(nullptr,8,8,kCVPixelFormatType_32BGRA,nullptr,&image));
 CMVideoFormatDescriptionRef f=nullptr;assert(!CMVideoFormatDescriptionCreateForImageBuffer(nullptr,image,&f));
 CMSampleTimingInfo t={CMTimeMake(1,25),CMTimeMake(n,25),kCMTimeInvalid};
 CMSampleBufferRef s=nullptr;assert(!CMSampleBufferCreateReadyWithImageBuffer(nullptr,image,f,&t,&s));CFRelease(image);CFRelease(f);return s;
}
static void tick(void){CFRunLoopRunInMode(kCFRunLoopDefaultMode,.012,false);}
int main(){@autoreleasepool{
 for(int mode=0;mode<13;++mode){@autoreleasepool{
  assert(core.refs==1);core.epoch=1;commandOK=YES;cueProof=YES;
  HostRenderer *r=[HostRenderer new];r->_orvexASSCommandProof=^BOOL{return commandOK;};
  ProofSibling *s=[ProofSibling new];NSObject *prep=[NSObject new];
  AVSampleBufferDisplayLayer *l=[AVSampleBufferDisplayLayer new],*other=[AVSampleBufferDisplayLayer new];
  AVPictureInPictureController *c=[AVPictureInPictureController new];
  c.contentSource=[AVPictureInPictureControllerContentSource new];c.contentSource.sampleBufferDisplayLayer=l;
  OrvexComposedPublisher *p=[[OrvexComposedPublisher alloc]initWithSession:@"s" generation:1 renderer:r layer:l sibling:s preparingController:prep];r.current=p;
  OrvexPiPDrainBinding *b=[[OrvexPiPDrainBinding alloc]initWithSession:@"s" generation:1 rendererEpoch:p.rendererEpoch controller:c layer:l];
  assert([p pipDrainWillBindBinding:b]);
  vout_display_t vd={},foreign={};picture_t pic={},wrong={};vlc_render_subpicture cue={},empty={};
  cue.regions.size=1;currentDisplay=&vd;currentPicture=&pic;
  if(mode==0){
   for(int64_t i=1;i<=3;++i){
    pic.date=i;declaredGapEpoch=i==2?1:0;
    CMSampleBufferRef f=video(i);submit(r,p,&vd,&pic,i==2?nullptr:&cue,f);CFRelease(f);
    tick();assert(l.enqueues==i && l.lastPTS==i && !p.revoked && !l.clears && !other.clears);
   }
  } else {
   declaredGapEpoch=mode==1?0:mode==4?2:1;
   if(mode==5)commandOK=NO;
   if(mode==6)s.invalidateOnHide=YES;
   if(mode==10)cueProof=NO;
   if(mode==11)s.retireOnHide=r;
   CMSampleBufferRef f=video(5);
   if(mode==12){
    CMSampleTimingInfo t={};assert(!CMSampleBufferGetSampleTimingInfo(f,0,&t));
    assert(![p submitSample:f originalTiming:t pictureTick:5 hasSubpicture:YES spuOrder:0 regionCount:1
          liveAssFrameKind:OrvexLiveAssFrameGap liveAssProof:^BOOL{return YES;}]);
   }else submit(r,p,mode==8?&foreign:&vd,mode==3?&wrong:&pic,
       mode==2?&empty:mode==10?&cue:nullptr,f,mode!=9);
   if(mode==7)c.contentSource.sampleBufferDisplayLayer=other;
   tick();
   assert(p.revoked && !l.enqueues && !other.enqueues && !l.clears && !other.clears);
   CFRelease(f);
  }
 }}
 assert(core.refs==1);puts("PASS actual renderer splice + publisher + mailbox: cue/gap/cue, malformed/unknown/wrong/revoked/detached/pending cases");
}}
'''
    hostpath=out/'host.mm'
    hostpath.write_text(host)
    common=[out/pub,out/owned,out/'src',adapter,adapter/'renderer',repo/'prototypes/modern-compositor']
    incs=['-I'+str(x) for x in common]
    hostincs=incs+['-I'+str(vlc/'include'),'-I'+str(vlc/'build-iphoneos-arm64/build/include')]
    run(['xcrun','clang++','-std=c++17','-Drestrict=__restrict','-DORVEX_PIP_HOST_TEST=1','-DORVEX_PUBLISHER_HOST=1',
         '-DORVEX_LIVE_ASS_PUBLICATION=1','-DORVEX_ASS_SPU_PROVENANCE=1','-fobjc-arc',*hostincs,
         str(hostpath),str(out/pub/'OrvexComposedPublisher.mm'),str(out/owned/'OrvexOwnedComposition.mm'),
         '-framework','Foundation','-framework','CoreFoundation','-framework','CoreMedia','-framework','CoreVideo','-o',str(out/'host')])
    run([str(out/'host')])
    old=json.loads((repo/'build/stock-evidence/compile-receipt.json').read_text())
    renderer=next(c for c in old['commands'] if '-fsyntax-only' in c and 'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c)
    sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    for gate in (0,1):
        flag=f'-DORVEX_LIVE_ASS_PUBLICATION={gate}'
        run(renderer[:-1]+incs+['-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=1',
             '-DORVEX_OWNED_COMPOSITION_PREPARATION=1','-DORVEX_COMPOSED_PUBLISHER=1','-DORVEX_ASS_SPU_PROVENANCE=1',
             flag,str(out/rbase)])
        for n in (pub+'/OrvexComposedPublisher.mm',owned+'/OrvexOwnedComposition.mm'):
            run(['xcrun','clang++','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=c++17',
                 '-fobjc-arc','-fsyntax-only',flag,*incs,str(out/n)])
print('PASS exact 0028+0029 replay, actual publisher host and renderer/mailbox/publisher arm64 gates 0/1; no App link/device')
