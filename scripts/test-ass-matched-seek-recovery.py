#!/usr/bin/env python3
"""Replay and exercise exact matched-seek recovery with source host and iOS syntax checks."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import shlex
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[1])
parser.add_argument("--continuous", action="store_true")
parser.add_argument("--typed-controller", action="store_true")
parser.add_argument("--manual-start", action="store_true")
parser.add_argument("--manual-restore", action="store_true")
parser.add_argument("--warm-active-seek", action="store_true")
parser.add_argument("--new-patch-root", type=Path)
args = parser.parse_args()
if args.warm_active_seek: args.manual_restore = True
if args.manual_restore: args.manual_start = True
if args.manual_start: args.typed_controller = True
if args.typed_controller: args.continuous = True
repo = args.repo.resolve()
prod = repo/"prototypes/modern-compositor/provenance"
renderer = "modules/video_output/apple/VLCSampleBufferDisplay.m"
pub = "prototypes/modern-compositor/publisher"
owned = "prototypes/modern-compositor/owned-publication"
adapter = repo/"prototypes/modern-rn-adapter"
h = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()

def run(cmd, **kw):
    subprocess.run(cmd, check=True, timeout=55, **kw)

with tempfile.TemporaryDirectory(prefix="orvex-matched-seek.") as scratch:
    out = Path(scratch)
    prev = json.loads((prod/"live-gap-publication-manifest.json").read_text())
    base = prod/"0029-live-ass-gap-publication.patch"
    assert h(base) == prev["patchSHA256"]
    for n, m in prev["files"].items():
        src, dst = repo/m["base"], out/n
        assert h(src) == m["baseSHA256"], n
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(src.read_bytes())
    run(["patch", "--batch", "-p1", "-i", str(base)], cwd=out)
    for n, m in prev["files"].items():
        assert h(out/n) == m["patchedSHA256"], n
    core = json.loads((prod/"gap-witness-manifest.json").read_text())
    core_patch = prod/"0028-ass-direct-gap-witness.patch"
    assert h(core_patch) == core["patchSHA256"]
    for n, sha in core["baseSHA256"].items():
        src, dst = repo/"build/direct-vout-ass-supplier"/n, out/n
        assert h(src) == sha, n
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(src.read_bytes())
    run(["patch", "--batch", "-p1", "-i", str(core_patch)], cwd=out)
    assert all(h(out/n) == m for n, m in core["patchedSHA256"].items())
    manifest = json.loads((prod/"dormant-warm-probe-manifest.json").read_text())
    patch = prod/"0034-dormant-ass-warm-probe.patch"
    assert h(patch) == manifest["patchSHA256"]
    assert h(out/renderer) == manifest["baseSHA256"]
    orig = (out/renderer).read_text()
    run(["patch", "--batch", "-p1", "-i", str(patch)], cwd=out)
    assert h(out/renderer) == manifest["patchedSHA256"]
    v = (out/renderer).read_text()
    manifest = json.loads((prod/"private-warm-layer-manifest.json").read_text())
    patch = prod/"0036-private-ass-warm-layer.patch"
    assert h(patch) == manifest["patchSHA256"]
    assert h(out/renderer) == manifest["baseSHA256"]
    run(["patch", "--batch", "-p1", "-i", str(patch)], cwd=out)
    assert h(out/renderer) == manifest["patchedSHA256"]
    seek = json.loads((prod/"renderer-seek-match-manifest.json").read_text())["renderer"]
    seek_patch = prod/seek["patch"]
    assert h(seek_patch) == seek["patchSHA256"]
    assert h(out/renderer) == seek["baseSHA256"]
    run(["patch", "--batch", "-p1", "-i", str(seek_patch)], cwd=out)
    assert h(out/renderer) == seek["patchedSHA256"]
    extra = json.loads((prod/"warm-owner-export-manifest.json").read_text())
    export_patch = prod/"0038-ass-warm-owner-export.patch"
    assert h(export_patch) == extra["patchSHA256"]
    assert h(out/renderer) == extra["baseSHA256"]
    run(["patch", "--batch", "-p1", "-i", str(export_patch)], cwd=out)
    assert h(out/renderer) == extra["patchedSHA256"]

    m = json.loads((prod/"seek-reservation-manifest.json").read_text())
    patch = prod/"0039-ass-seek-reservation.patch"
    assert h(patch)==m["patchSHA256"]
    assert all(h(out/n)==row["baseSHA256"] for n,row in m["files"].items())
    run(["patch","--batch","-p1","-i",str(patch)],cwd=out)
    assert all(h(out/n)==row["patchedSHA256"] for n,row in m["files"].items())
    m = json.loads((prod/"warm-renew-manifest.json").read_text())
    patch = prod/"0040-ass-detached-warm-renew.patch"
    assert h(patch)==m["patchSHA256"] and h(out/renderer)==m["baseSHA256"]
    run(["patch","--batch","-p1","-i",str(patch)],cwd=out)
    assert h(out/renderer)==m["patchedSHA256"]
    m = json.loads((prod/"matched-seek-recovery-manifest.json").read_text())
    patch = prod/"0041-ass-matched-seek-recovery.patch"
    assert h(patch)==m["patchSHA256"]
    assert all(h(out/n)==row["baseSHA256"] for n,row in m["files"].items())
    run(["patch","--batch","-p1","-i",str(patch)],cwd=out)
    assert all(h(out/n)==row["patchedSHA256"] for n,row in m["files"].items())
    if args.continuous:
        m=json.loads((prod/"warm-hidden-adoption-manifest.json").read_text())
        patch=prod/"0042-ass-hidden-warm-adoption.patch"
        assert h(patch)==m["patchSHA256"] and h(out/renderer)==m["baseSHA256"]
        run(["patch","--batch","-p1","-i",str(patch)],cwd=out)
        assert h(out/renderer)==m["patchedSHA256"]
        pd=(args.new_patch_root or prod).resolve()
        m=json.loads((pd/"hidden-continuous-manifest.json").read_text())
        patch=pd/"0043-ass-hidden-continuous.patch"
        assert h(patch)==m["patchSHA256"]
        assert all(h(out/n)==row["baseSHA256"] for n,row in m["files"].items())
        run(["patch","--batch","-p1","-i",str(patch)],cwd=out)
        assert all(h(out/n)==row["patchedSHA256"] for n,row in m["files"].items())
        actual=(out/renderer).read_text()
        assert actual.count("initForHiddenWarmSession:")==1
        assert "_transferSpent=YES;" in actual and "continuous submitSample:" in actual
    if args.typed_controller:
        m=json.loads((prod/"warm-typed-controller-manifest.json").read_text())
        patch=prod/"0044-ass-warm-typed-controller.patch"
        assert h(patch)==m["patchSHA256"]
        assert all(h(out/n)==row["baseSHA256"] for n,row in m["files"].items())
        run(["patch","--batch","-p1","-i",str(patch)],cwd=out)
        assert all(h(out/n)==row["patchedSHA256"] for n,row in m["files"].items())
        actual=(out/renderer).read_text()
        assert "[controller formalPrepare:output drainSession:publisher.session" in actual
        assert "startPictureInPicture" not in actual[actual.index("installHiddenWarmControllerPreparation:"):actual.index("// No warm fall-back")]
    if args.manual_start:
        m=json.loads((prod/"warm-manual-start-manifest.json").read_text())
        patch=prod/"0045-ass-warm-manual-start.patch"
        assert h(patch)==m["patchSHA256"]
        assert all(h(out/n)==row["baseSHA256"] for n,row in m["files"].items())
        run(["patch","--batch","-p1","-i",str(patch)],cwd=out)
        assert all(h(out/n)==row["patchedSHA256"] for n,row in m["files"].items())
    if args.warm_active_seek:
        m=json.loads((prod/"warm-active-seek-manifest.json").read_text())
        patch=prod/"0046-ass-warm-active-seek.patch"
        assert h(patch)==m["patchSHA256"]
        assert all(h(out/n)==row["baseSHA256"] for n,row in m["files"].items())
        run(["patch","--batch","-p1","-i",str(patch)],cwd=out)
        assert all(h(out/n)==row["patchedSHA256"] for n,row in m["files"].items())
    assert "exactWitness:frameSeekWitness" in (out/renderer).read_text()
    visual=(repo/pub/"PublisherFakeAV.h").read_text()
    visual=visual.replace("@property NSUInteger enqueues;", """@property NSUInteger enqueues,clears;
