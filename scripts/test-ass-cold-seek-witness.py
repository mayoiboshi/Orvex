#!/usr/bin/env python3
"""Private renderer witness, not a PiP or warm-layer integration test."""
from pathlib import Path
from hashlib import sha256
import argparse, json, shlex, shutil, subprocess, tempfile

repo = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--fresh-stage', required=True, type=Path)
a = p.parse_args()
stage = a.fresh_stage.resolve()
src = stage / 'vlc-source'
cc = stage / 'compile-checked'
name = 'modules/video_output/apple/VLCSampleBufferDisplay.m'
provenance = repo/'prototypes/modern-compositor/provenance'
patch = provenance/'0047-ass-cold-seek-witness.patch'
receipt = json.loads((provenance/'cold-seek-witness-manifest.json').read_text())
h = lambda x: sha256(x.read_bytes()).hexdigest()
assert h(patch) == receipt['patchSHA256']
assert h(src/name) == receipt['files'][name]['baseSHA256']
structural_patch = provenance/'0048-ass-cold-structural-owner.patch'
structural_receipt = json.loads((provenance/'cold-structural-owner-manifest.json').read_text())
assert h(structural_patch) == structural_receipt['patchSHA256']
candidate_patch = provenance/'0049-ass-cold-proof-candidate.patch'
candidate_receipt = json.loads((provenance/'cold-proof-candidate-manifest.json').read_text())
assert h(candidate_patch) == candidate_receipt['patchSHA256']
scratch_patch = provenance/'0050-ass-cold-hidden-scratch.patch'
scratch_receipt = json.loads((provenance/'cold-hidden-scratch-manifest.json').read_text())
assert h(scratch_patch) == scratch_receipt['patchSHA256']
typed_patch = provenance/'0051-ass-cold-continuous-typed.patch'
typed_receipt = json.loads((provenance/'cold-continuous-typed-manifest.json').read_text())
assert h(typed_patch) == typed_receipt['patchSHA256']
diag_patch = provenance/'0052-ass-pip-render-stage-diagnostic.patch'
diag_receipt = json.loads((provenance/'pip-render-stage-diagnostic-manifest.json').read_text())
assert h(diag_patch) == diag_receipt['patchSHA256']

def run(*cmd, **kw):
    return subprocess.run(cmd, check=True, timeout=60, **kw)

def marker(text, begin, end):
    return text.split(begin,1)[1].split(end,1)[0]

