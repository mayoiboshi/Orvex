#import "RCTOrvexVLCPlayer+Private.h"
#import "../OrvexMountedGlassView.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <algorithm>
#include <cmath>

static UIColor *OrvexDanmakuPanelForeground(BOOL secondary)
{
  return OrvexSubtitleForeground(secondary);
}

static UIVisualEffect *OrvexDanmakuPanelGlassEffect(void)
{
  if (@available(iOS 26.0, *)) {
    UIGlassEffect *effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
    effect.interactive = YES;
    return effect;
  }
  return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
}

static void ApplyDanmakuCardStyle(UIView *view, BOOL selected, BOOL accentDestructive)
{
  view.layer.cornerRadius = 12;
  view.clipsToBounds = YES;
  if (accentDestructive) {
    view.backgroundColor = [UIColor colorWithRed:0.86 green:0.22 blue:0.24 alpha:0.22];
    view.layer.borderWidth = 0.5;
    view.layer.borderColor = [UIColor colorWithRed:1.0 green:0.42 blue:0.42 alpha:0.35].CGColor;
  } else if (selected) {
    view.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.22];
    view.layer.borderWidth = 0.75;
    view.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.36].CGColor;
  } else {
    view.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.09];
    view.layer.borderWidth = 0.5;
    view.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
  }
}

@implementation RCTOrvexVLCPlayer (Danmaku)

- (void)setupDanmakuViews
{
  if (_danmakuOverlayView == nil) {
    _danmakuOverlayView = [[OrvexDanmakuOverlayView alloc] initWithFrame:self.bounds];
    _danmakuOverlayView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self insertSubview:_danmakuOverlayView aboveSubview:_videoView];
  }
  if (_danmakuHeatmapView == nil) {
    _danmakuHeatmapView = [[OrvexDanmakuHeatmapView alloc] initWithFrame:CGRectZero];
    _danmakuHeatmapView.hidden = YES;
    [_danmakuHeatmapView setAccentColor:_episodeAccentColor];
  }
  [_danmakuOverlayView applyPreferences:[OrvexDanmakuPreferences loadFromDefaults]];
}

- (void)teardownDanmaku
{
  [[OrvexDanmakuService sharedService] cancelActiveRequests];
  _danmakuLoadToken += 1;
  _danmakuLoading = NO;
  _danmakuTimeOffsetSec = 0;
  _danmakuEpisodeTitle = nil;
  _danmakuSourceSummary = nil;
  _danmakuCandidates = @[];
  _danmakuTotalCount = 0;
  [_danmakuOverlayView setTimeOffsetSeconds:0.0];
  [_danmakuOverlayView clearAll];
  [_danmakuHeatmapView setDensityBuckets:nil];
  _danmakuHeatmapView.hidden = YES;
  if ([_controlPopoverKind isEqualToString:@"danmakuPanel"]) {
    [self closeControlPopover];
  }
}

- (void)refreshDanmakuHeatmapFromOverlay
{
  NSArray<OrvexDanmakuComment *> *visibleComments = _danmakuOverlayView ? _danmakuOverlayView.filteredComments : @[];
  _danmakuTotalCount = (NSInteger)visibleComments.count;
  double durationSec = MAX(0.0, (double)_player.media.length.intValue / 1000.0);
  NSArray<NSNumber *> *buckets = (durationSec > 1.0 && visibleComments.count > 0)
      ? OrvexDanmakuComputeDensityBuckets(visibleComments, durationSec, 96)
      : @[];
  [_danmakuHeatmapView setAccentColor:_episodeAccentColor];
  [_danmakuHeatmapView setDensityBuckets:buckets];
}

- (void)applyDanmakuLoadResult:(OrvexDanmakuLoadResult *)result
{
  _danmakuLoading = NO;
  _danmakuEpisodeTitle = result.episodeTitle ?: @"";
  _danmakuSourceSummary = result.sourceSummary ?: @"";
  if (result.candidates.count > 0) {
    _danmakuCandidates = result.candidates;
  }
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  [_danmakuOverlayView setRawComments:result.comments];
  [_danmakuOverlayView applyPreferences:prefs];
  [self refreshDanmakuHeatmapFromOverlay];
  [self updateDanmakuVisibilityAndChrome];
  [self syncDanmakuPlaybackForceSeek:YES];
  if ([_controlPopoverKind isEqualToString:@"danmakuPanel"]) {
    [self renderDanmakuPanel];
  }
}

- (void)loadDanmakuForCurrentMediaForceRefresh:(BOOL)forceRefresh
{
  NSURL *mediaURL = _player.media.url;
  if (_player == nil || _player.media == nil) return;
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  if (!forceRefresh && !prefs.autoLoad) {
    _danmakuSourceSummary = @"已关闭自动加载（可手动搜番或导入）";
    [self updateDanmakuVisibilityAndChrome];
    return;
  }

  [[OrvexDanmakuService sharedService] cancelActiveRequests];
  _danmakuLoadToken += 1;
  NSUInteger token = _danmakuLoadToken;
  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  NSString *mediaName = [_mediaName copy];
  NSString *displayTitle = [_displayTitle copy];
  double durationSec = MAX(0.0, (double)_player.media.length.intValue / 1000.0);

  _danmakuLoading = YES;
  _danmakuSourceSummary = @"正在匹配弹幕…";
  if ([_controlPopoverKind isEqualToString:@"danmakuPanel"]) {
    [self renderDanmakuPanel];
  }

  __weak RCTOrvexVLCPlayer *weakSelf = self;
  [[OrvexDanmakuService sharedService] autoLoadForMediaURL:mediaURL
                                                mediaName:mediaName
                                             displayTitle:displayTitle
                                              durationSec:durationSec
                                             forceRefresh:forceRefresh
                                               tokenCheck:^BOOL{
    RCTOrvexVLCPlayer *owner = weakSelf;
    return owner && owner->_danmakuLoadToken.load() == token && owner->_viewGeneration == generation;
  } completion:^(OrvexDanmakuLoadResult *result, NSString *errorMessage) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_danmakuLoadToken != token ||
        owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) {
      return;
    }
    owner->_danmakuLoading = NO;
    if (result != nil) {
      [owner applyDanmakuLoadResult:result];
    } else {
      owner->_danmakuSourceSummary = errorMessage ?: @"未加载弹幕";
      [owner updateDanmakuVisibilityAndChrome];
      if ([owner->_controlPopoverKind isEqualToString:@"danmakuPanel"]) {
        [owner renderDanmakuPanel];
      }
    }
  }];
}

