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
    # No legacy stock/SPU/promotion paths are modified; the new branch itself
    # has no output/clear/revoke/readiness paths, escaping picture owners or success return.
    inline = 'static void RenderSubpicture'
    assert orig.split(inline)[1] == v.split(inline)[1]
    splice = v.split("// ORVEX_DORMANT_WARM_RENDER_BEGIN")[1].split("// ORVEX_DORMANT_WARM_RENDER_END")[0]
    for forbidden in ("enqueue", "flush", "Publisher", "displayLayer", "revoke", "setEligible"):
        assert forbidden not in splice
    assert "if (!composedIntent && !sys->_orvexDormantASSAttempted && orvexDirectCVPX" in splice
    assert "orvex_AssExpectedForDisplay(vd)" in splice
    assert "OrvexCaptureLiveAssProof(vd, pic, fixtureSpu" in splice
    assert "OrvexLiveAssFrameShape" in splice
    assert "enqueueSampleBuffer:sampleBuffer" in v.split("// ORVEX_DORMANT_WARM_RENDER_END")[1]
    helper = v.split("// ORVEX_DORMANT_WARM_HELPERS_BEGIN")[1].split("// ORVEX_DORMANT_WARM_HELPERS_END")[0]
    host = out/"host.m"
    host.write_text(r'''
#import <CoreMedia/CoreMedia.h>
#import "OrvexPreparedASSOwnerContext.h"
''' + helper + r'''
@interface C:NSObject<OrvexPreparedASSOwnerContext>
@property(nonatomic,copy) NSString *session;
@property(nonatomic) NSUInteger generation;
@property(getter=isCurrent) BOOL current;
@end
@implementation C @end
@interface D:NSObject<OrvexPreparedASSOwnerDrawable>
@property(strong) id<OrvexPreparedASSOwnerContext> ctx;
@property NSUInteger queries;
@end
@implementation D
-(id<OrvexPreparedASSOwnerContext>)orvexPreparedASSOwnerContext {++self.queries;return self.ctx;}
@end
static CMSampleBufferRef fresh(void) {
 CMSampleBufferRef s=NULL;
 assert(CMSampleBufferCreate(kCFAllocatorDefault,NULL,true,NULL,NULL,NULL,0,0,NULL,0,NULL,&s)==0);
 return s;
}
int main(void) { @autoreleasepool {
 D *d=[D new]; C *c=[C new]; d.ctx=c;
 assert(!OrvexDiscoverDormantASSOwner([NSObject new],NO));
 assert(!OrvexDiscoverDormantASSOwner(d,YES) && d.queries==0);
 assert(!OrvexDiscoverDormantASSOwner(d,NO) && d.queries==1);
 c.session=@"x"; c.current=YES;
 assert(!OrvexDiscoverDormantASSOwner(d,NO));c.generation=1;
 assert(OrvexDiscoverDormantASSOwner(d,NO)==c);
 __block NSUInteger copies=0,checks=0;
 CMSampleBufferRef (^valid)(void)=^{++copies;return fresh();};
 assert(!OrvexTryDormantASSCandidate(c,nil,valid) && copies==0);
 assert(!OrvexTryDormantASSCandidate(c,^BOOL{return NO;},valid) && copies==0);
 assert(!OrvexTryDormantASSCandidate(c,^BOOL{return YES;},^{return (CMSampleBufferRef)NULL;}));
 assert(!OrvexTryDormantASSCandidate(c,^BOOL{return ++checks==1;},valid));
 assert(copies==1 && checks==2);
 assert(!OrvexTryDormantASSCandidate(c,^BOOL{return YES;},^CMSampleBufferRef{c.current=NO;return fresh();}));
 assert(!OrvexTryDormantASSCandidate(c,^BOOL{return YES;},valid) && copies==1);
 c.current=YES;
 assert(!OrvexTryDormantASSCandidate(c,^BOOL{return YES;},^CMSampleBufferRef{
   [NSException raise:@"test" format:@"bounded"];return NULL;
 }));
 assert(OrvexTryDormantASSCandidate(c,^BOOL{return YES;},valid) && copies==2);
 puts("PASS actual dormant warm discovery and one-shot scratch helper");
}}
''')
    run(["xcrun","clang","-fobjc-arc","-DORVEX_PREPARED_ASS_OWNER_INTENT=1","-DORVEX_LIVE_ASS_PUBLICATION=1",
         "-I"+str(adapter),str(host),"-framework","Foundation","-framework","CoreMedia","-o",str(out/"host")])
    run([str(out/"host")])
    old = json.loads((repo/"build/stock-evidence/compile-receipt.json").read_text())
    command = next(c for c in old["commands"] if "-fsyntax-only" in c and
                   "VLCSampleBufferDisplay.m" in c[-1] and "-DORVEX_STOCK_FRAME_EVIDENCE=0" in c)
    paths = (out/pub,out/owned,out/"src",adapter,adapter/"renderer",repo/"prototypes/modern-compositor")
    for live, warm in ((0,0),(1,0),(1,1)):
        run(command[:-1]+["-I"+str(p) for p in paths]+[
            "-UORVEX_FORMAL_VOUT_SHADOW","-DORVEX_FORMAL_VOUT_SHADOW=1",
            "-DORVEX_OWNED_COMPOSITION_PREPARATION=1","-DORVEX_COMPOSED_PUBLISHER=1",
            "-DORVEX_ASS_SPU_PROVENANCE=1",f"-DORVEX_LIVE_ASS_PUBLICATION={live}",
            f"-DORVEX_PREPARED_ASS_OWNER_INTENT={warm}",f"-DORVEX_DORMANT_ASS_WARM_PROBE={warm}",str(out/renderer)])
print("PASS exact replay, actual helper host, real renderer arm64 0/0 1/0 1/1; no queue or device")
