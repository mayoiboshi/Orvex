#!/usr/bin/env python3
"""Replay exact seek reservation, exercise the real publisher and check iOS syntax."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import shlex
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[1])
args = parser.parse_args()
repo = args.repo.resolve()
prod = repo/"prototypes/modern-compositor/provenance"
renderer = "modules/video_output/apple/VLCSampleBufferDisplay.m"
pub = "prototypes/modern-compositor/publisher"
owned = "prototypes/modern-compositor/owned-publication"
adapter = repo/"prototypes/modern-rn-adapter"
h = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()

def run(cmd, **kw):
    subprocess.run(cmd, check=True, timeout=55, **kw)

with tempfile.TemporaryDirectory(prefix="orvex-seek-reservation.") as scratch:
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
    assert "[exactPublisher reserveClearedSeekInBinding:exactBinding]" in (out/renderer).read_text()
    visual=(repo/pub/"PublisherFakeAV.h").read_text()
    visual=visual.replace("@property NSUInteger enqueues;", """@property NSUInteger enqueues,clears;
@property(nonatomic,copy) void (^duringClear)(void);
@property BOOL throwOnClear;
- (void)flushAndRemoveImage;""")
    visual=visual.replace("@property(strong)AVPictureInPictureControllerContentSource*contentSource;",
      """@property(strong)AVPictureInPictureControllerContentSource*contentSource;