- (void)syncDanmakuPlaybackForceSeek:(BOOL)forceSeek
{
  if (_danmakuOverlayView == nil || _player == nil || _player.media == nil) {
    [_danmakuOverlayView pauseRendering];
    return;
  }
  BOOL danmakuHidden = _danmakuOverlayView.hidden &&
      (_danmakuHeatmapView == nil || _danmakuHeatmapView.hidden);
  if (danmakuHidden) {
    [_danmakuOverlayView pauseRendering];
    return;
  }
  double timeSec = (!_player.isPlaying && _pausedSeekTargetMs != nil)
      ? (_pausedSeekTargetMs.doubleValue / 1000.0)
      : (MAX(0.0, (double)_player.time.intValue) / 1000.0);
  double durationSec = MAX(0.0, (double)_player.media.length.intValue / 1000.0);
  double rate = _player.rate > 0.1f ? _player.rate : (_preferredRate > 0.1f ? _preferredRate : 1.0);
  [_danmakuOverlayView syncPlaybackTimeSeconds:timeSec
                                     isPlaying:(_player.isPlaying && !_naturalEndReached)
                                          rate:rate
                                     forceSeek:forceSeek];
  if (durationSec > 0 && _danmakuHeatmapView != nil && !_danmakuHeatmapView.hidden) {
    [_danmakuHeatmapView setProgress:(CGFloat)MAX(0.0, MIN(1.0, timeSec / durationSec))];
  }
}

- (void)updateDanmakuVisibilityAndChrome
{
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  BOOL pipActive = NO;
#if ORVEX_NATIVE_PIP_DRAWABLE
  OrvexNativePiPDrawable *drawable = [_videoView isKindOfClass:OrvexNativePiPDrawable.class]
      ? (OrvexNativePiPDrawable *)_videoView : nil;
  pipActive = _nativePiPWasActive || drawable.pipActive;
#endif
  BOOL inlinePortrait = [self usesPortraitChrome];
  [_danmakuOverlayView setCompactInline:(inlinePortrait || (!_isFullscreen && CGRectGetWidth(self.bounds) < 520))];

  BOOL showOverlay = _playerVisible && _player.media != nil && !pipActive && !_castActive &&
      prefs.enabled && !_portraitReturnAwaitingUIKit && _episodePickerOverlay == nil;
  _danmakuOverlayView.hidden = !showOverlay;
  if (!showOverlay) {
    [_danmakuOverlayView pauseRendering];
  }

  BOOL hasHeatmapData = _danmakuTotalCount > 0 && _player.media.length.intValue > 0 && prefs.enabled && !_castActive;
  _danmakuHeatmapView.hidden = !hasHeatmapData || _controlsLocked || inlinePortrait || _episodePickerOverlay != nil;
  if (!_danmakuHeatmapView.hidden && _danmakuHeatmapView.superview != _controlsContainer) {
    [_controlsContainer insertSubview:_danmakuHeatmapView belowSubview:_timeline];
  }

  if (_danmakuButton != nil) {
    NSString *sym = prefs.enabled ? @"bubble.left.and.bubble.right.fill" : @"bubble.left.and.bubble.right";
    [_danmakuButton setImage:[UIImage systemImageNamed:sym] forState:UIControlStateNormal];
    _danmakuButton.tintColor = prefs.enabled ? UIColor.whiteColor : [UIColor colorWithWhite:1.0 alpha:0.55];
    _danmakuGlass.alpha = prefs.enabled ? 1.0 : 0.72;
  }
}

- (void)handleDanmakuPreferencesChanged:(__unused NSNotification *)notification
{
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  [_danmakuOverlayView applyPreferences:prefs];
  [self refreshDanmakuHeatmapFromOverlay];
  [self updateDanmakuVisibilityAndChrome];
  [self syncDanmakuPlaybackForceSeek:NO];
  if ([_controlPopoverKind isEqualToString:@"danmakuPanel"]) {
    [self renderDanmakuPanel];
  }
}

