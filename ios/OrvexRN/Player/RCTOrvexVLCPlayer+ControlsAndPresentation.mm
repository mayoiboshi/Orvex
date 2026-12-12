#import "RCTOrvexVLCPlayer+Private.h"
#import "../OrvexMountedGlassView.h"
#import "../OrvexGlassTrace.h"
#import "../OrvexGesturePolicy.h"
#import <React/UIView+React.h>
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#include <algorithm>
#include <cmath>

using namespace facebook::react;

@implementation RCTOrvexVLCPlayer (ControlsAndPresentation)

- (UIVisualEffectView *)overlayButton:(NSString *)label symbol:(NSString *)symbol action:(SEL)action button:(UIButton *__strong *)outButton
{
  UIButton *button = nil;
  UIVisualEffectView *glass = [self glassButtonWithTitle:label button:&button];
  glass.translatesAutoresizingMaskIntoConstraints = YES;
  glass.layer.cornerRadius = 22;
  if (symbol.length) {
    [button setTitle:nil forState:UIControlStateNormal];
    [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    button.tintColor = UIColor.whiteColor;
  }
  [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
  if (outButton) *outButton = button;
  [_controlsContainer addSubview:glass];
  return glass;
}

- (void)buildControls
{
  _controlsContainer = [[OrvexFullscreenControlsContainer alloc] initWithFrame:self.bounds];
  _controlsContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  _controlsContainer.tintColor = UIColor.whiteColor;
  [self addSubview:_controlsContainer];
  _topScrimView = [[OrvexPlayerScrimView alloc] initWithTopAlpha:0.46 bottomAlpha:0.0];
  _bottomScrimView = [[OrvexPlayerScrimView alloc] initWithTopAlpha:0.0 bottomAlpha:0.58];
  [_controlsContainer addSubview:_topScrimView];
  [_controlsContainer addSubview:_bottomScrimView];
  _titleLabel = [UILabel new];
  _titleLabel.text = @"选择视频开始播放";
  _titleLabel.textColor = UIColor.whiteColor;
  _titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
  _titleLabel.textAlignment = NSTextAlignmentCenter;
  _titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
  _titleLabel.layer.shadowColor = UIColor.blackColor.CGColor;
  _titleLabel.layer.shadowOpacity = 0.8;
  _titleLabel.layer.shadowRadius = 3;
  [_controlsContainer addSubview:_titleLabel];
  _landscapeStatus = [OrvexLandscapeStatus new];
  _landscapeStatus.hidden = YES;
  [_controlsContainer addSubview:_landscapeStatus];
  _pickGlass = [self overlayButton:@"选择视频" symbol:@"folder" action:@selector(pickVideo) button:&_pickButton];
  _playGlass = [self overlayButton:@"播放" symbol:@"play.fill" action:@selector(togglePlayback) button:&_playButton];
  _playButton.enabled = NO;
  _fullscreenGlass = [self overlayButton:@"全屏" symbol:@"arrow.up.left.and.arrow.down.right" action:@selector(toggleFullscreen) button:&_fullscreenButton];
#if ORVEX_CANONICAL_ASS_MANUAL
  _canonicalPiPGlass = [self overlayButton:@"画中画" symbol:@"pip.enter"
      action:@selector(requestCanonicalPictureInPicture) button:&_canonicalPiPButton];
  _canonicalPiPGlass.hidden = YES;
  _canonicalPiPButton.enabled = NO;
  _canonicalPiPButton.accessibilityIdentifier = @"player-system-picture-in-picture";
  __weak RCTOrvexVLCPlayer *weakPiPHost = self;
  ((OrvexCanonicalASSDrawable *)_videoView).manualOfferChanged = ^{
    [weakPiPHost refreshCanonicalPictureInPictureButton];
  };
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
  _pipGlass = [self overlayButton:@"画中画" symbol:@"pip.enter"
      action:@selector(requestNativePictureInPicture) button:&_pipButton];
  _pipGlass.hidden = YES;
  _pipButton.enabled = NO;
  _pipButton.accessibilityIdentifier = @"player-native-pip";
#endif
  _episodesGlass = [self overlayButton:@"选集" symbol:@"list.bullet" action:@selector(showEpisodePicker) button:&_episodesButton];
  _previousGlass = [self overlayButton:@"上一集" symbol:@"backward.end.fill" action:@selector(previousEpisode) button:&_previousButton];
  _nextGlass = [self overlayButton:@"下一集" symbol:@"forward.end.fill" action:@selector(nextEpisode) button:&_nextButton];
  _backGlass = [self overlayButton:@"后退 10 秒" symbol:@"gobackward.10" action:@selector(skipBack) button:NULL];
  _forwardGlass = [self overlayButton:@"前进 10 秒" symbol:@"goforward.10" action:@selector(skipForward) button:NULL];
  _speedGlass = [self overlayButton:@"1×" symbol:nil action:@selector(showSpeedPopover) button:&_speedButton];
  _subtitleGlass = [self overlayButton:@"字幕" symbol:@"captions.bubble" action:@selector(showSubtitlePopover) button:NULL];
  _danmakuGlass = [self overlayButton:@"弹幕" symbol:@"bubble.left.and.bubble.right" action:@selector(showDanmakuPopover) button:&_danmakuButton];
  _castGlass = [self overlayButton:@"投屏" symbol:@"tv.badge.wifi" action:@selector(showCastPopover) button:&_castButton];
  _castButton.accessibilityIdentifier = @"player-dlna-cast";
  UILongPressGestureRecognizer *danmakuQuickLP = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(toggleDanmakuQuick:)];
  danmakuQuickLP.minimumPressDuration = 0.4;
  [_danmakuButton addGestureRecognizer:danmakuQuickLP];
  _audioGlass = [self overlayButton:@"音轨" symbol:@"waveform" action:@selector(showAudioPopover) button:NULL];
  _settingsGlass = [self overlayButton:@"播放设置" symbol:@"gearshape" action:@selector(showSettingsPopover) button:NULL];
  _fitGlass = [self overlayButton:@"画面适配" symbol:@"rectangle.expand.vertical" action:@selector(toggleVideoFit) button:NULL];
  _lockGlass = [self overlayButton:@"锁定控件" symbol:@"lock.open" action:@selector(toggleControlLock) button:&_lockButton];
  _portraitMoreGlass = [self overlayButton:@"播放选项" symbol:@"ellipsis" action:@selector(requestPortraitSettings) button:&_portraitMoreButton];
  UIButton *returnButton = nil;
  _portraitReturnGlass = [self overlayButton:@"返回" symbol:@"chevron.left" action:@selector(requestPortraitClose) button:&returnButton];
#if ORVEX_TEST_DIAGNOSTICS
  [(OrvexMountedGlassView *)_portraitReturnGlass setGlassTraceRole:OrvexGlassTraceReturn];
  [(OrvexMountedGlassView *)_portraitMoreGlass setGlassTraceRole:OrvexGlassTraceMore];
  [(OrvexMountedGlassView *)_playGlass setGlassTraceRole:OrvexGlassTracePlay];
  [(OrvexMountedGlassView *)_fullscreenGlass setGlassTraceRole:OrvexGlassTraceFullscreen];
#endif
  returnButton.accessibilityIdentifier = @"portrait-player-return";
  _portraitMoreButton.accessibilityIdentifier = @"portrait-player-more";
  _portraitProgressTrack = [UIView new];
  _portraitProgressTrack.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
  _portraitProgressTrack.userInteractionEnabled = NO;
  _portraitProgressTrack.accessibilityElementsHidden = YES;
  _portraitProgressFill = [UIView new];
  _portraitProgressFill.backgroundColor = [UIColor colorWithRed:40.0 / 255.0 green:88.0 / 255.0 blue:166.0 / 255.0 alpha:1.0];
  [_portraitProgressTrack addSubview:_portraitProgressFill];
  [self addSubview:_portraitProgressTrack];
  _overlayGlasses = @[_lockGlass, _pickGlass, _playGlass, _fullscreenGlass, _episodesGlass, _previousGlass, _nextGlass,
    _backGlass, _forwardGlass, _speedGlass, _danmakuGlass, _castGlass, _subtitleGlass, _audioGlass, _settingsGlass, _fitGlass,
    _portraitReturnGlass, _portraitMoreGlass];
  UIImageSymbolConfiguration *coreConfig = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold];
  UIImageSymbolConfiguration *playConfig = [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold];
  UIImageSymbolConfiguration *utilityConfig = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium];
  for (UIVisualEffectView *glass in @[_lockGlass, _pickGlass, _fullscreenGlass, _fitGlass, _castGlass, _portraitReturnGlass, _portraitMoreGlass]) {
    UIButton *btn = (UIButton *)glass.contentView.subviews.firstObject;
    if ([btn isKindOfClass:UIButton.class]) [btn setPreferredSymbolConfiguration:coreConfig forImageInState:UIControlStateNormal];
  }
  [_playButton setPreferredSymbolConfiguration:playConfig forImageInState:UIControlStateNormal];
  for (UIVisualEffectView *glass in @[_episodesGlass, _previousGlass, _nextGlass, _backGlass, _forwardGlass, _danmakuGlass, _subtitleGlass, _audioGlass, _settingsGlass]) {
    UIButton *btn = (UIButton *)glass.contentView.subviews.firstObject;
    if ([btn isKindOfClass:UIButton.class]) [btn setPreferredSymbolConfiguration:utilityConfig forImageInState:UIControlStateNormal];
  }
#if ORVEX_CANONICAL_ASS_MANUAL
  [_canonicalPiPButton setPreferredSymbolConfiguration:coreConfig forImageInState:UIControlStateNormal];
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
  [_pipButton setPreferredSymbolConfiguration:coreConfig forImageInState:UIControlStateNormal];
