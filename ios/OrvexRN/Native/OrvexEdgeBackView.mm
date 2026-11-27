#import "../Player/RCTOrvexVLCPlayer+Private.h"
#import "../Player/OrvexPlayerSupportingViews.h"
#import "../OrvexMountedGlassView.h"
#import "../OrvexGlassTrace.h"
#import "../OrvexGesturePolicy.h"
#import <React/UIView+React.h>
#import <react/renderer/components/OrvexNativeSpec/ComponentDescriptors.h>
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#import <react/renderer/components/OrvexNativeSpec/RCTComponentViewHelpers.h>
#include <cmath>

using namespace facebook::react;

static BOOL OrvexEdgeShouldFinish(CGFloat progress, CGFloat peak, CGFloat translationX, CGFloat translationY, CGFloat velocityX)
{
  BOOL reversed=velocityX < -100 || peak-progress>0.08;
  return !reversed && (progress>=0.4 || (translationX>=40 && velocityX>=650)) &&
      fabs(translationY)<=MAX(60,translationX);
}
@interface RCTOrvexEdgeBackView : RCTViewComponentView <RCTOrvexEdgeBackViewViewProtocol, UIGestureRecognizerDelegate, OrvexGlassPresentationOwner>
@end
@implementation RCTOrvexEdgeBackView {
  OrvexGlassVisibilityPolicy _glassVisibility;
  BOOL _glassPresentationOwner;
  UIScreenEdgePanGestureRecognizer *_edgeBackPan;
  BOOL _edgeBackEnabled;
  BOOL _edgeBackPlayerClose;
  __weak RCTOrvexVLCPlayer *_edgeBackBeganPlayer;
  NSString *_edgeBackPlayerIdentity;
  NSString *_edgeBackRoute;
  CGFloat _edgeBackExcludedBottom;
  NSUInteger _edgeBackRevision;
  NSUInteger _edgeBackBeganRevision;
  NSString *_edgeBackBeganRoute;
  __weak UIWindow *_edgeBackBeganWindow;
  CGSize _edgeBackBeganSize;
  CGRect _edgeBackdropBounds;
  int32_t _edgeBackGestureId;
  BOOL _edgeBackCommitted;
  NSString *_edgeBackdropNativeId;
  __weak UIView *_edgeBackdrop;
  __weak UIView *_edgeCoordinateView;
  CGAffineTransform _edgeOriginalTransform, _edgeBackdropTransform;
  CGFloat _edgeBackdropAlpha, _edgeProgress, _edgePeak;
  UIView *_edgeDim;
  UIViewPropertyAnimator *_edgeAnimator;
  CADisplayLink *_edgeWatch;
  NSUInteger _edgeAnimationEpoch;
  NSInteger _edgePhase; // 0 idle, 1 dragging, 2 settling, 3 awaiting close acknowledgment
  CFTimeInterval _edgeCloseDeadline;
}
- (instancetype)init
{
  if(self=[super init]) {
    static const auto defaultProps=std::make_shared<const OrvexEdgeBackViewProps>();
    _props=defaultProps;
    self.isAccessibilityElement=NO;
    _edgeBackPan=[[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(handleEdgeBack:)];
    _edgeBackPan.edges=UIRectEdgeLeft;
    _edgeBackPan.delegate=self;
    _edgeBackPan.cancelsTouchesInView=YES;
    _edgeBackPan.delaysTouchesBegan=NO;
    _edgeBackPan.enabled=NO;
    [self addGestureRecognizer:_edgeBackPan];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(edgeApplicationInactive:) name:UIApplicationWillResignActiveNotification object:nil];
  }
  return self;
}
#if ORVEX_TEST_DIAGNOSTICS
- (void)tracePlayerGlassEvent:(OrvexGlassTraceEvent)event
{
  if (!_glassPresentationOwner) return;
  OrvexGlassTraceOwnerState state;
  state.present = true;
  state.generation = _glassVisibility.generation;
  state.visible = _glassVisibility.visible;
  state.barrier = _glassVisibility.barrierCrossed;
  state.dirty = _glassVisibility.dirty;
  OrvexTraceManagedGlassDescendants(self, event, &state);
}
#endif