- (void)toggleDanmakuQuick:(UILongPressGestureRecognizer *)recognizer
{
  if (recognizer.state != UIGestureRecognizerStateBegan) return;
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  prefs.enabled = !prefs.enabled;
  [prefs saveToDefaultsAndNotify:YES];
  [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
  [self showGestureFeedback:(prefs.enabled ? @"弹幕：已开启" : @"弹幕：已关闭") persistent:NO];
}

- (BOOL)handleDanmakuControlCommand:(NSString *)type value:(id)value requestId:(NSString *)requestId
{
  if ([type isEqualToString:@"danmakuEnabled"]) {
    OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
    prefs.enabled = [value isKindOfClass:NSNumber.class] ? [value boolValue] : !prefs.enabled;
    [prefs saveToDefaultsAndNotify:YES];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:(prefs.enabled ? @"true" : @"false") error:nil];
    return YES;
  }
  if ([type isEqualToString:@"danmakuArea"]) {
    double ratio = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0.5;
    OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
    prefs.areaRatio = ratio;
    [prefs saveToDefaultsAndNotify:YES];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:[NSString stringWithFormat:@"%.2f", prefs.areaRatio] error:nil];
    return YES;
  }
  if ([type isEqualToString:@"danmakuOffsetDelta"]) {
    double delta = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0.0;
    _danmakuTimeOffsetSec = fabs(delta) < 0.0001 ? 0.0 : MIN(600.0, MAX(-600.0, _danmakuTimeOffsetSec + delta));
    [_danmakuOverlayView setTimeOffsetSeconds:_danmakuTimeOffsetSec];
    [self syncDanmakuPlaybackForceSeek:YES];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:[NSString stringWithFormat:@"%+.1f", _danmakuTimeOffsetSec] error:nil];
    return YES;
  }
  if ([type isEqualToString:@"danmakuPickLocal"]) {
    [self pickLocalDanmakuFile];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:@"opened" error:nil];
    return YES;
  }
  return NO;
}

- (void)pickLocalDanmakuFile
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  NSMutableArray<UTType *> *types = [NSMutableArray new];
  if (UTTypeXML) [types addObject:UTTypeXML];
  if (UTTypeJSON) [types addObject:UTTypeJSON];
  UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
  picker.delegate = self;
  picker.allowsMultipleSelection = NO;
  _documentPickerPurpose = OrvexDocumentPickerPurposeDanmakuFile;
  _subtitleDocumentPicker = picker;
  [presenter presentViewController:picker animated:YES completion:nil];
}

- (void)importLocalDanmakuAtURL:(NSURL *)url
{
  if (!url) return;
  [[OrvexDanmakuService sharedService] cancelActiveRequests];
  _danmakuLoadToken += 1;
  NSUInteger token = _danmakuLoadToken;
  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  _danmakuLoading = YES;
  _danmakuSourceSummary = @"正在导入本地弹幕…";
  if ([_controlPopoverKind isEqualToString:@"danmakuPanel"]) [self renderDanmakuPanel];

  __weak RCTOrvexVLCPlayer *weakSelf = self;
  [[OrvexDanmakuService sharedService] loadLocalFileAtURL:url completion:^(OrvexDanmakuLoadResult *result, NSString *errorMessage) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_danmakuLoadToken != token ||
        owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) {
      return;
    }
    owner->_danmakuLoading = NO;
    if (result != nil) {
      [owner applyDanmakuLoadResult:result];
      [owner showGestureFeedback:[NSString stringWithFormat:@"已导入 %ld 条弹幕", (long)result.comments.count] persistent:NO];
    } else {
      owner->_danmakuSourceSummary = errorMessage ?: @"导入失败";
      [owner showGestureFeedback:owner->_danmakuSourceSummary persistent:NO];
      if ([owner->_controlPopoverKind isEqualToString:@"danmakuPanel"]) [owner renderDanmakuPanel];
    }
  }];
}

- (void)promptSearchDanmakuAnime
{
  UIViewController *presenter = [self topViewController];
  if (!presenter) return;
  UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"搜索弹弹play 番剧"
                                                                 message:@"输入番剧关键字以查找对应分集弹幕"
                                                          preferredStyle:UIAlertControllerStyleAlert];
  [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
    tf.placeholder = @"例如：葬送的芙莉莲";
    tf.text = self->_displayTitle.length > 0 ? self->_displayTitle : @"";
    tf.clearButtonMode = UITextFieldViewModeWhileEditing;
  }];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:@"搜索" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *act) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    NSString *query = alert.textFields.firstObject.text ?: @"";
    if (!owner || query.length == 0) return;
    [[OrvexDanmakuService sharedService] cancelActiveRequests];
    owner->_danmakuLoadToken += 1;
    NSUInteger token = owner->_danmakuLoadToken;
    NSUInteger generation = owner->_viewGeneration;
    NSString *session = [owner->_sessionId copy];
    owner->_danmakuLoading = YES;
    owner->_danmakuSourceSummary = @"正在搜索弹幕剧集…";
    if ([owner->_controlPopoverKind isEqualToString:@"danmakuPanel"]) [owner renderDanmakuPanel];
    [[OrvexDanmakuService sharedService] searchEpisodesWithQuery:query
                                                      completion:^(NSArray<OrvexDanmakuEpisodeCandidate *> *cands, NSString *err) {
      RCTOrvexVLCPlayer *strongOwner = weakSelf;
      if (!strongOwner || strongOwner->_danmakuLoadToken != token ||
          strongOwner->_viewGeneration != generation || ![strongOwner->_sessionId isEqualToString:session]) {
        return;
      }
      strongOwner->_danmakuLoading = NO;
      strongOwner->_danmakuCandidates = cands ?: @[];
      if (err != nil) strongOwner->_danmakuSourceSummary = err;
      else strongOwner->_danmakuSourceSummary = [NSString stringWithFormat:@"搜到 %lu 个分集", (unsigned long)cands.count];
      if ([strongOwner->_controlPopoverKind isEqualToString:@"danmakuPanel"]) {
        [strongOwner renderDanmakuPanel];
      }
    }];
  }]];
  [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)promptAddDanmakuBlockRule
{
  UIViewController *presenter = [self topViewController];
  if (!presenter) return;
  UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"添加弹幕屏蔽词"
                                                                 message:@"支持普通关键词，或以 re: 开头填写入正则表达式"
                                                          preferredStyle:UIAlertControllerStyleAlert];
  [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
    tf.placeholder = @"例如：剧透 或 re:^前方";
    tf.clearButtonMode = UITextFieldViewModeWhileEditing;
  }];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *act) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    NSString *rule = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!owner || rule.length == 0) return;
    OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
    NSMutableArray<NSString *> *next = [prefs.blockRules mutableCopy];
    if (![next containsObject:rule]) [next addObject:rule];
    prefs.blockRules = next;
    [prefs saveToDefaultsAndNotify:YES];
  }]];
  [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)showDanmakuPopover
{
  if (_player.media == nil) return;
  BOOL same = [_controlPopoverKind isEqualToString:@"danmakuPanel"];
  [self closeControlPopover];
  if (same) return;
  [self showDanmakuPanelPage:@"root"];
}