@property(getter=isPictureInPictureActive) BOOL pictureInPictureActive;""")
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
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample {assert(sample);++self.enqueues;}
- (void)flushAndRemoveImage {
 ++self.clears;
 if(self.throwOnClear)[NSException raise:@"Test" format:@"clear failed"];
 if(self.duringClear)self.duringClear();
}
@end
@implementation AVPictureInPictureControllerContentSource @end
@implementation AVPictureInPictureController @end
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
static CMSampleBufferRef video(void) {
 CVPixelBufferRef image=NULL;
 assert(!CVPixelBufferCreate(NULL,8,8,kCVPixelFormatType_32BGRA,NULL,&image));
 CMVideoFormatDescriptionRef format=NULL;assert(!CMVideoFormatDescriptionCreateForImageBuffer(NULL,image,&format));
 CMSampleTimingInfo timing={CMTimeMake(1,25),CMTimeMake(1,25),kCMTimeInvalid};CMSampleBufferRef sample=NULL;
 assert(!CMSampleBufferCreateReadyWithImageBuffer(NULL,image,format,&timing,&sample));
 CFRelease(image);CFRelease(format);return sample;
}
static void tick(double time){CFRunLoopRunInMode(kCFRunLoopDefaultMode,time,false);}
int main(void){@autoreleasepool{
 CMSampleBufferRef sample=video();
 for (int n=0;n<9;++n) {@autoreleasepool{
  AVSampleBufferDisplayLayer *layer=[AVSampleBufferDisplayLayer new],*other=[AVSampleBufferDisplayLayer new];
  AVPictureInPictureController *c=[AVPictureInPictureController new];
  c.contentSource=[AVPictureInPictureControllerContentSource new];c.contentSource.sampleBufferDisplayLayer=layer;c.pictureInPictureActive=YES;
  UIView *sibling=[UIView new];Renderer *r=[Renderer new];NSObject *prep=[NSObject new];
  OrvexComposedPublisher *p=[[OrvexComposedPublisher alloc]initWithSession:@"seek" generation:1 renderer:r layer:layer sibling:sibling preparingController:prep];r.current=p;
  OrvexPiPDrainBinding *b=[[OrvexPiPDrainBinding alloc]initWithSession:@"seek" generation:1 rendererEpoch:p.rendererEpoch controller:c layer:layer];
  assert([p pipDrainWillBindBinding:b] && [p installVisualObserver:r]);
  CMSampleTimingInfo t={CMTimeMake(1,25),CMTimeMake(1,25),kCMTimeInvalid};
  BOOL (^submit)(int)=^BOOL(int k){return [p submitSample:sample originalTiming:t pictureTick:k hasSubpicture:YES spuOrder:k regionCount:1 liveAssFrameKind:OrvexLiveAssFrameCue liveAssProof:^BOOL{return YES;}];};
  assert(submit(1));tick(.015);assert(layer.enqueues==1);
  assert(submit(2)); // deliberately pending in the old mailbox
  OrvexPiPDrainBinding *request=b;
  if(n==2)request=[[OrvexPiPDrainBinding alloc]initWithSession:@"seek" generation:1 rendererEpoch:p.rendererEpoch controller:c layer:layer];
  if(n==3)c.pictureInPictureActive=NO;
  if(n==4)c.contentSource.sampleBufferDisplayLayer=other;
  if(n==5)layer.throwOnClear=YES;
  if(n==6)layer.duringClear=^{[p revoke];};
  if(n==7)layer.duringClear=^{c.contentSource.sampleBufferDisplayLayer=other;};
  assert([p reserveClearedSeekInBinding:request]==(n<2 || n==8));
  layer.duringClear=nil;
  assert(!other.clears && layer.enqueues==1);
  if(n<2 || n==8){
    assert(layer.clears==1 && [p isHoldingClearedSeek] && p.acceptedBinding==b);
    assert(!submit(3));tick(.015);
    assert(!r.revokes && layer.enqueues==1 && !p.revoked);
    if(n==1){assert(![p reserveClearedSeekInBinding:b]);assert(layer.clears==1);}
    if(n==8){[p pipDrainDidDetachBinding:b outcome:(OrvexPiPDrainOutcome)0];assert(!p.acceptedBinding);}
    if(n==0)tick(2.05);
  }
  tick(.025);
  assert(r.revokes==1 && p.revoked && ![p isHoldingClearedSeek] && layer.enqueues==1);
 }}
 CFRelease(sample);
 puts("PASS exact seek hold: reserve, old queue blocked, supersession, retirement, replacement, exception and timeout");
}}
''')
    compile_receipt=json.loads((repo/"build/stock-evidence/compile-receipt.json").read_text())
    cmd=next(c for c in compile_receipt["commands"] if "-fsyntax-only" in c and
             "VLCSampleBufferDisplay.m" in c[-1] and "-DORVEX_STOCK_FRAME_EVIDENCE=0" in c)
    paths=[out/pub,out/owned,out/"src",adapter,adapter/"renderer",repo/"prototypes/modern-compositor"]
    inc=["-I"+str(p) for p in paths]
    run(["xcrun","clang++","-std=c++17","-fobjc-arc","-DORVEX_PIP_HOST_TEST=1","-DORVEX_PUBLISHER_HOST=1",
        "-DORVEX_LIVE_ASS_PUBLICATION=1","-DORVEX_ASS_SEEK_RESERVATION=1",*inc,str(host),
        str(out/pub/"OrvexComposedPublisher.mm"),str(out/owned/"OrvexOwnedComposition.mm"),
        "-framework","Foundation","-framework","CoreFoundation","-framework","CoreMedia","-framework","CoreVideo",
        "-o",str(out/"host")])
    run([str(out/"host")])
    sdk=subprocess.check_output(["xcrun","--sdk","iphoneos","--show-sdk-path"],text=True).strip()
    ref=repo/"build/modern-rn-ass-dev-b10"
    log=(ref/"rn-build.log").read_text()
    app=next(shlex.split(l) for l in log.splitlines() if l.lstrip().startswith("/Applications/") and "/OrvexModernSession.mm" in l and " -MMD " in l)
    for live,match,reserve in ((0,0,0),(1,1,0),(1,1,1)):
        flags=["-DORVEX_COMPOSED_PUBLISHER=1","-DORVEX_OWNED_COMPOSITION_PREPARATION=1",
            "-DORVEX_ASS_SPU_PROVENANCE=1",f"-DORVEX_LIVE_ASS_PUBLICATION={live}",
            f"-DORVEX_ASS_RENDERER_SEEK_MATCH={match}",f"-DORVEX_ASS_TRACKED_SEEK={match}",
            f"-DORVEX_ASS_RETAINED_SEEK={match}",f"-DORVEX_ASS_SEEK_RESERVATION={reserve}"]
        run(["xcrun","clang++","-target","arm64-apple-ios26.0","-isysroot",sdk,"-std=c++17","-fobjc-arc","-fsyntax-only",*flags,*inc,str(out/pub/"OrvexComposedPublisher.mm")])
        run(cmd[:-1]+inc+["-UORVEX_FORMAL_VOUT_SHADOW","-DORVEX_FORMAL_VOUT_SHADOW=1",*flags,str(out/renderer)])
        run(app[:app.index("-MMD")]+["-I"+str(adapter),*flags,"-fsyntax-only",str(adapter/"OrvexModernSession.mm")],cwd=ref)
print("PASS publisher, actual renderer and App owner iPhoneOS arm64 syntax (0/0/0, 1/1/0, 1/1/1); no link/device")
