#import "OrvexCanonicalASSSeek.h"
#import "OrvexCanonicalASSDrawable.h"
#import <VLCKit/VLCKit.h>
#include <assert.h>
#include <climits>
@implementation UIWindow
@end
@implementation UIWindowScene
@end
// Shape used by the actual pinned VLC iOS window/output pair. Distinct class
// identities exercise the same exact runtime lookup as the installed binary.
@interface VLCVideoUIView : UIView
@end
@implementation VLCVideoUIView
@end
@interface VLCSampleBufferDisplayView : UIView
@end
@implementation VLCSampleBufferDisplayView
@end
@implementation CALayer
@end
@implementation UIView
@end
@implementation VLCTime
+ (instancetype)timeWithNumber:(NSNumber *)n { VLCTime *t=[VLCTime new]; t.value=n; return t; }
@end
@implementation VLCMedia
@end
@implementation VLCMediaPlayer
- (BOOL)isSeekable { return self.seekable; }
- (id)orvexPendingTrackedSeekToMilliseconds:(int64_t)target expectedMedia:(VLCMedia *)media {
  assert(media==self.media);
  self.calls++; self.last=target;
  if(self.during)self.during();
  return self.answer;
}
@end
@interface MockReceipt : NSObject <OrvexPendingASSSeekReceipt>
@end
@implementation MockReceipt
- (const struct orvex_seek_receipt *)orvexBorrowSeekReceipt { return (const struct orvex_seek_receipt *)0x1; }
@end
#if ORVEX_CANONICAL_ASS_BINDER
@implementation AVAudioSession
+ (instancetype)sharedInstance
{
  static AVAudioSession *instance = [AVAudioSession new];
  return instance;
}
@end
@implementation AVSampleBufferDisplayLayer
@end
@implementation OrvexSeekMockBufferRenderer
@end
@implementation OrvexSeekMockContentSource
@end
@implementation AVPictureInPictureController
@end
static BOOL (^OrvexTestBrokerEvidence)(void);
static NSUInteger OrvexTestBrokerRetires, OrvexTestBrokerPlaybackUpdates;
#if ORVEX_CANONICAL_ASS_MANUAL
NSUInteger OrvexSeekMockAnnouncementCalls;
static BOOL OrvexTestBrokerActive, OrvexTestBrokerRequested, OrvexTestBrokerPossible;
static OrvexPiPPresentation *OrvexTestBroker;
#endif
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
#pragma clang diagnostic ignored "-Wprotocol"
@implementation OrvexPiPPresentation
- (instancetype)initWithController:(AVPictureInPictureController *)controller
                             layer:(AVSampleBufferDisplayLayer *)layer
                           session:(NSString *)session generation:(NSUInteger)generation
                          evidence:(id<OrvexStockFrameEvidence>)evidence
                    appEligibility:(BOOL (^)(void))eligible
{
  assert(controller.contentSource.sampleBufferDisplayLayer == layer && session.length && generation);
  OrvexTestBrokerEvidence = ^BOOL { return [evidence isValid] && eligible(); };
#if ORVEX_CANONICAL_ASS_MANUAL
  OrvexTestBroker = [super init];
  OrvexTestBrokerActive = NO; OrvexTestBrokerRequested = NO; OrvexTestBrokerPossible = NO;
  return OrvexTestBroker;
#else
  return [super init];
#endif
}
#if ORVEX_CANONICAL_ASS_MANUAL
@synthesize inlineRouteIsRestored, activateInlineRoute, changed;
- (NSDictionary *)snapshot
{
  return @{
    @"phase": OrvexTestBrokerActive ? @"active" : (OrvexTestBrokerRequested ? @"starting" : @"idle"),
    @"lastOutcome": OrvexTestBrokerActive ? @"started" : @"none",
    @"confirmedActive": @(OrvexTestBrokerActive),
  };
}
- (BOOL)canOfferManualStartForSession:(NSString *)session generation:(NSUInteger)generation
{
  BOOL exact = ([session isEqual:@"live"] && generation == 7) ||
      ([session isEqual:@"cold"] && generation == 8);
  return exact && !OrvexTestBrokerRequested &&
      OrvexTestBrokerPossible && OrvexTestBrokerEvidence();
}
- (BOOL)requestManualStartForSession:(NSString *)session generation:(NSUInteger)generation
{
  if (![self canOfferManualStartForSession:session generation:generation]) return NO;
  OrvexTestBrokerRequested = YES;
  if (self.changed) self.changed([self snapshot]);
  return YES;
}
#endif
- (void)retire { OrvexTestBrokerRetires++; }
- (void)playbackDidChange { OrvexTestBrokerPlaybackUpdates++; }
@end
#pragma clang diagnostic pop