#endif
  _speedButton.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightSemibold];
  _timeline = [UISlider new];
  _timeline.minimumValue = 0; _timeline.maximumValue = 1;
  _timeline.accessibilityLabel = @"播放进度";
  _timeline.minimumTrackTintColor = UIColor.whiteColor;
  _timeline.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.35];
  UIGraphicsImageRenderer *thumbRenderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(6, 20)];
  UIImage *thumb = [thumbRenderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
    [UIColor.whiteColor setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(1, 1, 4, 18) cornerRadius:2] fill];
  }];
  [_timeline setThumbImage:thumb forState:UIControlStateNormal];
  [_timeline setThumbImage:thumb forState:UIControlStateHighlighted];
  [_timeline addTarget:self action:@selector(beginSeeking) forControlEvents:UIControlEventTouchDown];
  [_timeline addTarget:self action:@selector(seekToValue:) forControlEvents:UIControlEventValueChanged];
  [_timeline addTarget:self action:@selector(endSeeking) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
  [_controlsContainer addSubview:_timeline];
  _timeLabel = [UILabel new]; _durationLabel = [UILabel new];
  for (UILabel *label in @[_timeLabel, _durationLabel]) {
    label.text = @"00:00"; label.textColor = UIColor.whiteColor;
    label.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    label.textAlignment = NSTextAlignmentCenter;
    label.layer.shadowColor = UIColor.blackColor.CGColor;
    label.layer.shadowOpacity = 0.65;
    label.layer.shadowRadius = 4;
    label.layer.shadowOffset = CGSizeMake(0, 1);
    [_controlsContainer addSubview:label];
  }
  _seekTargetLabel = [UILabel new];
  _seekTargetLabel.textColor = UIColor.whiteColor;
  _seekTargetLabel.textAlignment = NSTextAlignmentCenter;
  _seekTargetLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
  _seekTargetLabel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.8];
  _seekTargetLabel.layer.cornerRadius = 10; _seekTargetLabel.clipsToBounds = YES;
  _seekTargetLabel.hidden = YES;
  _seekTargetLabel.accessibilityIdentifier = @"player-paused-seek-target";
  [_controlsContainer addSubview:_seekTargetLabel];
  _gestureFeedbackLabel = [UILabel new];
  _gestureFeedbackLabel.textColor = UIColor.whiteColor;
  _gestureFeedbackLabel.textAlignment = NSTextAlignmentCenter;
  _gestureFeedbackLabel.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightMedium];
  _gestureFeedbackLabel.numberOfLines = 1;
  _gestureFeedbackLabel.adjustsFontSizeToFitWidth = YES;
  _gestureFeedbackLabel.minimumScaleFactor = 0.75;
  _gestureFeedbackLabel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.78];
  _gestureFeedbackLabel.layer.cornerRadius = 10;
  _gestureFeedbackLabel.clipsToBounds = YES; _gestureFeedbackLabel.hidden = YES;
  [_controlsContainer addSubview:_gestureFeedbackLabel];
  _volumeFeedbackLabel = [UILabel new];
  _volumeFeedbackLabel.textColor = UIColor.whiteColor;
  _volumeFeedbackLabel.textAlignment = NSTextAlignmentCenter;
  _volumeFeedbackLabel.lineBreakMode = NSLineBreakByTruncatingTail;
  _volumeFeedbackLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
  _volumeFeedbackLabel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.86];
  _volumeFeedbackLabel.layer.cornerRadius = 19; _volumeFeedbackLabel.clipsToBounds = YES;
  _volumeFeedbackLabel.isAccessibilityElement = YES;
  _volumeFeedbackLabel.accessibilityTraits = UIAccessibilityTraitUpdatesFrequently;
  _volumeFeedbackLabel.hidden = YES;
  [self addSubview:_volumeFeedbackLabel];

  _skipIntroButton = [UIButton buttonWithType:UIButtonTypeSystem];
  _skipIntroButton.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.80];
  _skipIntroButton.layer.cornerRadius = 17.0;
  _skipIntroButton.layer.cornerCurve = kCACornerCurveContinuous;
  _skipIntroButton.layer.borderWidth = 0.5;
  _skipIntroButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
  _skipIntroButton.clipsToBounds = YES;
  _skipIntroButton.hidden = YES;
  _skipIntroButton.accessibilityIdentifier = @"player-skip-intro";
  UIButtonConfiguration *skipCfg = [UIButtonConfiguration plainButtonConfiguration];
  skipCfg.image = [UIImage systemImageNamed:@"forward.end.fill"];
  skipCfg.title = @"跳过片头";
  skipCfg.imagePadding = 6;
  skipCfg.imagePlacement = NSDirectionalRectEdgeTrailing;
  skipCfg.baseForegroundColor = UIColor.whiteColor;
  skipCfg.contentInsets = NSDirectionalEdgeInsetsMake(0, 12, 0, 12);
  _skipIntroButton.configuration = skipCfg;
  _skipIntroButton.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
  [_skipIntroButton addTarget:self action:@selector(skipIntroPressed) forControlEvents:UIControlEventTouchUpInside];
  [self addSubview:_skipIntroButton];

  _scrubPreviewEngine = [OrvexScrubPreviewEngine new];
  _scrubPreviewView = [[OrvexScrubPreviewView alloc] initWithFrame:CGRectMake(0, 0, 164, 118)];
  _scrubPreviewView.hidden = YES;
  _scrubPreviewView.accessibilityIdentifier = @"player-scrub-preview";
  [_controlsContainer addSubview:_scrubPreviewView];

  [self updateControlGlassEffects];
}

- (BOOL)usesPortraitChrome
{
  return _portraitChrome && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && !_isFullscreen;
}

- (void)requestPortraitClose
{
  if (self.portraitEdgeTransitionActive || ![self usesPortraitChrome] || !_playerVisible) return;
  _activeControlType = @"portraitNavigation";
  [self emitControlEvent:@"portraitActionRequested" requestId:@"" value:@"close" error:nil];
}

// Edge return delegates to the exact same close action/checkpoint as the button.
- (NSString *)portraitEdgeCloseIdentity
{
  if(![self usesPortraitChrome] || !_playerVisible || _player.media==nil || _sessionId.length==0 ||
      _isFullscreen || _isExitingFullscreen || _fullscreenController!=nil || _portraitSettingsOpen ||
      _controlPopover!=nil || _episodePickerOverlay!=nil || _isSeeking || self.window==nil || !_eventEmitter) return nil;
  return [NSString stringWithFormat:@"%lu:%@",(unsigned long)_viewGeneration,_sessionId];
}
- (void)requestPortraitEdgeCloseWithIdentity:(NSString *)identity
{
  NSString *current=[self portraitEdgeCloseIdentity];
  if(identity.length==0 || ![current isEqual:identity]) return;
  // Commit is the sole edge-transition caller allowed through the ordinary close path.
  BOOL edgeActive=self.portraitEdgeTransitionActive;
  self.portraitEdgeTransitionActive=NO;
  [self requestPortraitClose];
  self.portraitEdgeTransitionActive=edgeActive;
}
- (BOOL)portraitEdgeShouldPrecedeGesture:(UIGestureRecognizer *)gesture
{
  return gesture==_gesturePanRecognizer && [self portraitEdgeCloseIdentity]!=nil;
}

- (void)requestPortraitSettings
{
  if (![self usesPortraitChrome] || !_playerVisible || _player.media == nil) return;
  [_fullscreenHideTimer invalidate]; _fullscreenHideTimer = nil;
  _activeControlType = @"portraitNavigation";
  [self emitControlEvent:@"portraitActionRequested" requestId:@"" value:@"settings" error:nil];
}

- (void)updatePortraitPersistentChrome
{
  BOOL visible = [self usesPortraitChrome] && _playerVisible;
  _portraitProgressTrack.hidden = !visible || !_controlsContainer.hidden || _player.media == nil;
  _portraitProgressTrack.frame = CGRectMake(0, MAX(0, CGRectGetHeight(self.bounds) - 2), CGRectGetWidth(self.bounds), 2);
  double duration = MAX(0, _player.media.length.intValue);
  double progress = duration > 0 ? MAX(0.0, MIN(1.0, _player.time.intValue / duration)) : 0;
  _portraitProgressFill.frame = CGRectMake(0, 0, CGRectGetWidth(self.bounds) * progress, 2);
}

