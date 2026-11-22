#import "OrvexCanonicalASSDrawable.h"
#if ORVEX_CANONICAL_ASS_DRAWABLE
#if ORVEX_CANONICAL_ASS_BINDER
#include <algorithm>
#include <climits>
#endif
@class OrvexCanonicalPreparedASSContext;
@interface OrvexCanonicalASSDrawable ()
@property(atomic,strong,nullable) OrvexCanonicalPreparedASSContext *preparedContext;
@end

#if ORVEX_CANONICAL_ASS_BINDER
@interface OrvexCanonicalWarmEvidence : NSObject <OrvexStockFrameEvidence>
@property(nonatomic,copy) BOOL (^valid)(void);
@end
@implementation OrvexCanonicalWarmEvidence
- (BOOL)isValid { return NSThread.isMainThread && _valid && _valid(); }
- (BOOL)isRevoked { return NO; } // Immutable broker binding; owner retires it on replacement.
@end
#endif

@interface OrvexCanonicalPreparedASSContext : NSObject <OrvexPreparedASSOwnerContext>
@property(nonatomic,readonly,copy) NSString *session;
@property(nonatomic,readonly) NSUInteger generation;
@property(nonatomic,readonly,strong) OrvexCanonicalASSSeek *seek;
#if ORVEX_CANONICAL_ASS_BINDER
@property(nonatomic,weak,nullable) VLCMediaPlayer *player;
@property(nonatomic,copy,nullable) BOOL (^appRoute)(void);
@property(nonatomic,copy,nullable) void (^playback)(BOOL);
@property(nonatomic,weak,nullable) UIWindow *boundWindow;
@property(nonatomic,weak,nullable) UIWindowScene *boundScene;
@property(nonatomic,weak,nullable) AVSampleBufferDisplayLayer *preparingLayer;
@property(nonatomic,weak,nullable) AVSampleBufferDisplayLayer *warmLayer;
@property(nonatomic,weak,nullable) AVPictureInPictureController *controller;
@property(nonatomic,strong,nullable) OrvexPiPPresentation *presenter;
@property(nonatomic,copy,nullable) BOOL (^frameProof)(void);
@property(nonatomic,copy,nullable) dispatch_block_t removeWarmLayer;
- (BOOL)ownsBoundControllerOnMain;
- (BOOL)ownsForegroundRouteOnMain;
- (BOOL)currentFrameAllowsManualStart;
- (void)retireWarmPresenter;
#if ORVEX_CANONICAL_ASS_COLD_STAGING
@property(nonatomic,copy,nullable) dispatch_block_t coldScratchWithdrawal;
@property(nonatomic) BOOL acceptingColdWitness;
@property(nonatomic) BOOL coldWithdrawalInstalled;
@property(nonatomic) NSUInteger coldRevision;
- (void)withdrawColdScratch;
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
@property(nonatomic,strong,nullable) id<OrvexPendingASSSeekReceipt> coldPreparedReceipt;
@property(nonatomic,strong,nullable) id<OrvexPendingASSSeekReceipt> coldAttemptedReceipt;
@property(nonatomic,strong,nullable) id<OrvexPendingASSSeekReceipt> coldDeniedReceipt;
@property(nonatomic,weak,nullable) UIWindow *coldWindow;
@property(nonatomic,weak,nullable) UIWindowScene *coldScene;
@property(nonatomic,weak,nullable) UIView *coldDrawableParent;
@property(nonatomic,weak,nullable) UIView *coldOrdinaryRender;
@property(nonatomic,weak,nullable) UIView *coldOrdinaryWrapper;
@property(nonatomic,weak,nullable) AVSampleBufferDisplayLayer *coldContinuityLayer;
@property(nonatomic,copy,nullable) BOOL (^coldPrepareProof)(void);
@property(nonatomic) BOOL coldPrepareInFlight;
@property(nonatomic,copy,nullable) BOOL (^coldLiveFrameProof)(void);
- (BOOL)coldContinuityMatchesLayer:(AVSampleBufferDisplayLayer *)layer;
- (BOOL)coldPreparationAllowsLayer:(AVSampleBufferDisplayLayer *)layer;
- (void)retireColdContinuity;
#endif
#endif
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
- (nullable UIView *)uniqueOrdinaryRenderView;
- (BOOL)ordinaryRenderViewIsVisible:(UIView *)render;
#endif
#if ORVEX_CANONICAL_ASS_MANUAL
@property(nonatomic,weak,nullable) UIView *originalRenderView;
@property(nonatomic,weak,nullable) UIView *originalRenderWrapper;
@property(nonatomic,weak,nullable) UIView *originalDrawableParent;
@property(nonatomic) BOOL announcedStart;
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
@property(atomic) NSUInteger rendererDiagnosticStage;
@property(nonatomic) BOOL rendererDiagnosticHasExactOwner;
#endif
- (BOOL)ownsOriginalRestoreRoute;
- (BOOL)originalRestoreRouteVisible;
#endif
#endif
- (instancetype)initWithDrawable:(OrvexCanonicalASSDrawable *)drawable seek:(OrvexCanonicalASSSeek *)seek
                        session:(NSString *)session generation:(NSUInteger)generation;