- (BOOL)orvexAllowsMountedGlass
{
  if (!_glassPresentationOwner) return YES;
  return _glassVisibility.visible && _glassVisibility.barrierCrossed && OrvexGlassViewOpacityReady(self, YES);
}

- (void)refreshVisiblePlayerGlassForGeneration:(unsigned long long)generation
{
  BOOL ready = [self orvexAllowsMountedGlass] && OrvexGlassPresentationReady(self);
  if (_glassVisibility.consume(generation, ready)) OrvexRefreshManagedGlassDescendants(self);
}

- (void)scheduleVisiblePlayerGlassRefresh
{
  if (self.window == nil || !_glassVisibility.schedule()) return;
  unsigned long long generation = _glassVisibility.generation;
  __weak RCTOrvexEdgeBackView *weakSelf = self;
  __weak UIWindow *window = self.window;
  // One coalesced attempt after Fabric's mounting turn, never a retry loop.
  dispatch_async(dispatch_get_main_queue(), ^{
    RCTOrvexEdgeBackView *owner = weakSelf;
#if ORVEX_TEST_DIAGNOSTICS
    [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierAttempt];
#endif
    if (owner == nil || window == nil || owner.window != window ||
        owner->_glassVisibility.generation != generation) {
#if ORVEX_TEST_DIAGNOSTICS
      [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierReject];
      OrvexGlassTraceFlush();
#endif
      return;
    }
    if (!owner->_glassVisibility.crossBarrier(generation)) {
#if ORVEX_TEST_DIAGNOSTICS
      [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierReject];
      OrvexGlassTraceFlush();
#endif
      return;
    }
#if ORVEX_TEST_DIAGNOSTICS
    [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierPass];
#endif
    [owner refreshVisiblePlayerGlassForGeneration:generation];
#if ORVEX_TEST_DIAGNOSTICS
    [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierResult];
    OrvexGlassTraceFlush();
#endif
  });
}

- (void)updateLayoutMetrics:(const LayoutMetrics &)layoutMetrics
          oldLayoutMetrics:(const LayoutMetrics &)oldLayoutMetrics
{
  [super updateLayoutMetrics:layoutMetrics oldLayoutMetrics:oldLayoutMetrics];
  // Fabric's initial layout writes UIView.hidden after props. Reassert only
  // this retained owner, while preserving explicit layout display:none.
  if (_glassPresentationOwner) {
    self.hidden = !_glassVisibility.visible || layoutMetrics.displayType == DisplayType::None;
  }
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  // Zero geometry at the post-Fabric attempt leaves one dirty generation for
  // the first real layout. A settled player never walks descendants here.
  if (_glassVisibility.dirty) [self refreshVisiblePlayerGlassForGeneration:_glassVisibility.generation];
}