- (void)layoutOverlayControls
{
  UIView *popoverHost = _isFullscreen ? _fullscreenController.view : self;
  if (_controlPopover != nil && !CGSizeEqualToSize(_controlPopoverHostSize, popoverHost.bounds.size)) [self closeControlPopover];
  [self updatePortraitPersistentChrome];
  BOOL flatControls = _isFullscreen && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone;
  if (_flatFullscreenControls != flatControls) [self updateControlGlassEffects];
  BOOL portrait = [self usesPortraitChrome];
  UIColor *playedTrackColor = portrait ? _portraitProgressFill.backgroundColor : UIColor.whiteColor;
  if (![_timeline.minimumTrackTintColor isEqual:playedTrackColor]) _timeline.minimumTrackTintColor = playedTrackColor;
  CGFloat w = CGRectGetWidth(_controlsContainer.bounds), h = CGRectGetHeight(_controlsContainer.bounds);
  CGFloat inset = 12, bottom = MAX(4, h - (_isFullscreen ? 54 : 56));
  BOOL compact = w < 600;
  for (UIView *view in _controlsContainer.subviews) {
    if (view != _gestureFeedbackLabel && view != _seekTargetLabel &&
        view != _skipIntroButton && view != _scrubPreviewView) {
      view.hidden = _controlsLocked;
    }
  }
  _topScrimView.frame = CGRectMake(0, 0, w, portrait ? 72 : 88);
  _bottomScrimView.frame = CGRectMake(0, MAX(0, h - (portrait ? 76 : 124)), w, portrait ? 76 : 124);
  [_controlsContainer sendSubviewToBack:_bottomScrimView];
  [_controlsContainer sendSubviewToBack:_topScrimView];
  _portraitReturnGlass.hidden = YES;
  _portraitMoreGlass.hidden = YES;
  _lockGlass.hidden = !_isFullscreen;
  _lockGlass.frame = CGRectMake(inset, MAX(60, h / 2 - 22), 44, 44);
  _titleLabel.frame = CGRectMake(120, 10, MAX(0, w - 240), 28);
  _pickGlass.frame = CGRectMake(inset, 8, 44, 44);
  _fullscreenGlass.frame = CGRectMake(_isFullscreen ? inset : w - 56, 8, 44, 44);
  _pickGlass.hidden = _isFullscreen || _controlsLocked;
  _episodesGlass.hidden = _controlsLocked || !_isFullscreen || _episodeQueueItems.count < 1;
  if (_controlsLocked) _gestureFeedbackLabel.hidden = YES;
  _fitGlass.frame = CGRectMake(_isFullscreen ? w - 56 : w - 108, 8, 44, 44);
  // Landscape has two distinct rows: passive status first, unchanged buttons
  // below. The row shares the existing controls alpha/lock/auto-hide behavior.
  // During teardown _isFullscreen remains true until UIKit dismissal finishes.
  // Require the live fullscreen host, never an inline 16:9 reattachment.
  BOOL landscapeStatus = _isFullscreen && !_isExitingFullscreen && _fullscreenController != nil &&
      _controlsContainer.superview == _fullscreenController.view && w > h;
  CGFloat pipTopY = 8;
  _landscapeStatus.enabled = landscapeStatus && _playerVisible;
  _landscapeStatus.hidden = !landscapeStatus || _controlsLocked || _episodePickerOverlay != nil;
  if (landscapeStatus) {
    _landscapeStatus.frame = CGRectMake(0, 0, w, 24);
    CGPoint drawableCenter = [_videoView convertPoint:CGPointMake(CGRectGetMidX(_videoView.bounds), 0)
        toView:_controlsContainer];
    _landscapeStatus.drawableCenter = drawableCenter.x;
    _titleLabel.hidden = YES;
    OrvexLandscapeStatusGeometry geometry = OrvexLandscapeStatusLayout(w, drawableCenter.x, 60, 122);
    pipTopY = geometry.buttonY;
    _pickGlass.frame = CGRectMake(inset, geometry.buttonY, 44, 44);
    _fullscreenGlass.frame = CGRectMake(inset, geometry.buttonY, 44, 44);
    _fitGlass.frame = CGRectMake(w - 56, geometry.buttonY, 44, 44);
  }
  _timeLabel.frame = CGRectMake(inset, bottom - 44, 48, 40);
  _durationLabel.frame = CGRectMake(w - 60, bottom - 44, 48, 40);
  _timeline.frame = CGRectMake(64, bottom - 44, MAX(0, w - 128), 40);
  _seekTargetLabel.frame = CGRectMake(MAX(12, w / 2 - 125), compact ? 48 : bottom - 70, MIN(250, w - 24), 24);
  _seekTargetLabel.hidden = _pausedSeekTargetMs == nil || _controlsLocked || _episodePickerOverlay != nil;
  CGFloat centerY = compact ? bottom - 92 : bottom;
  CGFloat center = w / 2;
  _previousGlass.frame = CGRectMake(center - 140, centerY, 44, 44);
  _backGlass.frame = CGRectMake(center - 88, centerY, 44, 44);
  _playGlass.frame = CGRectMake(center - 36, centerY - 3, 72, 50);
  _playGlass.layer.cornerRadius = 25;
  _forwardGlass.frame = CGRectMake(center + 44, centerY, 44, 44);
  _nextGlass.frame = CGRectMake(center + 96, centerY, 44, 44);
  _episodesGlass.frame = CGRectMake(inset, bottom, 44, 44);
  _speedGlass.frame = CGRectMake(inset + 52, bottom, 48, 44);
  _danmakuGlass.frame = CGRectMake(w - 212, bottom, 44, 44);
  _subtitleGlass.frame = CGRectMake(w - 160, bottom, 44, 44);
  if (_danmakuHeatmapView != nil) {
    CGRect trackRect = [_timeline trackRectForBounds:_timeline.bounds];
    CGRect trackInControls = [_timeline convertRect:trackRect toView:_controlsContainer];
    if (CGRectGetWidth(trackInControls) > 20.0) {
      _danmakuHeatmapView.frame = CGRectMake(
          CGRectGetMinX(trackInControls),
          MAX(4.0, CGRectGetMinY(_timeline.frame) - 12.0),
          CGRectGetWidth(trackInControls),
          16.0);
    }
  }
  _audioGlass.frame = CGRectMake(w - 108, bottom, 44, 44);
  _settingsGlass.frame = CGRectMake(w - 56, bottom, 44, 44);
  [self layoutGestureFeedback];
  [self layoutSpeedBoostHUD];
  BOOL queue = _episodeQueueItems.count > 1 && [_episodeQueueSessionId isEqualToString:_sessionId];
  _previousButton.enabled = queue && _episodeQueueCurrentIndex > 0;
  _nextButton.enabled = queue && _episodeQueueCurrentIndex < (NSInteger)_episodeQueueItems.count - 1;
  _previousGlass.alpha = _previousButton.enabled ? 1 : 0.35;
  _nextGlass.alpha = _nextButton.enabled ? 1 : 0.35;
  [_speedButton setTitle:[NSString stringWithFormat:@"%@×", OrvexFormatRateValue(_player.rate > 0 ? _player.rate : 1)] forState:UIControlStateNormal];
  if (portrait) {
    for (UIView *view in @[_titleLabel, _pickGlass, _episodesGlass, _previousGlass, _nextGlass,
        _backGlass, _forwardGlass, _speedGlass, _danmakuGlass, _subtitleGlass, _audioGlass, _settingsGlass, _fitGlass, _lockGlass]) view.hidden = YES;
    _portraitReturnGlass.hidden = !_playerVisible;
    _portraitReturnGlass.frame = CGRectMake(8, 8, 44, 44);
    _portraitMoreGlass.hidden = NO;
    _portraitMoreGlass.frame = CGRectMake(MAX(0, w - 52), 8, 44, 44);
    _portraitMoreButton.enabled = _player.media != nil;
    CGFloat y = MAX(0, h - 48);
    CGFloat labelWidth = MIN(64, MAX(44, MAX([_timeLabel sizeThatFits:CGSizeMake(100, 44)].width,
        [_durationLabel sizeThatFits:CGSizeMake(100, 44)].width) + 4));
    _playGlass.frame = CGRectMake(4, y, 44, 44);
    _playGlass.layer.cornerRadius = 22;
    _timeLabel.frame = CGRectMake(52, y, labelWidth, 44);
    _fullscreenGlass.frame = CGRectMake(MAX(0, w - 48), y, 44, 44);
    _durationLabel.frame = CGRectMake(MAX(0, w - 52 - labelWidth), y, labelWidth, 44);
    _timeline.frame = CGRectMake(56 + labelWidth, y, MAX(0, w - 112 - 2 * labelWidth), 44);
    _seekTargetLabel.frame = CGRectMake(MAX(12, w / 2 - 125), MAX(54, y - 30), MIN(250, w - 24), 24);
    if (_player.media == nil) {
      // Home's empty-state import route opens this host before a source exists.
      // Keep the real document-picker action reachable, including after cancellation.
      _titleLabel.hidden = NO;
      _titleLabel.frame = CGRectMake(16, MAX(56, h / 2 - 32), MAX(0, w - 32), 28);
      if (_sourceOpeningPending) {
        _pickGlass.hidden = YES;
      } else {
        _pickGlass.hidden = NO;
        _pickGlass.frame = CGRectMake(MAX(8, w / 2 - 22), MAX(88, h / 2 + 4), 44, 44);
      }
      for (UIView *view in @[_playGlass, _timeLabel, _timeline, _durationLabel, _fullscreenGlass, _portraitMoreGlass, _bottomScrimView]) view.hidden = YES;
    }
  }
  [self updatePlaybackIcon];
  if (_episodePickerOverlay != nil) {
    for (UIView *view in @[_timeline, _timeLabel, _durationLabel, _previousGlass, _nextGlass, _backGlass, _forwardGlass,
        _playGlass, _episodesGlass, _speedGlass, _danmakuGlass, _subtitleGlass, _audioGlass, _settingsGlass, _fitGlass, _lockGlass,
        _topScrimView, _bottomScrimView]) view.hidden = YES;
  }
  [self updateDanmakuVisibilityAndChrome];
  [self updateStatsHUDVisibilityAndTimer];
  [self layoutSkipIntroButton];
  if (_isSeeking && !_controlsLocked && _episodePickerOverlay == nil) {
    [_controlsContainer bringSubviewToFront:_scrubPreviewView];
  } else {
    _scrubPreviewView.hidden = YES;
  }
#if ORVEX_CANONICAL_ASS_MANUAL
  UIEdgeInsets safe = _controlsContainer.safeAreaInsets;
  // Existing chrome owns the first top-right row (fit/fullscreen/menu).
  _canonicalPiPGlass.frame = CGRectMake(MAX(0, w-safe.right-56), MAX(52, safe.top+48), 44, 44);
  [self refreshCanonicalPictureInPictureButton];
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
  if (portrait) {
    _pipGlass.frame = CGRectMake(MAX(0, w - 104), 8, 44, 44);
  } else {
    _pipGlass.frame = CGRectMake(_isFullscreen ? w - 108 : w - 160, pipTopY, 44, 44);
  }
  [self refreshNativePiPButton];
#endif
  _castGlass.hidden = _controlsLocked || _episodePickerOverlay != nil || _player.media == nil;
  _castButton.enabled = _player.media != nil;
  if (!_castGlass.hidden) {
    BOOL pipVisible = !_pipGlass.hidden;
    if (portrait) {
      CGFloat castX = pipVisible ? MAX(0, w - 156) : MAX(0, w - 104);
      _castGlass.frame = CGRectMake(castX, 8, 44, 44);
    } else {
      CGFloat castX = _isFullscreen ? (pipVisible ? w - 160 : w - 108) : (pipVisible ? w - 212 : w - 160);
      _castGlass.frame = CGRectMake(castX, pipTopY, 44, 44);
    }
  }
}

#if ORVEX_NATIVE_PIP_DRAWABLE
- (void)refreshNativePiPButton
{
  OrvexNativePiPDrawable *drawable = [_videoView isKindOfClass:OrvexNativePiPDrawable.class]
      ? (OrvexNativePiPDrawable *)_videoView : nil;
  BOOL allowed = _playerVisible && !_controlsLocked && _player.media != nil && !_castActive &&
      !_isExitingFullscreen && _episodePickerOverlay == nil && _controlPopover == nil &&
      !_portraitSettingsOpen && _documentPickerPurpose == OrvexDocumentPickerPurposeNone;
  BOOL show = allowed && drawable != nil && drawable.pipReady && !drawable.pipActive;
  _pipGlass.hidden = !show;
  _pipButton.enabled = show;
}

- (void)handleNativePiPStateChangedReady:(__unused BOOL)ready active:(BOOL)active
{
  BOOL wasActive = _nativePiPWasActive;
  _nativePiPWasActive = active;
  [self refreshNativePiPButton];
  [self updateDanmakuVisibilityAndChrome];
  [self updateStatsHUDVisibilityAndTimer];
  if (wasActive && !active) {
    [self resetTapTransportFeedback];
    [self cancelActiveGestureRestoringRate:NO];
    _videoView.userInteractionEnabled = YES;
    [self updateTouchGestureAvailability];
    [self updatePlaybackIcon];
    [self setNeedsLayout];
    [self layoutOverlayControls];
    if (_isFullscreen) {
      [self showFullscreenControlsAndScheduleHide];
    } else if (_playerVisible) {
      [self showInlineControlsAndScheduleHide];
    }
  }
}

- (void)requestNativePictureInPicture
{
  OrvexNativePiPDrawable *drawable = [_videoView isKindOfClass:OrvexNativePiPDrawable.class]
      ? (OrvexNativePiPDrawable *)_videoView : nil;
  if (drawable == nil || _controlsLocked || _player.media == nil) return;
  if ([drawable beginNativePictureInPicture]) {
    if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  }
  [self refreshNativePiPButton];
}
#endif