- (void)showDanmakuPanelPage:(NSString *)page
{
  [self resetTapTransportFeedback];
  [self cancelActiveGestureRestoringRate:YES];
  [self hideVolumeFeedback];
  if (_player.media == nil) return;
  if (![_controlPopoverKind isEqualToString:@"danmakuPanel"]) {
    [self closeControlPopover];
    [self closeEpisodePickerOverlay];
    [_fullscreenHideTimer invalidate];
    _fullscreenHideTimer = nil;
    UIView *host = _isFullscreen ? _fullscreenController.view : self;
    OrvexSubtitlePopoverView *overlay = [[OrvexSubtitlePopoverView alloc] initWithFrame:host.bounds];
    __weak RCTOrvexVLCPlayer *weakOwner = self;
    overlay.onEscape = ^{
      RCTOrvexVLCPlayer *owner = weakOwner;
      if (!owner) return;
      if ([owner->_danmakuPanelPage isEqualToString:@"root"]) [owner closeControlPopover];
      else [owner showDanmakuPanelPage:@"root"];
    };
    _controlPopover = overlay;
    _controlPopover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _controlPopover.accessibilityViewIsModal = YES;
    _controlPopoverKind = @"danmakuPanel";
    _controlPopoverHostSize = host.bounds.size;

    UIButton *backdrop = [[UIButton alloc] initWithFrame:host.bounds];
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    backdrop.accessibilityLabel = @"关闭弹幕面板";
    [backdrop addTarget:self action:@selector(closeControlPopover) forControlEvents:UIControlEventTouchUpInside];
    [_controlPopover addSubview:backdrop];

    _controlPopoverGlass = [[UIVisualEffectView alloc] initWithEffect:OrvexDanmakuPanelGlassEffect()];
    _controlPopoverGlass.layer.cornerRadius = 24;
    _controlPopoverGlass.clipsToBounds = YES;
    [_controlPopover addSubview:_controlPopoverGlass];
    [self updateControlGlass:_controlPopoverGlass];
    [host addSubview:_controlPopover];
  }
  _danmakuPanelPage = page.length > 0 ? page : @"root";
  [self renderDanmakuPanel];
}

