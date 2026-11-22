#!/usr/bin/env python3
"""Replay 0029 and the dormant warm probe, test actual helpers, and check iOS syntax."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[1])
parser.add_argument("--patch-dir", type=Path)
args = parser.parse_args()
repo = args.repo.resolve()
prod = repo/"prototypes/modern-compositor/provenance"
pd = (args.patch_dir or prod).resolve()
renderer = "modules/video_output/apple/VLCSampleBufferDisplay.m"
pub = "prototypes/modern-compositor/publisher"
owned = "prototypes/modern-compositor/owned-publication"
adapter = repo/"prototypes/modern-rn-adapter"
h = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()

def run(cmd, **kw):
    subprocess.run(cmd, check=True, timeout=55, **kw)

with tempfile.TemporaryDirectory(prefix="orvex-dormant-warm-test.") as scratch:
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
    manifest = json.loads((pd/"dormant-warm-probe-manifest.json").read_text())
    patch = pd/"0034-dormant-ass-warm-probe.patch"
    assert h(patch) == manifest["patchSHA256"]
    assert h(out/renderer) == manifest["baseSHA256"]
    orig = (out/renderer).read_text()
    run(["patch", "--batch", "-p1", "-i", str(patch)], cwd=out)
    assert h(out/renderer) == manifest["patchedSHA256"]
    v = (out/renderer).read_text()
    manifest = json.loads((pd/"private-warm-layer-manifest.json").read_text())
    patch = pd/"0036-private-ass-warm-layer.patch"
    assert h(patch) == manifest["patchSHA256"]
    assert h(out/renderer) == manifest["baseSHA256"]
    run(["patch", "--batch", "-p1", "-i", str(patch)], cwd=out)
    assert h(out/renderer) == manifest["patchedSHA256"]
    new = (out/renderer).read_text()
    assert new.split("static void RenderSubpicture")[1] == v.split("static void RenderSubpicture")[1]
    assert new.count("enqueueSampleBuffer:sampleBuffer") == v.count("enqueueSampleBuffer:sampleBuffer")
    assert "[_orvexPrivateWarmPublisher retire];" in new.split("- (void)close {")[2].split("static void Close(")[0]
    splice = new.split("// ORVEX_DORMANT_WARM_RENDER_BEGIN")[1].split("// ORVEX_DORMANT_WARM_RENDER_END")[0]
    assert "if (!composedIntent && !sys->_orvexDormantASSAttempted && orvexDirectCVPX" in splice
    assert "OrvexCaptureLiveAssProof(vd, pic, fixtureSpu" in splice
    assert "stageSample:candidate proof:proof" in splice
    helper = new.split("// ORVEX_PRIVATE_WARM_PUBLISHER_BEGIN")[1].split("// ORVEX_PRIVATE_WARM_PUBLISHER_END")[0]
    for forbidden in ("addSublayer", "addSubview", "setEligible", "startPictureInPicture",
                      "dispatch_sync", "vout_display_t", "picture_t"):
        assert forbidden not in helper
    host = out/"host.m"
    host.write_text(r'''
#import <CoreMedia/CoreMedia.h>
#import "OrvexPreparedASSOwnerContext.h"
#include <assert.h>
static NSMutableArray *tasks;
static void queueTask(dispatch_queue_t queue, dispatch_block_t task) {
 assert(queue==dispatch_get_main_queue());
 [tasks addObject:[task copy]];
}
static NSUInteger enqueues,allocations;
static BOOL ready=YES,attached,throws,failed;
static void (^allocationHook)(void);
enum { AVQueuedSampleBufferRenderingStatusFailed=2 };
@interface AVSampleBufferDisplayLayer : NSObject
@property(readonly) id superlayer;
@property(readonly) BOOL readyForMoreMediaData;
@property(readonly) NSInteger status;
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample;
@end
@implementation AVSampleBufferDisplayLayer
- (instancetype)init { ++allocations; if(allocationHook)allocationHook(); return [super init]; }
- (id)superlayer { return attached ? self : nil; }
- (BOOL)readyForMoreMediaData { return ready; }
- (NSInteger)status { return failed ? 2 : 0; }
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample {
 assert(NSThread.isMainThread && sample);
 if(throws)[NSException raise:@"test" format:@"bounded"];
 ++enqueues;
}
@end
#define dispatch_async queueTask
''' + helper + r'''
@interface C:NSObject<OrvexPreparedASSOwnerContext>
@property(nonatomic,copy) NSString *session;
@property(nonatomic) NSUInteger generation;
@property(getter=isCurrent) BOOL current;
@end
@implementation C @end
static void drain(void) { while(tasks.count) { dispatch_block_t t=tasks[0]; [tasks removeObjectAtIndex:0]; t(); } }
int main(void) { @autoreleasepool {
 tasks=[NSMutableArray new];
 C *c=[C new];c.session=@"x";c.generation=1;
 assert(![[OrvexPrivateWarmPublisher alloc] initWithOwner:c]);
 c.current=YES;
 CMSampleBufferRef s=NULL;
 assert(!CMSampleBufferCreate(kCFAllocatorDefault,NULL,true,NULL,NULL,NULL,0,0,NULL,0,NULL,&s));
 BOOL (^yes)(void)=^BOOL{return YES;};
 OrvexPrivateWarmPublisher *(^make)(void)=^{return [[OrvexPrivateWarmPublisher alloc] initWithOwner:c];};
 OrvexPrivateWarmPublisher *p=make();
 [p stageSample:s proof:nil];[p stageSample:NULL proof:yes];[p stageSample:s proof:^BOOL{return NO;}];
 assert(tasks.count==0 && allocations==0);
 __block BOOL valid=YES;
 [p stageSample:s proof:^BOOL{return valid;}];[p stageSample:s proof:yes];
 assert(tasks.count==1 && allocations==0);valid=NO;drain();assert(allocations==0 && enqueues==0);
 p=make();[p stageSample:s proof:yes];c.current=NO;drain();assert(allocations==0 && enqueues==0);
 c.current=YES;p=make();[p stageSample:s proof:yes];[p retire];drain();assert(allocations==0 && enqueues==0);
 __block NSUInteger checks=0;
 p=make();[p stageSample:s proof:^BOOL{return ++checks<3;}];drain();
 assert(checks==3 && allocations==1 && enqueues==0);
 ready=NO;p=make();[p stageSample:s proof:yes];drain();assert(allocations==2 && enqueues==0);ready=YES;
 attached=YES;p=make();[p stageSample:s proof:yes];drain();assert(allocations==3 && enqueues==0);attached=NO;
 failed=YES;p=make();[p stageSample:s proof:yes];drain();assert(allocations==4 && enqueues==0);failed=NO;
 throws=YES;p=make();[p stageSample:s proof:yes];drain();assert(allocations==5 && enqueues==0);throws=NO;
 allocationHook=^{c.current=NO;};p=make();[p stageSample:s proof:yes];drain();
 assert(allocations==6 && enqueues==0);allocationHook=nil;c.current=YES;
 p=make();OrvexPrivateWarmPublisher *reentering=p;allocationHook=^{[reentering retire];};
 [p stageSample:s proof:yes];drain();allocationHook=nil;assert(allocations==7 && enqueues==0);
 p=make();[p stageSample:s proof:yes];CFRelease(s);drain();assert(allocations==8 && enqueues==1);[p retire];
 puts("PASS actual private warm stage/commit/retire with fake AV layer");
}}
''')
    run(["xcrun","clang","-fobjc-arc","-DORVEX_PREPARED_ASS_OWNER_INTENT=1","-DORVEX_LIVE_ASS_PUBLICATION=1",
         "-I"+str(adapter),str(host),"-framework","Foundation","-framework","CoreMedia","-o",str(out/"host")])
    run([str(out/"host")])
    old = json.loads((repo/"build/stock-evidence/compile-receipt.json").read_text())
    command = next(c for c in old["commands"] if "-fsyntax-only" in c and
                   "VLCSampleBufferDisplay.m" in c[-1] and "-DORVEX_STOCK_FRAME_EVIDENCE=0" in c)
    paths = (out/pub,out/owned,out/"src",adapter,adapter/"renderer",repo/"prototypes/modern-compositor")
    for live, warm, layer in ((0,0,0),(1,0,0),(1,1,0),(1,1,1)):
        run(command[:-1]+["-I"+str(p) for p in paths]+[
            "-UORVEX_FORMAL_VOUT_SHADOW","-DORVEX_FORMAL_VOUT_SHADOW=1",
            "-DORVEX_OWNED_COMPOSITION_PREPARATION=1","-DORVEX_COMPOSED_PUBLISHER=1",
            "-DORVEX_ASS_SPU_PROVENANCE=1",f"-DORVEX_LIVE_ASS_PUBLICATION={live}",
            f"-DORVEX_PREPARED_ASS_OWNER_INTENT={warm}",f"-DORVEX_DORMANT_ASS_WARM_PROBE={warm}",
            f"-DORVEX_PRIVATE_ASS_WARM_LAYER={layer}",str(out/renderer)])
print("PASS exact replay, actual host stage/commit/retire, real renderer arm64 combinations; no controller or device")