#if ORVEX_CANONICAL_ASS_MANUAL
- (BOOL)canonicalPictureInPictureControlsAllowed
{
  return _playerVisible && !_controlsLocked && !_isExitingFullscreen &&
      !_episodePickerOverlay && !_controlPopover && !_portraitSettingsOpen &&
      _documentPickerPurpose == OrvexDocumentPickerPurposeNone;
}
- (void)refreshCanonicalPictureInPictureButton
{
  BOOL controlsAllowed = [self canonicalPictureInPictureControlsAllowed];
  BOOL ready = controlsAllowed &&
      [(OrvexCanonicalASSDrawable *)_videoView canOfferManualPictureInPicture];
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
  // In the diagnostic candidate the dim icon remains a status control,
  // but only the original verified path may issue playback start.
  BOOL statusAvailable = controlsAllowed && _player.media != nil && !_naturalEndReached;
  _canonicalPiPGlass.hidden = !statusAvailable;
  _canonicalPiPGlass.alpha = ready ? 1.0 : 0.58;
  _canonicalPiPButton.enabled = statusAvailable;
  _canonicalPiPButton.accessibilityLabel = ready ? @"画中画" : @"画中画暂不可用";
  _canonicalPiPButton.accessibilityHint = ready ? nil : @"点按查看原因";
#else
  _canonicalPiPGlass.hidden = !ready;
  _canonicalPiPButton.enabled = ready;
#endif
}
- (void)requestCanonicalPictureInPicture
{
  if ([self canonicalPictureInPictureControlsAllowed]) {
    OrvexCanonicalASSDrawable *view = (OrvexCanonicalASSDrawable *)_videoView;
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
    if (_player.media && !_naturalEndReached) {
      // Only the original proof-bound request may trigger AVKit; raced-out
      // readiness falls back to the same local status instead.
      if (![view canOfferManualPictureInPicture] || ![view requestManualPictureInPicture]) {
        NSString *reason = nil;
        NSString *code = nil;
        id modes = [NSBundle.mainBundle objectForInfoDictionaryKey:@"UIBackgroundModes"];
        if (!_player.media.url.isFileURL) {
          reason = @"当前来源不是本地视频"; code = @"A01/R00";
        } else if (![modes isKindOfClass:NSArray.class] || ![modes containsObject:@"audio"]) {
          reason = @"此版本未配置后台音频"; code = @"A02/R00";
        } else {
          reason = [view manualPictureInPictureDiagnosticStatus:&code];
        }
        UIWindow *window = view.window;
        UIViewController *presenter = window.rootViewController;
        while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed)
          presenter = presenter.presentedViewController;
        if (reason.length && code.length && window.isKeyWindow &&
            window.windowScene.activationState == UISceneActivationStateForegroundActive &&
            presenter.viewIfLoaded.window == window && !presenter.presentedViewController &&
            ![presenter isKindOfClass:UIAlertController.class]) {
          NSString *message = [NSString stringWithFormat:@"%@\n%@", reason, code];
          UIAlertController *status = [UIAlertController alertControllerWithTitle:@"画中画暂不可用"
              message:message preferredStyle:UIAlertControllerStyleAlert];
          [status addAction:[UIAlertAction actionWithTitle:@"复制状态码" style:UIAlertActionStyleDefault
              handler:^(__unused UIAlertAction *action){ UIPasteboard.generalPasteboard.string = code; }]];
          [status addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
          [presenter presentViewController:status animated:YES completion:nil];
        }
      }
    }
#else
    [view requestManualPictureInPicture];
#endif
  }
  [self refreshCanonicalPictureInPictureButton];
}
#endif
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
- (void)revokeCanonicalPictureInPictureForSubtitleMutation
{
  [(OrvexCanonicalASSDrawable *)_videoView invalidateManualPictureInPictureForSeek:_canonicalASSSeek];
}
#endif

- (void)updatePlaybackIcon
{
  BOOL effectivePlaying = _castActive
      ? ([OrvexDLNACastManager sharedManager].state == OrvexDLNACastStatePlaying)
      : _player.isPlaying;
  [_playButton setTitle:nil forState:UIControlStateNormal];
  [_playButton setImage:[UIImage systemImageNamed:effectivePlaying ? @"pause.fill" : @"play.fill"] forState:UIControlStateNormal];
  _playButton.accessibilityLabel = effectivePlaying ? @"暂停" : @"播放";
#if ORVEX_NATIVE_PIP_DRAWABLE
  BOOL playingNow = _player.isPlaying;
  if (_pipLastObservedPlaying != playingNow) {
    _pipLastObservedPlaying = playingNow;
    if ([_videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
      [(OrvexNativePiPDrawable *)_videoView invalidatePlaybackState];
    }
  }
#endif
}

- (void)toggleControlLock
{
  [self resetTapTransportFeedback];
  [self closeControlPopover];
  _controlsLocked = !_controlsLocked;
  [self cancelActiveGestureRestoringRate:YES];
  [_lockButton setImage:[UIImage systemImageNamed:_controlsLocked ? @"lock.fill" : @"lock.open"] forState:UIControlStateNormal];
  _lockButton.accessibilityLabel = _controlsLocked ? @"解锁控件" : @"锁定控件";
  [self updateTouchGestureAvailability];
  [self layoutOverlayControls];
  [self showFullscreenControlsAndScheduleHide];
}

- (UIVisualEffectView *)glassButtonWithTitle:(NSString *)title button:(UIButton **)buttonOut
{
  UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
  button.translatesAutoresizingMaskIntoConstraints = NO;
  button.accessibilityLabel = title;
  [button setTitle:title forState:UIControlStateNormal];
  [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
  button.tintColor = UIColor.whiteColor;
  button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];

  OrvexMountedGlassView *glass = [OrvexMountedGlassView new];
  glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
  glass.tintColor = UIColor.whiteColor;
  glass.translatesAutoresizingMaskIntoConstraints = NO;
  glass.effect = nil;
  glass.backgroundColor = UIColor.clearColor;
  glass.clipsToBounds = NO;
  button.layer.shadowColor = UIColor.blackColor.CGColor;
  button.layer.shadowOpacity = 0.65;
  button.layer.shadowRadius = 4;
  button.layer.shadowOffset = CGSizeMake(0, 1);
  [glass.contentView addSubview:button];
  [NSLayoutConstraint activateConstraints:@[
    [button.leadingAnchor constraintEqualToAnchor:glass.contentView.leadingAnchor constant:0],
    [button.trailingAnchor constraintEqualToAnchor:glass.contentView.trailingAnchor constant:0],
    [button.topAnchor constraintEqualToAnchor:glass.contentView.topAnchor constant:0],
    [button.bottomAnchor constraintEqualToAnchor:glass.contentView.bottomAnchor constant:0],
  ]];
  *buttonOut = button;
  return glass;
}

- (void)subtitleTransparencyChanged:(NSNotification *)notification
{
  if (_controlPopover == nil) return; // Updates subtitlePanel and unified player popovers
  // Refresh both already-open surfaces without recreating rows or scan context.
  [self updateControlGlass:_controlPopoverGlass];
  [self updateControlGlass:_subtitleChildGlass];
}

- (void)updateControlGlassEffects
{
  _flatFullscreenControls = _isFullscreen && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone;
  for (UIVisualEffectView *glass in _overlayGlasses) [self updateControlGlass:glass];
#if ORVEX_CANONICAL_ASS_MANUAL
  [self updateControlGlass:_canonicalPiPGlass];
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
  [self updateControlGlass:_pipGlass];
#endif
  [self updateControlGlass:_controlPopoverGlass];
  [self updateControlGlass:_subtitleChildGlass];
}

- (void)updateControlGlass:(UIVisualEffectView *)glass
{
  if (glass == nil) return;
  if (glass == _controlPopoverGlass || glass == _subtitleChildGlass) {
    BOOL opaque = _reduceTransparency || UIAccessibilityIsReduceTransparencyEnabled();
    BOOL clearMaterial = NO;
    if (@available(iOS 26.0, *)) clearMaterial = !opaque;
    glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    if (opaque || glass.effect == nil) {
      glass.effect = opaque ? nil : (glass == _subtitleChildGlass ? OrvexSubtitleChildGlassEffect() : OrvexSubtitleGlassEffect());
    }
    glass.backgroundColor = opaque ? UIColor.secondarySystemGroupedBackgroundColor : UIColor.clearColor;
    [glass.contentView layoutIfNeeded];
    OrvexSubtitleGlyphContrast(glass.contentView, clearMaterial);
    return;
  }
  glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
  glass.effect = nil;
  glass.backgroundColor = UIColor.clearColor;
  glass.clipsToBounds = NO;
  for (UIView *subview in glass.contentView.subviews) {
    subview.layer.shadowColor = UIColor.blackColor.CGColor;
    subview.layer.shadowOpacity = 0.65;
    subview.layer.shadowRadius = 4;
    subview.layer.shadowOffset = CGSizeMake(0, 1);
  }
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  if ([self phoneVolumeObservationAllowed]) [self startSystemVolumeObservation];
  else {
    [self stopSystemVolumeObservation];
    [self hideVolumeFeedback];
    _skipIntroButton.hidden = YES;
    [self cancelActiveGestureRestoringRate:YES];
  }
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  if (!_isFullscreen && !CGSizeEqualToSize(_gestureLayoutSize, self.bounds.size)) {
    [self resetTapTransportFeedback];
    _gestureLayoutSize = self.bounds.size;
    [self cancelActiveGestureRestoringRate:YES];
    [self hideVolumeFeedback];
  }
  if (_isFullscreen) [self layoutVolumeFeedback];
  if (_videoView.superview == self && !_isFullscreen) {
    CGRect previousVideoBounds = _videoView.bounds;
    _videoView.frame = self.bounds;
    _controlsContainer.frame = self.bounds;
    [self bringSubviewToFront:_videoView];
    if (_danmakuOverlayView != nil && !_danmakuOverlayView.hidden) {
      _danmakuOverlayView.frame = self.bounds;
      [self bringSubviewToFront:_danmakuOverlayView];
    }
    if (_castRemoteOverlayView != nil && !_castRemoteOverlayView.hidden) {
      _castRemoteOverlayView.frame = self.bounds;
      [self bringSubviewToFront:_castRemoteOverlayView];
    }
    if (_statsHUDView != nil && !_statsHUDView.hidden) {
      CGFloat hudW = MIN(308.0, MAX(230.0, CGRectGetWidth(self.bounds) - 24.0));
      CGFloat hudY = MAX(60.0, self.safeAreaInsets.top + 60.0);
      _statsHUDView.frame = CGRectMake(12.0, hudY, hudW, 92.0);
      [self bringSubviewToFront:_statsHUDView];
    }
    [self bringSubviewToFront:_controlsContainer];
    [self bringSubviewToFront:_portraitProgressTrack];
    if (_controlPopover != nil) [self bringSubviewToFront:_controlPopover];
    _videoView.userInteractionEnabled = YES;
    [self updateTouchGestureAvailability];
    if (_playerVisible && _player.media != nil) [self ensureSystemVolumeViewAttached];
    if (!CGRectEqualToRect(previousVideoBounds, _videoView.bounds) &&
        _player.media != nil) {
      if ([_currentFit isEqualToString:@"fill"]) [self applyFit:@"fill" requestId:nil];
      else if ([_currentFit isEqualToString:@"stretch"]) [self applyFit:@"stretch" requestId:nil];
    }
  }
  [self layoutOverlayControls];
  if (!_isFullscreen) {
    // Inline layout raises the drawable and controls. Restore the feedback
    // above them last, otherwise a level update can bury it behind the video.
    [self layoutVolumeFeedback];
    if (_controlPopover != nil) [self bringSubviewToFront:_controlPopover];
  }
}

- (void)toggleFullscreen
{
  if (_isFullscreen) {
    [self exitFullscreenAnimated:YES notify:YES];
  } else {
    [self enterFullscreen];
  }
}

- (void)enterFullscreen
{
  if (self.portraitEdgeTransitionActive || _isFullscreen || _player.media == nil) return;
  UIViewController *presenter = [self topViewController];
  UIWindowScene *scene = self.window.windowScene;
  if (presenter == nil || presenter.presentedViewController != nil ||
      presenter.isBeingPresented || presenter.isBeingDismissed || scene == nil) return;

  _orientationBeforeFullscreen = scene.effectiveGeometry.interfaceOrientation;
  _portraitFullscreenTransition = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone &&
      _portraitChrome && _orientationBeforeFullscreen == UIInterfaceOrientationPortrait;
  _portraitReturnProjection=nil;
  if(_portraitFullscreenTransition && [_currentFit isEqualToString:@"full"] && !UIAccessibilityIsReduceMotionEnabled()) {
    _portraitReturnProjection=[OrvexPortraitReturnProjection capturePlayer:self];
    _portraitReturnSession=[_sessionId copy]; _portraitReturnGeneration=_viewGeneration;
  }
  _fullscreenController = [OrvexFullscreenViewController new];
  if (_portraitFullscreenTransition) {
    // UIKit chooses the destination orientation as part of presentation, not as a
    // second rotation after an empty portrait full-screen controller appeared.
    _fullscreenController.orientationMask = UIInterfaceOrientationMaskLandscape;
    _fullscreenController.entryOrientation = UIInterfaceOrientationLandscapeRight;
    _fullscreenController.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
  }
  _fullscreenController.modalPresentationStyle = UIModalPresentationFullScreen;
  _fullscreenController.view.backgroundColor = UIColor.blackColor;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  _fullscreenController.layoutDidChange = ^{
    [weakSelf fullscreenLayoutDidChange];
  };
  _fullscreenController.episodePickerEscapeHandler = ^{
    [weakSelf closeEpisodePickerOverlay];
    [weakSelf closeControlPopover];
  };
  [self cancelActiveGestureRestoringRate:YES];
  [self resetTapTransportFeedback];
  _isFullscreen = YES;
  [self updatePortraitPersistentChrome];
  _isExitingFullscreen = NO;
  _fullscreenExitPending = NO;
  _fullscreenPresented = NO;
  _fullscreenAnnounced = NO;
  [_fullscreenButton setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
  _fullscreenButton.accessibilityLabel = @"退出全屏";

  _fullscreenTapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleFullscreenVideoTap:)];
  _fullscreenTapRecognizer.cancelsTouchesInView = NO;
  _fullscreenTapRecognizer.numberOfTapsRequired = 1;
  [_videoView addGestureRecognizer:_fullscreenTapRecognizer];
  [_fullscreenTapRecognizer requireGestureRecognizerToFail:_gestureDoubleTapRecognizer];
  [self updateTouchGestureAvailability];

  OrvexFullscreenViewController *fullscreenController = _fullscreenController;
  UIInterfaceOrientation entrySourceOrientation = _orientationBeforeFullscreen;
  BOOL padFullscreenTransition = (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad);
  if (_portraitFullscreenTransition) [self attachFullscreenContent];
  else if (padFullscreenTransition) [self attachFullscreenContent];
  [presenter presentViewController:fullscreenController animated:!padFullscreenTransition completion:^{
    RCTOrvexVLCPlayer *strongSelf = weakSelf;
    if (strongSelf == nil) {
      // Presentation may itself rotate; restore the origin even if the player died.
      [fullscreenController dismissViewControllerAnimated:NO completion:^{
        OrvexRequestSceneOrientation(scene, entrySourceOrientation);
      }];
      return;
    }
    if (strongSelf->_fullscreenController != fullscreenController) return;
    strongSelf->_fullscreenPresented = YES;
    if (strongSelf->_fullscreenExitPending) {
      [strongSelf exitFullscreenAnimated:NO notify:NO];
      return;
    }
    if (!strongSelf->_portraitFullscreenTransition &&
        strongSelf->_videoView.superview != fullscreenController.view) {
      [strongSelf attachFullscreenContent];
    }
    if ([strongSelf phoneVolumeObservationAllowed]) {
      [strongSelf ensureSystemVolumeViewAttached];
    }
    // Portrait-origin iPhone full screen stays landscape until its explicit exit.
    // Other entry modes keep their original unrestricted controller policy.
    [strongSelf updateEpisodePickerButton];
    [strongSelf emitFullscreenChanged:YES];
    strongSelf->_fullscreenAnnounced = YES;
    [strongSelf showFullscreenControlsAndScheduleHide];
    if (!padFullscreenTransition && (!strongSelf->_portraitFullscreenTransition ||
        !UIInterfaceOrientationIsLandscape(scene.effectiveGeometry.interfaceOrientation))) {
      // Single recovery request only if UIKit ignored the preferred entry geometry.
      // A denial leaves the live player reachable; never re-present or retry in a loop.
      [strongSelf requestLandscapeForScene:scene];
    }
  }];
}