- (void)renderDanmakuPanel
{
  if (_controlPopover == nil || ![_controlPopoverKind isEqualToString:@"danmakuPanel"] || _controlPopoverGlass == nil) {
    return;
  }
  UIView *host = _isFullscreen ? _fullscreenController.view : self;
  CGRect safe = CGRectInset(UIEdgeInsetsInsetRect(host.bounds, host.safeAreaInsets), 10, 10);
  CGFloat width = MIN(324.0, CGRectGetWidth(safe));
  CGFloat maxHeight = CGRectGetHeight(safe);
  NSString *page = _danmakuPanelPage ?: @"root";
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];

  UIView *content = _controlPopoverGlass.contentView;
  UIScrollView *existingScroll = (UIScrollView *)[content viewWithTag:401];
  CGPoint preservedOffset = existingScroll ? existingScroll.contentOffset : CGPointZero;
  for (UIView *v in content.subviews) [v removeFromSuperview];

  CGFloat headerH = 48.0;
  NSString *headerTitle = [page isEqualToString:@"filter"] ? @"屏蔽与过滤"
      : ([page isEqualToString:@"source"] ? @"弹幕源与匹配" : @"弹幕设置");
  UIButton *headerBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  headerBtn.frame = CGRectMake(6, 2, width - 12, 44);
  UIImageView *hIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(
      [page isEqualToString:@"root"] ? @"bubble.left.and.bubble.right" : @"chevron.left")]];
  hIcon.frame = CGRectMake(10, 13, 18, 18);
  hIcon.contentMode = UIViewContentModeScaleAspectFit;
  hIcon.tintColor = OrvexDanmakuPanelForeground(NO);
  hIcon.userInteractionEnabled = NO;
  [headerBtn addSubview:hIcon];
  UILabel *hLabel = [[UILabel alloc] initWithFrame:CGRectMake(36, 4, width - 80, 36)];
  hLabel.text = headerTitle;
  hLabel.textColor = OrvexDanmakuPanelForeground(NO);
  hLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
  hLabel.userInteractionEnabled = NO;
  [headerBtn addSubview:hLabel];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  [headerBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner) return;
    if ([page isEqualToString:@"root"]) [owner closeControlPopover];
    else [owner showDanmakuPanelPage:@"root"];
  }] forControlEvents:UIControlEventTouchUpInside];
  [content addSubview:headerBtn];

  UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(12, 47, width - 24, 0.5)];
  sep.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
  [content addSubview:sep];

  UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, headerH, width, 100)];
  scroll.tag = 401;
  scroll.showsVerticalScrollIndicator = YES;
  [content addSubview:scroll];

  CGFloat innerW = width - 24.0;
  __block CGFloat y = 10.0;

  if ([page isEqualToString:@"root"]) {
    // 1. Master switch card
    UIView *toggleCard = [[UIView alloc] initWithFrame:CGRectMake(12, y, innerW, 46)];
    ApplyDanmakuCardStyle(toggleCard, prefs.enabled, NO);
    UILabel *tglLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, innerW - 76, 46)];
    tglLbl.text = @"显示弹幕";
    tglLbl.textColor = OrvexDanmakuPanelForeground(NO);
    tglLbl.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium];
    [toggleCard addSubview:tglLbl];
    UISwitch *sw = [UISwitch new];
    sw.on = prefs.enabled;
    sw.center = CGPointMake(innerW - 36, 23);
    [sw addAction:[UIAction actionWithHandler:^(__kindof UIAction *act) {
      OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
      next.enabled = ((UISwitch *)act.sender).isOn;
      [next saveToDefaultsAndNotify:YES];
    }] forControlEvents:UIControlEventValueChanged];
    [toggleCard addSubview:sw];
    [scroll addSubview:toggleCard];
    y += 54.0;

    // 2. Source entry card
    UIButton *srcBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    srcBtn.frame = CGRectMake(12, y, innerW, 52);
    ApplyDanmakuCardStyle(srcBtn, NO, NO);
    UILabel *srcTitle = [[UILabel alloc] initWithFrame:CGRectMake(14, 7, innerW - 40, 20)];
    srcTitle.text = _danmakuEpisodeTitle.length > 0 ? _danmakuEpisodeTitle : @"弹幕源与匹配";
    srcTitle.textColor = OrvexDanmakuPanelForeground(NO);
    srcTitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    srcTitle.lineBreakMode = NSLineBreakByTruncatingTail;
    srcTitle.userInteractionEnabled = NO;
    [srcBtn addSubview:srcTitle];
    UILabel *srcSub = [[UILabel alloc] initWithFrame:CGRectMake(14, 27, innerW - 40, 18)];
    srcSub.text = _danmakuSourceSummary.length > 0 ? _danmakuSourceSummary : @"点击搜番换集或导入本地 XML";
    srcSub.textColor = OrvexDanmakuPanelForeground(YES);
    srcSub.font = [UIFont systemFontOfSize:12];
    srcSub.lineBreakMode = NSLineBreakByTruncatingMiddle;
    srcSub.userInteractionEnabled = NO;
    [srcBtn addSubview:srcSub];
    UIImageView *srcChev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    srcChev.tintColor = UIColor.secondaryLabelColor;
    srcChev.frame = CGRectMake(innerW - 22, 19, 8, 14);
    srcChev.userInteractionEnabled = NO;
    [srcBtn addSubview:srcChev];
    [srcBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      [weakSelf showDanmakuPanelPage:@"source"];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:srcBtn];
    y += 60.0;

    // 3. Display Area selector
    UILabel *areaHeader = [[UILabel alloc] initWithFrame:CGRectMake(14, y, innerW - 4, 18)];
    areaHeader.text = @"显示区域";
    areaHeader.textColor = OrvexDanmakuPanelForeground(YES);
    areaHeader.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    [scroll addSubview:areaHeader];
    y += 22.0;

    NSArray<NSDictionary *> *areas = @[
      @{@"lbl": @"1/4 屏", @"val": @0.25},
      @{@"lbl": @"半屏", @"val": @0.50},
      @{@"lbl": @"3/4 屏", @"val": @0.75},
      @{@"lbl": @"全屏", @"val": @1.0},
    ];
    CGFloat gap = 6.0;
    CGFloat colW = (innerW - gap * 3.0) * 0.25;
    for (NSUInteger i = 0; i < areas.count; i++) {
      double val = [areas[i][@"val"] doubleValue];
      BOOL active = fabs(prefs.areaRatio - val) < 0.05;
      UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
      b.frame = CGRectMake(12.0 + i * (colW + gap), y, colW, 36.0);
      ApplyDanmakuCardStyle(b, active, NO);
      [b setTitle:areas[i][@"lbl"] forState:UIControlStateNormal];
      [b setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
      b.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:active ? UIFontWeightBold : UIFontWeightMedium];
      [b addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
        OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
        next.areaRatio = val;
        [next saveToDefaultsAndNotify:YES];
      }] forControlEvents:UIControlEventTouchUpInside];
      [scroll addSubview:b];
    }
    y += 44.0;

    // 4. Opacity slider
    OrvexSubtitleBarSlider *opacitySlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(12, y, innerW, 42)];
    opacitySlider.title = @"不透明度";
    opacitySlider.minimumValue = 0.2f;
    opacitySlider.maximumValue = 1.0f;
    opacitySlider.stepValue = 0.05f;
    opacitySlider.value = (float)prefs.opacity;
    opacitySlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%d%%", (int)llround(v * 100.0)]; };
    opacitySlider.onValueChanged = ^(float v, BOOL ended) {
      if (!ended) return;
      OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
      next.opacity = v;
      [next saveToDefaultsAndNotify:YES];
    };
    [scroll addSubview:opacitySlider];
    y += 48.0;

    // 5. Font scale slider
    OrvexSubtitleBarSlider *fontSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(12, y, innerW, 42)];
    fontSlider.title = @"弹幕字号";
    fontSlider.minimumValue = 0.75f;
    fontSlider.maximumValue = 1.50f;
    fontSlider.stepValue = 0.05f;
    fontSlider.value = (float)prefs.fontScale;
    fontSlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%.2f×", v]; };
    fontSlider.onValueChanged = ^(float v, BOOL ended) {
      if (!ended) return;
      OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
      next.fontScale = v;
      [next saveToDefaultsAndNotify:YES];
    };
    [scroll addSubview:fontSlider];
    y += 48.0;

    // 6. Speed slider
    OrvexSubtitleBarSlider *speedSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(12, y, innerW, 42)];
    speedSlider.title = @"滚动速度";
    speedSlider.minimumValue = 0.60f;
    speedSlider.maximumValue = 1.60f;
    speedSlider.stepValue = 0.10f;
    speedSlider.value = (float)prefs.speedScale;
    speedSlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%.1f×", v]; };
    speedSlider.onValueChanged = ^(float v, BOOL ended) {
      if (!ended) return;
      OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
      next.speedScale = v;
      [next saveToDefaultsAndNotify:YES];
    };
    [scroll addSubview:speedSlider];
    y += 48.0;

    // 7. Time offset stepper card
    UIView *offsetCard = [[UIView alloc] initWithFrame:CGRectMake(12, y, innerW, 46)];
    ApplyDanmakuCardStyle(offsetCard, fabs(_danmakuTimeOffsetSec) > 0.05, NO);
    UILabel *offsetLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, innerW - 154, 46)];
    offsetLbl.text = @"时间偏移";
    offsetLbl.textColor = OrvexDanmakuPanelForeground(NO);
    offsetLbl.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    [offsetCard addSubview:offsetLbl];

    UIButton *minusBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    minusBtn.frame = CGRectMake(innerW - 140, 0, 38, 46);
    [minusBtn setTitle:@"−" forState:UIControlStateNormal];
    [minusBtn setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
    minusBtn.titleLabel.font = [UIFont systemFontOfSize:18];
    [minusBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner) return;
      owner->_danmakuTimeOffsetSec = MAX(-600.0, owner->_danmakuTimeOffsetSec - 0.5);
      [owner->_danmakuOverlayView setTimeOffsetSeconds:owner->_danmakuTimeOffsetSec];
      [owner syncDanmakuPlaybackForceSeek:YES];
      [owner renderDanmakuPanel];
    }] forControlEvents:UIControlEventTouchUpInside];
    [offsetCard addSubview:minusBtn];

    UIButton *resetOffBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    resetOffBtn.frame = CGRectMake(innerW - 102, 0, 62, 46);
    [resetOffBtn setTitle:[NSString stringWithFormat:@"%+.1fs", _danmakuTimeOffsetSec] forState:UIControlStateNormal];
    [resetOffBtn setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
    resetOffBtn.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.5 weight:UIFontWeightSemibold];
    [resetOffBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner) return;
      owner->_danmakuTimeOffsetSec = 0.0;
      [owner->_danmakuOverlayView setTimeOffsetSeconds:0.0];
      [owner syncDanmakuPlaybackForceSeek:YES];
      [owner renderDanmakuPanel];
    }] forControlEvents:UIControlEventTouchUpInside];
    [offsetCard addSubview:resetOffBtn];

    UIButton *plusBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    plusBtn.frame = CGRectMake(innerW - 40, 0, 38, 46);
    [plusBtn setTitle:@"+" forState:UIControlStateNormal];
    [plusBtn setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
    plusBtn.titleLabel.font = [UIFont systemFontOfSize:18];
    [plusBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner) return;
      owner->_danmakuTimeOffsetSec = MIN(600.0, owner->_danmakuTimeOffsetSec + 0.5);
      [owner->_danmakuOverlayView setTimeOffsetSeconds:owner->_danmakuTimeOffsetSec];
      [owner syncDanmakuPlaybackForceSeek:YES];
      [owner renderDanmakuPanel];
    }] forControlEvents:UIControlEventTouchUpInside];
    [offsetCard addSubview:plusBtn];
    [scroll addSubview:offsetCard];
    y += 54.0;

    // 7.5 Bottom-to-scroll subtitle protection card
    UIView *btsCard = [[UIView alloc] initWithFrame:CGRectMake(12, y, innerW, 46)];
    ApplyDanmakuCardStyle(btsCard, prefs.bottomToScroll, NO);
    UILabel *btsLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, innerW - 76, 46)];
    btsLbl.text = @"底部转滚动（避让字幕）";
    btsLbl.textColor = OrvexDanmakuPanelForeground(NO);
    btsLbl.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    [btsCard addSubview:btsLbl];
    UISwitch *btsSw = [UISwitch new];
    btsSw.on = prefs.bottomToScroll;
    btsSw.center = CGPointMake(innerW - 36, 23);
    [btsSw addAction:[UIAction actionWithHandler:^(__kindof UIAction *act) {
      OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
      next.bottomToScroll = ((UISwitch *)act.sender).isOn;
      [next saveToDefaultsAndNotify:YES];
    }] forControlEvents:UIControlEventValueChanged];
    [btsCard addSubview:btsSw];
    [scroll addSubview:btsCard];
    y += 54.0;

    // 8. Filter & Blocklist navigation card
    UIButton *fltBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    fltBtn.frame = CGRectMake(12, y, innerW, 46);
    ApplyDanmakuCardStyle(fltBtn, prefs.blockRules.count > 0, NO);
    UILabel *fltTitle = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, innerW - 110, 46)];
    fltTitle.text = @"屏蔽与类型过滤";
    fltTitle.textColor = OrvexDanmakuPanelForeground(NO);
    fltTitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    fltTitle.userInteractionEnabled = NO;
    [fltBtn addSubview:fltTitle];
    UILabel *fltVal = [[UILabel alloc] initWithFrame:CGRectMake(innerW - 98, 0, 72, 46)];
    fltVal.text = prefs.blockRules.count > 0 ? [NSString stringWithFormat:@"%lu 条词条", (unsigned long)prefs.blockRules.count] : @"全部显示";
    fltVal.textColor = OrvexDanmakuPanelForeground(YES);
    fltVal.font = [UIFont systemFontOfSize:12.5];
    fltVal.textAlignment = NSTextAlignmentRight;
    fltVal.userInteractionEnabled = NO;
    [fltBtn addSubview:fltVal];
    UIImageView *fltChev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    fltChev.tintColor = UIColor.secondaryLabelColor;
    fltChev.frame = CGRectMake(innerW - 22, 16, 8, 14);
    fltChev.userInteractionEnabled = NO;
    [fltBtn addSubview:fltChev];
    [fltBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      [weakSelf showDanmakuPanelPage:@"filter"];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:fltBtn];
    y += 54.0;
  } else if ([page isEqualToString:@"filter"]) {
    NSArray<NSDictionary *> *typeItems = @[
      @{@"lbl": @"滚动", @"key": @"allowScroll", @"on": @(prefs.allowScroll)},
      @{@"lbl": @"顶部", @"key": @"allowTop", @"on": @(prefs.allowTop)},
      @{@"lbl": @"底部", @"key": @"allowBottom", @"on": @(prefs.allowBottom)},
      @{@"lbl": @"彩色", @"key": @"allowColor", @"on": @(prefs.allowColor)},
    ];
    CGFloat gap = 6.0;
    CGFloat colW = (innerW - gap * 3.0) * 0.25;
    for (NSUInteger i = 0; i < typeItems.count; i++) {
      NSDictionary *item = typeItems[i];
      BOOL on = [item[@"on"] boolValue];
      NSString *key = item[@"key"];
      UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
      b.frame = CGRectMake(12.0 + i * (colW + gap), y, colW, 38.0);
      ApplyDanmakuCardStyle(b, on, NO);
      [b setTitle:item[@"lbl"] forState:UIControlStateNormal];
      [b setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
      b.titleLabel.font = [UIFont systemFontOfSize:13 weight:on ? UIFontWeightBold : UIFontWeightMedium];
      [b addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
        OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
        [next applyDictionaryPatch:@{key: @(!on)}];
        [next saveToDefaultsAndNotify:YES];
      }] forControlEvents:UIControlEventTouchUpInside];
      [scroll addSubview:b];
    }
    y += 46.0;

    OrvexSubtitleBarSlider *maxSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(12, y, innerW, 42)];
    maxSlider.title = @"同屏上限";
    maxSlider.minimumValue = 20.0f;
    maxSlider.maximumValue = 120.0f;
    maxSlider.stepValue = 10.0f;
    maxSlider.value = (float)prefs.maxOnScreen;
    maxSlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%d 条", (int)llround(v)]; };
    maxSlider.onValueChanged = ^(float v, BOOL ended) {
      if (!ended) return;
      OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
      next.maxOnScreen = (NSInteger)llround(v);
      [next saveToDefaultsAndNotify:YES];
    };
    [scroll addSubview:maxSlider];
    y += 50.0;

    UIButton *addRuleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    addRuleBtn.frame = CGRectMake(12, y, innerW, 44);
    ApplyDanmakuCardStyle(addRuleBtn, YES, NO);
    [addRuleBtn setTitle:@"＋ 添加关键词 / 正则屏蔽词" forState:UIControlStateNormal];
    [addRuleBtn setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
    addRuleBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [addRuleBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      [weakSelf promptAddDanmakuBlockRule];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:addRuleBtn];
    y += 52.0;

    if (prefs.blockRules.count == 0) {
      UILabel *emptyLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, innerW - 4, 24)];
      emptyLbl.text = @"暂无屏蔽词；点击上方可快速添加或前往全局设置管理";
      emptyLbl.textColor = OrvexDanmakuPanelForeground(YES);
      emptyLbl.font = [UIFont systemFontOfSize:12];
      emptyLbl.numberOfLines = 2;
      [scroll addSubview:emptyLbl];
      y += 30.0;
    } else {
      for (NSUInteger idx = 0; idx < prefs.blockRules.count; idx++) {
        NSString *rule = prefs.blockRules[idx];
        UIButton *rb = [UIButton buttonWithType:UIButtonTypeSystem];
        rb.frame = CGRectMake(12, y, innerW, 40);
        ApplyDanmakuCardStyle(rb, NO, NO);
        UILabel *rl = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, innerW - 46, 40)];
        rl.text = rule;
        rl.textColor = OrvexDanmakuPanelForeground(NO);
        rl.font = [UIFont systemFontOfSize:13.5];
        rl.userInteractionEnabled = NO;
        [rb addSubview:rl];
        UILabel *del = [[UILabel alloc] initWithFrame:CGRectMake(innerW - 36, 0, 26, 40)];
        del.text = @"×";
        del.textColor = [UIColor colorWithRed:1.0 green:0.45 blue:0.45 alpha:0.9];
        del.font = [UIFont systemFontOfSize:18];
        del.textAlignment = NSTextAlignmentCenter;
        del.userInteractionEnabled = NO;
        [rb addSubview:del];
        [rb addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
          OrvexDanmakuPreferences *next = [OrvexDanmakuPreferences loadFromDefaults];
          NSMutableArray<NSString *> *mut = [next.blockRules mutableCopy];
          if (idx < mut.count) [mut removeObjectAtIndex:idx];
          next.blockRules = mut;
          [next saveToDefaultsAndNotify:YES];
        }] forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:rb];
        y += 46.0;
      }
    }
  } else {
    // Source management page
    CGFloat colW = (innerW - 8.0) * 0.5;
    UIButton *searchBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    searchBtn.frame = CGRectMake(12, y, colW, 44);
    ApplyDanmakuCardStyle(searchBtn, YES, NO);
    [searchBtn setTitle:@"🔍 手动搜番" forState:UIControlStateNormal];
    [searchBtn setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
    searchBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    [searchBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      [weakSelf promptSearchDanmakuAnime];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:searchBtn];

    UIButton *pickBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    pickBtn.frame = CGRectMake(12 + colW + 8.0, y, colW, 44);
    ApplyDanmakuCardStyle(pickBtn, NO, NO);
    [pickBtn setTitle:@"📁 本地 XML/JSON" forState:UIControlStateNormal];
    [pickBtn setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
    pickBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    [pickBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner) return;
      [owner closeControlPopover];
      [owner pickLocalDanmakuFile];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:pickBtn];
    y += 52.0;

    UIButton *refreshBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    refreshBtn.frame = CGRectMake(12, y, innerW, 42);
    ApplyDanmakuCardStyle(refreshBtn, NO, NO);
    [refreshBtn setTitle:(_danmakuLoading ? @"正在拉取弹幕…" : @"↻ 强制重新匹配并拉取") forState:UIControlStateNormal];
    [refreshBtn setTitleColor:OrvexDanmakuPanelForeground(NO) forState:UIControlStateNormal];
    refreshBtn.enabled = !_danmakuLoading;
    [refreshBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      [weakSelf loadDanmakuForCurrentMediaForceRefresh:YES];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:refreshBtn];
    y += 50.0;

    if (_danmakuCandidates.count > 0) {
      UILabel *candHeader = [[UILabel alloc] initWithFrame:CGRectMake(14, y, innerW - 4, 18)];
      candHeader.text = @"候选匹配集（点击切换）";
      candHeader.textColor = OrvexDanmakuPanelForeground(YES);
      candHeader.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
      [scroll addSubview:candHeader];
      y += 22.0;

      for (OrvexDanmakuEpisodeCandidate *cand in _danmakuCandidates) {
        NSString *label = cand.animeTitle.length > 0 && cand.episodeTitle.length > 0
            ? [NSString stringWithFormat:@"%@ · %@", cand.animeTitle, cand.episodeTitle]
            : (cand.episodeTitle.length > 0 ? cand.episodeTitle : cand.animeTitle);
        BOOL selected = [label isEqualToString:_danmakuEpisodeTitle];
        UIButton *cb = [UIButton buttonWithType:UIButtonTypeSystem];
        cb.frame = CGRectMake(12, y, innerW, 44);
        ApplyDanmakuCardStyle(cb, selected, NO);
        UILabel *cl = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, innerW - 24, 44)];
        cl.text = label;
        cl.textColor = OrvexDanmakuPanelForeground(NO);
        cl.font = [UIFont systemFontOfSize:13 weight:selected ? UIFontWeightSemibold : UIFontWeightRegular];
        cl.lineBreakMode = NSLineBreakByTruncatingMiddle;
        cl.userInteractionEnabled = NO;
        [cb addSubview:cl];
        [cb addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
          RCTOrvexVLCPlayer *owner = weakSelf;
          if (!owner) return;
          [[OrvexDanmakuService sharedService] cancelActiveRequests];
          owner->_danmakuLoadToken += 1;
          NSUInteger token = owner->_danmakuLoadToken;
          NSUInteger generation = owner->_viewGeneration;
          NSString *session = [owner->_sessionId copy];
          owner->_danmakuLoading = YES;
          owner->_danmakuSourceSummary = @"正在切换剧集弹幕…";
          [owner renderDanmakuPanel];
          [[OrvexDanmakuService sharedService] fetchCommentsForEpisodeId:cand.episodeId
                                                           episodeTitle:label
                                                               cacheKey:nil
                                                             completion:^(OrvexDanmakuLoadResult *res, NSString *err) {
            RCTOrvexVLCPlayer *strongOwner = weakSelf;
            if (!strongOwner || strongOwner->_danmakuLoadToken != token ||
                strongOwner->_viewGeneration != generation || ![strongOwner->_sessionId isEqualToString:session]) {
              return;
            }
            strongOwner->_danmakuLoading = NO;
            if (res != nil) [strongOwner applyDanmakuLoadResult:res];
            else {
              strongOwner->_danmakuSourceSummary = err ?: @"加载失败";
              [strongOwner renderDanmakuPanel];
            }
          }];
        }] forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:cb];
        y += 50.0;
      }
    }
  }

  CGFloat contentHeight = MAX(120.0, y + 8.0);
  CGFloat totalHeight = MIN(headerH + contentHeight, maxHeight);
  CGRect anchor = (_danmakuGlass && !_danmakuGlass.hidden && CGRectGetWidth(_danmakuGlass.bounds) > 0)
      ? [_danmakuGlass convertRect:_danmakuGlass.bounds toView:host]
      : CGRectMake(CGRectGetMaxX(safe) - 180, CGRectGetMaxY(safe) - 44, 44, 44);
  CGFloat x = MIN(MAX(CGRectGetMidX(anchor) - width * 0.5, CGRectGetMinX(safe)), CGRectGetMaxX(safe) - width);
  CGFloat py = MIN(MAX(CGRectGetMinY(anchor) - totalHeight - 8, CGRectGetMinY(safe)), CGRectGetMaxY(safe) - totalHeight);
  _controlPopoverGlass.frame = CGRectMake(x, py, width, totalHeight);
  scroll.frame = CGRectMake(0, headerH, width, MAX(0, totalHeight - headerH));
  scroll.contentSize = CGSizeMake(width, contentHeight);
  scroll.contentOffset = CGPointMake(0, MIN(preservedOffset.y, MAX(0, contentHeight - CGRectGetHeight(scroll.bounds))));
  [self updateControlGlass:_controlPopoverGlass];
}

@end
