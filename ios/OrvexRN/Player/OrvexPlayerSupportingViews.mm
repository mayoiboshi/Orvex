#import "OrvexPlayerSupportingViews.h"
#import <React/RCTScrollViewComponentView.h>
#import <React/RCTViewComponentView.h>
#include <cmath>

@implementation OrvexFullscreenControlsContainer

- (BOOL)orvexAllowsMountedGlass { return OrvexGlassViewOpacityReady(self, YES); }

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
  UIView *hit = [super hitTest:point withEvent:event];
  return hit == self ? nil : hit;
}

@end


NSString *OrvexProjectionNativeID(UIView *view) {
  return [view isKindOfClass:RCTViewComponentView.class] ? ((RCTViewComponentView *)view).nativeId : nil;
}
NSString *OrvexProjectionRevision(UIView *view) {
  NSString *identifier=OrvexProjectionNativeID(view);
  if([identifier hasPrefix:@"orvex-player-projection-model:"]) return identifier;
  NSString *found=nil;
  for(UIView *child in view.subviews) {
    NSString *revision=OrvexProjectionRevision(child);
    if(revision) { if(found) return @""; found=revision; }
  }
  return found;
}
BOOL OrvexProjectionClose(CGFloat a,CGFloat b) { return std::isfinite(a)&&std::isfinite(b)&&fabs(a-b)<0.75; }
BOOL OrvexProjectionRectClose(CGRect a,CGRect b) {
  return OrvexProjectionClose(a.origin.x,b.origin.x)&&OrvexProjectionClose(a.origin.y,b.origin.y)&&OrvexProjectionClose(a.size.width,b.size.width)&&OrvexProjectionClose(a.size.height,b.size.height);
}
void OrvexProjectionImages(UIView *view,UIView *exclude,NSMapTable *images) {
  if(view==exclude) return;
  if([view isKindOfClass:UIImageView.class]) [images setObject:((UIImageView *)view).image ?: NSNull.null forKey:view];
  for(UIView *child in view.subviews) OrvexProjectionImages(child,exclude,images);
}
@implementation OrvexPortraitReturnProjection
+ (instancetype)capturePlayer:(UIView *)player {
  UIWindow *window=player.window;
  if(!window||window.windowScene.activationState!=UISceneActivationStateForegroundActive||
      window.windowScene.effectiveGeometry.interfaceOrientation!=UIInterfaceOrientationPortrait) return nil;
  UIView *surface=player.superview;
  while(surface && ![OrvexProjectionNativeID(surface) isEqual:@"orvex-player-projection-surface"]) surface=surface.superview;
  RCTScrollViewComponentView *component=[RCTScrollViewComponentView findScrollViewComponentViewForView:player];
  UIScrollView *scroll=component.scrollView;
  if(!surface||surface.window!=window||scroll.window!=window||
      ![OrvexProjectionNativeID(component) isEqual:@"orvex-player-projection-scroll"]||
      scroll.dragging||scroll.tracking||scroll.decelerating||scroll.zoomScale!=1) return nil;
  NSString *revision=OrvexProjectionRevision(surface);
  if(revision.length==0) return nil;
  CGRect stage=[player convertRect:player.bounds toView:window];
  CGRect scrollInWindow=[scroll convertRect:scroll.bounds toView:window];
  if(!OrvexProjectionRectClose(stage,stage)||stage.size.width<=0||stage.size.height<=0||
      !CGRectContainsRect(window.bounds,stage)||!CGRectContainsRect(scrollInWindow,stage)) return nil;
  CGRect stageInSurface=[player convertRect:player.bounds toView:surface];
  CGRect crop=CGRectMake(0,CGRectGetMaxY(stageInSurface),surface.bounds.size.width,surface.bounds.size.height-CGRectGetMaxY(stageInSurface));
  if(crop.size.width<=0||crop.size.height<=0||!CGRectContainsRect(surface.bounds,crop)||
      !CGRectContainsRect(window.bounds,[surface convertRect:crop toView:window])) return nil;
  // Cropping excludes the live VLC stage, controls and all unrelated app surfaces.
  UIView *snapshot=[surface resizableSnapshotViewFromRect:crop afterScreenUpdates:YES withCapInsets:UIEdgeInsetsZero];
  if(!snapshot) return nil;
  snapshot.userInteractionEnabled=NO; snapshot.accessibilityElementsHidden=YES;
  OrvexPortraitReturnProjection *result=[self new]; result.snapshot=snapshot; result.surface=surface; result.playerHost=player;
  result.scroll=scroll; result.window=window; result.revision=revision; result.stageRect=stage;
  result.snapshotRect=[surface convertRect:crop toView:window]; result.windowBounds=window.bounds;
  result.scrollRect=[scroll convertRect:scroll.bounds toView:window]; result.offset=scroll.contentOffset;
  result.insets=scroll.contentInset; result.adjustedInsets=scroll.adjustedContentInset;
  result.images=[NSMapTable weakToStrongObjectsMapTable]; OrvexProjectionImages(surface,player,result.images); result.imageCount=result.images.count;
  return result;
}
- (BOOL)contentUnchanged {
  if(!self.snapshot||!self.surface||!self.playerHost||![self.revision isEqual:OrvexProjectionRevision(self.surface)]) return NO;
  NSMapTable *current=[NSMapTable weakToStrongObjectsMapTable]; OrvexProjectionImages(self.surface,self.playerHost,current);
  if(current.count!=self.imageCount||self.images.count!=self.imageCount) return NO;
  for(UIImageView *view in self.images) if([current objectForKey:view]!=[self.images objectForKey:view]) return NO;
  return YES;
}
- (BOOL)landingMatchesPlayer:(UIView *)player {
  UIScrollView *scroll=self.scroll; UIWindow *window=self.window;
  if(![self contentUnchanged]||player!=self.playerHost||!window||player.window!=window||self.surface.window!=window||scroll.window!=window||
      window.windowScene.activationState!=UISceneActivationStateForegroundActive||window.windowScene.effectiveGeometry.interfaceOrientation!=UIInterfaceOrientationPortrait||
      scroll.dragging||scroll.tracking||scroll.decelerating||scroll.zoomScale!=1) return NO;
  return OrvexProjectionRectClose(window.bounds,self.windowBounds)&&OrvexProjectionRectClose([player convertRect:player.bounds toView:window],self.stageRect)&&
      OrvexProjectionRectClose([scroll convertRect:scroll.bounds toView:window],self.scrollRect)&&
      OrvexProjectionClose(scroll.contentOffset.x,self.offset.x)&&OrvexProjectionClose(scroll.contentOffset.y,self.offset.y)&&
      UIEdgeInsetsEqualToEdgeInsets(scroll.contentInset,self.insets)&&UIEdgeInsetsEqualToEdgeInsets(scroll.adjustedContentInset,self.adjustedInsets);
}
@end