static void exerciseBinder(OrvexCanonicalASSDrawable *view, OrvexCanonicalASSSeek *owner,
                           id<OrvexPreparedASSOwnerContext> context, VLCMediaPlayer *player)
{
  AVSampleBufferDisplayLayer *layer = [AVSampleBufferDisplayLayer new];
  layer.hidden = YES; layer.superlayer = view.layer;
  AVPictureInPictureController *controller = [AVPictureInPictureController new];
  controller.contentSource = [OrvexSeekMockContentSource new];
  controller.contentSource.sampleBufferDisplayLayer = layer;
  UIWindow *window = view.window;
  window.windowScene = [UIWindowScene new];
  window.keyWindow = YES; window.alpha = 1;
  window.layer = [CALayer new]; window.layer.opacity = 1;
  view.superview = window;
  view.alpha = 1; view.layer.opacity = 1;
  view.bounds = CGRectMake(0, 0, 128, 72);
#if ORVEX_CANONICAL_ASS_MANUAL
  VLCVideoUIView *inlineWrapper = [VLCVideoUIView new];
  inlineWrapper.window = window; inlineWrapper.superview = view;
  inlineWrapper.alpha = 1; inlineWrapper.bounds = view.bounds;
  inlineWrapper.layer = [CALayer new]; inlineWrapper.layer.opacity = 1;
  inlineWrapper.layer.superlayer = view.layer;
  UIView *originalRender = [VLCSampleBufferDisplayView new];
  AVSampleBufferDisplayLayer *renderLayer = [AVSampleBufferDisplayLayer new];
  renderLayer.sampleBufferRenderer = [OrvexSeekMockBufferRenderer new];
  originalRender.layer = renderLayer;
  originalRender.superview = inlineWrapper; originalRender.window = window;
  originalRender.alpha = 1; originalRender.bounds = view.bounds;
  renderLayer.superlayer = inlineWrapper.layer; renderLayer.opacity = 1;
  inlineWrapper.subviews = @[originalRender]; view.subviews = @[inlineWrapper];
  assert(![view canOfferManualPictureInPicture] && ![view requestManualPictureInPicture]);
#endif
  __block BOOL route = YES, freshFrame = NO;
  __block NSUInteger mutations = 0;
  [view qualifyWarmAudioForSeek:owner player:[VLCMediaPlayer new] appRoute:^BOOL{return YES;}
      playback:^(BOOL unused){(void)unused; assert(NO);}];
  assert(![context orvexWarmAdoptionHost]);
  [view qualifyWarmAudioForSeek:owner player:player appRoute:^BOOL{return route;}
      playback:^(BOOL playing){ player.playing = playing; mutations++; }];
  assert(![context orvexWarmAdoptionHost]); // no observed Playback category
  AVAudioSession.sharedInstance.category = AVAudioSessionCategoryPlayback;
  assert([context orvexWarmAdoptionHost] == view.layer && !view.mediaController);
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
  NSString *diagnosticCode = nil;
  NSString *diagnosticReason = [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert(diagnosticReason.length && [diagnosticCode isEqual:@"A08/R00"]);
  renderLayer.sampleBufferRenderer.status = AVQueuedSampleBufferRenderingStatusRendering;
  [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert([diagnosticCode isEqual:@"A09/R00"]);
  [view orvexRecordRendererPiPStage:3 owner:nil];
  [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert([diagnosticCode isEqual:@"A09/R03"]);
  NSArray<NSString *> *composeReasons = @[@"时间", @"像素格式", @"色彩标记", @"裁切",
      @"缩放", @"字幕", @"色彩校正", @"生成小窗"];
  for (NSUInteger stage = 15; stage <= 22; ++stage) {
    [view orvexRecordRendererPiPStage:stage owner:nil];
    [view orvexRecordRendererPiPStage:stage owner:(id<OrvexPreparedASSOwnerContext>)[NSObject new]];
    [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
    NSString *priorCode = stage == 15 ? @"A09/R03" :
        [NSString stringWithFormat:@"A09/R%02lu", (unsigned long)stage - 1];
    assert([diagnosticCode isEqual:priorCode]);
    [view orvexRecordRendererPiPStage:stage owner:context];
    diagnosticReason = [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
    NSString *currentCode = [NSString stringWithFormat:@"A09/R%02lu", (unsigned long)stage];
    assert([diagnosticCode isEqual:currentCode] &&
        [diagnosticReason containsString:composeReasons[stage - 15]]);
    assert(![view canOfferManualPictureInPicture]); // diagnostics cannot grant admission
  }
  [view orvexRecordRendererPiPStage:11 owner:context];
  [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert([diagnosticCode isEqual:@"A09/R11"]); // older/generic compositor diagnostic
  [view orvexRecordRendererPiPStage:5 owner:context];
  [view orvexRecordRendererPiPStage:1 owner:nil]; // Weak startup evidence cannot overwrite bound evidence.
  [view orvexRecordRendererPiPStage:14 owner:(id<OrvexPreparedASSOwnerContext>)[NSObject new]];
  [view orvexRecordRendererPiPStage:99 owner:context];
  diagnosticReason = [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert([diagnosticCode isEqual:@"A09/R05"] && [diagnosticReason containsString:@"内封 ASS"]);
#endif
  assert(![view orvexObserverForController:controller layer:layer]); // not a typed preparation callback
  [context orvexPrepareWarmControllerForLayer:layer using:^{
    assert(view.mediaController == view);
    assert([view isMediaSeekable]);
    assert([view orvexObserverForController:controller layer:layer]);
  }];
  assert(OrvexTestBrokerEvidence && !OrvexTestBrokerEvidence());
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
  [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert([diagnosticCode isEqual:@"A10/R05"]);
#endif
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
  renderLayer.sampleBufferRenderer.status = AVQueuedSampleBufferRenderingStatusUnknown;
#endif
  [view observedPlaybackStateDidChangeForSeek:owner];
  assert(OrvexTestBrokerPlaybackUpdates == 1);
  [context orvexSetWarmManualAdmissionForLayer:layer proof:^BOOL{return freshFrame;}];
  assert(!OrvexTestBrokerEvidence());
  freshFrame = YES;
  [context orvexSetWarmManualAdmissionForLayer:layer proof:^BOOL{return freshFrame;}];
  assert(OrvexTestBrokerEvidence());
  UIWindowScene *originalScene = window.windowScene;
  window.windowScene = [UIWindowScene new];
  assert(!OrvexTestBrokerEvidence() && !view.mediaController);
  window.windowScene = originalScene;
  assert(OrvexTestBrokerEvidence());
#if ORVEX_CANONICAL_ASS_MANUAL
  assert(![view canOfferManualPictureInPicture]); // AVKit not possible.
  OrvexTestBrokerPossible = YES;
  assert(![view canOfferManualPictureInPicture]); // No rendering original layer.
  renderLayer.sampleBufferRenderer.status = AVQueuedSampleBufferRenderingStatusRendering;
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
  [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert([diagnosticCode isEqual:@"A11/R05"]);
  controller.pictureInPicturePossible = YES;
  [view orvexRecordRendererPiPStage:14 owner:context];
  [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert([diagnosticCode isEqual:@"A12/R14"]);
#endif
  // A direct-child fixture would hide the real product entry. Wrong class,
  // hidden wrapper, ambiguous wrappers/render layers, and wrong layer parent
  // remain closed despite good proof and AVKit possible.
  view.subviews = @[originalRender];
  assert(![view canOfferManualPictureInPicture]);
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
  [view manualPictureInPictureDiagnosticStatus:&diagnosticCode];
  assert([diagnosticCode isEqual:@"A07/R14"]);
#endif
  view.subviews = @[inlineWrapper, [VLCVideoUIView new]];
  assert(![view canOfferManualPictureInPicture]);
  view.subviews = @[inlineWrapper];
  inlineWrapper.subviews = @[originalRender, [VLCSampleBufferDisplayView new]];
  assert(![view canOfferManualPictureInPicture]);
  inlineWrapper.subviews = @[originalRender];
  inlineWrapper.hidden = YES;
  assert(![view canOfferManualPictureInPicture]);
  inlineWrapper.hidden = NO;
  renderLayer.superlayer = view.layer;
  assert(![view canOfferManualPictureInPicture]);
  renderLayer.superlayer = inlineWrapper.layer;
  assert([view canOfferManualPictureInPicture] && [view requestManualPictureInPicture]);
  assert(![view requestManualPictureInPicture] && OrvexSeekMockAnnouncementCalls == 0);
  controller.pictureInPictureActive = YES;
  [view play]; assert(mutations == 0); // Only the actual broker-confirmed phase authorizes mutation.
  OrvexTestBrokerActive = YES;
  OrvexTestBroker.changed([OrvexTestBroker snapshot]);
  OrvexTestBroker.changed([OrvexTestBroker snapshot]);
  assert(OrvexSeekMockAnnouncementCalls == 1 && OrvexTestBroker.inlineRouteIsRestored());
  __block NSUInteger restoreCompletions = 0;
  OrvexTestBroker.activateInlineRoute(^(BOOL restored){ assert(restored); restoreCompletions++; });
  assert(restoreCompletions == 1 && mutations == 0);
  window.windowScene.activationState = UISceneActivationStateBackground;
  assert(!OrvexTestBroker.inlineRouteIsRestored());
  window.windowScene.activationState = UISceneActivationStateForegroundActive;
  view.subviews = @[[UIView new]];
  assert(!OrvexTestBroker.inlineRouteIsRestored());
  VLCVideoUIView *replacement = [VLCVideoUIView new];
  replacement.window = window; replacement.superview = view;
  replacement.alpha = 1; replacement.bounds = view.bounds;
  replacement.layer = [CALayer new]; replacement.layer.opacity = 1;
  replacement.layer.superlayer = view.layer;
  replacement.subviews = @[originalRender];
  originalRender.superview = replacement; renderLayer.superlayer = replacement.layer;
  view.subviews = @[replacement];
  assert(!OrvexTestBroker.inlineRouteIsRestored()); // Same leaf moved under a different wrapper.
  originalRender.superview = inlineWrapper; renderLayer.superlayer = inlineWrapper.layer;
  view.subviews = @[inlineWrapper];
  assert(OrvexTestBroker.inlineRouteIsRestored());
#else
  [view play]; assert(mutations == 0);
  controller.pictureInPictureActive = YES;
#endif
  [view play]; assert(mutations == 1 && player.isPlaying);
  [view pause]; assert(mutations == 2 && !player.isPlaying);
  route = NO;
  assert(!OrvexTestBrokerEvidence() && !view.mediaController);
  [view play]; assert(mutations == 2);
  route = YES;
  UIWindow *wrong = [UIWindow new];
  view.window = wrong;
  assert(!OrvexTestBrokerEvidence() && !view.mediaController);
  view.window = window;
  freshFrame = NO;
  assert(!OrvexTestBrokerEvidence());
  puts("PASS canonical dormant typed binder mock: exact preparation, standard audio/readiness gates, no frame or activation claim, exact active forwarding and replacement fences");
}
#endif
#if ORVEX_CANONICAL_ASS_COLD_STAGING
@protocol OrvexTestColdWitness
- (void)orvexObserveColdSeekWitnessForHost:(CALayer *)host whileValid:(BOOL (^)(void))proof;
- (void)orvexObserveColdSeekWitnessForHost:(CALayer *)host
                               whileValid:(BOOL (^)(void))proof
                                    adopt:(dispatch_block_t _Nullable (^)(void))adopt;
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
- (void)orvexPrepareColdControllerForLayer:(AVSampleBufferDisplayLayer *)layer
                                    proof:(BOOL (^)(void))proof using:(dispatch_block_t)prepare;
- (void)orvexSetColdManualAdmissionForLayer:(AVSampleBufferDisplayLayer *)layer
                                     proof:(BOOL (^)(void))proof;
#endif
@end
static void exerciseColdWitness(VLCMediaPlayer *player, VLCMedia *media)
{
  OrvexCanonicalASSDrawable *view = [OrvexCanonicalASSDrawable new];
  view.layer = [CALayer new]; view.layer.opacity = 1; view.alpha = 1;
  UIWindow *window = [UIWindow new]; window.windowScene = [UIWindowScene new];
  window.keyWindow = YES; window.alpha = 1;
  window.layer = [CALayer new]; window.layer.opacity = 1;
  view.window = window; view.superview = window;
  view.bounds = CGRectMake(0, 0, 128, 72);
  VLCVideoUIView *inlineWrapper = [VLCVideoUIView new];
  inlineWrapper.window = window; inlineWrapper.superview = view;
  inlineWrapper.alpha = 1; inlineWrapper.bounds = view.bounds;
  inlineWrapper.layer = [CALayer new]; inlineWrapper.layer.opacity = 1;
  inlineWrapper.layer.superlayer = view.layer;
  UIView *ordinary = [VLCSampleBufferDisplayView new];
  AVSampleBufferDisplayLayer *renderLayer = [AVSampleBufferDisplayLayer new];
  renderLayer.sampleBufferRenderer = [OrvexSeekMockBufferRenderer new];
  renderLayer.sampleBufferRenderer.status = AVQueuedSampleBufferRenderingStatusRendering;
  renderLayer.superlayer = inlineWrapper.layer; renderLayer.opacity = 1;
  ordinary.layer = renderLayer; ordinary.window = window; ordinary.superview = inlineWrapper;
  ordinary.alpha = 1; ordinary.bounds = view.bounds;
  inlineWrapper.subviews = @[ordinary]; view.subviews = @[inlineWrapper];
  player.media = media;
  OrvexCanonicalASSSeek *owner = [[OrvexCanonicalASSSeek alloc] initWithPlayer:player media:media
      session:@"cold" generation:8 exactMain:^BOOL{return YES;}];
  [view bindSeek:owner session:@"cold" generation:8];
  [view qualifyWarmAudioForSeek:owner player:player appRoute:^BOOL{return YES;}
      playback:^(BOOL unused){(void)unused; assert(NO);}];
  AVAudioSession.sharedInstance.category = AVAudioSessionCategoryPlayback;
  id<OrvexPreparedASSOwnerContext,OrvexTestColdWitness> context =
      (id<OrvexPreparedASSOwnerContext,OrvexTestColdWitness>)[view orvexColdSeekStructuralOwnerContext];
  player.answer = [MockReceipt new];
  assert([owner seekToMilliseconds:54 allowOrdinaryFallback:NO] == OrvexCanonicalASSSeekTracked);
  assert(!context.isCurrent && ![view orvexPreparedASSOwnerContext]);
  __block NSUInteger adoptions = 0, withdrawals = 0, proofCalls = 0;
  __block BOOL valid = YES;
  BOOL (^proof)(void) = ^BOOL{proofCalls++; return valid;};
  dispatch_block_t (^adopt)(void) = ^dispatch_block_t{
    adoptions++; return ^{ withdrawals++; };
  };
  [context orvexObserveColdSeekWitnessForHost:view.layer whileValid:proof];
  assert(proofCalls == 0 && adoptions == 0 && withdrawals == 0);
  [context orvexObserveColdSeekWitnessForHost:[CALayer new] whileValid:proof adopt:adopt];
  assert(proofCalls == 0 && adoptions == 0);
  valid = NO;
  [context orvexObserveColdSeekWitnessForHost:view.layer whileValid:proof adopt:adopt];
  assert(proofCalls == 1 && adoptions == 0);
  valid = YES;
  [context orvexObserveColdSeekWitnessForHost:view.layer whileValid:proof adopt:^dispatch_block_t{
    valid = NO; return adopt();
  }];
  assert(adoptions == 1 && withdrawals == 1); // Post-call receipt invalidation, immediately clean.
  valid = YES;
  [context orvexObserveColdSeekWitnessForHost:view.layer whileValid:proof adopt:adopt];
  assert(adoptions == 2 && withdrawals == 1 && !view.mediaController);
#if ORVEX_CANONICAL_ASS_MANUAL
  assert(![view canOfferManualPictureInPicture]);
#endif
  player.answer = [MockReceipt new];
  assert([owner seekToMilliseconds:82 allowOrdinaryFallback:NO] == OrvexCanonicalASSSeekTracked);
  assert(withdrawals == 2);
  [context orvexObserveColdSeekWitnessForHost:view.layer whileValid:proof adopt:adopt];
  [view invalidateManualPictureInPictureForSeek:owner]; // Subtitle mutation.
  assert(adoptions == 3 && withdrawals == 3);
  [context orvexObserveColdSeekWitnessForHost:view.layer whileValid:proof adopt:^dispatch_block_t{
    player.answer = [MockReceipt new];
    assert([owner seekToMilliseconds:96 allowOrdinaryFallback:NO] == OrvexCanonicalASSSeekTracked);
    return adopt(); // Reenter a replacement seek before returning cleanup.
  }];
  assert(adoptions == 4 && withdrawals == 4);
  [context orvexObserveColdSeekWitnessForHost:view.layer whileValid:proof adopt:adopt];
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  AVSampleBufferDisplayLayer *continuous = [AVSampleBufferDisplayLayer new];
  continuous.hidden = YES; continuous.superlayer = view.layer;
  AVPictureInPictureController *controller = [AVPictureInPictureController new];
  controller.contentSource = [OrvexSeekMockContentSource new];
  controller.contentSource.sampleBufferDisplayLayer = continuous;
  __block BOOL readyProof = NO;
  __block NSUInteger preparations = 0;
  dispatch_block_t bindController = ^{
    preparations++;
    assert(view.mediaController == view);
    assert([view orvexObserverForController:controller layer:continuous]);
  };
  [context orvexPrepareColdControllerForLayer:continuous proof:^BOOL{ return readyProof; } using:bindController];
  assert(preparations == 0 && !view.mediaController);
  readyProof = YES;
  [context orvexPrepareColdControllerForLayer:continuous proof:^BOOL{ return readyProof; } using:bindController];
  assert(preparations == 1 && !context.isCurrent && !OrvexTestBrokerEvidence());
  // The preparation closure is not retained as authority or treated as a live frame.
  readyProof = NO;
  __block BOOL liveFrame = NO;
  [context orvexSetColdManualAdmissionForLayer:continuous proof:^BOOL { return liveFrame; }];
  assert(!OrvexTestBrokerEvidence());
  liveFrame = YES;
  [context orvexSetColdManualAdmissionForLayer:continuous proof:^BOOL { return liveFrame; }];
  assert(OrvexTestBrokerEvidence());
#if ORVEX_CANONICAL_ASS_MANUAL
  assert(![view canOfferManualPictureInPicture]);
  OrvexTestBrokerPossible = YES;
  assert([view canOfferManualPictureInPicture] && [view requestManualPictureInPicture]);
  controller.pictureInPictureActive = YES;
  OrvexTestBrokerActive = YES;
  OrvexTestBroker.changed([OrvexTestBroker snapshot]);
  assert(OrvexTestBroker.inlineRouteIsRestored());
#endif
  liveFrame = NO;
  assert(!OrvexTestBrokerEvidence());
  // A new seek withdraws the old publisher and typed controller before submission.
  player.answer = nil;
  player.time = [VLCTime timeWithNumber:@96];
  controller.pictureInPictureActive = YES;
  assert([owner seekToMilliseconds:102 allowOrdinaryFallback:YES] == OrvexCanonicalASSSeekRejected);
  assert(player.time.value.intValue == 96 && !view.mediaController && withdrawals == 5);
  assert(!OrvexTestBrokerEvidence());
  [context orvexPrepareColdControllerForLayer:continuous proof:^BOOL{ return YES; } using:bindController];
  assert(preparations == 1);
  OrvexTestBrokerEvidence = nil;
#if ORVEX_CANONICAL_ASS_MANUAL
  OrvexTestBroker = nil;
#endif
#endif
  [view retireSeek:owner]; [owner retire];
  assert(adoptions == 5 && withdrawals == 5 && ![view orvexColdSeekStructuralOwnerContext]);
  puts("PASS cold scope: exact witness only, withdrawal on postcheck/seek/mutation/retire, no manual PiP permission");
}
#endif
int main() { @autoreleasepool {
  VLCMedia *media=[VLCMedia new];
  media.length=[VLCTime timeWithNumber:@3500];
  VLCMediaPlayer *player=[VLCMediaPlayer new];
  player.media=media;player.seekable=YES;
  __block BOOL exact=YES;
  OrvexCanonicalASSSeek *owner=[[OrvexCanonicalASSSeek alloc] initWithPlayer:player media:media session:@"session" generation:4 exactMain:^BOOL{return exact;}];
  assert(owner);
  assert(![[OrvexCanonicalASSSeek alloc] initWithPlayer:player media:[VLCMedia new] session:@"session" generation:4 exactMain:^BOOL{return YES;}]);
  assert(![owner supplierForSession:@"session" generation:3]);
  assert(![owner supplierForSession:@"other" generation:4]);
  OrvexPendingASSSeekSupplier supply=[owner supplierForSession:@"session" generation:4];
  assert(supply && !supply());
  __block int clears=0;
  __block BOOL activeBinding=NO;
  assert([owner installDiscontinuity:^{assert(owner.isCommandRevoked);assert(!supply());clears++;} activeBindingOnMain:^BOOL{return activeBinding;}]);
  assert(![owner installDiscontinuity:^{} activeBindingOnMain:^BOOL{return NO;}]);
  assert([owner seekToMilliseconds:-1 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
  assert([owner seekToMilliseconds:(int64_t)INT_MAX+1 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
  assert([owner seekToMilliseconds:900 allowOrdinaryFallback:NO]==OrvexCanonicalASSSeekRejected);
  assert(clears==1 && !player.time && !supply());
  assert([owner seekToMilliseconds:900 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekOrdinaryOnly);
  assert(clears==2 && player.time.value.intValue==900 && !supply());
  player.answer=[NSObject new];
  assert([owner seekToMilliseconds:1100 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
  assert(clears==3 && player.time.value.intValue==900 && !supply());
  player.answer=[MockReceipt new];
  assert([owner seekToMilliseconds:5000 allowOrdinaryFallback:NO]==OrvexCanonicalASSSeekTracked);
  assert(clears==4 && player.last==3500 && supply()==player.answer);
  id old=supply(); player.answer=[MockReceipt new];
  assert([owner seekToMilliseconds:2300 allowOrdinaryFallback:NO]==OrvexCanonicalASSSeekTracked);
  assert(clears==5 && player.last==2300 && old!=supply() && supply()==player.answer);
  dispatch_semaphore_t waited=dispatch_semaphore_create(0);
  dispatch_async(dispatch_get_global_queue(0,0), ^{
    assert(!NSThread.isMainThread && supply()==player.answer);
    assert([owner seekToMilliseconds:3000 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
    dispatch_semaphore_signal(waited);
  });
  dispatch_semaphore_wait(waited, DISPATCH_TIME_FOREVER);
  activeBinding=YES;
  player.answer=nil;
  assert([owner seekToMilliseconds:2900 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
  assert(clears==6 && !supply() && player.time.value.intValue==900);
  activeBinding=NO;
  player.answer=[MockReceipt new];
  player.during=^{ exact=NO; };
  assert([owner seekToMilliseconds:2900 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
  assert(clears==7 && !supply() && player.time.value.intValue==900);
  assert([owner seekToMilliseconds:3000 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
  exact=YES; player.during=nil;
  VLCMedia *replacement=[VLCMedia new]; player.media=replacement;
  assert([owner seekToMilliseconds:3000 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
  [owner retire]; [owner retire];
  assert(owner.isRetired && clears==8 && !supply());
  player.media=media;
  OrvexCanonicalASSSeek *replaced=[[OrvexCanonicalASSSeek alloc] initWithPlayer:player media:media session:@"session2" generation:5 exactMain:^BOOL{return YES;}];
  const NSUInteger realCalls=player.calls;
  __weak OrvexCanonicalASSSeek *weakReplaced=replaced;
  assert([replaced installDiscontinuity:^{[weakReplaced retire];} activeBindingOnMain:^BOOL{return NO;}]);
  assert([replaced seekToMilliseconds:600 allowOrdinaryFallback:YES]==OrvexCanonicalASSSeekRejected);
  assert(replaced.isRetired && player.calls==realCalls);
  // Same stable view, no presenter; mimic the independent renderer thread.
  OrvexCanonicalASSDrawable *view=[OrvexCanonicalASSDrawable new];
  view.layer=[CALayer new];
  OrvexCanonicalASSSeek *active=[[OrvexCanonicalASSSeek alloc] initWithPlayer:player media:media session:@"live" generation:7 exactMain:^BOOL{return YES;}];
  [view bindSeek:active session:@"invalid" generation:7];
  assert(![view orvexPreparedASSOwnerContext]);
  [view bindSeek:active session:@"live" generation:7];
  id<OrvexPreparedASSOwnerContext> context=[view orvexPreparedASSOwnerContext];
  assert(context.isCurrent && context.generation==7 && [context.session isEqualToString:@"live"]);
  assert(![context orvexWarmSeekStructuralHost]);
  view.window=[UIWindow new];
  assert([context orvexWarmSeekStructuralHost]==view.layer);
#if ORVEX_CANONICAL_ASS_BINDER
  exerciseBinder(view, active, context, player);
#else
  assert(![context respondsToSelector:@selector(orvexWarmAdoptionHost)]);
  assert(![view respondsToSelector:@selector(mediaController)]);
#endif
  OrvexPendingASSSeekSupplier liveSupply=[view orvexPendingASSSeekSupplierForSession:@"live" generation:7];
  assert(liveSupply && !liveSupply());
  player.answer=[MockReceipt new];
  assert([active seekToMilliseconds:77 allowOrdinaryFallback:NO]==OrvexCanonicalASSSeekTracked);
  assert(![view orvexPreparedASSOwnerContext] && [view orvexColdSeekStructuralOwnerContext]==context && !context.isCurrent);
  assert([context orvexWarmSeekStructuralHost]==view.layer && liveSupply()==player.answer);
  [view retireSeek:replaced];
  assert([view orvexColdSeekStructuralOwnerContext]==context);
  [view retireSeek:active];
#if ORVEX_CANONICAL_ASS_BINDER
  assert(OrvexTestBrokerRetires == 1 && !OrvexTestBrokerEvidence());
  OrvexTestBrokerEvidence = nil;
#if ORVEX_CANONICAL_ASS_MANUAL
  assert(!OrvexTestBroker.inlineRouteIsRestored() && ![view canOfferManualPictureInPicture]);
  OrvexTestBroker = nil;
#endif
#endif
  assert(![view orvexPreparedASSOwnerContext] && !liveSupply() && ![context orvexWarmSeekStructuralHost]);
  [active retire];
#if ORVEX_CANONICAL_ASS_COLD_STAGING
  exerciseColdWitness(player, media);
#endif
  puts("PASS canonical prepared drawable mock: mounted exact backing layer, no presenter/adoption, revoked proof keeps structural identity, stale retirement harmless, detach fences retained reader");
  puts("PASS canonical ASS seek mock: exact/stale owner, revoke before receipt, fast second seek, strict active lane, ordinary fallback, clamp, off-main receipt, reentrancy, and retirement");
} }