@end

@implementation OrvexCanonicalPreparedASSContext {
  __weak OrvexCanonicalASSDrawable *_drawable;
}
- (instancetype)initWithDrawable:(OrvexCanonicalASSDrawable *)drawable seek:(OrvexCanonicalASSSeek *)seek
                        session:(NSString *)session generation:(NSUInteger)generation
{
  if ((self = [super init])) {
    _drawable = drawable; _seek = seek; _session = [session copy]; _generation = generation;
  }
  return self;
}
- (BOOL)isCurrent
{
  // Renderer thread may ask; never read UI state or the live wrapper here.
  return _drawable.preparedContext == self && !_seek.isRetired && !_seek.isCommandRevoked;
}
- (CALayer *)orvexWarmSeekStructuralHost
{
  if (!NSThread.isMainThread || ![_seek ownsOnMain]) return nil;
  OrvexCanonicalASSDrawable *view = _drawable;
  return view.preparedContext == self && view.window ? view.layer : nil;
}
#if ORVEX_CANONICAL_ASS_BINDER
- (BOOL)routeIsAttachedOnMain
{
  if (!NSThread.isMainThread || ![_seek ownsOnMain] || !_player || !_appRoute || !_appRoute())
    return NO;
  OrvexCanonicalASSDrawable *view = _drawable;
  return view.preparedContext == self && view.window && view.window.windowScene &&
      [AVAudioSession.sharedInstance.category isEqualToString:AVAudioSessionCategoryPlayback];
}
- (BOOL)ownsForegroundRouteOnMain
{
  if (![self routeIsAttachedOnMain]) return NO;
  OrvexCanonicalASSDrawable *view = _drawable;
  UIWindow *window = view.window;
  if (!window.isKeyWindow ||
      window.windowScene.activationState != UISceneActivationStateForegroundActive ||
      CGRectIsEmpty(view.bounds)) return NO;
  for (UIView *item = view; item; item = item.superview) {
    if (item.hidden || item.alpha <= 0.01 || item.layer.hidden || item.layer.opacity <= 0.01) return NO;
    if (item == window) return YES;
  }
  return NO;
}
- (BOOL)currentFrameAllowsManualStart
{
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  if (_coldPreparedReceipt) {
    BOOL (^proof)(void) = _coldLiveFrameProof;
    return [self coldContinuityMatchesLayer:_warmLayer] && proof && proof() &&
        [self coldContinuityMatchesLayer:_warmLayer] && _coldLiveFrameProof == proof;
  }
#endif
  BOOL (^proof)(void) = _frameProof;
  return self.isCurrent && proof && proof() && self.isCurrent && _frameProof == proof;
}
- (BOOL)ownsBoundControllerOnMain
{
  if (![self routeIsAttachedOnMain] || !_presenter || !_controller || !_warmLayer) return NO;
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  if (_coldPreparedReceipt && ![self coldContinuityMatchesLayer:_warmLayer]) return NO;
#endif
  OrvexCanonicalASSDrawable *view = _drawable;
  return view.window == _boundWindow && _boundScene && _boundWindow.windowScene == _boundScene &&
      _boundScene.activationState != UISceneActivationStateUnattached &&
      _controller.contentSource.sampleBufferDisplayLayer == _warmLayer &&
      _warmLayer.hidden && _warmLayer.superlayer == view.layer;
}
- (CALayer *)orvexWarmAdoptionHost
{
  return self.isCurrent && [self ownsForegroundRouteOnMain] ? _drawable.layer : nil;
}
- (BOOL)orvexRegisterWarmRemoval:(dispatch_block_t)remove
{
  if (![self orvexWarmAdoptionHost] || !remove || _removeWarmLayer) return NO;
  _removeWarmLayer = [remove copy];
  return YES;
}
- (void)orvexPrepareWarmControllerForLayer:(AVSampleBufferDisplayLayer *)layer using:(dispatch_block_t)prepare
{
  CALayer *host = [self orvexWarmAdoptionHost];
  if (!host || !layer || !prepare || _preparingLayer || _presenter || !layer.hidden || layer.superlayer != host)
    return;
  _preparingLayer = layer;
  @try { prepare(); }
  @finally { _preparingLayer = nil; }
}
- (void)orvexSetWarmManualAdmissionForLayer:(AVSampleBufferDisplayLayer *)layer proof:(BOOL (^)(void))proof
{
  if (!layer || _warmLayer != layer || _frameProof || ![self ownsBoundControllerOnMain] ||
      !self.isCurrent || !proof || !proof() || ![self ownsBoundControllerOnMain] || !self.isCurrent) return;
  _frameProof = [proof copy];
#if ORVEX_CANONICAL_ASS_MANUAL
  if (_drawable.manualOfferChanged) _drawable.manualOfferChanged();
#endif
}
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
- (UIView *)uniqueOrdinaryRenderView
{
  if (!NSThread.isMainThread) return nil;
  UIView *drawable = _drawable;
  UIWindow *window = drawable.window;
  // The pinned iOS VLC vout owns exactly one VLCVideoUIView window wrapper.
  // Its direct VLCSampleBufferDisplayView contains the true inline layer;
  // cold/warm hidden publishers attach separately directly to drawable.layer.
  // Never search arbitrary descendants or accept another renderer class.
  Class wrapperClass = NSClassFromString(@"VLCVideoUIView");
  Class renderClass = NSClassFromString(@"VLCSampleBufferDisplayView");
  if (!window || !wrapperClass || !renderClass) return nil;
  UIView *wrapper = nil;
  for (UIView *child in drawable.subviews) {
    if ([child class] != wrapperClass) continue;
    if (wrapper) return nil;
    wrapper = child;
  }
  if (!wrapper || wrapper.superview != drawable || wrapper.window != window ||
      wrapper.layer.superlayer != drawable.layer) return nil;
  UIView *result = nil;
  for (UIView *child in wrapper.subviews) {
    if ([child class] != renderClass) continue;
    if (result || child.superview != wrapper || child.window != window ||
        child.layer.superlayer != wrapper.layer ||
        ![child.layer isKindOfClass:AVSampleBufferDisplayLayer.class] || child.layer == _warmLayer)
      return nil;
    result = child;
  }
  return result;
}
- (BOOL)ordinaryRenderViewIsVisible:(UIView *)render
{
  if (!render || render != [self uniqueOrdinaryRenderView]) return NO;
  UIView *wrapper = render.superview;
  AVSampleBufferDisplayLayer *layer = (AVSampleBufferDisplayLayer *)render.layer;
  return !wrapper.hidden && wrapper.alpha > 0.01 && !wrapper.layer.hidden && wrapper.layer.opacity > 0.01 &&
      !CGRectIsEmpty(wrapper.bounds) && !render.hidden && render.alpha > 0.01 &&
      !layer.hidden && layer.opacity > 0.01 && !CGRectIsEmpty(render.bounds) &&
      layer.sampleBufferRenderer.status == AVQueuedSampleBufferRenderingStatusRendering;
}
#endif
#if ORVEX_CANONICAL_ASS_MANUAL
- (BOOL)ownsOriginalRestoreRoute
{
  if (![self ownsBoundControllerOnMain]) return NO;
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  if (_coldPreparedReceipt && ![self coldContinuityMatchesLayer:_warmLayer]) return NO;
#endif
  OrvexCanonicalASSDrawable *view = _drawable;
  UIView *render = _originalRenderView;
  return _originalDrawableParent && view.superview == _originalDrawableParent && render &&
      _originalRenderWrapper && render.superview == _originalRenderWrapper &&
      render == [self uniqueOrdinaryRenderView] && render.window == _boundWindow;
}
- (BOOL)originalRestoreRouteVisible
{
  return [self ownsOriginalRestoreRoute] && [self ownsForegroundRouteOnMain] &&
      [self ordinaryRenderViewIsVisible:_originalRenderView] && [self ownsOriginalRestoreRoute];
}
static void OrvexObservePassiveCanonicalRestore(
    OrvexCanonicalPreparedASSContext *context, CFTimeInterval deadline, void (^finish)(BOOL))
{
  if (!context || ![context ownsOriginalRestoreRoute] || CACurrentMediaTime() >= deadline) {
    finish(NO); return;
  }
  if ([context originalRestoreRouteVisible]) { finish(YES); return; }
  __weak OrvexCanonicalPreparedASSContext *weakContext = context;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
    OrvexObservePassiveCanonicalRestore(weakContext, deadline, finish);
  });
}
#endif
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
- (BOOL)coldContinuityMatchesLayer:(AVSampleBufferDisplayLayer *)layer
{
  if (!NSThread.isMainThread || !_coldPreparedReceipt || !_seek.isCommandRevoked ||
      self.isCurrent || !layer || layer != _coldContinuityLayer || !layer.hidden ||
      ![self routeIsAttachedOnMain]) return NO;
  OrvexCanonicalASSDrawable *view = _drawable;
  UIView *ordinary = _coldOrdinaryRender;
  OrvexPendingASSSeekSupplier supply = [_seek supplierForSession:_session generation:_generation];
  return _coldDrawableParent && view.superview == _coldDrawableParent &&
      _coldWindow && view.window == _coldWindow && _coldScene && _coldWindow.windowScene == _coldScene &&
      _coldScene.activationState != UISceneActivationStateUnattached &&
      ordinary && _coldOrdinaryWrapper && ordinary == [self uniqueOrdinaryRenderView] &&
      ordinary.superview == _coldOrdinaryWrapper && ordinary.window == _coldWindow &&
      layer.superlayer == view.layer && [self orvexWarmSeekStructuralHost] == view.layer &&
      supply && supply() == _coldPreparedReceipt;
}
- (BOOL)coldPreparationAllowsLayer:(AVSampleBufferDisplayLayer *)layer
{
  if (!NSThread.isMainThread || !layer || _preparingLayer != layer) return NO;
  BOOL (^proof)(void) = _coldPrepareProof;
  return proof && [self coldContinuityMatchesLayer:layer] && proof() &&
      [self coldContinuityMatchesLayer:layer] && _coldPrepareProof == proof;
}
- (void)orvexPrepareColdControllerForLayer:(AVSampleBufferDisplayLayer *)layer
                                    proof:(BOOL (^)(void))proof using:(dispatch_block_t)prepare
{
  if (!NSThread.isMainThread || !layer || !proof || !prepare || _preparingLayer ||
      _coldPrepareInFlight || _coldPreparedReceipt || _controller || _presenter || _warmLayer || _frameProof ||
      !_coldWithdrawalInstalled || !_coldScratchWithdrawal || self.isCurrent || !_seek.isCommandRevoked ||
      ![self ownsForegroundRouteOnMain]) return;
  OrvexCanonicalASSDrawable *view = _drawable;
  UIView *ordinary = [self uniqueOrdinaryRenderView];
  OrvexPendingASSSeekSupplier supply = [_seek supplierForSession:_session generation:_generation];
  id<OrvexPendingASSSeekReceipt> receipt = supply ? supply() : nil;
  if (!receipt || receipt == _coldDeniedReceipt || receipt == _coldAttemptedReceipt ||
      !ordinary || !view.superview || ordinary.layer == layer) return;
  _coldPreparedReceipt = receipt;
  _coldWindow = view.window; _coldScene = view.window.windowScene;
  _coldDrawableParent = view.superview; _coldOrdinaryRender = ordinary;
  _coldOrdinaryWrapper = ordinary.superview;
  _coldContinuityLayer = layer;
  _coldPrepareInFlight = YES;
  _preparingLayer = layer; _coldPrepareProof = [proof copy];
  @try {
    if (![self coldPreparationAllowsLayer:layer]) return;
    _coldAttemptedReceipt = receipt;
    prepare();
    if (!_presenter || !_controller || _warmLayer != layer ||
        ![self coldPreparationAllowsLayer:layer]) {
      [self retireColdContinuity];
    }
  } @finally {
    _coldPrepareProof = nil;
    _preparingLayer = nil;
    if (!_presenter) [self retireColdContinuity];
    _coldPrepareInFlight = NO;
  }
}
- (void)orvexSetColdManualAdmissionForLayer:(AVSampleBufferDisplayLayer *)layer
                                     proof:(BOOL (^)(void))proof
{
  if (!NSThread.isMainThread || !proof || _preparingLayer || _coldLiveFrameProof ||
      _warmLayer != layer || ![self ownsBoundControllerOnMain] ||
      ![self coldContinuityMatchesLayer:layer] || !proof() ||
      ![self ownsBoundControllerOnMain] || ![self coldContinuityMatchesLayer:layer] || _coldLiveFrameProof) return;
  _coldLiveFrameProof = [proof copy];
#if ORVEX_CANONICAL_ASS_MANUAL
  if (_drawable.manualOfferChanged) _drawable.manualOfferChanged();
#endif
}
- (void)retireColdContinuity
{
  if (!_coldPreparedReceipt) return;
  _coldPreparedReceipt = nil;
  _coldPrepareProof = nil; _coldLiveFrameProof = nil;
  _coldWindow = nil; _coldScene = nil; _coldDrawableParent = nil; _coldOrdinaryRender = nil; _coldOrdinaryWrapper = nil;
  _coldContinuityLayer = nil; _preparingLayer = nil;
  OrvexPiPPresentation *presenter = _presenter;
  _presenter = nil; _controller = nil; _warmLayer = nil; _boundWindow = nil; _boundScene = nil;
#if ORVEX_CANONICAL_ASS_MANUAL
  _originalRenderView = nil; _originalRenderWrapper = nil; _originalDrawableParent = nil;
  _announcedStart = NO;
#endif
  [presenter retire];
}
#endif
#if ORVEX_CANONICAL_ASS_COLD_STAGING
- (void)withdrawColdScratch
{
  ++_coldRevision;
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  [self retireColdContinuity];
#endif
  dispatch_block_t withdraw = _coldScratchWithdrawal;
  _coldScratchWithdrawal = nil;
  if (withdraw) withdraw();
}
- (void)orvexObserveColdSeekWitnessForHost:(CALayer *)host whileValid:(BOOL (^)(void))proof
{
  // Evidence-only 0049 compatibility. Without a renderer-owned adopt and
  // withdrawal pair this callback has no native effect.
  (void)host; (void)proof;
}
- (void)orvexObserveColdSeekWitnessForHost:(CALayer *)host
                               whileValid:(BOOL (^)(void))proof
                                    adopt:(dispatch_block_t _Nullable (^)(void))adopt
{
  if (!NSThread.isMainThread || !host || !proof || !adopt || _acceptingColdWitness || !_coldWithdrawalInstalled ||
      !_seek.isCommandRevoked || self.isCurrent || _presenter || _controller || _preparingLayer ||
      _warmLayer || _frameProof || [self orvexWarmSeekStructuralHost] != host ||
      ![self ownsForegroundRouteOnMain]) return;
  OrvexCanonicalASSDrawable *view = _drawable;
  UIWindow *window = view.window;
  UIWindowScene *scene = window.windowScene;
  UIView *parent = view.superview;
  UIView *originalRender = [self uniqueOrdinaryRenderView];
  UIView *originalWrapper = originalRender.superview;
  OrvexPendingASSSeekSupplier supply = [_seek supplierForSession:_session generation:_generation];
  id<OrvexPendingASSSeekReceipt> exactReceipt = supply ? supply() : nil;
  if (!window || !scene || !parent || !originalRender || !originalWrapper || !exactReceipt) return;
  _acceptingColdWitness = YES;
  @try {
    [self withdrawColdScratch];
    NSUInteger revision = _coldRevision;
    BOOL (^stillExact)(void) = ^BOOL{
      return self->_acceptingColdWitness && self->_coldRevision == revision && self->_seek.isCommandRevoked &&
          !self.isCurrent && !self->_presenter && !self->_controller && !self->_preparingLayer &&
          !self->_warmLayer && !self->_frameProof && [self ownsForegroundRouteOnMain] &&
          [self orvexWarmSeekStructuralHost] == host && self->_drawable == view && view.superview == parent &&
          view.window == window && window.windowScene == scene &&
          originalRender.superview == originalWrapper && [self ordinaryRenderViewIsVisible:originalRender] &&
          supply() == exactReceipt;
    };
    if (!stillExact() || !proof() || !stillExact()) return;
    dispatch_block_t withdraw = adopt();
    if (!withdraw) return;
    if (!stillExact() || !proof() || !stillExact()) { withdraw(); return; }
    // The only retained value is cleanup for an independently expiring scratch
    // surface. It is never read as frame evidence or controller readiness.
    _coldScratchWithdrawal = [withdraw copy];
  } @finally {
    _acceptingColdWitness = NO;
  }
}
#endif
- (void)retireWarmPresenter
{
#if ORVEX_CANONICAL_ASS_COLD_STAGING
  [self withdrawColdScratch];
#endif
  OrvexPiPPresentation *presenter = _presenter;
  _presenter = nil; _frameProof = nil; _controller = nil; _warmLayer = nil;
  _boundWindow = nil; _boundScene = nil; _preparingLayer = nil;
  _appRoute = nil; _playback = nil; _player = nil;
#if ORVEX_CANONICAL_ASS_MANUAL
  _originalRenderView = nil; _originalRenderWrapper = nil; _originalDrawableParent = nil;
#endif
  [presenter retire];
  dispatch_block_t remove = _removeWarmLayer; _removeWarmLayer = nil;
  if (remove) remove();
}
#endif
@end