@implementation OrvexFullscreenViewController

- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)canBecomeFirstResponder { return YES; }
- (UIStatusBarAnimation)preferredStatusBarUpdateAnimation { return UIStatusBarAnimationFade; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
  return self.orientationMask ?: UIInterfaceOrientationMaskAllButUpsideDown;
}
- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation
{
  if (self.entryOrientation != UIInterfaceOrientationUnknown) return self.entryOrientation;
  return (UIInterfaceOrientation)[super preferredInterfaceOrientationForPresentation];
}
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator
{
  [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
  if (self.portraitReturnRotation) self.portraitReturnRotation(size,coordinator);
  __weak OrvexFullscreenViewController *weakSelf = self;
  [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
    if (weakSelf.rotationCompletion) weakSelf.rotationCompletion();
  }];
}
- (void)viewDidLayoutSubviews
{
  [super viewDidLayoutSubviews];
  if (self.layoutDidChange) self.layoutDidChange();
}

- (NSArray<UIKeyCommand *> *)keyCommands
{
  return @[ [UIKeyCommand keyCommandWithInput:UIKeyInputEscape modifierFlags:0 action:@selector(handleEpisodePickerEscape:)] ];
}

- (void)handleEpisodePickerEscape:(UIKeyCommand *)command
{
  if (self.episodePickerEscapeHandler) self.episodePickerEscapeHandler();
}

@end

@implementation OrvexEpisodeBackdrop
+ (Class)layerClass { return CAGradientLayer.class; }
- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor,
                        (id)[UIColor colorWithWhite:0 alpha:0.7].CGColor];
    self.userInteractionEnabled = NO;
  }
  return self;
}
@end

@implementation OrvexPlayerScrimView
+ (Class)layerClass { return CAGradientLayer.class; }
- (instancetype)initWithTopAlpha:(CGFloat)topAlpha bottomAlpha:(CGFloat)bottomAlpha
{
  if (self = [super initWithFrame:CGRectZero]) {
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.colors = @[(id)[UIColor colorWithWhite:0 alpha:topAlpha].CGColor,
                        (id)[UIColor colorWithWhite:0 alpha:bottomAlpha].CGColor];
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
  }
  return self;
}
@end