@property BOOL readyForMoreMediaData;
@property CMTime lastPTS;
@property(nonatomic,copy) void (^duringClear)(void);
@property BOOL throwOnClear;
- (void)flushAndRemoveImage;""")
    visual=visual.replace("@property(strong)AVPictureInPictureControllerContentSource*contentSource;",
      """@property(strong)AVPictureInPictureControllerContentSource*contentSource;
@property(getter=isPictureInPictureActive) BOOL pictureInPictureActive;
@property NSUInteger stops;
- (void)stopPictureInPicture;""")
    (out/pub/"PublisherFakeAV.h").write_text(visual)
    host=out/"host.mm"
    host.write_text(r'''
#import "OrvexComposedPublisher.h"
#import "OrvexPiPDrainBinding.inc"
#import <CoreVideo/CoreVideo.h>
@implementation UIView
- (void)drawSubpicture:(id)cue {(void)cue;}
@end
@implementation AVSampleBufferDisplayLayer
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample {assert(sample);self.lastPTS=CMSampleBufferGetPresentationTimeStamp(sample);++self.enqueues;}
- (void)flushAndRemoveImage {
 ++self.clears;
 if(self.throwOnClear)[NSException raise:@"Test" format:@"clear failed"];
 if(self.duringClear)self.duringClear();
}
@end
@implementation AVPictureInPictureControllerContentSource @end
@implementation AVPictureInPictureController
- (void)stopPictureInPicture {self.stops++;self.pictureInPictureActive=NO;}
@end
@interface Renderer:NSObject<OrvexComposedPublisherRenderer,OrvexComposedVisualObserver>
@property(nonatomic,weak) OrvexComposedPublisher *current;
@property NSUInteger revokes;
@end
@implementation Renderer
- (BOOL)orvexOwnsComposedPublisher:(OrvexComposedPublisher *)p{return p==self.current;}
- (void)composedPublisherWasRevoked:(OrvexComposedPublisher *)p{assert(p);++self.revokes;}
- (void)composedPublisher:(OrvexComposedPublisher *)p detachedBinding:(OrvexPiPDrainBinding *)b outcome:(OrvexPiPDrainOutcome)o {
 (void)p;(void)b;(void)o;
}
@end
static CMSampleBufferRef video(int pts) {
 CVPixelBufferRef image=NULL;
 assert(!CVPixelBufferCreate(NULL,8,8,kCVPixelFormatType_32BGRA,NULL,&image));
 CMVideoFormatDescriptionRef format=NULL;assert(!CMVideoFormatDescriptionCreateForImageBuffer(NULL,image,&format));
 CMSampleTimingInfo timing={CMTimeMake(1,25),CMTimeMake(pts,25),kCMTimeInvalid};CMSampleBufferRef sample=NULL;
 assert(!CMSampleBufferCreateReadyWithImageBuffer(NULL,image,format,&timing,&sample));
 CFRelease(image);CFRelease(format);return sample;
}
static void tick(double time){CFRunLoopRunInMode(kCFRunLoopDefaultMode,time,false);}
int main(void){@autoreleasepool{
 CMSampleBufferRef old=video(100), next=video(20), following=video(21);
 for(int n=0;n<9;++n){@autoreleasepool{
  AVSampleBufferDisplayLayer *layer=[AVSampleBufferDisplayLayer new],*other=[AVSampleBufferDisplayLayer new];
  AVPictureInPictureController *c=[AVPictureInPictureController new];
  c.contentSource=[AVPictureInPictureControllerContentSource new];c.contentSource.sampleBufferDisplayLayer=layer;c.pictureInPictureActive=YES;
  UIView *sibling=[UIView new];Renderer *r=[Renderer new];NSObject *prep=[NSObject new];
  OrvexComposedPublisher *p=[[OrvexComposedPublisher alloc]initWithSession:@"seek" generation:1 renderer:r layer:layer sibling:sibling preparingController:prep];r.current=p;
  OrvexPiPDrainBinding *b=[[OrvexPiPDrainBinding alloc]initWithSession:@"seek" generation:1 rendererEpoch:p.rendererEpoch controller:c layer:layer];
  assert([p pipDrainWillBindBinding:b] && [p installVisualObserver:r]);
  CMSampleTimingInfo t={CMTimeMake(1,25),CMTimeMake(100,25),kCMTimeInvalid};
  BOOL (^regular)(void)=^BOOL{return [p submitSample:old originalTiming:t pictureTick:100 hasSubpicture:YES spuOrder:1 regionCount:1 liveAssFrameKind:OrvexLiveAssFrameCue liveAssProof:^BOOL{return YES;}];};
  assert(regular());tick(.015);assert(layer.enqueues==1 && CMTimeCompare(layer.lastPTS,t.presentationTimeStamp)==0);
  assert(regular()); // pending old tuple must never reach AV after clear
  assert([p reserveClearedSeekInBinding:b] && layer.clears==1);
  __block int checks=0;
  BOOL (^proof)(void)=^BOOL {
     assert(NSThread.isMainThread);++checks;
     if(n==1)return NO;         // old seek receipt or old applied epoch
     if(n==4 && checks>4)return NO; // revoke immediately before final AV enqueue
     if(n==5 && checks==2)c.contentSource.sampleBufferDisplayLayer=other; // reentrant replacement
     if(n==7 && checks==2)[p revoke]; // retired during witness evaluation
     return YES;
  };
  BOOL (^recover)(CMSampleBufferRef,int,OrvexLiveAssFrameKind,BOOL)=^BOOL(CMSampleBufferRef sample,int pts,OrvexLiveAssFrameKind kind,BOOL has){
     CMSampleTimingInfo timing={CMTimeMake(1,25),CMTimeMake(pts,25),kCMTimeInvalid};
     return [p stageMatchedSeekSample:sample originalTiming:timing pictureTick:pts hasSubpicture:has
             spuOrder:has?1:0 regionCount:has?1:0 liveAssFrameKind:kind exactWitness:proof];
  };
  assert(!recover(next,20,OrvexLiveAssFrameUnknown,NO));
  assert(recover(next,20,n==0?OrvexLiveAssFrameGap:OrvexLiveAssFrameCue,n!=0));
  if(n==2)assert(![p reserveClearedSeekInBinding:b]);  // supersedes pending recovery
  if(n==3)c.contentSource.sampleBufferDisplayLayer=other;
  if(n==6)[p pipDrainDidDetachBinding:b outcome:(OrvexPiPDrainOutcome)0];
  tick(.04);
  if(n==0 || n==8){
    assert(layer.enqueues==2 && CMTimeCompare(layer.lastPTS,CMTimeMake(20,25))==0);
    assert(!p.revoked && ![p isHoldingClearedSeek] && p.acceptedBinding==b);
    assert(recover(following,21,OrvexLiveAssFrameCue,YES)); tick(.04);
    assert(layer.enqueues==3 && CMTimeCompare(layer.lastPTS,CMTimeMake(21,25))==0);
    if(n==8){
      // After recovery a second exact clear may begin a completely new epoch.
      assert([p reserveClearedSeekInBinding:b]);
      assert(recover(next,20,OrvexLiveAssFrameGap,NO));tick(.04);
      assert(layer.clears==2 && layer.enqueues==4 && CMTimeCompare(layer.lastPTS,CMTimeMake(20,25))==0);
    }
  } else {
    assert(layer.enqueues==1);
    if(n==4)assert(checks>=5 && p.revoked);
  }
  assert(!other.enqueues);
 }}
#if ORVEX_ASS_HIDDEN_CONTINUOUS
 AVSampleBufferDisplayLayer *warm=[AVSampleBufferDisplayLayer new]; warm.readyForMoreMediaData=YES;
 Renderer *owner=[Renderer new]; NSObject *adopt=[NSObject new];
 __block BOOL attached=YES,proven=YES;
 OrvexComposedPublisher *p=[[OrvexComposedPublisher alloc]initForHiddenWarmSession:@"warm" generation:3
     renderer:owner layer:warm adoption:adopt mainProof:^BOOL{return attached;}]; owner.current=p;
 assert(p && !p.acceptedBinding && !p.hasEverBound);
 BOOL (^submit)(CMSampleBufferRef,int,OrvexLiveAssFrameKind)=^BOOL(CMSampleBufferRef sample,int pts,OrvexLiveAssFrameKind kind){
   CMSampleTimingInfo time={CMTimeMake(1,25),CMTimeMake(pts,25),kCMTimeInvalid};
   return [p submitSample:sample originalTiming:time pictureTick:pts hasSubpicture:NO spuOrder:0 regionCount:0
      liveAssFrameKind:kind liveAssProof:^BOOL{return proven;}];
 };
#if ORVEX_ASS_WARM_TYPED_BIND
 __block unsigned requests=0;
 AVPictureInPictureController *native=[AVPictureInPictureController new];
 native.contentSource=[AVPictureInPictureControllerContentSource new];native.contentSource.sampleBufferDisplayLayer=warm;
 OrvexPiPDrainBinding *typed=[[OrvexPiPDrainBinding alloc]initWithSession:@"warm" generation:3 rendererEpoch:p.rendererEpoch controller:native layer:warm];
 OrvexPiPDrainBinding *wrong=[[OrvexPiPDrainBinding alloc]initWithSession:@"other" generation:3 rendererEpoch:p.rendererEpoch controller:native layer:warm];
 assert(![p pipDrainWillBindBinding:typed] && p.acceptedBinding==nil);
#if ORVEX_ASS_WARM_MANUAL_START
 assert(![p canStartHiddenWarmControllerForLayer:warm]);
#endif
 assert([p installHiddenWarmControllerPreparation:^(OrvexComposedPublisher *publisher){
   assert(++requests==1 && publisher.committedFrames==1 && warm.enqueues==1);
   assert(![publisher pipDrainWillBindBinding:wrong] && [publisher pipDrainWillBindBinding:typed]);
   assert(![publisher pipDrainWillBindBinding:typed]);
 }]);
#endif
 assert(!submit(next,20,OrvexLiveAssFrameUnknown));
#if ORVEX_ASS_WARM_TYPED_BIND
 tick(.02);assert(requests==0);
#endif
 assert(submit(next,20,OrvexLiveAssFrameGap) && submit(following,21,OrvexLiveAssFrameGap));
 tick(.03);assert(warm.enqueues==1 && p.committedFrames==1 &&
     CMTimeCompare(warm.lastPTS,CMTimeMake(21,25))==0); // mailbox latest only
#if ORVEX_ASS_WARM_TYPED_BIND
 assert(requests==1 && p.acceptedBinding==typed && p.hasEverBound && !native.isPictureInPictureActive);
 assert(![p installHiddenWarmControllerPreparation:^(__unused OrvexComposedPublisher *pp){abort();}]);
#if ORVEX_ASS_WARM_MANUAL_START
 AVSampleBufferDisplayLayer *nextLayer=[AVSampleBufferDisplayLayer new];

 assert([p canStartHiddenWarmControllerForLayer:warm] && ![p canStartHiddenWarmControllerForLayer:nextLayer]);
 proven=NO;assert(![p canStartHiddenWarmControllerForLayer:warm]);proven=YES;
 attached=NO;assert(![p canStartHiddenWarmControllerForLayer:warm]);attached=YES;
 native.contentSource.sampleBufferDisplayLayer=nextLayer;assert(![p canStartHiddenWarmControllerForLayer:warm]);
 native.contentSource.sampleBufferDisplayLayer=warm;
 tick(.77);assert(![p canStartHiddenWarmControllerForLayer:warm]);
#if ORVEX_ASS_WARM_ACTIVE_SEEK
 // Exact warm flow uses adoption mailbox identity, but actual active typed
 // controller and request witness are still required for recovery.
 native.pictureInPictureActive=YES;
 assert([p reserveClearedSeekInBinding:typed] && warm.clears==1);
 assert(!submit(old,22,OrvexLiveAssFrameGap) && !p.revoked);
 __block BOOL receipt=NO;CMSampleBufferRef backward=video(7);
 CMSampleTimingInfo back={CMTimeMake(1,25),CMTimeMake(7,25),kCMTimeInvalid};
 assert([p stageMatchedSeekSample:backward originalTiming:back pictureTick:7 hasSubpicture:NO spuOrder:0 regionCount:0
   liveAssFrameKind:OrvexLiveAssFrameGap exactWitness:^BOOL{return receipt;}]);
 tick(.04);assert(warm.enqueues==1 && p.isHoldingClearedSeek);
 receipt=YES;
 assert([p stageMatchedSeekSample:backward originalTiming:back pictureTick:7 hasSubpicture:NO spuOrder:0 regionCount:0
   liveAssFrameKind:OrvexLiveAssFrameGap exactWitness:^BOOL{return receipt;}]);
 tick(.04);assert(warm.enqueues==2 && !p.isHoldingClearedSeek && warm.clears==1 &&
    CMTimeCompare(warm.lastPTS,CMTimeMake(7,25))==0);
 assert([p reserveClearedSeekInBinding:typed] && warm.clears==2);
 assert(![p reserveClearedSeekInBinding:typed]);
 tick(.04);assert(p.revoked && warm.enqueues==2 && native.stops==1);
  CFRelease(backward);puts("PASS exact typed warm active seek, gap with backward PTS, rejection and terminal stop");CFRelease(old);CFRelease(next);CFRelease(following);return 0;
#endif
#endif
#endif
 warm.readyForMoreMediaData=NO;
 assert(submit(old,100,OrvexLiveAssFrameGap));tick(.03);
 assert(warm.enqueues==1 && !p.revoked); // pressure drops rather than stalls/revokes
 warm.readyForMoreMediaData=YES;
 assert(submit(old,100,OrvexLiveAssFrameGap));proven=NO;tick(.03);
 assert(warm.enqueues==1 && !p.revoked);
 proven=YES;assert(submit(old,100,OrvexLiveAssFrameGap));attached=NO;tick(.03);
 assert(warm.enqueues==1);
#if ORVEX_ASS_WARM_TYPED_BIND
 assert(requests==1 && p.acceptedBinding==typed);
 [p pipDrainDidDetachBinding:wrong outcome:OrvexPiPDrainOutcomeNeverStarted];
 assert(!p.revoked && p.acceptedBinding==typed);
 [p pipDrainDidDetachBinding:typed outcome:OrvexPiPDrainOutcomeNeverStarted];
 assert(p.revoked && !p.acceptedBinding);
#else
 assert(!p.acceptedBinding);
 attached=YES;assert(submit(old,100,OrvexLiveAssFrameGap));[p revoke];tick(.03);
 assert(warm.enqueues==1 && p.revoked);
#endif
#endif
 CFRelease(old);CFRelease(next);CFRelease(following);
 puts("PASS exact matched seek: backward PTS, gap/cue, stale, superseded, replaced, retired and final proof failure");
}}
''')
    compile_receipt=json.loads((repo/"build/stock-evidence/compile-receipt.json").read_text())
    cmd=next(c for c in compile_receipt["commands"] if "-fsyntax-only" in c and
             "VLCSampleBufferDisplay.m" in c[-1] and "-DORVEX_STOCK_FRAME_EVIDENCE=0" in c)
    paths=[out/pub,out/owned,out/"src",adapter,adapter/"renderer",repo/"prototypes/modern-compositor"]
    inc=["-I"+str(p) for p in paths]
    run(["xcrun","clang++","-std=c++17","-fobjc-arc","-DORVEX_PIP_HOST_TEST=1","-DORVEX_PUBLISHER_HOST=1",
        "-DORVEX_LIVE_ASS_PUBLICATION=1",f"-DORVEX_ASS_HIDDEN_CONTINUOUS={int(args.continuous)}",f"-DORVEX_ASS_WARM_TYPED_BIND={int(args.typed_controller)}",f"-DORVEX_ASS_WARM_MANUAL_START={int(args.manual_start)}",f"-DORVEX_ASS_WARM_ACTIVE_SEEK={int(args.warm_active_seek)}","-DORVEX_FORMAL_PIP_TYPED_DRAIN=1","-DORVEX_ASS_SEEK_RESERVATION=1","-DORVEX_ASS_SEEK_RECOVERY=1",*inc,str(host),
        str(out/pub/"OrvexComposedPublisher.mm"),str(out/owned/"OrvexOwnedComposition.mm"),
        "-framework","Foundation","-framework","CoreFoundation","-framework","CoreMedia","-framework","CoreVideo",
        "-o",str(out/"host")])
    run([str(out/"host")])
    if args.manual_start:
        run(["xcrun","clang++","-std=c++17","-fobjc-arc","-DORVEX_ASS_WARM_MANUAL_START=1",
             "-framework","Foundation",str(adapter/"PiPPresentationHost.mm"),"-o",str(out/"manual-broker")])
        run([str(out/"manual-broker")])
    sdk=subprocess.check_output(["xcrun","--sdk","iphoneos","--show-sdk-path"],text=True).strip()
    ref=repo/"build/modern-rn-ass-dev-b10"
    log=(ref/"rn-build.log").read_text()
    app=next(shlex.split(l) for l in log.splitlines() if l.lstrip().startswith("/Applications/") and "/OrvexModernSession.mm" in l and " -MMD " in l)
    for live,match,reserve,recover,warm in ((0,0,0,0,0),(1,1,1,0,0),(1,1,1,1,0),(1,1,1,1,1)):
        flags=["-DORVEX_COMPOSED_PUBLISHER=1","-DORVEX_OWNED_COMPOSITION_PREPARATION=1",
            "-DORVEX_ASS_SPU_PROVENANCE=1",f"-DORVEX_LIVE_ASS_PUBLICATION={live}",
            f"-DORVEX_ASS_RENDERER_SEEK_MATCH={match}",f"-DORVEX_ASS_TRACKED_SEEK={match}",
            f"-DORVEX_ASS_RETAINED_SEEK={match}",f"-DORVEX_ASS_SEEK_RESERVATION={reserve}",f"-DORVEX_ASS_SEEK_RECOVERY={recover}",f"-DORVEX_PREPARED_ASS_OWNER_INTENT={warm}",
            f"-DORVEX_DORMANT_ASS_WARM_PROBE={warm}",f"-DORVEX_PRIVATE_ASS_WARM_LAYER={warm}",
            f"-DORVEX_ASS_WARM_OWNER_EXPORT={warm}",f"-DORVEX_ASS_WARM_RENEW={warm}",
            f"-DORVEX_ASS_WARM_HIDDEN_ADOPTION={int(args.continuous and bool(warm))}",
            f"-DORVEX_ASS_HIDDEN_CONTINUOUS={int(args.continuous and bool(warm))}",
            f"-DORVEX_ASS_WARM_TYPED_BIND={int(args.typed_controller and bool(warm))}",
            f"-DORVEX_ASS_WARM_MANUAL_START={int(args.manual_start and bool(warm))}",
            f"-DORVEX_ASS_WARM_ACTIVE_SEEK={int(args.warm_active_seek and bool(warm))}",
            f"-DORVEX_ASS_WARM_MANUAL_RESTORE={int(args.manual_restore and bool(warm))}",
            f"-DORVEX_FORMAL_PIP_SCENE_RESTORE={int(args.manual_restore and bool(warm))}"]
        if args.typed_controller and warm: flags += ["-UORVEX_FORMAL_PIP_TYPED_DRAIN","-DORVEX_FORMAL_PIP_TYPED_DRAIN=1"]
        run(["xcrun","clang++","-target","arm64-apple-ios26.0","-isysroot",sdk,"-std=c++17","-fobjc-arc","-fsyntax-only",*flags,*inc,str(out/pub/"OrvexComposedPublisher.mm")])
        run(cmd[:-1]+inc+["-UORVEX_FORMAL_VOUT_SHADOW","-DORVEX_FORMAL_VOUT_SHADOW=1",*flags,str(out/renderer)])
        if args.manual_start:
            run(["xcrun","clang++","-target","arm64-apple-ios26.0","-isysroot",sdk,"-std=c++17","-fobjc-arc","-fsyntax-only",*flags,*inc,str(adapter/"OrvexPiPPresentation.mm")])
        if args.typed_controller:
            native=repo/"prototypes/modern-rn-dev/ModernNativePlayer.mm"
            fab=next(shlex.split(l) for l in log.splitlines() if l.lstrip().startswith("/Applications/") and str(native) in l)
            run(fab[:fab.index("-MMD")]+["-I"+str(adapter),"-fmodules-cache-path="+str(out/"modules"),*flags,"-fsyntax-only",str(native)],cwd=ref)
        run(app[:app.index("-MMD")]+["-I"+str(adapter),*flags,"-fsyntax-only",str(adapter/"OrvexModernSession.mm")],cwd=ref)
print("PASS publisher, actual renderer and App owner iPhoneOS arm64 syntax (four gate combinations including concurrent warm gates); no link/device")