with tempfile.TemporaryDirectory(prefix='orvex-cold-seek-test.') as temp:
    d = Path(temp)
    dest = d/name
    dest.parent.mkdir(parents=True)
    shutil.copyfile(src/name, dest)
    run('patch','--batch','-p1','-i', str(patch), cwd=d)
    assert h(dest) == receipt['files'][name]['patchedSHA256']
    assert h(dest) == structural_receipt['files'][name]['baseSHA256']
    run('patch','--batch','-p1','-i', str(structural_patch), cwd=d)
    assert h(dest) == structural_receipt['files'][name]['patchedSHA256']
    assert h(dest) == candidate_receipt['files'][name]['baseSHA256']
    run('patch','--batch','-p1','-i', str(candidate_patch), cwd=d)
    assert h(dest) == candidate_receipt['files'][name]['patchedSHA256']
    assert h(dest) == scratch_receipt['files'][name]['baseSHA256']
    run('patch','--batch','-p1','-i', str(scratch_patch), cwd=d)
    assert h(dest) == scratch_receipt['files'][name]['patchedSHA256']
    assert h(dest) == typed_receipt['files'][name]['baseSHA256']
    run('patch','--batch','-p1','-i', str(typed_patch), cwd=d)
    assert h(dest) == typed_receipt['files'][name]['patchedSHA256']
    assert h(dest) == diag_receipt['files'][name]['baseSHA256']
    run('patch','--batch','-p1','-i', str(diag_patch), cwd=d)
    assert h(dest) == diag_receipt['files'][name]['patchedSHA256']
    related = d/'modules/codec'
    related.mkdir()
    (related/'vt_utils.h').symlink_to(src/'modules/codec/vt_utils.h')
    after = dest.read_text()
    lane = marker(after,'// Private post-seek candidate only','// ORVEX_DORMANT_WARM_RENDER_BEGIN')
    assert all(k in lane for k in ('!composedIntent && orvexDirectCVPX', 'OrvexCaptureLiveAssProof(vd,pic',
        'OrvexLiveAssFrameShape', 'OrvexRendererSeekMatch', 'orvex_AssAppliedSeekForDisplay(vd,pic',
        'orvex_AssLeaseAppliedSeekMatches'))
    assert not any(k in lane for k in ('stageSample:', 'enqueueSampleBuffer:', 'startPictureInPicture'))
    assert lane.index('orvex_AssAppliedSeekForDisplay(vd,pic') < lane.index('copyCandidateForDisplay:')
    assert 'status==OrvexComposeOK && placement()' in lane
    assert 'CFRelease(coldCandidate)' in lane
    assert after.count('|| _coldSeekWitnessOnly')==2
    base = (src/name).read_text()
    assert base.count('enqueueSampleBuffer:')+1 == after.count('enqueueSampleBuffer:')
    scratch = marker(after,'- (dispatch_block_t)adoptColdScratchForOwner:', '- (void)finishColdSeekWitnessForOwner:')
    assert scratch.count('enqueueSampleBuffer:')==1
    assert scratch.index('attachColdScratchWithProof:') < scratch.index('enqueueSampleBuffer:')
    assert 'if (!proof() || ![adoption ownsHiddenLayer:layer]' in scratch
    assert 'if (!kept) [adoption retire]' in scratch
    assert not any(k in scratch for k in ('formalPrepare:', 'warmPreparingController', 'startPictureInPicture'))
    assert 'if (withdrawal && !scoped()) withdrawal();' in after
    typed = marker(after,'- (BOOL)promoteColdAdoption:', '- (dispatch_block_t)adoptColdScratchForOwner:')
    assert 'initForHiddenWarmSession:' in typed and 'mainProof:bound' in typed
    assert 'installHiddenWarmControllerPreparation:' in typed and 'formalPrepare:output drainSession:exact.session' in typed
    assert '[exact canStartHiddenWarmControllerForLayer:output]' in typed
    assert 'enqueueSampleBuffer' not in typed and 'startPictureInPicture' not in typed
    assert 'if (wantsContinuous)' in scratch and 'if (!kept) return nil;' in scratch
    rollover = marker(after,'OrvexComposedPublisher *continuous=[sys->_orvexPrivateWarmPublisher continuousPublisher];','// Private post-seek candidate only')
    assert 'liveSupplier()!=coldLive' in rollover and 'withdrawColdPublisher:continuous' in rollover
    assert 'OrvexRendererSeekMatch(liveSupplier,inLane' in rollover
    assert 'NSThread.isMainThread ? matched() : inLane() && placement()' in rollover
    log = (cc/'make-modules.log').read_text().splitlines()
    record = next(x for x in log if x.startswith('libtool: compile:  ') and 'VLCSampleBufferDisplay.m' in x)
    args = shlex.split(record.removeprefix('libtool: compile:  '))
    args = args[:args.index('-MT') if '-MT' in args else args.index('-c')]
    assert not any(x in args for x in ('-c','-o','-MF','-MMD','-MD'))
    assert args[args.index('-arch')+1] == 'arm64'
    for gate, diag_gate in ((0, 0), (1, 0), (1, 1)):
        with (d/f'arm{gate}-diag{diag_gate}.log').open('w+') as output:
            try:
                run(*args, '-iquote', str((src/name).parent), f'-DORVEX_ASS_COLD_SEEK_WITNESS={gate}',
                    f'-DORVEX_ASS_PIP_RENDER_DIAGNOSTICS={diag_gate}', '-fsyntax-only', str(dest), cwd=cc/'build/modules', stdout=output, stderr=output)
            except subprocess.CalledProcessError:
                output.seek(0); print(output.read()); raise
    host = d/'host.m'
    host.write_text(r'''
#import <Foundation/Foundation.h>
#include <assert.h>
struct orvex_seek_receipt { long value; };
@protocol OrvexPendingASSSeekReceipt <NSObject>
- (const struct orvex_seek_receipt *)orvexBorrowSeekReceipt;
@end
@interface Ticket : NSObject <OrvexPendingASSSeekReceipt>
@property(nonatomic) struct orvex_seek_receipt receipt;
@end
@implementation Ticket
- (const struct orvex_seek_receipt *)orvexBorrowSeekReceipt {return &_receipt;}
@end
typedef id<OrvexPendingASSSeekReceipt> (^OrvexPendingASSSeekSupplier)(void);
@protocol OrvexPreparedASSOwnerContext <NSObject>
@property(copy, nonatomic) NSString *session;
@property(nonatomic) NSUInteger generation;
@property(nonatomic, getter=isCurrent) BOOL current;
@end
@protocol OrvexColdSeekStructuralDrawable <NSObject>
- (id<OrvexPreparedASSOwnerContext>)orvexColdSeekStructuralOwnerContext;
@end
@interface Owner : NSObject <OrvexPreparedASSOwnerContext>
@property(copy, nonatomic) NSString *session;
@property(nonatomic) NSUInteger generation;
@property(nonatomic, getter=isCurrent) BOOL current;
@end
@implementation Owner
@end
@interface Drawable : NSObject <OrvexColdSeekStructuralDrawable>
@property(nonatomic) NSUInteger reads;
@property(nonatomic, strong) Owner *owner;
@property(nonatomic, strong) Owner *replacement;
@end
@implementation Drawable
- (id<OrvexPreparedASSOwnerContext>)orvexColdSeekStructuralOwnerContext {
    self.reads++;
    return self.reads==2 && self.replacement ? self.replacement : self.owner;
}
@end
'''+ marker(after,'// ORVEX_RENDERER_SEEK_MATCH_HELPER_BEGIN','// ORVEX_RENDERER_SEEK_MATCH_HELPER_END')
       + marker(after,'// ORVEX_COLD_SEEK_DEADLINE_BEGIN','// ORVEX_COLD_SEEK_DEADLINE_END')
       + marker(after,'// ORVEX_COLD_SEEK_SCOPE_BEGIN','// ORVEX_COLD_SEEK_SCOPE_END')
       + marker(after,'// ORVEX_COLD_STRUCTURAL_DISCOVERY_BEGIN','// ORVEX_COLD_STRUCTURAL_DISCOVERY_END') + r'''
int main(void) { @autoreleasepool {
 Ticket *one=[Ticket new], *two=[Ticket new];
 __block Ticket *latest=one;
 __block BOOL ownerOK=YES, leaseOK=YES, frameOK=YES;
 __block NSUInteger borrowedDirect=0;
 OrvexPendingASSSeekSupplier supplier=^id<OrvexPendingASSSeekReceipt>{ return latest; };
 BOOL (^route)(void)=^BOOL{return ownerOK;};
 BOOL (^direct)(const struct orvex_seek_receipt *)=^BOOL(const struct orvex_seek_receipt *r){
   borrowedDirect++; return frameOK && r==[one orvexBorrowSeekReceipt];
 };
 BOOL (^lease)(const struct orvex_seek_receipt *)=^BOOL(const struct orvex_seek_receipt *r){
   return leaseOK && r==[one orvexBorrowSeekReceipt];
 };
 BOOL (^witness)(void)=OrvexRendererSeekMatch(supplier,route,direct,lease);
 assert(witness && borrowedDirect==1);
 assert(OrvexColdSeekMayDeliver(1.1,1,route,witness) && borrowedDirect==1);
 assert(!OrvexColdSeekMayDeliver(1.75,1,route,witness));
 assert(!OrvexColdSeekMayDeliver(.9,1,route,witness));
 latest=two; assert(!OrvexColdSeekMayDeliver(1.1,1,route,witness));
 latest=one; ownerOK=NO; assert(!OrvexColdSeekMayDeliver(1.1,1,route,witness));
 ownerOK=YES; leaseOK=NO; assert(!OrvexColdSeekMayDeliver(1.1,1,route,witness));
 leaseOK=YES; frameOK=NO; assert(!OrvexRendererSeekMatch(supplier,route,direct,lease));
 frameOK=YES; latest=nil; assert(!OrvexRendererSeekMatch(supplier,route,direct,lease));
 latest=one;
 assert(!OrvexRendererSeekMatch(supplier,route,^(const struct orvex_seek_receipt *r) {
     (void)r; latest=two; return YES;
 },lease));
 latest=one; assert(!OrvexColdSeekMayDeliver(1.1,1,route,^BOOL{
     ownerOK=NO;return YES;
 }));
 ownerOK=YES;
 dispatch_semaphore_t done=dispatch_semaphore_create(0);
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
   assert(!OrvexColdSeekMayDeliver(1.1,1,route,witness));
   dispatch_semaphore_signal(done);
 });
 assert(dispatch_semaphore_wait(done,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC))==0);
 Drawable *drawable=[Drawable new];
 Owner *first=[Owner new], *replacing=[Owner new];
 first.session=@"a"; first.generation=1; drawable.owner=first;
 assert(OrvexDiscoverColdStructuralOwner(drawable,NO)==first && drawable.reads==2);
 assert(!OrvexDiscoverColdStructuralOwner(drawable,YES) && drawable.reads==2);
 assert(!OrvexDiscoverColdStructuralOwner([NSObject new],NO));
 first.current=YES; assert(!OrvexDiscoverColdStructuralOwner(drawable,NO)); first.current=NO;
 first.generation=0; assert(!OrvexDiscoverColdStructuralOwner(drawable,NO)); first.generation=1;
 first.session=@""; assert(!OrvexDiscoverColdStructuralOwner(drawable,NO)); first.session=@"a";
 drawable.reads=0; drawable.replacement=replacing;
 assert(!OrvexDiscoverColdStructuralOwner(drawable,NO));
 drawable.owner=nil; assert(!OrvexDiscoverColdStructuralOwner(drawable,NO));
 __block BOOL (^escaped)(void)=nil;
 __block double now=1.1;
 __block unsigned deliveries=0;
 NSTimeInterval (^clock)(void)=^NSTimeInterval{return now;};
 OrvexColdSeekWithProof(1,clock,route,witness,^(BOOL (^proof)(void)){
    deliveries++;
    assert(proof()); escaped=[proof copy];
    latest=two; assert(!proof()); latest=one; assert(!proof());
    ownerOK=NO; assert(!proof()); ownerOK=YES;
    leaseOK=NO; assert(!proof()); leaseOK=YES;
    now=1.8; assert(!proof());
 });
 assert(deliveries==1 && escaped && !escaped());
 OrvexColdSeekWithProof(1,clock,route,witness,^(BOOL (^proof)(void)){
    (void)proof; deliveries++;
 });
 assert(deliveries==1);
 now=1.1;
 @try {
   OrvexColdSeekWithProof(1,clock,route,witness,^(BOOL (^proof)(void)){
      escaped=[proof copy]; @throw [NSException exceptionWithName:@"Synthetic" reason:nil userInfo:nil];
   });
   assert(0);
 } @catch(NSException *e) {(void)e; assert(escaped && !escaped());}
 now=1.1;
 OrvexColdSeekWithProof(1,clock,route,^BOOL{
    now=1.8; return YES;
 },^(BOOL (^proof)(void)){
    (void)proof; assert(0);
 });
 now=1.1; escaped=nil;
 OrvexColdSeekWithProof(1,clock,route,^BOOL{
    if (escaped) assert(!escaped());
    return YES;
 },^(BOOL (^proof)(void)){
    escaped=[proof copy];
    assert(proof());
 });
 assert(escaped && !escaped());
 puts("cold seek source helpers: 12 evidence, 8 structural and scoped revocation/timeout/reentry checks");
} return 0; }
''')
    run('xcrun', 'clang', '-fobjc-arc','-fsanitize=address,undefined','-framework','Foundation',
        str(host), '-o', str(d/'host'))
    run(str(d/'host'))
    attach_test = d/'attach.m'
    attach_test.write_text(r'''
#import <Foundation/Foundation.h>
#include <assert.h>
#define CALayer OrvexMockCALayer
#define CATransaction OrvexMockCATransaction
#define AVSampleBufferDisplayLayer OrvexMockSampleLayer
@interface CALayer : NSObject
@property BOOL hidden;
@property NSRect frame,bounds;
@property(weak) CALayer *superlayer;
@property NSUInteger adds;
- (void)addSublayer:(CALayer *)layer;
@end
@implementation CALayer
- (void)addSublayer:(CALayer *)layer {self.adds++;layer.superlayer=self;}
@end
@interface AVSampleBufferDisplayLayer : CALayer
@end
@implementation AVSampleBufferDisplayLayer
@end
@interface CATransaction : NSObject
+ (void)begin;
+ (void)commit;
+ (void)setDisableActions:(BOOL)b;
@end
@implementation CATransaction
+ (void)begin {}
+ (void)commit {}
+ (void)setDisableActions:(BOOL)b {(void)b;}
@end
@protocol OrvexPreparedASSOwnerContext <NSObject>
@property(getter=isCurrent) BOOL current;
@property(strong) CALayer *orvexWarmSeekStructuralHost;
@end
@interface Owner : NSObject<OrvexPreparedASSOwnerContext>
@property(getter=isCurrent) BOOL current;
@property(strong) CALayer *orvexWarmSeekStructuralHost;
@end
@implementation Owner
@end
@interface TestAdoption : NSObject {
@public
  BOOL _retired;
  CALayer *_host;
  AVSampleBufferDisplayLayer *_layer;
  id<OrvexPreparedASSOwnerContext> _owner;
}
- (BOOL)attachColdScratchWithProof:(BOOL (^)(void))proof;
- (BOOL)ownsHiddenLayer:(AVSampleBufferDisplayLayer *)layer;
@end
@implementation TestAdoption
- (BOOL)ownsHiddenLayer:(AVSampleBufferDisplayLayer *)layer {
    return !_retired && layer==_layer && layer.superlayer==_host && layer.hidden &&
       [_owner orvexWarmSeekStructuralHost]==_host;
}
''' + marker(after,'// ORVEX_COLD_SCRATCH_ATTACH_BEGIN','// ORVEX_COLD_SCRATCH_ATTACH_END') + r'''
@end
int main(void) {@autoreleasepool {
 TestAdoption *binding=[TestAdoption new];
 Owner *first=[Owner new];
 binding->_owner=first; first.orvexWarmSeekStructuralHost=[CALayer new];
 binding->_host=first.orvexWarmSeekStructuralHost;
 binding->_layer=[AVSampleBufferDisplayLayer new];
 assert(![binding attachColdScratchWithProof:^BOOL{return NO;}] && !binding->_host.adds);
 first.current=YES;
 assert(![binding attachColdScratchWithProof:^BOOL{return YES;}] && !binding->_host.adds);
 first.current=NO;
 __block NSUInteger validations=0;
 assert(![binding attachColdScratchWithProof:^BOOL{return ++validations<2;}] && !binding->_host.adds);
 assert([binding attachColdScratchWithProof:^BOOL{return YES;}]);
 assert(binding->_layer.hidden && binding->_layer.superlayer==binding->_host && binding->_host.adds==1);
 assert(![binding attachColdScratchWithProof:^BOOL{return YES;}] && binding->_host.adds==1);
 binding->_layer=[AVSampleBufferDisplayLayer new];
 first.orvexWarmSeekStructuralHost=[CALayer new];
 assert(![binding attachColdScratchWithProof:^BOOL{return YES;}] && binding->_host.adds==1);
 puts("cold scratch: 7 source-extracted hidden attach mock checks");
} return 0;}
''')
    run('xcrun','clang','-fobjc-arc','-fsanitize=address,undefined','-framework','Foundation',str(attach_test),'-o',str(d/'attach'))
    run(str(d/'attach'))
    turnover = d/'rollover.m'
    turnover.write_text(r'''
#import <Foundation/Foundation.h>
#include <assert.h>
@protocol OrvexPendingASSSeekReceipt <NSObject>
@end
@interface Receipt : NSObject<OrvexPendingASSSeekReceipt>
@end
@implementation Receipt
@end
@interface OrvexComposedPublisher : NSObject
@end
@implementation OrvexComposedPublisher
@end
@interface OrvexHiddenWarmAdoption : NSObject
@end
@implementation OrvexHiddenWarmAdoption
@end
@interface TestRollover : NSObject {
@public
 BOOL _retired;
 OrvexComposedPublisher *_continuous;
 OrvexHiddenWarmAdoption *_adoption, *_withdrawn;
 id<OrvexPendingASSSeekReceipt> _coldContinuousReceipt;
}
- (id<OrvexPendingASSSeekReceipt>)coldReceiptForPublisher:(OrvexComposedPublisher *)publisher;
- (void)withdrawColdPublisher:(OrvexComposedPublisher *)publisher;
- (void)withdrawColdScratch:(OrvexHiddenWarmAdoption *)adoption;
@end
@implementation TestRollover
- (void)withdrawColdScratch:(OrvexHiddenWarmAdoption *)adoption {_withdrawn=adoption;}
''' + marker(after,'// ORVEX_COLD_ROLLOVER_BEGIN','// ORVEX_COLD_ROLLOVER_END') + r'''
@end
int main(void) { @autoreleasepool {
 TestRollover *v=[TestRollover new];
 OrvexComposedPublisher *old=[OrvexComposedPublisher new], *fresh=[OrvexComposedPublisher new];
 Receipt *oldReceipt=[Receipt new], *freshReceipt=[Receipt new];
 OrvexHiddenWarmAdoption *oldLayer=[OrvexHiddenWarmAdoption new], *freshLayer=[OrvexHiddenWarmAdoption new];
 v->_continuous=old; v->_coldContinuousReceipt=oldReceipt; v->_adoption=oldLayer;
 assert([v coldReceiptForPublisher:old]==oldReceipt && ![v coldReceiptForPublisher:fresh]);
 v->_continuous=fresh; v->_coldContinuousReceipt=freshReceipt; v->_adoption=freshLayer;
 [v withdrawColdPublisher:old]; assert(!v->_withdrawn);
 assert(![v coldReceiptForPublisher:old] && [v coldReceiptForPublisher:fresh]==freshReceipt);
 [v withdrawColdPublisher:fresh]; assert(v->_withdrawn==freshLayer);
 v->_retired=YES; assert(![v coldReceiptForPublisher:fresh]);
 v->_withdrawn=nil; v->_coldContinuousReceipt=nil;
 [v withdrawColdPublisher:fresh]; assert(!v->_withdrawn);
 puts("cold continuous: 6 exact stale publisher/receipt rollover checks");
} return 0;}
''')
    run('xcrun','clang','-fobjc-arc','-fsanitize=address,undefined','-framework','Foundation',str(turnover),'-o',str(d/'rollover'))
    run(str(d/'rollover'))
    diagnostic = d/'diagnostic.m'
    diagnostic.write_text(r'''
#import <Foundation/Foundation.h>
#include <assert.h>
''' + marker(after,'// ORVEX_RENDER_DIAG_BEGIN','// ORVEX_RENDER_DIAG_END') + r'''
@interface DiagnosticReceiver : NSObject
@property(nonatomic) NSUInteger count, last;
@property(nonatomic, weak) id owner;
@end
@implementation DiagnosticReceiver
- (void)orvexRecordRendererPiPStage:(NSUInteger)stage owner:(id)owner
{ self.last=stage; self.owner=owner; self.count++; }
@end
int main(void) { @autoreleasepool {
 DiagnosticReceiver *report=[DiagnosticReceiver new];
 NSObject *owner=[NSObject new];
 OrvexRendererPiPDiagnostic *status=[[OrvexRendererPiPDiagnostic alloc] initWithDrawable:report owner:owner];
 assert(OrvexRenderLoaded==1 && OrvexRenderNoReceipt==9 && OrvexRenderControllerPossible==14);
 [status stage:OrvexRenderLoaded]; assert(report.count==1 && report.owner==owner);
 [status stage:OrvexRenderLoaded]; [status stage:100]; assert(report.count==1);
 [status stage:OrvexRenderNoSelectedASS]; assert(report.last==5);
 [status stage:OrvexRenderHiddenSubmitted]; [status stage:OrvexRenderCue]; assert(report.last==12);
 [status stage:OrvexRenderTypedAccepted]; [status stage:OrvexRenderHiddenSubmitted]; assert(report.last==13);
 [status stage:OrvexRenderControllerPossible]; assert(report.last==14);
 owner=nil; [status stage:OrvexRenderNoOwner]; assert(report.last==14);
 OrvexRendererPiPDiagnostic *missing=[[OrvexRendererPiPDiagnostic alloc] initWithDrawable:report owner:nil];
 [missing stage:OrvexRenderNoOwner]; assert(report.last==2 && !report.owner);
 [missing retire]; [missing stage:OrvexRenderNoTyped]; assert(report.last==2);
 assert(![[OrvexRendererPiPDiagnostic alloc] initWithDrawable:[NSObject new] owner:nil]);
 puts("renderer diagnostics: finite enum, dedup, owner expiry, retire checked");
} return 0;}
''')
    run('xcrun','clang','-fobjc-arc','-fsanitize=address,undefined','-framework','Foundation',str(diagnostic),'-o',str(d/'diag'))
    run(str(d/'diag'))


print('Cold witness exact 0047–0052 replay and actual iPhoneOS arm64 gate matrix passed.')