@implementation OrvexCanonicalASSDrawable
- (void)bindSeek:(OrvexCanonicalASSSeek *)seek session:(NSString *)session generation:(NSUInteger)generation
{
  if (!NSThread.isMainThread || self.preparedContext || ![seek ownsOnMain] ||
      ![seek supplierForSession:session generation:generation]) return;
  self.preparedContext = [[OrvexCanonicalPreparedASSContext alloc] initWithDrawable:self seek:seek
                                                                          session:session generation:generation];
}
- (void)retireSeek:(OrvexCanonicalASSSeek *)seek
{
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  if (!NSThread.isMainThread || !seek || context.seek != seek) return;
  self.preparedContext = nil;
#if ORVEX_CANONICAL_ASS_BINDER
  [context retireWarmPresenter];
#endif
}
- (id<OrvexPreparedASSOwnerContext>)orvexPreparedASSOwnerContext
{
  // Revocation does not erase structural identity. It closes normal proof and
  // requires the renderer to verify actual receipt and current ASS epoch.
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  return context.isCurrent ? context : nil;
}
- (id<OrvexPreparedASSOwnerContext>)orvexColdSeekStructuralOwnerContext
{
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  return context && !context.seek.isRetired ? context : nil;
}
- (OrvexPendingASSSeekSupplier)orvexPendingASSSeekSupplierForSession:(NSString *)session generation:(NSUInteger)generation
{
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  OrvexPendingASSSeekSupplier supply = [context.seek supplierForSession:session generation:generation];
  if (!context || !supply) return nil;
  __weak OrvexCanonicalASSDrawable *weakView = self;
  __weak OrvexCanonicalPreparedASSContext *weakContext = context;
  return ^id<OrvexPendingASSSeekReceipt>{
    OrvexCanonicalASSDrawable *view = weakView;
    OrvexCanonicalPreparedASSContext *expected = weakContext;
    if (!view || !expected || view.preparedContext != expected) return nil;
    id<OrvexPendingASSSeekReceipt> receipt = supply();
    return view.preparedContext == expected && !expected.seek.isRetired ? receipt : nil;
  };
}
#if ORVEX_CANONICAL_ASS_BINDER
- (void)qualifyWarmAudioForSeek:(OrvexCanonicalASSSeek *)seek player:(VLCMediaPlayer *)player
                       appRoute:(BOOL (^)(void))route playback:(void (^)(BOOL))playback
{
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  if (!NSThread.isMainThread || !seek || context.seek != seek || !player || ![seek ownsPlayerOnMain:player] ||
      context.player || !route || !playback) return;
  context.player = player;
  context.appRoute = route;
  context.playback = playback;
#if ORVEX_CANONICAL_ASS_COLD_STAGING
  __weak OrvexCanonicalPreparedASSContext *weakContext = context;
  context.coldWithdrawalInstalled = [seek installColdWithdrawalNotification:^{ [weakContext withdrawColdScratch]; }
      activeBindingOnMain:^BOOL{
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
        OrvexCanonicalPreparedASSContext *live = weakContext;
        return live.coldPreparedReceipt && [live ownsBoundControllerOnMain] && live.controller.isPictureInPictureActive;
#else
        return NO;
#endif
      }];
#endif
}
- (void)observedPlaybackStateDidChangeForSeek:(OrvexCanonicalASSSeek *)seek
{
  if (!NSThread.isMainThread || !seek) return;
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  if (context.seek == seek && [context ownsBoundControllerOnMain]) [context.presenter playbackDidChange];
}
- (id<OrvexPiPAVKitEvents>)orvexObserverForController:(AVPictureInPictureController *)controller
                                             layer:(AVSampleBufferDisplayLayer *)layer
{
  if (!NSThread.isMainThread) return nil;
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  CALayer *host = [context orvexWarmAdoptionHost];
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  if (!host && [context coldPreparationAllowsLayer:layer]) host = [context orvexWarmSeekStructuralHost];
#endif
  if (context.presenter || !host || !controller || !layer ||
      context.preparingLayer != layer || controller.contentSource.sampleBufferDisplayLayer != layer ||
      !layer.hidden || layer.superlayer != host) return nil;
  __weak OrvexCanonicalPreparedASSContext *weakContext = context;
  __weak AVPictureInPictureController *expectedController = controller;
  __weak AVSampleBufferDisplayLayer *expectedLayer = layer;
  OrvexCanonicalWarmEvidence *evidence = [OrvexCanonicalWarmEvidence new];
  evidence.valid = ^BOOL{
    OrvexCanonicalPreparedASSContext *live = weakContext;
    return [live ownsBoundControllerOnMain] &&
        live.controller == expectedController && live.warmLayer == expectedLayer &&
        [live currentFrameAllowsManualStart] && [live ownsBoundControllerOnMain];
  };
  OrvexPiPPresentation *presenter = [[OrvexPiPPresentation alloc] initWithController:controller layer:layer
      session:context.session generation:context.generation evidence:evidence appEligibility:evidence.valid];
  if (!presenter) return nil;
  context.boundWindow = self.window;
  context.boundScene = self.window.windowScene;
  context.warmLayer = layer;
  context.controller = controller;
  context.presenter = presenter;
#if ORVEX_CANONICAL_ASS_MANUAL
  presenter.inlineRouteIsRestored = ^BOOL { return [weakContext originalRestoreRouteVisible]; };
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
  presenter.activateInlineRoute = ^(void (^finish)(BOOL)){
    // Observe system restoring the exact already-mounted route only.
    OrvexObservePassiveCanonicalRestore(weakContext, CACurrentMediaTime()+1.5, finish);
  };
#endif
  __weak OrvexPiPPresentation *weakPresenter = presenter;
  __weak OrvexCanonicalASSDrawable *weakView = self;
  presenter.changed = ^(NSDictionary *state) {
    OrvexCanonicalPreparedASSContext *live = weakContext;
    OrvexCanonicalASSDrawable *view = weakView;
    if (!live || !view || view.preparedContext != live || live.presenter != weakPresenter) return;
    if (!live.announcedStart && [state[@"phase"] isEqual:@"active"] &&
        [state[@"lastOutcome"] isEqual:@"started"] && [state[@"confirmedActive"] boolValue] &&
        [live ownsOriginalRestoreRoute]) {
      live.announcedStart = YES;
      UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"画中画已开启");
    }
    if (view.manualOfferChanged) view.manualOfferChanged();
  };
