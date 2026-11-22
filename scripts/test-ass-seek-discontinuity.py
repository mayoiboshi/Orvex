#!/usr/bin/env python3
"""Verify exact publisher/renderer seek-clear replay on host and iOS syntax only."""
import hashlib
import json
from pathlib import Path
import runpy
import subprocess

r=Path(__file__).resolve().parents[1]
p=r/'prototypes/modern-compositor/provenance'
out=r/'build/ass-seek-discontinuity-check'
pub=out/'prototypes/modern-compositor/publisher'
owner=r/'build/retained-ass-publication/prototypes/modern-compositor/owned-publication'
prior=runpy.run_path(str(r/'scripts/test-ass-command-fence.py'))
receipt=json.loads((p/'seek-discontinuity-manifest.json').read_text())
patch=p/'0025-ass-seek-discontinuity.patch'
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
assert sha(patch)==receipt['patchSHA256']
for name,f in receipt['files'].items():
    src=r/f['base']; dest=out/name
    assert sha(src)==f['baseSHA256']
    dest.parent.mkdir(parents=True,exist_ok=True); dest.write_bytes(src.read_bytes())
subprocess.run(['patch','--batch','-p1','-i',str(patch)],cwd=out,check=True,timeout=15)
for name,f in receipt['files'].items():assert sha(out/name)==f['patchedSHA256']
render=out/'modules/video_output/apple/VLCSampleBufferDisplay.m'
src=render.read_text()
assert src.index('rendererEpoch:publisher.rendererEpoch sink:publisher]') < src.index('__weak OrvexPiPDrainBinding *exactBinding=accepted;')
assert src.count('[exactPublisher clearForSeekInBinding:exactBinding];')==1
h=(r/'prototypes/modern-compositor/publisher/PublisherFakeAV.h').read_text()
h=h.replace('@property NSUInteger enqueues;', '''@property NSUInteger enqueues,pending,clears;
@property BOOL displayed,throwOnClear;
- (void)flushAndRemoveImage;''')
h=h.replace('@property(strong)AVPictureInPictureControllerContentSource*contentSource;', '''@property(strong)AVPictureInPictureControllerContentSource*contentSource;
@property(getter=isPictureInPictureActive) BOOL pictureInPictureActive;''')
(pub/'PublisherFakeAV.h').write_text(h)
host=out/'host.mm'
host.write_text('''
#import "OrvexComposedPublisher.h"
#import "OrvexPiPDrainBinding.inc"
#import <CoreVideo/CoreVideo.h>
@implementation UIView
- (void)drawSubpicture:(id)cue {(void)cue;}
@end
@implementation AVSampleBufferDisplayLayer
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample {
 assert(sample);++self.enqueues;
 if(self.displayed)++self.pending;
 else self.displayed=YES;
}
- (void)flushAndRemoveImage {
 ++self.clears;
 if(self.throwOnClear) [NSException raise:@"FakeClear" format:@"clear failed"];
 self.pending=0;self.displayed=NO;
}
@end
@implementation AVPictureInPictureControllerContentSource @end
@implementation AVPictureInPictureController @end
@interface Renderer:NSObject<OrvexComposedPublisherRenderer>
@property(nonatomic,weak) OrvexComposedPublisher *current;
@end
@implementation Renderer
- (BOOL)orvexOwnsComposedPublisher:(OrvexComposedPublisher *)p {return p==self.current;}
@end
static CMSampleBufferRef video(void){
 CVPixelBufferRef image=NULL;
 assert(!CVPixelBufferCreate(NULL,8,8,kCVPixelFormatType_32BGRA,NULL,&image));
 CMVideoFormatDescriptionRef format=NULL;assert(!CMVideoFormatDescriptionCreateForImageBuffer(NULL,image,&format));
 CMSampleTimingInfo timing={CMTimeMake(1,25),CMTimeMake(1,25),kCMTimeInvalid};CMSampleBufferRef sample=NULL;
 assert(!CMSampleBufferCreateReadyWithImageBuffer(NULL,image,format,&timing,&sample));
 CFRelease(image);CFRelease(format); return sample;
}
static void tick(void){CFRunLoopRunInMode(kCFRunLoopDefaultMode,.015,false);}
int main(void){@autoreleasepool{
 CMSampleBufferRef sample=video();
 for (int n=0;n<7;++n) {@autoreleasepool{
  AVSampleBufferDisplayLayer *captured=[AVSampleBufferDisplayLayer new],*newer=[AVSampleBufferDisplayLayer new];
  AVPictureInPictureController *c=[AVPictureInPictureController new];
  c.contentSource=[AVPictureInPictureControllerContentSource new];
  c.contentSource.sampleBufferDisplayLayer=captured;c.pictureInPictureActive=YES;
  UIView *sibling=[UIView new];Renderer *r=[Renderer new];NSObject *prep=[NSObject new];
  OrvexComposedPublisher *p=[[OrvexComposedPublisher alloc]initWithSession:@"seek" generation:1 renderer:r layer:captured sibling:sibling preparingController:prep];r.current=p;
  OrvexPiPDrainBinding *b=[[OrvexPiPDrainBinding alloc]initWithSession:@"seek" generation:1 rendererEpoch:p.rendererEpoch controller:c layer:captured];
  assert([p pipDrainWillBindBinding:b]);
  CMSampleTimingInfo t={CMTimeMake(1,25),CMTimeMake(1,25),kCMTimeInvalid};
  for(int k=1;k<=3;k++){
    assert([p submitSample:sample originalTiming:t pictureTick:k hasSubpicture:YES spuOrder:k regionCount:1 liveAssProof:^BOOL{return YES;}]);
    if(k<3)tick();
  }
  assert(captured.displayed && captured.pending==1 && captured.enqueues==2);
  assert(captured.clears==0 && newer.clears==0); // normal output never clears
  OrvexPiPDrainBinding *request=b;
  if(n==1)request=[[OrvexPiPDrainBinding alloc]initWithSession:@"seek" generation:1 rendererEpoch:p.rendererEpoch controller:c layer:captured];
  if(n==2)c.pictureInPictureActive=NO;
  if(n==3)c.contentSource.sampleBufferDisplayLayer=newer;
  if(n==4)[p revoke];
  if(n==5)captured.throwOnClear=YES;
  if(n==6)r.current=nil;
  assert([p clearForSeekInBinding:request]==(n==0));
  assert(!newer.clears);
  if(n==0){assert(!captured.displayed && !captured.pending && captured.clears==1);assert(![p clearForSeekInBinding:b]);tick();assert(captured.enqueues==2);}
  else {assert(captured.displayed && captured.pending==1);assert(captured.clears==(n==5));}
  if(n==5){tick();assert(p.revoked && captured.enqueues==2);}
 }}
 CFRelease(sample);
 NSLog(@"PASS actual publisher: staged, renderer-pending, and displayed are independent; exact-only active clear, no duplicate, failure stays closed");
}}
''')
adapter=r/'prototypes/modern-rn-adapter'
incs=['-I'+str(f) for f in [pub,owner,adapter,adapter/'renderer']]
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
def run(args):subprocess.run(args,check=True,timeout=45)
run(['xcrun','clang++','-std=c++17','-fobjc-arc','-DORVEX_PIP_HOST_TEST=1','-DORVEX_PUBLISHER_HOST=1',
 '-DORVEX_LIVE_ASS_PUBLICATION=1',*incs,str(host),str(pub/'OrvexComposedPublisher.mm'),str(owner/'OrvexOwnedComposition.mm'),
 '-framework','Foundation','-framework','CoreFoundation','-framework','CoreMedia','-framework','CoreVideo','-o',str(out/'host')])
run([str(out/'host')])
for gate in (0,1):
    flag=f'-DORVEX_LIVE_ASS_PUBLICATION={gate}'
    run(['xcrun','clang++','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=c++17','-fobjc-arc','-fsyntax-only',flag,*incs,str(pub/'OrvexComposedPublisher.mm')])
    run(prior['cmd'][:-1]+incs+['-I'+str(f) for f in prior['incs']]+['-UORVEX_FORMAL_VOUT_SHADOW',
        '-DORVEX_FORMAL_VOUT_SHADOW=1','-DORVEX_OWNED_COMPOSITION_PREPARATION=1',
        '-DORVEX_COMPOSED_PUBLISHER=1','-DORVEX_ASS_SPU_PROVENANCE=1',flag,str(render)])
print('PASS seek-discontinuity exact replay, actual publisher host and real iOS arm64 gates 0/1; no link/device')
