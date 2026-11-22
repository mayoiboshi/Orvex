#!/usr/bin/env python3
"""Replay the detached warm-owner lane, test actual publisher/owner, and check iOS syntax."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import shlex
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[1])
parser.add_argument("--patch-dir", type=Path)
parser.add_argument("--headers", type=Path)
parser.add_argument("--native", type=Path)
parser.add_argument("--renew", action="store_true", help="also replay 0039 and detached renewal 0040")
parser.add_argument("--adopt", action="store_true")
parser.add_argument("--typed-scope", action="store_true")
args = parser.parse_args()
if args.typed_scope: args.adopt = True
if args.adopt: args.renew = True
repo = args.repo.resolve()
prod = repo/"prototypes/modern-compositor/provenance"
pd = (args.patch_dir or prod).resolve()
renderer = "modules/video_output/apple/VLCSampleBufferDisplay.m"
pub = "prototypes/modern-compositor/publisher"
owned = "prototypes/modern-compositor/owned-publication"
adapter = repo/"prototypes/modern-rn-adapter"
headers = args.headers or adapter
native = args.native or repo/"prototypes/modern-rn-dev/ModernNativePlayer.mm"
a = native.read_text()
owner = a[a.index("@interface OrvexPreparedASSOwner :"):a.index("\n#endif\n@interface OrvexDevDrawable:")]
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
    seek = json.loads((pd/"renderer-seek-match-manifest.json").read_text())["renderer"]
    seek_patch = pd/seek["patch"]
    assert h(seek_patch) == seek["patchSHA256"]
    assert h(out/renderer) == seek["baseSHA256"]
    run(["patch", "--batch", "-p1", "-i", str(seek_patch)], cwd=out)
    assert h(out/renderer) == seek["patchedSHA256"]
    extra = json.loads((pd/"warm-owner-export-manifest.json").read_text())
    export_patch = pd/"0038-ass-warm-owner-export.patch"
    assert h(export_patch) == extra["patchSHA256"]
    assert h(out/renderer) == extra["baseSHA256"]
    run(["patch", "--batch", "-p1", "-i", str(export_patch)], cwd=out)
    assert h(out/renderer) == extra["patchedSHA256"]
    if args.renew:
        reserve = json.loads((pd/"seek-reservation-manifest.json").read_text())
        reservation_patch = pd/"0039-ass-seek-reservation.patch"
        assert h(reservation_patch) == reserve["patchSHA256"]
        assert all(h(out/n) == m["baseSHA256"] for n, m in reserve["files"].items())
        run(["patch", "--batch", "-p1", "-i", str(reservation_patch)], cwd=out)
        assert all(h(out/n) == m["patchedSHA256"] for n, m in reserve["files"].items())
        renew = json.loads((pd/"warm-renew-manifest.json").read_text())
        patch = pd/"0040-ass-detached-warm-renew.patch"
        assert h(patch) == renew["patchSHA256"]
        assert h(out/renderer) == renew["baseSHA256"]
        run(["patch", "--batch", "-p1", "-i", str(patch)], cwd=out)
        assert h(out/renderer) == renew["patchedSHA256"]
    if args.adopt:
        recovery = json.loads((pd/"matched-seek-recovery-manifest.json").read_text())
        recovery_patch = pd/"0041-ass-matched-seek-recovery.patch"
        assert h(recovery_patch) == recovery["patchSHA256"]
        assert all(h(out/n) == m["baseSHA256"] for n, m in recovery["files"].items())
        run(["patch", "--batch", "-p1", "-i", str(recovery_patch)], cwd=out)
        assert all(h(out/n) == m["patchedSHA256"] for n, m in recovery["files"].items())
        adopt = json.loads((pd/"warm-hidden-adoption-manifest.json").read_text())
        patch = pd/"0042-ass-hidden-warm-adoption.patch"
        assert h(patch) == adopt["patchSHA256"]
        assert h(out/renderer) == adopt["baseSHA256"]
        run(["patch", "--batch", "-p1", "-i", str(patch)], cwd=out)
        assert h(out/renderer) == adopt["patchedSHA256"]
    new = (out/renderer).read_text()
    assert new.split("static void RenderSubpicture")[1] == v.split("static void RenderSubpicture")[1]
    assert new.count("enqueueSampleBuffer:sampleBuffer") == v.count("enqueueSampleBuffer:sampleBuffer")
    assert "[_orvexPrivateWarmPublisher retire];" in new.split("- (void)close {")[2].split("static void Close(")[0]
    splice = new.split("// ORVEX_DORMANT_WARM_RENDER_BEGIN")[1].split("// ORVEX_DORMANT_WARM_RENDER_END")[0]
    assert "!sys->_orvexDormantASSAttempted" in splice
    assert ("beginWarmAttempt" in splice) == args.renew
    assert "OrvexCaptureLiveAssProof(vd, pic, fixtureSpu" in splice
    assert "stageSample:candidate proof:proof" in splice
    helper = new.split("// ORVEX_PRIVATE_WARM_PUBLISHER_BEGIN")[1].split("// ORVEX_PRIVATE_WARM_PUBLISHER_END")[0]
    assert helper.count("addSublayer:") == int(args.adopt)
    for forbidden in ("addSubview", "setEligible", "startPictureInPicture",
                      "dispatch_sync", "vout_display_t", "picture_t"):
        assert forbidden not in helper
    host = out/"host.m"
    host.write_text(r'''
#import <CoreMedia/CoreMedia.h>
#import <QuartzCore/QuartzCore.h>
#import "OrvexPreparedASSOwnerContext.h"
#include <assert.h>
static NSMutableArray *tasks;
static void queueTask(dispatch_queue_t queue, dispatch_block_t task) {
 assert(queue==dispatch_get_main_queue());
 [tasks addObject:[task copy]];
}
static NSUInteger enqueues,allocations,flushes;
static void (^flushHook)(void);
static BOOL ready=YES,attached,throws,failed;
static void (^allocationHook)(void);
static void (^enqueueHook)(void);
enum { AVQueuedSampleBufferRenderingStatusFailed=2 };
@interface AVSampleBufferDisplayLayer : CALayer
@property(readonly) BOOL readyForMoreMediaData;
@property(readonly) NSInteger status;
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample;
- (void)flushAndRemoveImage;
@end
@implementation AVSampleBufferDisplayLayer
- (instancetype)init { ++allocations; if(allocationHook)allocationHook(); return [super init]; }
- (CALayer *)superlayer { return attached ? self : [super superlayer]; }
- (BOOL)readyForMoreMediaData { return ready; }
- (NSInteger)status { return failed ? 2 : 0; }
- (void)flushAndRemoveImage {assert(NSThread.isMainThread && !attached);++flushes;if(flushHook)flushHook();}
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample {
 assert(NSThread.isMainThread && sample);
 if(throws)[NSException raise:@"test" format:@"bounded"];
 ++enqueues;
 if(enqueueHook)enqueueHook();
}
@end
static void queueRealOffMain(dispatch_block_t b) {dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),b);}
#define dispatch_async queueTask
''' + helper + r'''
@interface OrvexModernSession:NSObject
@property(atomic,getter=isLiveASSCommandRevoked) BOOL liveASSCommandRevoked;
@end
@implementation OrvexModernSession @end
''' + owner + r'''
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
 OrvexModernSession *actual=[OrvexModernSession new];
 __block BOOL current=YES;
 OrvexPreparedASSOwner *o=[[OrvexPreparedASSOwner alloc] initWithOwner:actual session:@"scope" generation:1 exactOwner:^BOOL{return current;}];
 OrvexPreparedASSOwner *other=[[OrvexPreparedASSOwner alloc] initWithOwner:actual session:@"scope" generation:1 exactOwner:^BOOL{return YES;}];
 p=[[OrvexPrivateWarmPublisher alloc]initWithOwner:o];
 assert(![o orvexCurrentWarmLayerObservation]);
 assert(!CMSampleBufferCreate(kCFAllocatorDefault,NULL,true,NULL,NULL,NULL,0,0,NULL,0,NULL,&s));
 valid=YES;
 [p stageSample:s proof:^BOOL{return valid;}];drain();
 id<OrvexASSWarmLayerObservation> observed=[o orvexCurrentWarmLayerObservation];
 assert(observed && [observed detachedLayerForOwner:o] && ![observed detachedLayerForOwner:other]);
 assert(![other orvexRecordWarmLayer:observed] && ![o orvexRecordWarmLayer:observed]);
 dispatch_semaphore_t offMain=dispatch_semaphore_create(0);
 queueRealOffMain(^{assert(![observed detachedLayerForOwner:o] && ![o orvexCurrentWarmLayerObservation]);dispatch_semaphore_signal(offMain);});
 assert(!dispatch_semaphore_wait(offMain,dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC)));
 attached=YES;assert(![o orvexCurrentWarmLayerObservation]);attached=NO;
 failed=YES;assert(![o orvexCurrentWarmLayerObservation]);failed=NO;
 valid=NO;assert(![o orvexCurrentWarmLayerObservation]);valid=YES;
 current=NO;assert(![o orvexCurrentWarmLayerObservation]);current=YES;
 [p retire];assert(![o orvexCurrentWarmLayerObservation] && ![observed detachedLayerForOwner:o]);
 p=[[OrvexPrivateWarmPublisher alloc]initWithOwner:o];
 OrvexPrivateWarmPublisher *postEnqueue=p;
 enqueueHook=^{[postEnqueue retire];};
 [p stageSample:s proof:^BOOL{return YES;}];drain();
 enqueueHook=nil;assert(![o orvexCurrentWarmLayerObservation]);
 p=[[OrvexPrivateWarmPublisher alloc]initWithOwner:o];
 enqueueHook=^{valid=NO;};
 [p stageSample:s proof:^BOOL{return valid;}];drain();
 enqueueHook=nil;assert(![o orvexCurrentWarmLayerObservation]);
 o.retired=YES;assert(![o orvexRecordWarmLayer:observed]);CFRelease(s);
#if ORVEX_ASS_WARM_RENEW
 OrvexPreparedASSOwner *renew=[[OrvexPreparedASSOwner alloc] initWithOwner:actual session:@"renew" generation:2 exactOwner:^BOOL{return YES;}];
 p=[[OrvexPrivateWarmPublisher alloc]initWithOwner:renew];
 assert(!CMSampleBufferCreate(kCFAllocatorDefault,NULL,true,NULL,NULL,NULL,0,0,NULL,0,NULL,&s));
 NSUInteger n=enqueues, made=allocations;
 assert([p beginWarmAttempt] && ![p beginWarmAttempt]);
 [p stageSample:s proof:yes];
 [p stageSample:s proof:yes];
 assert(tasks.count==1 && ![p beginWarmAttempt]);
 drain();assert(enqueues==n+1 && allocations==made+1 && flushes==0);
 id<OrvexASSWarmLayerObservation> prior=[renew orvexCurrentWarmLayerObservation];
 AVSampleBufferDisplayLayer *same=[prior detachedLayerForOwner:renew]; assert(same);
 [NSThread sleepForTimeInterval:0.26];assert([p beginWarmAttempt]);
 [p stageSample:s proof:yes];drain();
 assert(enqueues==n+2 && allocations==made+1 && flushes==1);
 assert(![prior detachedLayerForOwner:renew] && [[renew orvexCurrentWarmLayerObservation] detachedLayerForOwner:renew]==same);
 attached=YES;[p stageSample:s proof:yes];drain();attached=NO;
 assert(enqueues==n+2 && flushes==1);
 [p stageSample:s proof:yes];[NSThread sleepForTimeInterval:0.76];drain();
 assert(enqueues==n+2 && flushes==1 && ![renew orvexCurrentWarmLayerObservation]);
 flushHook=^{[p retire];};[p stageSample:s proof:yes];drain();flushHook=nil;
 assert(enqueues==n+2 && flushes==2 && ![renew orvexCurrentWarmLayerObservation]);
 CFRelease(s);
#endif
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
 CALayer *host=[CALayer new], *wrongHost=[CALayer new], *stock=[CALayer new];
 [host addSublayer:stock];
 __block CALayer *liveHost=host;
 OrvexPreparedASSOwner *mount=[[OrvexPreparedASSOwner alloc] initWithOwner:actual session:@"mount" generation:4 exactOwner:^BOOL{return YES;}];
 mount.warmHost=^CALayer *{return liveHost;};
 p=[[OrvexPrivateWarmPublisher alloc]initWithOwner:mount];
 assert(!CMSampleBufferCreate(kCFAllocatorDefault,NULL,true,NULL,NULL,NULL,0,0,NULL,0,NULL,&s));
 n=enqueues; made=allocations;
 [p stageSample:s proof:yes];drain();assert(enqueues==n+1 && allocations==made+1);
 id<OrvexASSWarmLayerObservation> mounted=[mount orvexCurrentWarmLayerObservation];
 AVSampleBufferDisplayLayer *warm=[mounted warmLayerForOwner:mount];
 assert(warm && warm.hidden && warm.superlayer==host && ![mounted detachedLayerForOwner:mount]);
 assert(![mounted warmLayerForOwner:other] && stock.superlayer==host && !stock.hidden);
#if ORVEX_ASS_WARM_TYPED_BIND
 __block int typed=0;
 assert(![mount isPreparingWarmControllerForLayer:warm]);
 [mount orvexPrepareWarmControllerForLayer:warm using:^{
   ++typed;assert([mount isPreparingWarmControllerForLayer:warm] &&
      ![other isPreparingWarmControllerForLayer:warm]);
   [mount orvexPrepareWarmControllerForLayer:warm using:^{abort();}];
   liveHost=wrongHost;assert(![mount isPreparingWarmControllerForLayer:warm]);liveHost=host;
 }];
 assert(typed==1 && ![mount isPreparingWarmControllerForLayer:warm]);
 [other orvexPrepareWarmControllerForLayer:warm using:^{abort();}];
 [mount orvexPrepareWarmControllerForLayer:(id)stock using:^{abort();}];
#endif
 [p stageSample:s proof:yes];drain();assert(enqueues==n+2 && allocations==made+1);
 assert([[mount orvexCurrentWarmLayerObservation] warmLayerForOwner:mount]==warm && ![mounted warmLayerForOwner:mount]);
 liveHost=wrongHost;[p stageSample:s proof:yes];drain();assert(enqueues==n+2 && ![mount orvexCurrentWarmLayerObservation]);
 assert(warm.superlayer==host && wrongHost.sublayers.count==0);
 mount.retired=YES;[mount removeWarmAdoption];assert(!warm.superlayer && stock.superlayer==host);
 [p retire];CFRelease(s);
#endif
 puts("PASS actual private publisher/owner with fake AV layer");
}}
''')
    for renew in ((0, 1) if args.renew else (0,)):
        adopt = int(args.adopt and renew)
        run(["xcrun","clang","-fobjc-arc","-DORVEX_PREPARED_ASS_OWNER_INTENT=1","-DORVEX_LIVE_ASS_PUBLICATION=1",
         "-I"+str(headers),"-DORVEX_ASS_WARM_OWNER_EXPORT=1",f"-DORVEX_ASS_WARM_RENEW={renew}",f"-DORVEX_ASS_WARM_HIDDEN_ADOPTION={adopt}",f"-DORVEX_ASS_WARM_TYPED_BIND={int(args.typed_scope and adopt)}",str(host),"-framework","Foundation","-framework","CoreMedia","-framework","QuartzCore","-o",str(out/"host")])
        run([str(out/"host")])
    old = json.loads((repo/"build/stock-evidence/compile-receipt.json").read_text())
    command = next(c for c in old["commands"] if "-fsyntax-only" in c and
                   "VLCSampleBufferDisplay.m" in c[-1] and "-DORVEX_STOCK_FRAME_EVIDENCE=0" in c)
    def seek_flags(active):
        return [f"-D{k}={active}" for k in ("ORVEX_ASS_TRACKED_SEEK", "ORVEX_ASS_RETAINED_SEEK", "ORVEX_ASS_RENDERER_SEEK_MATCH")]
    paths = (headers,out/pub,out/owned,out/"src",adapter,adapter/"renderer",repo/"prototypes/modern-compositor")
    gates = ((0,0,0,0,0),(1,0,0,0,0),(1,1,0,0,0),(1,1,1,0,0),(1,1,1,1,0))
    if args.renew:
        gates = ((0,0,0,0,0),(1,1,1,1,0),(1,1,1,1,1))
    for live, warm, layer, export, renew in gates:
        run(command[:-1]+["-iquote",str(headers)]+["-I"+str(p) for p in paths]+[
            "-UORVEX_FORMAL_VOUT_SHADOW","-DORVEX_FORMAL_VOUT_SHADOW=1",
            "-DORVEX_OWNED_COMPOSITION_PREPARATION=1","-DORVEX_COMPOSED_PUBLISHER=1",
            "-DORVEX_ASS_SPU_PROVENANCE=1",f"-DORVEX_LIVE_ASS_PUBLICATION={live}",
            f"-DORVEX_PREPARED_ASS_OWNER_INTENT={warm}",f"-DORVEX_DORMANT_ASS_WARM_PROBE={warm}",
            f"-DORVEX_PRIVATE_ASS_WARM_LAYER={layer}",f"-DORVEX_ASS_WARM_OWNER_EXPORT={export}",f"-DORVEX_ASS_WARM_RENEW={renew}",
            f"-DORVEX_ASS_SEEK_RESERVATION={int(args.renew and bool(export))}",
            f"-DORVEX_ASS_WARM_HIDDEN_ADOPTION={int(args.adopt and renew)}",
            f"-DORVEX_ASS_SEEK_RECOVERY={int(args.adopt and bool(export))}",*seek_flags(export),str(out/renderer)])
    if not args.renew or args.adopt:
        app = repo/"build/modern-rn-ass-dev-b10"
        cl = next(l for l in (app/"rn-build.log").read_text().splitlines()
                  if l.lstrip().startswith("/Applications/") and
                  str(repo/"prototypes/modern-rn-dev/ModernNativePlayer.mm") in l)
        cmd = shlex.split(cl)
        for live, owner_enabled, export in ((0,0,0),(1,1,0),(1,1,1)):
            adopt = int(args.adopt and bool(export))
            run(cmd[:cmd.index("-MMD")]+["-iquote",str(headers),"-I"+str(headers),"-I"+str(repo/"prototypes/modern-rn-dev"),
                 "-fmodules-cache-path="+str(out/"modules"),f"-DORVEX_LIVE_ASS_PUBLICATION={live}",
                 f"-DORVEX_PREPARED_ASS_OWNER_INTENT={owner_enabled}",f"-DORVEX_ASS_WARM_OWNER_EXPORT={export}",
                 f"-DORVEX_ASS_WARM_HIDDEN_ADOPTION={adopt}",f"-DORVEX_ASS_WARM_TYPED_BIND={int(args.typed_scope and adopt)}",*seek_flags(export),"-fsyntax-only",str(native)],cwd=app)
print("PASS exact replay, actual detached host and arm64; no device")