@implementation OrvexEpisodePickerCell

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.contentView.clipsToBounds = NO;
    self.accessibilityTraits = UIAccessibilityTraitButton;

    _thumbnailView = [UIImageView new];
    _thumbnailView.translatesAutoresizingMaskIntoConstraints = NO;
    _thumbnailView.contentMode = UIViewContentModeScaleAspectFill;
    _thumbnailView.clipsToBounds = YES;
    _thumbnailView.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1.0];
    _thumbnailView.layer.cornerRadius = 10;
    _thumbnailView.layer.borderWidth = 0;
    [self.contentView addSubview:_thumbnailView];

    _titleLabel = [UILabel new];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _titleLabel.textColor = UIColor.whiteColor;
    _titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _titleLabel.numberOfLines = 1;
    _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.contentView addSubview:_titleLabel];

    _episodeLabel = [UILabel new];
    _episodeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _episodeLabel.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    _episodeLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    _episodeLabel.numberOfLines = 1;
    [self.contentView addSubview:_episodeLabel];

    _currentLabel = [UILabel new];
    _currentLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _currentLabel.text = @"  当前集  ";
    _currentLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
    _currentLabel.layer.cornerRadius = 5;
    _currentLabel.clipsToBounds = YES;
    _currentLabel.textColor = UIColor.whiteColor;
    _currentLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption2];
    _currentLabel.numberOfLines = 1;
    [self.contentView addSubview:_currentLabel];

    [NSLayoutConstraint activateConstraints:@[
      [_thumbnailView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
      [_thumbnailView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
      [_thumbnailView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
      [_thumbnailView.heightAnchor constraintEqualToAnchor:_thumbnailView.widthAnchor multiplier:9.0 / 16.0],
      [_titleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
      [_titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
      [_titleLabel.topAnchor constraintEqualToAnchor:_thumbnailView.bottomAnchor constant:6],
      [_episodeLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
      [_episodeLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
      [_episodeLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:3],
      [_currentLabel.leadingAnchor constraintEqualToAnchor:_thumbnailView.leadingAnchor constant:8],
      [_currentLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_thumbnailView.trailingAnchor constant:-8],
      [_currentLabel.bottomAnchor constraintEqualToAnchor:_thumbnailView.bottomAnchor constant:-6],
    ]];
  }
  return self;
}

- (void)configureWithTitle:(NSString *)title episodeLabel:(NSString *)episodeLabel selected:(BOOL)selected accent:(UIColor *)accent
{
  _titleLabel.text = title;
  _episodeLabel.text = episodeLabel;
  _currentLabel.hidden = !selected;
  _thumbnailView.layer.borderWidth = selected ? 2 : 0;
  _thumbnailView.layer.borderColor = accent.CGColor;
  self.accessibilityLabel = [@[title ?: @"", episodeLabel ?: @""] componentsJoinedByString:@"，"];
  self.accessibilityValue = selected ? @"当前集" : nil;
  self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
  self.isAccessibilityElement = YES;
}

- (void)prepareForReuse
{
  [super prepareForReuse];
  self.representedMediaId = nil;
  _thumbnailView.image = nil;
  _titleLabel.text = nil;
  _episodeLabel.text = nil;
  _currentLabel.hidden = YES;
}

@end

// A dedicated accessibility escape path without changing player or other popovers.
@implementation OrvexSubtitlePopoverView
- (BOOL)accessibilityPerformEscape { if (!self.onEscape) return NO; self.onEscape(); return YES; }
@end

NSString *OrvexFormatRateValue(float rate)
{
  double rounded = round((double)(rate > 0 ? rate : 1.0f) * 100.0) / 100.0;
  return [NSString stringWithFormat:@"%.3g", rounded];
}

// Dynamic long-press speed HUD with animated alternating double arrows and lock state.

@implementation OrvexSpeedBoostHUD {
  UIStackView *_pillStack;
  UILabel *_hintLabel;
  NSArray<NSNumber *> *_rates;
  NSMutableArray<UIView *> *_pills;
  NSMutableArray<UILabel *> *_rateLabels;
  NSMutableArray<UIView *> *_arrowContainers;
  NSMutableArray<UIImageView *> *_leftArrows;
  NSMutableArray<UIImageView *> *_rightArrows;
  NSInteger _activeIndex;
  BOOL _lockArmed;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (!(self = [super initWithFrame:frame])) return nil;
  self.userInteractionEnabled = NO;
  self.accessibilityElementsHidden = YES;
  _rates = @[@1.25, @1.5, @2.0, @3.0, @4.0];
  NSArray<NSString *> *labels = @[@"1.25x", @"1.5x", @"2.0x", @"3.0x", @"4.0x"];
  _pills = [NSMutableArray new];
  _rateLabels = [NSMutableArray new];
  _arrowContainers = [NSMutableArray new];
  _leftArrows = [NSMutableArray new];
  _rightArrows = [NSMutableArray new];
  _activeIndex = -1;

  _pillStack = [UIStackView new];
  _pillStack.translatesAutoresizingMaskIntoConstraints = NO;
  _pillStack.axis = UILayoutConstraintAxisHorizontal;
  _pillStack.alignment = UIStackViewAlignmentCenter;
  _pillStack.distribution = UIStackViewDistributionFill;
  _pillStack.spacing = 6;
  [self addSubview:_pillStack];

  UIImageSymbolConfiguration *arrowConfig = [UIImageSymbolConfiguration configurationWithPointSize:8.5 weight:UIImageSymbolWeightBold];
  UIImage *arrowImage = [UIImage systemImageNamed:@"play.fill" withConfiguration:arrowConfig];

  [labels enumerateObjectsUsingBlock:^(NSString *text, NSUInteger idx, BOOL *stop) {
    UIView *pill = [UIView new];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.layer.cornerRadius = 14;
    pill.clipsToBounds = YES;
    [pill.heightAnchor constraintEqualToConstant:28].active = YES;

    UIStackView *inner = [UIStackView new];
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    inner.axis = UILayoutConstraintAxisHorizontal;
    inner.alignment = UIStackViewAlignmentCenter;
    inner.spacing = 4;
    inner.layoutMarginsRelativeArrangement = YES;
    inner.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 10, 0, 10);
    [pill addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
      [inner.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor],
      [inner.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor],
      [inner.topAnchor constraintEqualToAnchor:pill.topAnchor],
      [inner.bottomAnchor constraintEqualToAnchor:pill.bottomAnchor],
    ]];

    UIStackView *arrowBox = [UIStackView new];
    arrowBox.axis = UILayoutConstraintAxisHorizontal;
    arrowBox.alignment = UIStackViewAlignmentCenter;
    arrowBox.spacing = 1;
    arrowBox.hidden = YES;

    UIImageView *leftArrow = [[UIImageView alloc] initWithImage:arrowImage];
    leftArrow.tintColor = UIColor.whiteColor;
    leftArrow.contentMode = UIViewContentModeScaleAspectFit;
    UIImageView *rightArrow = [[UIImageView alloc] initWithImage:arrowImage];
    rightArrow.tintColor = UIColor.whiteColor;
    rightArrow.contentMode = UIViewContentModeScaleAspectFit;
    [arrowBox addArrangedSubview:leftArrow];
    [arrowBox addArrangedSubview:rightArrow];

    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightMedium];
    label.textAlignment = NSTextAlignmentCenter;

    [inner addArrangedSubview:arrowBox];
    [inner addArrangedSubview:label];

    [_pillStack addArrangedSubview:pill];
    [_pills addObject:pill];
    [_rateLabels addObject:label];
    [_arrowContainers addObject:arrowBox];
    [_leftArrows addObject:leftArrow];
    [_rightArrows addObject:rightArrow];
  }];

  _hintLabel = [UILabel new];
  _hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
  _hintLabel.text = @"下滑锁定";
  _hintLabel.textColor = [UIColor colorWithWhite:0.96 alpha:0.92];
  _hintLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
  _hintLabel.textAlignment = NSTextAlignmentCenter;
  _hintLabel.layer.shadowColor = UIColor.blackColor.CGColor;
  _hintLabel.layer.shadowOpacity = 0.85;
  _hintLabel.layer.shadowRadius = 2.5;
  _hintLabel.layer.shadowOffset = CGSizeMake(0, 1);
  [self addSubview:_hintLabel];

  [NSLayoutConstraint activateConstraints:@[
    [_pillStack.topAnchor constraintEqualToAnchor:self.topAnchor],
    [_pillStack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
    [_pillStack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
    [_hintLabel.topAnchor constraintEqualToAnchor:_pillStack.bottomAnchor constant:6],
    [_hintLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
    [_hintLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
  ]];
  [self updateSelectedIndex:2 lockArmed:NO];
  return self;
}

- (void)applyArrowAnimationsAtIndex:(NSInteger)index
{
  for (NSUInteger i = 0; i < _pills.count; i++) {
    UIImageView *left = _leftArrows[i];
    UIImageView *right = _rightArrows[i];
    [left.layer removeAllAnimations];
    [right.layer removeAllAnimations];
    left.alpha = 1.0;
    right.alpha = 1.0;
  }
  if (index < 0 || index >= (NSInteger)_pills.count || UIAccessibilityIsReduceMotionEnabled()) return;
  CAKeyframeAnimation *leftAnim = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
  leftAnim.values = @[@1.0, @0.25, @0.25, @1.0];
  leftAnim.keyTimes = @[@0.0, @0.45, @0.55, @1.0];
  leftAnim.duration = 0.72;
  leftAnim.repeatCount = HUGE_VALF;
  leftAnim.removedOnCompletion = NO;
  [_leftArrows[index].layer addAnimation:leftAnim forKey:@"orvexSpeedPulseLeft"];

  CAKeyframeAnimation *rightAnim = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
  rightAnim.values = @[@0.25, @1.0, @1.0, @0.25];
  rightAnim.keyTimes = @[@0.0, @0.45, @0.55, @1.0];
  rightAnim.duration = 0.72;
  rightAnim.repeatCount = HUGE_VALF;
  rightAnim.removedOnCompletion = NO;
  [_rightArrows[index].layer addAnimation:rightAnim forKey:@"orvexSpeedPulseRight"];
}

- (void)stopAnimations
{
  for (NSUInteger i = 0; i < _pills.count; i++) {
    [_leftArrows[i].layer removeAllAnimations];
    [_rightArrows[i].layer removeAllAnimations];
    _leftArrows[i].alpha = 1.0;
    _rightArrows[i].alpha = 1.0;
  }
}

- (void)updateSelectedIndex:(NSInteger)index lockArmed:(BOOL)lockArmed
{
  NSInteger clamped = MAX(0, MIN((NSInteger)_pills.count - 1, index));
  BOOL indexChanged = (_activeIndex != clamped);
  _activeIndex = clamped;
  _lockArmed = lockArmed;
  for (NSUInteger i = 0; i < _pills.count; i++) {
    BOOL active = ((NSInteger)i == clamped);
    UIView *pill = _pills[i];
    UILabel *label = _rateLabels[i];
    _arrowContainers[i].hidden = !active;
    if (active) {
      pill.backgroundColor = lockArmed
          ? [UIColor colorWithRed:0.18 green:0.48 blue:0.96 alpha:0.86]
          : [UIColor colorWithWhite:0.95 alpha:0.34];
      pill.layer.borderWidth = 1.0;
      pill.layer.borderColor = lockArmed
          ? [UIColor colorWithWhite:1.0 alpha:0.5].CGColor
          : [UIColor colorWithWhite:1.0 alpha:0.32].CGColor;
      label.textColor = UIColor.whiteColor;
      label.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightSemibold];
    } else {
      pill.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.68];
      pill.layer.borderWidth = 0.5;
      pill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
      label.textColor = [UIColor colorWithWhite:0.92 alpha:0.9];
      label.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightMedium];
    }
  }
  double chosenRate = _rates[clamped].doubleValue;
  _hintLabel.text = lockArmed ? [NSString stringWithFormat:@"松手锁定 %.3gx", chosenRate] : @"下滑锁定";
  _hintLabel.textColor = lockArmed
      ? [UIColor colorWithRed:0.48 green:0.82 blue:1.0 alpha:1.0]
      : [UIColor colorWithWhite:0.96 alpha:0.92];
  _hintLabel.font = [UIFont systemFontOfSize:12 weight:lockArmed ? UIFontWeightSemibold : UIFontWeightMedium];
  if (indexChanged || _leftArrows[clamped].layer.animationKeys.count == 0) {
    [self applyArrowAnimationsAtIndex:clamped];
  }
  [self invalidateIntrinsicContentSize];
}

@end

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
// One relay per exact player. Do not expose the VLC 3 notification-shaped
// state selector to VLC 4, which invokes the same selector with an integer.
@implementation OrvexModernProductionTransportRelay
- (void)mediaPlayerStateChanged:(VLCMediaPlayerState)state { self.onState(state); }
- (void)mediaPlayerTimeChanged:(NSNotification *)notification { self.onTime(notification); }
- (void)mediaPlayer:(VLCMediaPlayer *)player stoppingMedia:(VLCMedia *)media reason:(VLCMediaPlayerStoppingReason)reason
{ self.onStopping(player, media, reason); }
@end
#endif