- (void)attachFullscreenContent
{
  UIViewController *controller = _fullscreenController;
  if (controller == nil) return;
  if (_controlsContainer.superview == self) {
    // Reset only when crossing from inline; reattaching an existing fullscreen
    // host during transition recovery must retain its established fade state.
    _fullscreenControlsAnimationGeneration += 1;
    [_controlsContainer.layer removeAllAnimations];
    [UIView performWithoutAnimation:^{
      self->_controlsContainer.hidden = NO;
      self->_controlsContainer.alpha = 1;
    }];
  }
  UIView *host = controller.view;
  [_fullscreenConstraints enumerateObjectsUsingBlock:^(NSLayoutConstraint *constraint, NSUInteger index, BOOL *stop) {
    constraint.active = NO;
  }];
  _fullscreenConstraints = nil;
  [_videoView removeFromSuperview];
  [_danmakuOverlayView removeFromSuperview];
  [_castRemoteOverlayView removeFromSuperview];
  [_controlsContainer removeFromSuperview];
  [_statsHUDView removeFromSuperview];
  _videoView.translatesAutoresizingMaskIntoConstraints = NO;
  _danmakuOverlayView.translatesAutoresizingMaskIntoConstraints = NO;
  _castRemoteOverlayView.translatesAutoresizingMaskIntoConstraints = NO;
  _controlsContainer.translatesAutoresizingMaskIntoConstraints = NO;
  _statsHUDView.translatesAutoresizingMaskIntoConstraints = NO;
  [host addSubview:_videoView];
  if (_danmakuOverlayView != nil) [host addSubview:_danmakuOverlayView];
  if (_castRemoteOverlayView != nil) [host addSubview:_castRemoteOverlayView];
  if (_statsHUDView != nil) [host addSubview:_statsHUDView];
  [host addSubview:_controlsContainer];
  UILayoutGuide *safeArea = host.safeAreaLayoutGuide;
  NSMutableArray<NSLayoutConstraint *> *constraints = [@[
    [_videoView.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
    [_videoView.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
    [_videoView.topAnchor constraintEqualToAnchor:host.topAnchor],
    [_videoView.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    [_controlsContainer.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor],
    [_controlsContainer.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor],
    [_controlsContainer.topAnchor constraintEqualToAnchor:safeArea.topAnchor],
    [_controlsContainer.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
  ] mutableCopy];
  if (_danmakuOverlayView != nil) {
    [constraints addObjectsFromArray:@[
      [_danmakuOverlayView.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
      [_danmakuOverlayView.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
      [_danmakuOverlayView.topAnchor constraintEqualToAnchor:safeArea.topAnchor],
      [_danmakuOverlayView.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    ]];
  }
  if (_castRemoteOverlayView != nil) {
    [constraints addObjectsFromArray:@[
      [_castRemoteOverlayView.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
      [_castRemoteOverlayView.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
      [_castRemoteOverlayView.topAnchor constraintEqualToAnchor:host.topAnchor],
      [_castRemoteOverlayView.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    ]];
  }
  if (_statsHUDView != nil) {
    [constraints addObjectsFromArray:@[
      [_statsHUDView.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor constant:14.0],
      [_statsHUDView.topAnchor constraintEqualToAnchor:safeArea.topAnchor constant:80.0],
      [_statsHUDView.widthAnchor constraintEqualToConstant:308.0],
    ]];
  }
  _fullscreenConstraints = constraints;
  [NSLayoutConstraint activateConstraints:_fullscreenConstraints];
  [host bringSubviewToFront:_controlsContainer];
  [self syncDanmakuPlaybackForceSeek:NO];
  [self updateStatsHUDVisibilityAndTimer];
  [host layoutIfNeeded];
  _videoView.transform = CGAffineTransformIdentity;
  [_videoView setNeedsLayout];
  [_videoView layoutIfNeeded];
  [self layoutOverlayControls];
  OrvexRefreshManagedGlassDescendants(self->_controlsContainer);
  [self layoutVolumeFeedback];
  [self layoutSkipIntroButton];
  _lastFullscreenVideoSize = host.bounds.size;
#if ORVEX_TEST_DIAGNOSTICS
  OrvexTraceManagedGlassDescendants(_controlsContainer, OrvexGlassTraceAttach, nullptr);
  OrvexGlassTraceFlush();
#endif
}

- (void)restoreContentToHost
{
  _landscapeStatus.enabled = NO;
  _landscapeStatus.hidden = YES;
  _controlsLocked = NO;
  [self closeControlPopover];
  _fullscreenControlsAnimationGeneration += 1;
  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  [_controlsContainer.layer removeAllAnimations];
  [UIView performWithoutAnimation:^{
    self->_controlsContainer.hidden = NO;
    self->_controlsContainer.alpha = 1;
  }];
  _controlsContainer.userInteractionEnabled = YES;
  _controlsContainer.accessibilityElementsHidden = NO;
  [self restoreBrightness];
  [_fullscreenConstraints enumerateObjectsUsingBlock:^(NSLayoutConstraint *constraint, NSUInteger index, BOOL *stop) {
    constraint.active = NO;
  }];
  _fullscreenConstraints = nil;
  [_videoView removeGestureRecognizer:_fullscreenTapRecognizer];
  _fullscreenTapRecognizer = nil;
  [_videoView removeFromSuperview];
  [_danmakuOverlayView removeFromSuperview];
  [_castRemoteOverlayView removeFromSuperview];
  [_controlsContainer removeFromSuperview];
  [_statsHUDView removeFromSuperview];
  _videoView.translatesAutoresizingMaskIntoConstraints = YES;
  _danmakuOverlayView.translatesAutoresizingMaskIntoConstraints = YES;
  _castRemoteOverlayView.translatesAutoresizingMaskIntoConstraints = YES;
  _controlsContainer.translatesAutoresizingMaskIntoConstraints = YES;
  _statsHUDView.translatesAutoresizingMaskIntoConstraints = YES;
  _videoView.transform = CGAffineTransformIdentity;
  _videoView.frame = self.bounds;
  _danmakuOverlayView.frame = self.bounds;
  _castRemoteOverlayView.frame = self.bounds;
  _controlsContainer.frame = self.bounds;
  _statsHUDView.frame = CGRectMake(12.0, MAX(60.0, self.safeAreaInsets.top + 60.0),
                                   MIN(308.0, MAX(230.0, CGRectGetWidth(self.bounds) - 24.0)), 92.0);
  [self addSubview:_videoView];
  if (_danmakuOverlayView != nil) [self addSubview:_danmakuOverlayView];
  if (_castRemoteOverlayView != nil) [self addSubview:_castRemoteOverlayView];
  if (_statsHUDView != nil) [self addSubview:_statsHUDView];
  [self addSubview:_controlsContainer];
  [self syncDanmakuPlaybackForceSeek:NO];
  [self updateStatsHUDVisibilityAndTimer];
  [self layoutVolumeFeedback];
  [self layoutSkipIntroButton];
  _videoView.userInteractionEnabled = YES;
  [self updateTouchGestureAvailability];
  [_fullscreenButton setImage:[UIImage systemImageNamed:@"arrow.up.left.and.arrow.down.right"] forState:UIControlStateNormal];
  _fullscreenButton.accessibilityLabel = @"全屏";
  _episodesGlass.hidden = YES;
  _episodesButton.enabled = NO;
  [self setNeedsLayout];
  [self layoutIfNeeded];
  [_videoView setNeedsLayout];
  [_videoView layoutIfNeeded];
  [self layoutOverlayControls];
  OrvexRefreshManagedGlassDescendants(self->_controlsContainer);
#if ORVEX_TEST_DIAGNOSTICS
  OrvexTraceManagedGlassDescendants(_controlsContainer, OrvexGlassTraceReturnHost, nullptr);
  OrvexGlassTraceFlush();
#endif
}

- (void)discardPortraitReturnProjection
{
  // Privacy/lifecycle boundary: no retained visual content after background/source changes.
  if(_portraitReturnAbort) _portraitReturnAbort();
  [_portraitReturnProjection.snapshot removeFromSuperview];
  _portraitReturnProjection=nil; _portraitReturnSession=nil;
}

- (BOOL)beginProjectedPortraitReturn:(OrvexFullscreenViewController *)controller
                              scene:(UIWindowScene *)scene finish:(dispatch_block_t)finishExit
{
  OrvexPortraitReturnProjection *source=_portraitReturnProjection;
  UIWindow *window=controller.view.window;
  CGSize mediaSize=_player.videoSize;
  if(!source||source.window!=window||!window||scene.activationState!=UISceneActivationStateForegroundActive||
      _viewGeneration!=_portraitReturnGeneration||![_sessionId isEqual:_portraitReturnSession]||
      ![source contentUnchanged]||![_currentFit isEqual:@"full"]||UIAccessibilityIsReduceMotionEnabled()||
      controller.transitionCoordinator||!std::isfinite(mediaSize.width)||!std::isfinite(mediaSize.height)||mediaSize.width<=0||mediaSize.height<=0) return NO;
  CGSize frozenSize=_videoView.bounds.size;
  CGRect visibleSource=AVMakeRectWithAspectRatioInsideRect(mediaSize,_videoView.bounds);
  CGRect visibleTarget=AVMakeRectWithAspectRatioInsideRect(mediaSize,source.stageRect);
  CGFloat scale=visibleTarget.size.width/visibleSource.size.width;
  if(frozenSize.width<=0||frozenSize.height<=0||!std::isfinite(scale)||scale<=0) return NO;
  _danmakuOverlayView.hidden = YES;
  [_danmakuOverlayView pauseRendering];
  NSUInteger attempt=++_portraitReturnAttempt, generation=_viewGeneration;
  NSString *session=[_sessionId copy];
  VLCMediaPlayer *player=_player; UIView *video=_videoView;
  UIView *cover=[[UIView alloc] initWithFrame:controller.view.bounds];
  cover.backgroundColor=UIColor.blackColor; cover.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
  cover.accessibilityElementsHidden=YES;
  [controller.view addSubview:cover]; _portraitReturnCover=cover;
  UIView *raster=source.snapshot; raster.frame=source.snapshotRect; raster.hidden=YES; [cover addSubview:raster];
  CGRect videoFrame=[video convertRect:visibleSource toView:cover];
  UIView *projection=[[UIView alloc] initWithFrame:videoFrame]; projection.clipsToBounds=YES; projection.userInteractionEnabled=NO;
  [cover addSubview:projection];
  [NSLayoutConstraint deactivateConstraints:_fullscreenConstraints]; _fullscreenConstraints=nil;
  controller.layoutDidChange=nil; controller.rotationCompletion=nil;
  video.translatesAutoresizingMaskIntoConstraints=YES; [projection addSubview:video];
  video.center=CGPointMake(frozenSize.width/2-visibleSource.origin.x,frozenSize.height/2-visibleSource.origin.y);
  __weak RCTOrvexVLCPlayer *weakSelf=self;
  __weak OrvexFullscreenViewController *weakController=controller;
  __block BOOL finished=NO, dismissing=NO, revealed=NO, rotating=NO;
  __block id<UIViewControllerTransitionCoordinator> activeCoordinator=nil;
  BOOL (^current)(void)=^BOOL{
    RCTOrvexVLCPlayer *owner=weakSelf;
    return owner&&owner->_fullscreenController==weakController&&owner->_portraitReturnAttempt==attempt&&
        owner->_viewGeneration==generation&&[owner->_sessionId isEqual:session]&&owner->_player==player&&owner->_player.drawable==video;
  };
  // Owner-independent overlay disposal also runs after recycle/deallocation.
  dispatch_block_t dispose=^{ [raster removeFromSuperview]; [cover removeFromSuperview]; };
  dispatch_block_t abort=^{
    if(finished) return;
    finished=YES; OrvexFullscreenViewController *host=weakController;
    host.portraitReturnRotation=nil; host.rotationCompletion=nil;
    RCTOrvexVLCPlayer *owner=weakSelf;
    if(owner&&owner->_fullscreenController==host) {
      owner->_portraitReturnAbort=nil; owner->_portraitReturnProjection=nil; owner->_portraitReturnCover=nil;
      owner->_portraitReturnAwaitingUIKit=host.transitionCoordinator!=nil;
      if(!dismissing && current()) {
        [owner attachFullscreenContent];
        host.layoutDidChange=^{ [weakSelf fullscreenLayoutDidChange]; };
        owner->_isExitingFullscreen=NO;
        [owner showFullscreenControlsAndScheduleHide];
      }
    }
    dispose();
    if(!owner && host) {
      dispatch_block_t dismissOrphan=^{ [host dismissViewControllerAnimated:NO completion:^{ OrvexRequestSceneOrientation(scene,UIInterfaceOrientationPortrait); }]; };
      if(host.transitionCoordinator) host.rotationCompletion=dismissOrphan;
      else dismissOrphan();
    }
    if(dismissing) finishExit();
    NSLog(@"Orvex portrait return: conservative fallback (projection invalidated)");
  };
  _portraitReturnAbort=[abort copy];
  void (^land)(void)=^{
    if(finished||dismissing) return;
    OrvexFullscreenViewController *host=weakController;
    if(!current()||!host||scene.activationState!=UISceneActivationStateForegroundActive) { abort(); return; }
    if(rotating||host.transitionCoordinator||scene.effectiveGeometry.interfaceOrientation!=UIInterfaceOrientationPortrait) return;
    dismissing=YES; host.portraitReturnRotation=nil;
    // Preserve projected placement through UIKit's removal of the modal.
    CGRect frame=[host.view convertRect:cover.frame toView:window];
    [window addSubview:cover]; cover.frame=frame;
    [host dismissViewControllerAnimated:NO completion:^{
      if(finished) return;
      RCTOrvexVLCPlayer *owner=weakSelf;
      BOOL matched=current()&&owner->_playerVisible&&[source landingMatchesPlayer:owner];
      void (^complete)(BOOL)=^(BOOL faithful){
        if(finished) return;
        finished=YES;
        RCTOrvexVLCPlayer *live=weakSelf;
        if(live&&live->_fullscreenController==weakController) {
          live->_portraitReturnAbort=nil; live->_portraitReturnProjection=nil; live->_portraitReturnCover=nil;
          // Both success and mismatch return to the ORIGINAL current host. Never
          // modify its scroll offset or reconstruct a business page to force equality.
          if(current()) [UIView performWithoutAnimation:^{ [live restoreContentToHost]; }];
        }
        dispose(); finishExit();
        if(!faithful) NSLog(@"Orvex portrait return: original host restored without projection parity");
      };
      if(matched) { complete(YES); return; }
      // One fresh main-thread observation for pending Fabric layout, no polling.
      dispatch_async(dispatch_get_main_queue(),^{
        RCTOrvexVLCPlayer *live=weakSelf;
        complete(current()&&live->_playerVisible&&[source landingMatchesPlayer:live]);
      });
    }];
  };
  controller.portraitReturnRotation=^(CGSize size,id<UIViewControllerTransitionCoordinator> coordinator){
    if(finished||!current()) { abort(); return; }
    rotating=YES; activeCoordinator=coordinator;
    BOOL expected=size.height>size.width&&OrvexProjectionClose(size.width,source.windowBounds.size.width);
    BOOL registered=[coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context){
      if(finished||activeCoordinator!=coordinator||!expected||!current()||![source contentUnchanged]) return;
      raster.hidden=NO;
      projection.center=CGPointMake(CGRectGetMidX(visibleTarget),CGRectGetMidY(visibleTarget));
      projection.transform=CGAffineTransformMakeScale(scale,scale); revealed=YES;
    } completion:^(id<UIViewControllerTransitionCoordinatorContext> context){
      if(finished||activeCoordinator!=coordinator) return;
      rotating=NO; activeCoordinator=nil;
      if(!expected||context.isCancelled||!revealed||!current()) { abort(); return; }
      dispatch_async(dispatch_get_main_queue(),land);
    }];
    if(!registered) { rotating=NO; activeCoordinator=nil; abort(); }
  };
  controller.orientationMask=UIInterfaceOrientationMaskPortrait;
  [controller setNeedsUpdateOfSupportedInterfaceOrientations];
  if(scene.effectiveGeometry.interfaceOrientation==UIInterfaceOrientationPortrait) {
    // Already settled is a safe nonanimated recovery, not a second rotation.
    raster.hidden=NO; projection.center=CGPointMake(CGRectGetMidX(visibleTarget),CGRectGetMidY(visibleTarget));
    projection.transform=CGAffineTransformMakeScale(scale,scale); revealed=YES;
    land();
  } else {
    [scene requestGeometryUpdateWithPreferences:[[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskPortrait]
        errorHandler:^(NSError *error){ if(!finished) abort(); }];
  }
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
    if(finished) return;
    if(dismissing) { abort(); return; }
    if(current()&&!rotating&&!weakController.transitionCoordinator&&scene.effectiveGeometry.interfaceOrientation==UIInterfaceOrientationPortrait) land();
    else abort(); // Never dismiss an active UIKit transition to satisfy a deadline.
  });
  return YES;
}

- (void)exitFullscreenAnimated:(BOOL)animated notify:(BOOL)notify
{
  if (!_isFullscreen && _fullscreenController == nil) return;
  if (_isExitingFullscreen) return;
  if(_portraitReturnAwaitingUIKit) {
    id<UIViewControllerTransitionCoordinator> coordinator=_fullscreenController.transitionCoordinator;
    if(coordinator) {
      if(!animated && !notify) {
        // Recycle is teardown, not a user retry. The old modal must be dismissed
        // even after this view receives a new generation or is deallocated.
        OrvexFullscreenViewController *abandoned=_fullscreenController;
        __weak RCTOrvexVLCPlayer *weakOwner=self;
        __block BOOL disposed=NO;
        dispatch_block_t disposeAbandoned=^{
          if(disposed || abandoned.transitionCoordinator) return;
          disposed=YES; abandoned.rotationCompletion=nil; abandoned.portraitReturnRotation=nil; abandoned.layoutDidChange=nil;
          [abandoned dismissViewControllerAnimated:NO completion:^{
            RCTOrvexVLCPlayer *owner=weakOwner;
            if(owner && owner->_fullscreenController==abandoned) {
              owner->_fullscreenController=nil; owner->_isFullscreen=NO; owner->_isExitingFullscreen=NO;
              owner->_fullscreenPresented=NO; owner->_fullscreenAnnounced=NO;
              owner->_fullscreenExitPending=NO; owner->_portraitReturnAwaitingUIKit=NO;
            }
          }];
        };
        abandoned.rotationCompletion=^{ dispatch_async(dispatch_get_main_queue(),disposeAbandoned); };
        [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context){
          dispatch_async(dispatch_get_main_queue(),disposeAbandoned);
        }];
        // One independent check covers a missing coordinator completion, never
        // dismissing while UIKit still reports an active transition.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1.5*NSEC_PER_SEC)),dispatch_get_main_queue(),disposeAbandoned);
      }
      return;
    }
    _portraitReturnAwaitingUIKit=NO;
  }
  if (!_fullscreenPresented && _fullscreenController != nil) {
    _fullscreenExitPending = YES;
    return;
  }
  [self cancelActiveGestureRestoringRate:YES];
  [self resetTapTransportFeedback];
  _isExitingFullscreen = YES;
  _landscapeStatus.enabled = NO;
  _landscapeStatus.hidden = YES;
  if (_systemVolumeView != nil) {
    if ([self phoneVolumeObservationAllowed]) [self ensureSystemVolumeViewAttached];
    else [_systemVolumeView removeFromSuperview];
  }
  [self closeEpisodePickerOverlay];
  _fullscreenControlsAnimationGeneration += 1;
  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  UIWindowScene *scene = _fullscreenController.view.window.windowScene ?: self.window.windowScene;
  OrvexFullscreenViewController *controller = _fullscreenController;
  UIInterfaceOrientation orientationBeforeFullscreen = _orientationBeforeFullscreen;
  NSUInteger exitGeneration=_viewGeneration; NSString *exitSession=[_sessionId copy];
  _controlsContainer.userInteractionEnabled = NO;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  void (^finishExit)(void) = ^{
    // Keep orientation restoration independent of the player view's lifetime.
    if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPad) {
      OrvexRequestSceneOrientation(scene, orientationBeforeFullscreen);
    }
    RCTOrvexVLCPlayer *strongSelf = weakSelf;
    if (strongSelf == nil || strongSelf->_fullscreenController != controller) return;
    BOOL sameExitSession=strongSelf->_viewGeneration==exitGeneration && [strongSelf->_sessionId isEqual:exitSession];
    if (sameExitSession && strongSelf->_videoView.superview != strongSelf) [strongSelf restoreContentToHost];
    BOOL shouldNotify = notify && strongSelf->_fullscreenAnnounced && sameExitSession;
    controller.episodePickerEscapeHandler = nil;
    controller.layoutDidChange = nil;
    controller.rotationCompletion = nil;
    controller.portraitReturnRotation = nil;
    strongSelf->_portraitReturnProjection=nil;
    strongSelf->_fullscreenController = nil;
    strongSelf->_fullscreenPresented = NO;
    strongSelf->_fullscreenAnnounced = NO;
    strongSelf->_fullscreenExitPending = NO;
    strongSelf->_isFullscreen = NO;
    strongSelf->_isExitingFullscreen = NO;
    if(sameExitSession) {
      [strongSelf setNeedsLayout];
      [strongSelf layoutIfNeeded];
      [strongSelf showInlineControlsAndScheduleHide];
      [strongSelf updateTouchGestureAvailability];
      [strongSelf updateEpisodePickerButton];
    }
    if (shouldNotify) [strongSelf emitFullscreenChanged:NO];
  };
  if (_portraitFullscreenTransition && animated && scene != nil &&
      [self beginProjectedPortraitReturn:controller scene:scene finish:finishExit]) return;
  _portraitReturnProjection=nil;
  if (_portraitFullscreenTransition && animated && scene != nil) {
    // Keep the detail page covered by the SAME live player until portrait geometry
    // settles. Never dismiss first and rotate the exposed RN page afterwards.
    controller.orientationMask = UIInterfaceOrientationMaskPortrait;
    [controller setNeedsUpdateOfSupportedInterfaceOrientations];
    __block BOOL completed = NO;
    void (^completeRotation)(void) = ^{
      if (completed) return;
      completed = YES;
      controller.rotationCompletion = nil;
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (strongSelf != nil && strongSelf->_fullscreenController != controller) return;
      BOOL canReveal = strongSelf != nil && strongSelf->_playerVisible &&
          scene.activationState == UISceneActivationStateForegroundActive &&
          scene.effectiveGeometry.interfaceOrientation == UIInterfaceOrientationPortrait &&
          !UIAccessibilityIsReduceMotionEnabled();
      if (canReveal) {
        UIWindow *window = controller.view.window;
        UIView *video = strongSelf->_videoView;
        if (window == nil || video.window != window) {
          [strongSelf restoreContentToHost];
          [controller dismissViewControllerAnimated:NO completion:finishExit];
          return;
        }
        // A temporary view in the EXISTING window keeps the same live VLC surface
        // above UIKit's dismissal. No snapshot, new window, or presentation-style
        // change: the accepted entry path is untouched.
        UIView *cover = [[UIView alloc] initWithFrame:window.bounds];
        cover.backgroundColor = UIColor.blackColor;
        cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        cover.accessibilityElementsHidden = YES;
        [window addSubview:cover];
        CGRect origin = [video convertRect:video.bounds toView:cover];
        [NSLayoutConstraint deactivateConstraints:strongSelf->_fullscreenConstraints];
        strongSelf->_fullscreenConstraints = nil;
        controller.layoutDidChange = nil;
        video.translatesAutoresizingMaskIntoConstraints = YES;
        [cover addSubview:video];
        video.frame = origin;
        [controller dismissViewControllerAnimated:NO completion:^{
          RCTOrvexVLCPlayer *owner = weakSelf;
          [window.rootViewController.view setNeedsLayout];
          [window.rootViewController.view layoutIfNeeded];
          CGRect target = owner != nil ? [owner convertRect:owner.bounds toView:cover] : CGRectZero;
          BOOL targetReady = owner != nil && owner->_fullscreenController == controller &&
              owner->_playerVisible && scene.effectiveGeometry.interfaceOrientation == UIInterfaceOrientationPortrait &&
              owner.window == window && CGRectGetWidth(target) > 0 && CGRectGetHeight(target) > 0 &&
              CGRectGetWidth(target) <= CGRectGetWidth(cover.bounds) + 1 &&
              CGRectIntersectsRect(target, cover.bounds);
          void (^restoreAndFinish)(void) = ^{
            RCTOrvexVLCPlayer *current = weakSelf;
            if (current != nil && current->_fullscreenController == controller && current->_videoView.superview != current) [current restoreContentToHost];
            [cover removeFromSuperview];
            finishExit();
          };
          if (!targetReady || scene.activationState != UISceneActivationStateForegroundActive) {
            restoreAndFinish();
            return;
          }
          CGSize mediaSize = owner->_player.videoSize;
          CGSize frozenSize = video.bounds.size;
          BOOL canProject = [owner->_currentFit isEqualToString:@"full"] &&
              std::isfinite(mediaSize.width) && std::isfinite(mediaSize.height) &&
              mediaSize.width > 0 && mediaSize.height > 0 &&
              frozenSize.width > 0 && frozenSize.height > 0;
          if (!canProject) {
            // Fill uses a crop tied to drawable dimensions. Unknown video geometry
            // is equally unsafe: lay out the final live surface once, behind black,
            // then reveal it. Never interpolate VLC's width and height separately.
            [UIView performWithoutAnimation:^{
              [owner restoreContentToHost];
              if ([owner->_currentFit isEqualToString:@"fill"]) [owner applyFit:@"fill" requestId:nil];
              else if ([owner->_currentFit isEqualToString:@"stretch"]) [owner applyFit:@"stretch" requestId:nil];
            }];
            [UIView animateWithDuration:0.18 animations:^{ cover.alpha = 0; }
                completion:^(BOOL finished) { restoreAndFinish(); }];
            return;
          }
          CGRect visibleSource = AVMakeRectWithAspectRatioInsideRect(mediaSize, video.bounds);
          CGRect visibleTarget = AVMakeRectWithAspectRatioInsideRect(mediaSize, target);
          CGFloat uniformScale = CGRectGetWidth(visibleTarget) / CGRectGetWidth(visibleSource);
          if (!std::isfinite(uniformScale) || uniformScale <= 0) {
            restoreAndFinish();
            return;
          }
          // Freeze VLC's drawable bounds. Only a clipped parent is transformed,
          // so Core Animation never feeds a tall intermediate size to VLC layers.
          UIView *projection = [[UIView alloc] initWithFrame:[video convertRect:visibleSource toView:cover]];
          projection.clipsToBounds = YES;
          projection.userInteractionEnabled = NO;
          [cover addSubview:projection];
          [projection addSubview:video];
          video.center = CGPointMake(frozenSize.width / 2 - CGRectGetMinX(visibleSource),
                                     frozenSize.height / 2 - CGRectGetMinY(visibleSource));
          [UIView animateWithDuration:0.28 delay:0
              options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionBeginFromCurrentState
              animations:^{
                projection.center = CGPointMake(CGRectGetMidX(visibleTarget), CGRectGetMidY(visibleTarget));
                projection.transform = CGAffineTransformMakeScale(uniformScale, uniformScale);
                cover.backgroundColor = UIColor.clearColor;
              } completion:^(BOOL finished) {
                // Atomically reparent to the actual inline stage; the transform
                // belongs only to the disposable wrapper, never the VLC view.
                [UIView performWithoutAnimation:^{ restoreAndFinish(); }];
              }];
        }];
      } else {
        // Rotation denial, inactive scene, teardown and reduced motion retain the
        // bounded recovery path; never expose a sideways detail-page animation.
        [UIView performWithoutAnimation:^{
          [strongSelf restoreContentToHost];
          [controller dismissViewControllerAnimated:NO completion:finishExit];
        }];
      }
    };
    controller.rotationCompletion = ^{
      // Ignore canceled or unrelated transitions; error/deadline remains the escape.
      if (scene.effectiveGeometry.interfaceOrientation == UIInterfaceOrientationPortrait) completeRotation();
    };
    if (scene.effectiveGeometry.interfaceOrientation == UIInterfaceOrientationPortrait) {
      completeRotation();
    } else {
      UIWindowSceneGeometryPreferencesIOS *preferences = [[UIWindowSceneGeometryPreferencesIOS alloc]
          initWithInterfaceOrientations:UIInterfaceOrientationMaskPortrait];
      [scene requestGeometryUpdateWithPreferences:preferences errorHandler:^(NSError *error) {
        completeRotation();
      }];
      // Safety deadline only: normal completion comes from UIKit's coordinator.
      // Covers disconnect/inactive scenes that deliver neither rotation nor error.
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
          dispatch_get_main_queue(), completeRotation);
    }
    } else if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
      [UIView performWithoutAnimation:^{
        [self restoreContentToHost];
        [controller dismissViewControllerAnimated:NO completion:finishExit];
      }];
    } else if (animated) {
      [controller dismissViewControllerAnimated:YES completion:finishExit];
    } else {
    [self restoreContentToHost];
    [controller dismissViewControllerAnimated:NO completion:finishExit];
  }
}

- (void)requestLandscapeForScene:(UIWindowScene *)scene
{
  [self requestOrientationMask:UIInterfaceOrientationMaskLandscape inScene:scene];
}

- (void)requestOrientation:(UIInterfaceOrientation)orientation inScene:(UIWindowScene *)scene
{
  OrvexRequestSceneOrientation(scene, orientation);
}

- (void)requestOrientationMask:(UIInterfaceOrientationMask)mask inScene:(UIWindowScene *)scene
{
  OrvexRequestSceneOrientation(scene, mask);
}

- (void)handleFullscreenVideoTap:(UITapGestureRecognizer *)recognizer
{
  if (recognizer.state != UIGestureRecognizerStateRecognized || !_isFullscreen || _controlsLocked || _episodePickerOverlay != nil) return;
  [self resetTapTransportFeedback];
  if (_controlsContainer.alpha < 0.05) {
    [self showFullscreenControlsAndScheduleHide];
  } else {
    [_fullscreenHideTimer invalidate];
    _fullscreenHideTimer = nil;
    NSUInteger animationGeneration = ++_fullscreenControlsAnimationGeneration;
    [UIView animateWithDuration:0.2 animations:^{ self->_controlsContainer.alpha = 0; } completion:^(BOOL finished) {
      if (finished && animationGeneration == self->_fullscreenControlsAnimationGeneration &&
          self->_isFullscreen && self->_controlsContainer.alpha < 0.05) {
        self->_controlsContainer.userInteractionEnabled = NO;
      self->_controlsContainer.accessibilityElementsHidden = YES;
      [self updatePortraitPersistentChrome];
      }
    }];
  }
}

- (void)showFullscreenControlsAndScheduleHide
{
  if (!_isFullscreen || _isExitingFullscreen || _controlsContainer == nil) return;
  [_landscapeStatus refresh];
  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  _controlsContainer.userInteractionEnabled = YES;
  _controlsContainer.accessibilityElementsHidden = NO;
  NSUInteger glassGeneration = ++_fullscreenControlsAnimationGeneration;
  [UIView animateWithDuration:0.2 animations:^{ self->_controlsContainer.alpha = 1; } completion:^(BOOL finished) {
    if (finished && glassGeneration == self->_fullscreenControlsAnimationGeneration &&
        self->_isFullscreen && !self->_isExitingFullscreen && self->_controlsContainer.alpha >= 0.999) {
      OrvexRefreshManagedGlassDescendants(self->_controlsContainer);
#if ORVEX_TEST_DIAGNOSTICS
      OrvexTraceManagedGlassDescendants(self->_controlsContainer, OrvexGlassTraceControlsSettled, nullptr);
      OrvexGlassTraceFlush();
#endif
    }
  }];
  if (_player.isPlaying && !_controlsLocked && _episodePickerOverlay == nil && _controlPopover == nil) {
    __weak __typeof__(self) weakSelf = self;
    _fullscreenHideTimer = [NSTimer scheduledTimerWithTimeInterval:3.0 repeats:NO block:^(NSTimer * _Nonnull timer) {
      __strong __typeof__(weakSelf) owner = weakSelf;
      if (!owner) { [timer invalidate]; return; }
      [owner hideFullscreenControlsIfPlaying];
    }];
  }
}

- (void)setPortraitControlsVisible:(BOOL)visible
{
  if (![self usesPortraitChrome] || _controlsContainer == nil) return;
  BOOL changed = _controlsContainer.hidden == visible || _controlsContainer.alpha != 1 ||
      _controlsContainer.layer.animationKeys.count > 0;
  _fullscreenControlsAnimationGeneration += 1;
  [_controlsContainer.layer removeAllAnimations];
  [UIView performWithoutAnimation:^{
    self->_controlsContainer.alpha = 1;
    self->_controlsContainer.hidden = !visible;
    self->_controlsContainer.userInteractionEnabled = visible;
    self->_controlsContainer.accessibilityElementsHidden = !visible;
  }];
  if (visible) {
    // Resolve each button's current portrait/media visibility before the one
    // synchronous material refresh, including first-open empty-to-media changes.
    [self layoutOverlayControls];
    OrvexRefreshManagedGlassDescendants(_controlsContainer);
  }
  [self updatePortraitPersistentChrome];
#if ORVEX_TEST_DIAGNOSTICS
  if (changed) {
    OrvexTraceManagedGlassDescendants(_controlsContainer, OrvexGlassTraceControlsSettled, nullptr);
    OrvexGlassTraceFlush();
  }
#endif
}

- (void)showInlineControlsAndScheduleHide
{
  if (_isFullscreen || !_playerVisible || _controlsContainer == nil) return;
  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  if ([self usesPortraitChrome]) {
    [self setPortraitControlsVisible:YES];
  } else {
    // Leaving portrait inline can reuse a hidden container after device rotation.
    // Restore that semantic state before the existing nonportrait alpha fade.
    _controlsContainer.hidden = NO;
    _controlsContainer.userInteractionEnabled = YES;
    _controlsContainer.accessibilityElementsHidden = NO;
    NSUInteger glassGeneration = ++_fullscreenControlsAnimationGeneration;
    [UIView animateWithDuration:0.2 animations:^{ self->_controlsContainer.alpha = 1; } completion:^(BOOL finished) {
      if (finished && glassGeneration == self->_fullscreenControlsAnimationGeneration &&
          !self->_isFullscreen && self->_playerVisible && self->_controlsContainer.alpha >= 0.999) {
        OrvexRefreshManagedGlassDescendants(self->_controlsContainer);
#if ORVEX_TEST_DIAGNOSTICS
        OrvexTraceManagedGlassDescendants(self->_controlsContainer, OrvexGlassTraceControlsSettled, nullptr);
        OrvexGlassTraceFlush();
#endif
      }
    }];
  }
  [self updatePortraitPersistentChrome];
  if (_player.isPlaying && !_isSeeking && !_portraitSettingsOpen && _controlPopover == nil && _episodePickerOverlay == nil &&
      _gestureAxis == OrvexGestureAxisUndecided && !_gestureLongPressActive) {
    __weak __typeof__(self) weakSelf = self;
    _fullscreenHideTimer = [NSTimer scheduledTimerWithTimeInterval:3.0 repeats:NO block:^(NSTimer * _Nonnull timer) {
      __strong __typeof__(weakSelf) owner = weakSelf;
      if (!owner) { [timer invalidate]; return; }
      [owner hideInlineControlsIfPlaying];
    }];
  }
}

- (void)hideInlineControlsIfPlaying
{
  if (_controlPopover != nil || _portraitSettingsOpen || _episodePickerOverlay != nil) return;
  _fullscreenHideTimer = nil;
  if (_isFullscreen || !_playerVisible || !_player.isPlaying || _isSeeking ||
      _gestureAxis != OrvexGestureAxisUndecided || _gestureLongPressActive) return;
  if ([self usesPortraitChrome]) {
    [self setPortraitControlsVisible:NO];
    return;
  }
  NSUInteger animationGeneration = ++_fullscreenControlsAnimationGeneration;
  [UIView animateWithDuration:0.25 animations:^{ self->_controlsContainer.alpha = 0; } completion:^(BOOL finished) {
    if (finished && animationGeneration == self->_fullscreenControlsAnimationGeneration &&
        !self->_isFullscreen && self->_controlsContainer.alpha < 0.05) {
      self->_controlsContainer.userInteractionEnabled = NO;
      self->_controlsContainer.accessibilityElementsHidden = YES;
      [self updatePortraitPersistentChrome];
    }
  }];
}

- (void)hideFullscreenControlsIfPlaying
{
  _fullscreenHideTimer = nil;
  if (!_isFullscreen || _isExitingFullscreen || _episodePickerOverlay != nil || _controlPopover != nil || !_player.isPlaying || _isSeeking ||
      _gestureAxis != OrvexGestureAxisUndecided || _gestureLongPressActive) return;
  NSUInteger animationGeneration = ++_fullscreenControlsAnimationGeneration;
  [UIView animateWithDuration:0.25 animations:^{ self->_controlsContainer.alpha = 0; } completion:^(BOOL finished) {
    if (finished && animationGeneration == self->_fullscreenControlsAnimationGeneration &&
        self->_isFullscreen && self->_controlsContainer.alpha < 0.05) {
      self->_controlsContainer.userInteractionEnabled = NO;
      self->_controlsContainer.accessibilityElementsHidden = YES;
      [self updatePortraitPersistentChrome];
    }
  }];
}

- (void)fullscreenWillResignActive
{
  [self discardPortraitReturnProjection];
  [self resetTapTransportFeedback];
  [self hideScrubPreview];
  [self closeControlPopover];
  [self restoreBrightness];
  [self cancelActiveGestureRestoringRate:YES];
  [self stopSystemVolumeObservation];
  [self hideVolumeFeedback];
  [self updateNowPlayingInfo];
  if (!_isFullscreen) return;
  _fullscreenControlsAnimationGeneration += 1;
  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  _controlsContainer.alpha = 1;
  _controlsContainer.userInteractionEnabled = YES;
  _controlsContainer.accessibilityElementsHidden = NO;
}

- (void)fullscreenDidBecomeActive
{
  [self ensureForegroundDrawableIfNeeded];
  if (_playerVisible && _player.media != nil) {
    [self startSystemVolumeObservation];
    [self emitDisplayLevels];
    [self updateTouchGestureAvailability];
  }
  [self updateNowPlayingInfo];
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
}

- (void)fullscreenLayoutDidChange
{
  if ([self phoneVolumeObservationAllowed]) {
    [self ensureSystemVolumeViewAttached];
  }
  if (!CGSizeEqualToSize(_gestureLayoutSize, _fullscreenController.view.bounds.size)) {
    [self resetTapTransportFeedback];
    _gestureLayoutSize = _fullscreenController.view.bounds.size;
    [self cancelActiveGestureRestoringRate:YES];
    [self hideVolumeFeedback];
  }
  [self layoutTapTransportFeedback];
  [self layoutVolumeFeedback];
  [self layoutOverlayControls];
  [_videoView setNeedsLayout];
  [_videoView layoutIfNeeded];
  if (!_isFullscreen || _player.media == nil) return;
  if (![_currentFit isEqualToString:@"fill"] && ![_currentFit isEqualToString:@"stretch"]) return;
  CGSize size = _fullscreenController.view.bounds.size;
  if (CGSizeEqualToSize(size, _lastFullscreenVideoSize)) return;
  _lastFullscreenVideoSize = size;
  [self applyFit:_currentFit requestId:nil];
}

- (UIViewController *)topViewController
{
  UIViewController *controller = self.window.rootViewController;
  if (controller == nil) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
      if (![scene isKindOfClass:UIWindowScene.class] ||
          scene.activationState != UISceneActivationStateForegroundActive) {
        continue;
      }
      UIWindowScene *windowScene = (UIWindowScene *)scene;
      UIWindow *window = nil;
      for (UIWindow *candidate in windowScene.windows) {
        if (candidate.isKeyWindow) {
          window = candidate;
          break;
        }
      }
      if (window == nil) window = windowScene.windows.firstObject;
      if (window.rootViewController != nil) {
        controller = window.rootViewController;
        break;
      }
    }
  }
  while (controller.presentedViewController != nil &&
         !controller.presentedViewController.isBeingDismissed) {
    controller = controller.presentedViewController;
  }
  return controller;
}

- (void)pickVideo
{
  // RN owns the serialized canonical registry; picking never copies or auto-opens.
  [self emitEvent:@"fileReferenceRequested" error:@""];
}

// Per-media intent, independent of playback-history writes. Only verified selection

@end