#endif
  return presenter;
}
#if ORVEX_CANONICAL_ASS_MANUAL
- (BOOL)canOfferManualPictureInPicture
{
  if (!NSThread.isMainThread) return NO;
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  return [context ownsBoundControllerOnMain] && [context currentFrameAllowsManualStart] &&
      [context ownsForegroundRouteOnMain] && self.superview &&
      [context ordinaryRenderViewIsVisible:[context uniqueOrdinaryRenderView]] &&
      [context.presenter canOfferManualStartForSession:context.session generation:context.generation];
}
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
- (void)orvexRecordRendererPiPStage:(NSUInteger)stage owner:(id<OrvexPreparedASSOwnerContext>)owner
{
  // Render callbacks may arrive off-main. The atomic strong context remains
  // the only destination; a detached context cannot populate its replacement.
  if (stage == 0 || stage > 22 || (!owner && stage > 3)) return;
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  if (!context || context.seek.isRetired || (owner && owner != context)) return;
  @synchronized(context) {
    if (self.preparedContext == context && (owner || !context.rendererDiagnosticHasExactOwner)) {
      if (owner) context.rendererDiagnosticHasExactOwner = YES;
      context.rendererDiagnosticStage = stage;
    }
  }
}
- (NSString *)manualPictureInPictureDiagnosticStatus:(NSString **)code
{
  if (!NSThread.isMainThread) {
    if (code) *code = @"A03/R00";
    return @"未在当前播放页";
  }
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  NSString *app = nil;
  NSUInteger appStage = 0;
  if (!context || ![context.seek ownsOnMain] || !context.player)
    { appStage = 4; app = @"当前播放会话还未建立画中画通道"; }
  else if (![AVAudioSession.sharedInstance.category isEqualToString:AVAudioSessionCategoryPlayback])
    { appStage = 5; app = @"系统播放音频还未就绪"; }
  else if (![context ownsForegroundRouteOnMain])
    { appStage = 6; app = @"原播放页当前不可见"; }
  else if (![context uniqueOrdinaryRenderView])
    { appStage = 7; app = @"未找到原播放器的画面层"; }
  else if (![context ordinaryRenderViewIsVisible:[context uniqueOrdinaryRenderView]])
    { appStage = 8; app = @"原播放器的画面层还未稳定出图"; }
  else if (!context.presenter || !context.controller || ![context ownsBoundControllerOnMain])
    { appStage = 9; app = @"画中画还未绑定系统控制器"; }
  else if (![context currentFrameAllowsManualStart])
    { appStage = 10; app = @"画中画尚无可用的新画面"; }
  else if (!context.controller.isPictureInPicturePossible)
    { appStage = 11; app = @"系统暂不允许开启画中画"; }
  else
    { appStage = 12; app = @"正等待画中画状态更新"; }
  // Only literal status values are allowed. No URLs, media IDs, timing,
  // filenames, subtitle text, opaque tickets, or recording are involved.
  NSString *renderer = nil;
  NSUInteger renderStage = context.rendererDiagnosticStage;
  switch (renderStage) {
    case 0:  renderer = @"暂无渲染端状态"; break;
    case 1:  renderer = @"已检测到渲染端"; break;
    case 2:  renderer = @"渲染端未找到对应播放会话"; break;
    case 3:  renderer = @"渲染端未找到画中画模块"; break;
    case 4:  renderer = @"当前画面无法直接送入画中画"; break;
    case 5:  renderer = @"未确认当前选用的内封 ASS 字幕"; break;
    case 6:  renderer = @"尚未确认当前字幕画面"; break;
    case 7:  renderer = @"已确认一帧带字幕画面"; break;
    case 8:  renderer = @"已确认字幕空档中的画面"; break;
    case 9:  renderer = @"尚未取得本次跳转的确认信息"; break;
    case 10: renderer = @"当前画面还未匹配本次跳转"; break;
    case 11: renderer = @"当前帧无法合成"; break;
    case 12: renderer = @"已提交一帧，还不能开始画中画"; break;
    case 13: renderer = @"渲染端已绑定系统控制器"; break;
    case 14: renderer = @"系统曾报告可以开启"; break;
    case 15: renderer = @"当前帧的时间或样本信息不可用"; break;
    case 16: renderer = @"当前帧的像素格式或色彩范围不受支持"; break;
    case 17: renderer = @"当前帧的色彩标记不符合小窗要求"; break;
    case 18: renderer = @"当前帧的尺寸或裁切方式不受支持"; break;
    case 19: renderer = @"当前画面的位置或缩放方式不受支持"; break;
    case 20: renderer = @"当前字幕的像素格式或位置不受支持"; break;
    case 21: renderer = @"当前帧无法完成色彩校正"; break;
    case 22: renderer = @"当前帧无法生成小窗画面"; break;
    default: renderStage = 0; renderer = @"暂无渲染端状态"; break;
  }
  if (code) *code = [NSString stringWithFormat:@"A%02lu/R%02lu",
      (unsigned long)appStage, (unsigned long)renderStage];
  return renderStage ? [NSString stringWithFormat:@"%@。%@", app, renderer] : app;
}
#endif
- (BOOL)requestManualPictureInPicture
{
  if (![self canOfferManualPictureInPicture]) return NO;
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  context.originalRenderView = [context uniqueOrdinaryRenderView];
  context.originalRenderWrapper = context.originalRenderView.superview;
  context.originalDrawableParent = self.superview;
  if (![context originalRestoreRouteVisible] ||
      ![context.presenter requestManualStartForSession:context.session generation:context.generation]) {
    context.originalRenderView = nil; context.originalRenderWrapper = nil; context.originalDrawableParent = nil;
    return NO;
  }
  // This is only submission. Success is the matching real didStart callback.
  return YES;
}
#endif
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
- (void)invalidateManualPictureInPictureForSeek:(OrvexCanonicalASSSeek *)seek
{
  if (!NSThread.isMainThread || !seek) return;
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  if (context.seek != seek) return;
#if ORVEX_CANONICAL_ASS_COLD_STAGING
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  OrvexPendingASSSeekSupplier supply = [seek supplierForSession:context.session generation:context.generation];
  if (supply) context.coldDeniedReceipt = supply() ?: context.coldDeniedReceipt;
#endif
  [context withdrawColdScratch];
#endif
  if (!context.presenter && !context.frameProof) return;
  // Release proof before a different subtitle track can be committed. Nothing
  // re-arms this occurrence merely because a stale readiness message arrives.
  [self retireSeek:seek];
#if ORVEX_CANONICAL_ASS_MANUAL
  if (self.manualOfferChanged) self.manualOfferChanged();
#endif
}
#endif
- (void)orvexInstallLiveASSSeekDiscontinuity:(dispatch_block_t)clear
{
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  if (![context ownsBoundControllerOnMain]) return;
  __weak OrvexCanonicalPreparedASSContext *weakContext = context;
  [context.seek installDiscontinuity:clear activeBindingOnMain:^BOOL{
    OrvexCanonicalPreparedASSContext *live = weakContext;
    return [live ownsBoundControllerOnMain] && live.controller.isPictureInPictureActive;
  }];
}
- (BOOL)canStartPictureInPictureAutomaticallyFromInline { return NO; }
- (VLCMediaPlayer *)observedControlPlayerOnMain
{
  if (!NSThread.isMainThread) return nil;
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  if ([context ownsBoundControllerOnMain]) return context.player;
  AVSampleBufferDisplayLayer *preparing = context.preparingLayer;
  CALayer *host = preparing ? [context orvexWarmAdoptionHost] : nil;
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  if (!host && [context coldPreparationAllowsLayer:preparing]) host = [context orvexWarmSeekStructuralHost];
#endif
  return host && preparing.hidden && preparing.superlayer == host ? context.player : nil;
}
- (id<VLCPictureInPictureMediaControlling>)mediaController
{
  // The ordinary stock prepare does not get a media controller, even when
  // the candidate drawable conforms to the protocol.
  return [self observedControlPlayerOnMain] ? self : nil;
}
- (void (^)(id<VLCPictureInPictureWindowControlling>))pictureInPictureReady
{
  // Existing renderer owns controller; ready alone is not a start offer.
  return ^(id<VLCPictureInPictureWindowControlling> controller){ (void)controller; };
}
- (VLCMediaPlayer *)activeControlPlayerOnMain
{
  if (!NSThread.isMainThread) return nil;
  OrvexCanonicalPreparedASSContext *context = self.preparedContext;
  if (![context ownsBoundControllerOnMain] || !context.controller.isPictureInPictureActive) return nil;
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
  if (context.coldPreparedReceipt && ![context currentFrameAllowsManualStart]) return nil;
#endif
#if ORVEX_CANONICAL_ASS_MANUAL
  NSDictionary *state = [context.presenter snapshot];
  if (![state[@"phase"] isEqual:@"active"] || ![state[@"confirmedActive"] boolValue]) return nil;
#endif
  return context.player;
}
- (void)play
{
  VLCMediaPlayer *player = [self activeControlPlayerOnMain];
  if (!player) return;
  void (^playback)(BOOL) = self.preparedContext.playback;
  if (playback && !player.isPlaying) playback(YES);
}
- (void)pause
{
  VLCMediaPlayer *player = [self activeControlPlayerOnMain];
  if (!player) return;
  void (^playback)(BOOL) = self.preparedContext.playback;
  if (playback && player.isPlaying) playback(NO);
}
- (int64_t)mediaLength { return MAX(0, [self observedControlPlayerOnMain].media.length.value.longLongValue); }
- (int64_t)mediaTime { return MAX(0, [self observedControlPlayerOnMain].time.value.longLongValue); }
- (BOOL)isMediaSeekable { return [self observedControlPlayerOnMain].isSeekable; }
- (BOOL)isMediaPlaying { return [self observedControlPlayerOnMain].isPlaying; }
- (void)seekBy:(int64_t)offset completion:(dispatch_block_t)completion
{
  VLCMediaPlayer *player = [self activeControlPlayerOnMain];
  int64_t current = player.time.value.longLongValue;
  if (player.isSeekable && current >= 0 && current <= INT_MAX) {
    int64_t target = current + std::clamp(offset, -current, (int64_t)INT_MAX-current);
    [self.preparedContext.seek seekToMilliseconds:target allowOrdinaryFallback:NO];
  }
  // AVKit completion balances this request; it never certifies a post-seek frame.
  if (completion) dispatch_async(dispatch_get_main_queue(), completion);
}
#endif
@end
#endif