- (void)collectEdgePlayers:(UIView *)view into:(NSMutableArray<RCTOrvexVLCPlayer *> *)players
{
  if([view isKindOfClass:RCTOrvexVLCPlayer.class]) { [players addObject:(RCTOrvexVLCPlayer *)view]; return; }
  for(UIView *child in view.subviews) [self collectEdgePlayers:child into:players];
}
- (RCTOrvexVLCPlayer *)uniqueEdgePlayer
{
  NSMutableArray<RCTOrvexVLCPlayer *> *players=[NSMutableArray new];
  [self collectEdgePlayers:self into:players];
  RCTOrvexVLCPlayer *player=players.count==1?players.firstObject:nil;
  return player.window==self.window && player.window!=nil?player:nil;
}
- (BOOL)edgeBackAvailable
{
  UIWindow *window=self.window;
  return (!_edgeBackPlayerClose || [[self uniqueEdgePlayer] portraitEdgeCloseIdentity]!=nil) &&
      _edgeBackEnabled && _edgeBackRoute.length>0 && UI_USER_INTERFACE_IDIOM()==UIUserInterfaceIdiomPhone &&
      window && !self.hidden && self.alpha>0.01 && self.userInteractionEnabled &&
      window.windowScene.activationState==UISceneActivationStateForegroundActive &&
      window.windowScene.effectiveGeometry.interfaceOrientation==UIInterfaceOrientationPortrait &&
      window.rootViewController.presentedViewController==nil && self.bounds.size.width>0 && self.bounds.size.height>_edgeBackExcludedBottom;
}
- (void)collectEdgeBackdrops:(UIView *)view into:(NSMutableArray<UIView *> *)matches
{
  if([OrvexProjectionNativeID(view) isEqual:_edgeBackdropNativeId]) [matches addObject:view];
  for(UIView *child in view.subviews) [self collectEdgeBackdrops:child into:matches];
}
- (BOOL)edgeTransactionValid
{
  UIWindow *window=self.window;
  RCTOrvexVLCPlayer *player=_edgeBackBeganPlayer;
  return _edgeBackEnabled && _edgeBackdropNativeId.length>0 && window && !self.hidden && self.alpha>0.01 &&
      self.userInteractionEnabled && window.windowScene.activationState==UISceneActivationStateForegroundActive &&
      window.windowScene.effectiveGeometry.interfaceOrientation==UIInterfaceOrientationPortrait &&
      window.rootViewController.presentedViewController==nil &&
      _edgeBackBeganRevision==_edgeBackRevision && [_edgeBackBeganRoute isEqual:_edgeBackRoute] &&
      _edgeBackBeganWindow==window && CGSizeEqualToSize(_edgeBackBeganSize,self.bounds.size) &&
      _edgeCoordinateView==self.superview && _edgeBackdrop.superview==_edgeCoordinateView &&
      _edgeBackdrop.window==window && CGRectEqualToRect(_edgeBackdropBounds,_edgeBackdrop.bounds) &&
      (_edgeBackPlayerClose
          ? (player.window==window && [player isDescendantOfView:self] &&
              [_edgeBackPlayerIdentity isEqual:[player portraitEdgeCloseIdentity]])
          : (_eventEmitter!=nullptr && _edgeBackBeganRoute.length>0));
}
- (void)restoreEdgePresentation
{
  _edgeAnimationEpoch++;
  [_edgeAnimator stopAnimation:YES]; _edgeAnimator=nil;
  [_edgeWatch invalidate]; _edgeWatch=nil;
  if(_edgePhase) {
    self.transform=_edgeOriginalTransform;
    _edgeBackdrop.transform=_edgeBackdropTransform;
    _edgeBackdrop.alpha=_edgeBackdropAlpha;
  }
  [_edgeDim removeFromSuperview]; _edgeDim=nil;
  _edgeBackBeganPlayer.portraitEdgeTransitionActive=NO;
  _edgePhase=0; _edgeBackdrop=nil; _edgeCoordinateView=nil;
  _edgeBackBeganPlayer=nil; _edgeBackPlayerIdentity=nil;
  _edgeBackBeganRoute=nil; _edgeBackCommitted=YES;
}
- (void)edgeApplicationInactive:(NSNotification *)notification { [self restoreEdgePresentation]; }
- (void)edgeWatchTick:(CADisplayLink *)link
{
  if(_edgePhase && (![self edgeTransactionValid] ||
      (_edgePhase==3 && CACurrentMediaTime()>_edgeCloseDeadline))) [self restoreEdgePresentation];
}
- (void)applyEdgeProgress:(CGFloat)progress
{
  _edgeProgress=MAX(0,MIN(1,progress));
  CGFloat width=_edgeBackBeganSize.width;
  self.transform=CGAffineTransformTranslate(_edgeOriginalTransform,width*_edgeProgress,0);
  CGFloat parallax=UIAccessibilityIsReduceMotionEnabled()?0:width*0.22;
  _edgeBackdrop.transform=CGAffineTransformTranslate(_edgeBackdropTransform,-parallax*(1-_edgeProgress),0);
  _edgeDim.alpha=UIAccessibilityIsReduceMotionEnabled()?0:0.12*(1-_edgeProgress);
}
- (BOOL)beginInteractiveEdge
{
  NSMutableArray<UIView *> *matches=[NSMutableArray new];
  if(_edgeBackdropNativeId.length==0) return NO;
  [self collectEdgeBackdrops:self.window into:matches];
  UIView *backdrop=matches.count==1?matches.firstObject:nil;
  if(!backdrop || backdrop==self || [backdrop isDescendantOfView:self] ||
      [self isDescendantOfView:backdrop] || backdrop.superview!=self.superview) return NO;
  _edgeBackdrop=backdrop; _edgeCoordinateView=self.superview;
  _edgeOriginalTransform=self.transform; _edgeBackdropTransform=backdrop.transform;
  _edgeBackdropAlpha=backdrop.alpha; _edgeBackdropBounds=backdrop.bounds; _edgePhase=1; _edgeProgress=0; _edgePeak=0;
  _edgeBackBeganPlayer.portraitEdgeTransitionActive=YES;
  backdrop.alpha=1;
  _edgeDim=[[UIView alloc] initWithFrame:self.frame];
  _edgeDim.backgroundColor=UIColor.blackColor; _edgeDim.userInteractionEnabled=NO;
  _edgeDim.accessibilityElementsHidden=YES;
  [self.superview insertSubview:_edgeDim belowSubview:self];
  [self applyEdgeProgress:0];
  _edgeWatch=[CADisplayLink displayLinkWithTarget:self selector:@selector(edgeWatchTick:)];
  [_edgeWatch addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
  return YES;
}
- (void)settleInteractiveEdge:(BOOL)finish
{
  if(_edgePhase!=1) return;
  if(![self edgeTransactionValid]) { [self restoreEdgePresentation]; return; }
  _edgePhase=2; _edgeBackCommitted=YES;
  NSUInteger epoch=++_edgeAnimationEpoch;
  NSTimeInterval duration=UIAccessibilityIsReduceMotionEnabled()?0.12:0.22;
  __weak RCTOrvexEdgeBackView *weakSelf=self;
  _edgeAnimator=[[UIViewPropertyAnimator alloc] initWithDuration:duration curve:UIViewAnimationCurveEaseOut animations:^{
    [weakSelf applyEdgeProgress:finish?1:0];
  }];
  [_edgeAnimator addCompletion:^(UIViewAnimatingPosition position) {
    RCTOrvexEdgeBackView *strongSelf=weakSelf;
    if(!strongSelf || strongSelf->_edgeAnimationEpoch!=epoch) return;
    strongSelf->_edgeAnimator=nil;
    if(!finish || position!=UIViewAnimatingPositionEnd || ![strongSelf edgeTransactionValid] ||
        (strongSelf->_edgeBackPlayerClose && [strongSelf uniqueEdgePlayer]!=strongSelf->_edgeBackBeganPlayer)) {
      [strongSelf restoreEdgePresentation]; return;
    }
    // Keep the page offscreen until the existing route/close acknowledges via props.
    // Bounded recovery never issues a second request or bypasses the player checkpoint.
    strongSelf->_edgePhase=3; strongSelf->_edgeCloseDeadline=CACurrentMediaTime()+2;
    if(strongSelf->_edgeBackPlayerClose) {
      [strongSelf->_edgeBackBeganPlayer requestPortraitEdgeCloseWithIdentity:strongSelf->_edgeBackPlayerIdentity];
    } else {
      // Work-detail navigation is emitted only after this successful, still-current settle.
      auto emitter=std::static_pointer_cast<const OrvexEdgeBackViewEventEmitter>(strongSelf->_eventEmitter);
      emitter->onBackRequest({.routeToken=strongSelf->_edgeBackBeganRoute.UTF8String ?: "",.gestureId=strongSelf->_edgeBackGestureId});
    }
  }];
  [_edgeAnimator startAnimation];
}
- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  const auto &p=static_cast<const OrvexEdgeBackViewProps &>(*props);
  // Only the retained player host owns this visibility mechanism. Publish its
  // semantic gate before Fabric can synchronously lay out descendants.
  BOOL wasGlassPresentationOwner = _glassPresentationOwner;
  _glassPresentationOwner = p.playerClose;
  BOOL glassPresentationChanged = _glassVisibility.setVisible(p.playerClose && p.glassVisible);
  [super updateProps:props oldProps:oldProps];
  if (_glassPresentationOwner) {
    if (!p.glassVisible && !self.hidden) {
      // A route close must unwind an interactive edge transaction before its
      // still-mounted host disappears. This never emits another close request.
      [self restoreEdgePresentation];
      _edgeBackPan.enabled = NO;
    }
    // Keep the same mounted media/layout tree. Hidden, unlike ancestor opacity,
    // does not place a translucent compositor above native regular glass.
    [UIView performWithoutAnimation:^{ self.hidden = !p.glassVisible; }];
  } else if (wasGlassPresentationOwner) {
    self.hidden = NO;
  }
  if (glassPresentationChanged) {
#if ORVEX_TEST_DIAGNOSTICS
    [self tracePlayerGlassEvent:_glassVisibility.visible ? OrvexGlassTraceShow : OrvexGlassTraceHide];
#endif
    OrvexInvalidateManagedGlassDescendants(self);
    [self scheduleVisiblePlayerGlassRefresh];
#if ORVEX_TEST_DIAGNOSTICS
    OrvexGlassTraceFlush();
#endif
  }
  NSString *route=[NSString stringWithUTF8String:p.routeToken.c_str()] ?: @"";
  NSString *backdropId=[NSString stringWithUTF8String:p.edgeBackdropNativeId.c_str()] ?: @"";
  CGFloat excluded=std::isfinite(p.excludedBottomInset)?MAX(0,p.excludedBottomInset):0;
  if(_edgeBackEnabled!=p.enabled || _edgeBackPlayerClose!=p.playerClose || ![_edgeBackRoute isEqual:route] || _edgeBackExcludedBottom!=excluded || ![_edgeBackdropNativeId isEqual:backdropId]) {
    [self restoreEdgePresentation];
    _edgeBackRevision++;
    // Changing route, presentation or geometry invalidates an in-flight gesture.
    _edgeBackPan.enabled=NO;
    _edgeBackBeganRoute=nil; _edgeBackCommitted=YES;
    _edgeBackEnabled=p.enabled; _edgeBackPlayerClose=p.playerClose; _edgeBackRoute=route; _edgeBackExcludedBottom=excluded; _edgeBackdropNativeId=backdropId;
  }
  _edgeBackPan.enabled=_edgeBackEnabled && _edgeBackRoute.length>0 && !(_glassPresentationOwner && self.hidden);
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
  if(gestureRecognizer!=_edgeBackPan || _edgePhase || ![self edgeBackAvailable]) return NO;
  CGPoint velocity=[_edgeBackPan velocityInView:self];
  CGPoint location=[_edgeBackPan locationInView:self];
  return velocity.x>0 && fabs(velocity.x)>fabs(velocity.y) &&
      location.y>=0 && location.y<self.bounds.size.height-_edgeBackExcludedBottom;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch
{
  if(gestureRecognizer!=_edgeBackPan || ![self edgeBackAvailable]) return NO;
  CGPoint point=[touch locationInView:self];
  return point.y>=0 && point.y<self.bounds.size.height-_edgeBackExcludedBottom;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other
{
  // Descendant scrolling waits for this narrow edge recognizer, not a global
  // application gesture. Vertical intent fails shouldBegin and scrolls normally.
  if(gestureRecognizer!=_edgeBackPan || ![other.view isDescendantOfView:self]) return NO;
  if([other.view isKindOfClass:UIScrollView.class] && other==((UIScrollView *)other.view).panGestureRecognizer) return YES;
  // Only the scoped player's own seek/volume/brightness pan waits at the edge.
  // Away from the screen edge this recognizer fails, so ordinary gestures proceed.
  return _edgeBackPlayerClose && [[self uniqueEdgePlayer] portraitEdgeShouldPrecedeGesture:other];
}
- (void)handleEdgeBack:(UIScreenEdgePanGestureRecognizer *)gesture
{
  if(gesture.state==UIGestureRecognizerStateBegan) {
    _edgeBackBeganPlayer=_edgeBackPlayerClose?[self uniqueEdgePlayer]:nil;
    _edgeBackPlayerIdentity=[[_edgeBackBeganPlayer portraitEdgeCloseIdentity] copy];
    _edgeBackBeganRevision=_edgeBackRevision; _edgeBackBeganRoute=[_edgeBackRoute copy];
    _edgeBackBeganWindow=self.window; _edgeBackBeganSize=self.bounds.size; _edgeBackCommitted=NO;
    _edgeBackGestureId=_edgeBackGestureId==INT32_MAX?1:_edgeBackGestureId+1;
    if((_edgeBackPlayerClose || _edgeBackdropNativeId.length>0) && ![self beginInteractiveEdge]) {
      _edgeBackCommitted=YES; _edgeBackBeganRoute=nil;
    }
    return;
  }
  if(_edgeBackPlayerClose || _edgeBackdropNativeId.length>0) {
    if(_edgePhase!=1) return;
    if(![self edgeTransactionValid]) { [self restoreEdgePresentation]; return; }
    CGPoint translation=[gesture translationInView:_edgeCoordinateView];
    CGPoint velocity=[gesture velocityInView:_edgeCoordinateView];
    CGFloat progress=MAX(0,MIN(1,translation.x/_edgeBackBeganSize.width));
    if(gesture.state==UIGestureRecognizerStateChanged) {
      _edgePeak=MAX(_edgePeak,progress); [self applyEdgeProgress:progress]; return;
    }
    if(gesture.state==UIGestureRecognizerStateCancelled || gesture.state==UIGestureRecognizerStateFailed) {
      [self settleInteractiveEdge:NO]; return;
    }
    if(gesture.state==UIGestureRecognizerStateEnded) {
      // A deliberate reversal wins even after crossing the completion distance.
      BOOL finish=OrvexEdgeShouldFinish(progress,_edgePeak,translation.x,translation.y,velocity.x);
      [self settleInteractiveEdge:finish];
    }
    return;
  }
  if(gesture.state==UIGestureRecognizerStateCancelled || gesture.state==UIGestureRecognizerStateFailed) {
    _edgeBackBeganRoute=nil; _edgeBackCommitted=YES; return;
  }
  if(gesture.state!=UIGestureRecognizerStateEnded || _edgeBackCommitted) return;
  _edgeBackCommitted=YES;
  if(![self edgeBackAvailable] || _edgeBackBeganRevision!=_edgeBackRevision ||
      ![_edgeBackBeganRoute isEqual:_edgeBackRoute] || _edgeBackBeganWindow!=self.window ||
      !CGSizeEqualToSize(_edgeBackBeganSize,self.bounds.size)) return;
  CGPoint translation=[gesture translationInView:self], velocity=[gesture velocityInView:self];
  // Product thresholds, not a claim to reproduce Apple's navigation animation.
  CGFloat distance=MIN(80,self.bounds.size.width*0.25);
  BOOL intentional=translation.x>=distance || (translation.x>=20 && velocity.x>=650);
  if(!intentional || fabs(translation.y)>MAX(60,translation.x)) return;
  if(!_eventEmitter) return;
  auto emitter=std::static_pointer_cast<const OrvexEdgeBackViewEventEmitter>(_eventEmitter);
  emitter->onBackRequest({.routeToken=_edgeBackBeganRoute.UTF8String ?: "",.gestureId=_edgeBackGestureId});
  _edgeBackBeganRoute=nil;
}
- (void)didMoveToWindow
{
  [super didMoveToWindow];
  _glassVisibility.invalidate();
  [self scheduleVisiblePlayerGlassRefresh];
  if(!self.window) { [self restoreEdgePresentation]; _edgeBackRevision++; _edgeBackBeganRoute=nil; _edgeBackCommitted=YES; _edgeBackPan.enabled=NO; }
  else _edgeBackPan.enabled=_edgeBackEnabled && _edgeBackRoute.length>0 && !(_glassPresentationOwner && self.hidden);
}
- (void)prepareForRecycle
{
  _glassVisibility.reset();
  _glassPresentationOwner = NO;
  self.hidden = NO;
  [self restoreEdgePresentation];
  _edgeBackPan.enabled=NO; _edgeBackEnabled=NO; _edgeBackRoute=nil;
  _edgeBackBeganRoute=nil; _edgeBackCommitted=YES; _edgeBackRevision++;
  _edgeBackBeganPlayer=nil; _edgeBackPlayerIdentity=nil; _edgeBackPlayerClose=NO;
  [super prepareForRecycle];
}
- (void)dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [_edgeWatch invalidate];
  _edgeBackPan.delegate=nil; [_edgeBackPan removeTarget:self action:@selector(handleEdgeBack:)];
}
+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexEdgeBackViewComponentDescriptor>();
}
@end
