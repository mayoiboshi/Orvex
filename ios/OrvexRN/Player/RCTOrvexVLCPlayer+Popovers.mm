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

@implementation RCTOrvexVLCPlayer (Popovers)

- (void)closeControlPopover
{
  [self endCompareOriginalVideo];
  [self settleAppliedManualSubtitleBeforeDismiss];
  [self invalidateSubtitleDirectoryContext:YES];
  _subtitleDirectoryToken = nil;
  if (_pendingSubtitleCandidate.length) {
    _subtitleIntentRevision += 1;
    [self cancelPendingExternalSubtitlePicker];
  }
  if (_controlPopover == nil) return;
  _subtitleSlotIndex = 0;
  _danmakuPanelPage = nil;
  [_controlPopover removeFromSuperview]; _controlPopover = nil; _controlPopoverGlass = nil; _subtitleChildGlass = nil; _subtitlePanelPage = nil; _controlPopoverKind = nil;
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
}

- (void)refreshActiveControlPopover
{
  if (_controlPopover == nil || _controlPopoverKind.length == 0 ||
      [_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    return;
  }
  if ([_controlPopoverKind isEqualToString:@"danmakuPanel"]) {
    [self renderDanmakuPanel];
    return;
  }
  if ([_controlPopoverKind isEqualToString:@"castPanel"]) {
    [self renderCastPanel];
    return;
  }
  NSString *kind = [_controlPopoverKind copy];
  [self showControlPopover:kind animated:NO toggleIfSame:NO];
}

- (void)applyNativePlaybackRate:(float)rate refreshPopover:(BOOL)refresh
{
  float clamped = MIN(4.0f, MAX(0.25f, rate));
  _player.rate = clamped;
  _preferredRate = clamped;
  [self syncDanmakuPlaybackForceSeek:NO];
  [_speedButton setTitle:[NSString stringWithFormat:@"%@×", OrvexFormatRateValue(clamped)] forState:UIControlStateNormal];
  _activeControlType = @"rate";
  [self emitControlEvent:@"controlRequested" requestId:@"" value:OrvexFormatRateValue(clamped) error:nil];
  if (refresh && [_controlPopoverKind isEqualToString:@"rate"]) {
    [self refreshActiveControlPopover];
  }
}

- (void)applyNativeAudioDelaySeconds:(double)seconds
{
  double clamped = MIN(5.0, MAX(-5.0, seconds));
  _player.currentAudioPlaybackDelay = (NSInteger)llround(clamped * 1000000.0);
  if ([_controlPopoverKind isEqualToString:@"audio"]) {
    [self refreshActiveControlPopover];
  }
}

- (NSString *)fitModeDisplayName:(NSString *)mode
{
  if ([mode isEqualToString:@"stretch"]) return @"拉伸";
  if ([mode isEqualToString:@"fill"]) return @"填充";
  return @"自动";
}

- (void)applyNativeFitMode:(NSString *)mode
{
  NSString *normalized = [mode isEqualToString:@"fill"] ? @"fill"
      : ([mode isEqualToString:@"stretch"] ? @"stretch" : @"full");
  _currentFit = normalized;
  _preferredFit = normalized;
  [self applyFit:normalized requestId:nil];
  _activeControlType = @"fit";
  [self emitControlEvent:@"controlRequested" requestId:@"" value:normalized error:nil];
  [self showGestureFeedback:[NSString stringWithFormat:@"画面尺寸：%@", [self fitModeDisplayName:normalized]] persistent:NO];
  if ([_controlPopoverKind isEqualToString:@"settings"]) {
    [self refreshActiveControlPopover];
  }
}

- (void)showControlPopover:(NSString *)kind
{
  [self showControlPopover:kind animated:YES toggleIfSame:YES];
}

- (void)showControlPopover:(NSString *)kind animated:(BOOL)animated toggleIfSame:(BOOL)toggleIfSame
{
  [self resetTapTransportFeedback];
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    [self cancelActiveGestureRestoringRate:YES];
    [self hideVolumeFeedback];
  }
  if (_player.media == nil) return;
  BOOL same = [_controlPopoverKind isEqualToString:kind];
  CGPoint oldScrollOffset = CGPointZero;
  if (!toggleIfSame && same && _controlPopoverGlass != nil) {
    UIScrollView *oldScroll = (UIScrollView *)[_controlPopoverGlass.contentView viewWithTag:301];
    if ([oldScroll isKindOfClass:UIScrollView.class]) oldScrollOffset = oldScroll.contentOffset;
  }
  [self closeControlPopover];
  if (toggleIfSame && same) return;
  [self closeEpisodePickerOverlay];
  [_fullscreenHideTimer invalidate]; _fullscreenHideTimer = nil;
  UIView *host = _isFullscreen ? _fullscreenController.view : self;
  _controlPopoverKind = kind;
  _controlPopoverHostSize = host.bounds.size;
  _controlPopover = [[UIView alloc] initWithFrame:host.bounds];
  _controlPopover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  _controlPopover.accessibilityViewIsModal = YES;
  UIButton *backdrop = [[UIButton alloc] initWithFrame:_controlPopover.bounds];
  backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  backdrop.accessibilityLabel = @"关闭播放菜单";
  [backdrop addTarget:self action:@selector(closeControlPopover) forControlEvents:UIControlEventTouchUpInside];
  [_controlPopover addSubview:backdrop];

  NSMutableArray<NSDictionary *> *rows = [NSMutableArray new];
  NSString *title = @"播放设置";
  UIView *anchorView = _settingsGlass;
  NSString *symbolName = @"gearshape";
  if ([kind isEqualToString:@"rate"]) {
    title = @"播放速度";
    anchorView = _speedGlass;
    symbolName = @"speedometer";
  } else if ([kind isEqualToString:@"videoAdjust"]) {
    title = @"画面色彩与对比";
    anchorView = _settingsGlass;
    symbolName = @"slider.horizontal.3";
  } else if ([kind isEqualToString:@"chapters"]) {
    title = @"章节导航";
    anchorView = _settingsGlass;
    symbolName = @"list.bullet.rectangle";
    NSArray<OrvexChapterInfo *> *chapters = OrvexExtractPlayerChapters(_player);
    _cachedChapterPlayer = _player;
    _cachedChapterMedia = _player.media;
    _cachedChapters = chapters;
    if (chapters.count == 0) {
      [rows addObject:@{@"title": @"当前视频暂无内嵌章节", @"type": @"noop", @"value": @"", @"disabled": @YES}];
    } else {
      NSInteger curMs = MAX(0, _player.time.intValue);
      OrvexChapterInfo *curChapter = OrvexChapterAtMilliseconds(chapters, curMs);
      for (OrvexChapterInfo *ch in chapters) {
        NSString *badge = ch.kind == OrvexChapterKindOP ? @" · 片头" : (ch.kind == OrvexChapterKindED ? @" · 片尾" : @"");
        NSString *label = [NSString stringWithFormat:@"%@ · %@%@", OrvexFormatPlaybackClock(ch.startMs / 1000), ch.title, badge];
        [rows addObject:@{
          @"title": label,
          @"type": @"jumpChapter",
          @"value": @(ch.index).stringValue,
          @"chapterStartMs": @(ch.startMs),
          @"selected": @(curChapter == ch),
        }];
      }
    }
  } else if ([kind isEqualToString:@"sleepTimer"]) {
    title = @"定时关闭";
    anchorView = _settingsGlass;
    symbolName = @"timer";
    NSArray<NSDictionary *> *timerOpts = @[
      @{@"title": @"关闭", @"mode": @"off", @"minutes": @0, @"selected": @(_sleepTimerMode == OrvexSleepTimerModeOff)},
      @{@"title": @"15 分钟后", @"mode": @"countdown", @"minutes": @15, @"selected": @(_sleepTimerMode == OrvexSleepTimerModeCountdown && _sleepTimerMinutes == 15)},
      @{@"title": @"30 分钟后", @"mode": @"countdown", @"minutes": @30, @"selected": @(_sleepTimerMode == OrvexSleepTimerModeCountdown && _sleepTimerMinutes == 30)},
      @{@"title": @"45 分钟后", @"mode": @"countdown", @"minutes": @45, @"selected": @(_sleepTimerMode == OrvexSleepTimerModeCountdown && _sleepTimerMinutes == 45)},
      @{@"title": @"60 分钟后", @"mode": @"countdown", @"minutes": @60, @"selected": @(_sleepTimerMode == OrvexSleepTimerModeCountdown && _sleepTimerMinutes == 60)},
      @{@"title": @"90 分钟后", @"mode": @"countdown", @"minutes": @90, @"selected": @(_sleepTimerMode == OrvexSleepTimerModeCountdown && _sleepTimerMinutes == 90)},
    ];
    for (NSDictionary *opt in timerOpts) {
      [rows addObject:@{
        @"title": opt[@"title"],
        @"type": @"sleepTimerOption",
        @"value": [NSString stringWithFormat:@"%@:%@", opt[@"mode"], opt[@"minutes"]],
        @"selected": opt[@"selected"],
      }];
    }
  } else if ([kind isEqualToString:@"playbackEndMode"]) {
    title = @"播完后行为";
    anchorView = _settingsGlass;
    symbolName = @"repeat";
    NSString *curMode = OrvexPlaybackEndModeValue();
    NSArray<NSDictionary *> *modeOpts = @[
      @{@"mode": @"pause", @"title": @"播放完暂停"},
      @{@"mode": @"next", @"title": @"播完自动下一集（列表不循环）"},
      @{@"mode": @"listLoop", @"title": @"播完自动下一集（列表循环）"},
      @{@"mode": @"singleLoop", @"title": @"单集循环"},
    ];
    for (NSDictionary *opt in modeOpts) {
      NSString *m = opt[@"mode"];
      [rows addObject:@{
        @"title": opt[@"title"],
        @"type": @"playbackEndModeOption",
        @"value": m,
        @"selected": @([curMode isEqualToString:m]),
      }];
    }
  } else if ([kind isEqualToString:@"delay"]) {
    double delay = (double)_player.currentVideoSubTitleDelay / 1000000.0;
    title = [NSString stringWithFormat:@"字幕同步 %+.1f 秒", delay];
    anchorView = _subtitleGlass;
    symbolName = @"clock.arrow.circlepath";
    [rows addObject:@{@"title":@"提前 0.5 秒", @"type":@"subtitleDelay", @"value":[NSString stringWithFormat:@"%.1f", MAX(-10, delay - .5)]}];
    [rows addObject:@{@"title":@"恢复同步", @"type":@"subtitleDelay", @"value":@"0"}];
    [rows addObject:@{@"title":@"延后 0.5 秒", @"type":@"subtitleDelay", @"value":[NSString stringWithFormat:@"%.1f", MIN(10, delay + .5)]}];
  } else if ([kind isEqualToString:@"audio"] || [kind isEqualToString:@"subtitle"]) {
    BOOL audio = [kind isEqualToString:@"audio"];
    title = audio ? @"音轨" : @"字幕";
    anchorView = audio ? _audioGlass : _subtitleGlass;
    symbolName = audio ? @"waveform" : @"captions.bubble";
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    OrvexModernProductionTracks *tracks = [self modernProductionTracks];
    if (!audio) [self reconcileActiveSubtitleSlots];
    NSNumber *selected = audio
        ? [tracks observedSelectionForSubtitles:NO]
        : ([tracks observedSelectionForSubtitles:YES] ?: [self activeObservedSubtitleTokenForSlot:0] ?: @(-1));
    NSString *type = audio ? @"audioTrack" : @"subtitleTrack";
    [rows addObject:@{@"title": @"关闭", @"type":type, @"value":@"-1", @"selected":@([selected isEqual:@(-1)])}];
    for (NSDictionary *row in [tracks rowsForSubtitles:!audio]) {
      NSNumber *token = row[@"id"];
      if (!audio && ![self modernSubtitleTokenAuthorized:token]) continue;
      NSDictionary *trackedFile = !audio ? _subtitleTrackFiles[token] : nil;
      NSString *aiTitle = [trackedFile[@"route"] isEqual:@"ai"] ? trackedFile[@"name"] : nil;
      NSString *name = aiTitle.length ? aiTitle : ([row[@"name"] length] ? row[@"name"] : (audio ? @"音轨" : @"字幕"));
      [rows addObject:@{@"title":name, @"type":type, @"value":token.stringValue, @"selected":@([token isEqual:selected])}];
    }
#else
    NSArray *names = audio ? _player.audioTrackNames : _player.videoSubTitlesNames;
    NSArray *ids = audio ? _player.audioTrackIndexes : _player.videoSubTitlesIndexes;
    NSString *type = audio ? @"audioTrack" : @"subtitleTrack";
    int selected = audio ? _player.currentAudioTrackIndex : _player.currentVideoSubTitleIndex;
    [rows addObject:@{@"title": @"关闭", @"type":type, @"value":@"-1", @"selected":@(selected < 0)}];
    for (NSUInteger i = 0; i < MIN(names.count, ids.count); i++) {
      if ([ids[i] intValue] < 0) continue;
      [rows addObject:@{@"title":[names[i] description], @"type":type, @"value":[ids[i] description], @"selected":@([ids[i] intValue] == selected)}];
    }
#endif
    if (!audio) {
      BOOL aiGenerating = [OrvexAISubtitleBridge isGenerating];
      [rows addObject:@{@"title":@"加载本地字幕", @"type":@"externalSubtitlePick", @"value":@""}];
      [rows addObject:@{@"title":aiGenerating ? @"取消 AI 字幕生成" : @"AI 离线生成字幕", @"type":aiGenerating ? @"aiCancel" : @"aiGenerate", @"value":@""}];
      [rows addObject:@{@"title":@"字幕同步设置", @"type":@"subtitleSettings", @"value":@""}];
    }
  }

  BOOL isCardRich = ([kind isEqualToString:@"rate"] || [kind isEqualToString:@"audio"] ||
                     [kind isEqualToString:@"settings"] || [kind isEqualToString:@"videoAdjust"]);
  CGRect safe = CGRectInset(UIEdgeInsetsInsetRect(host.bounds, host.safeAreaInsets), 10, 10);
  CGFloat width = MIN(isCardRich ? 316.0 : 286.0, CGRectGetWidth(safe));
  CGFloat contentHeight = 0.0;
  if ([kind isEqualToString:@"rate"]) {
    contentHeight = 206.0;
  } else if ([kind isEqualToString:@"audio"]) {
    contentHeight = 84.0 + (CGFloat)rows.count * 52.0;
  } else if ([kind isEqualToString:@"settings"]) {
    contentHeight = 642.0;
  } else if ([kind isEqualToString:@"videoAdjust"]) {
    contentHeight = 424.0;
  } else {
    contentHeight = (CGFloat)rows.count * 52.0 + 4.0;
  }
  CGFloat height = MIN(50.0 + contentHeight + 10.0, CGRectGetHeight(safe));
  CGRect anchor = (anchorView && !anchorView.hidden && CGRectGetWidth(anchorView.bounds) > 0)
      ? [anchorView convertRect:anchorView.bounds toView:host]
      : CGRectMake(CGRectGetMaxX(safe) - 44, CGRectGetMaxY(safe) - 44, 44, 44);
  CGFloat x = MIN(MAX(CGRectGetMidX(anchor) - width * 0.5, CGRectGetMinX(safe)), CGRectGetMaxX(safe) - width);
  CGFloat y = MIN(MAX(CGRectGetMinY(anchor) - height - 8, CGRectGetMinY(safe)), CGRectGetMaxY(safe) - height);

  _controlPopoverGlass = [[UIVisualEffectView alloc] initWithEffect:OrvexSubtitleGlassEffect()];
  _controlPopoverGlass.frame = CGRectMake(x, y, width, height);
  _controlPopoverGlass.layer.cornerRadius = 24; _controlPopoverGlass.clipsToBounds = YES;
  [self updateControlGlass:_controlPopoverGlass];
  [_controlPopover addSubview:_controlPopoverGlass];

  UIView *glassContent = _controlPopoverGlass.contentView;
  UIButton *headerBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  headerBtn.frame = CGRectMake(6, 3, width - 12, 44);
  headerBtn.accessibilityLabel = [NSString stringWithFormat:@"关闭%@", title];
  UIImageView *headerIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbolName]];
  headerIcon.frame = CGRectMake(10, 12, 20, 20);
  headerIcon.contentMode = UIViewContentModeScaleAspectFit;
  headerIcon.tintColor = OrvexSubtitleForeground(NO);
  headerIcon.userInteractionEnabled = NO;
  [headerBtn addSubview:headerIcon];
  UILabel *heading = [[UILabel alloc] initWithFrame:CGRectMake(38, 4, MAX(0, width - 86), 36)];
  heading.text = title;
  heading.textAlignment = NSTextAlignmentLeft;
  heading.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
  heading.textColor = OrvexSubtitleForeground(NO);
  heading.userInteractionEnabled = NO;
  [headerBtn addSubview:heading];
  UIImageView *collapseIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.down"]];
  collapseIcon.tintColor = UIColor.secondaryLabelColor;
  collapseIcon.frame = CGRectMake(width - 42, 17, 14, 9);
  collapseIcon.userInteractionEnabled = NO;
  [headerBtn addSubview:collapseIcon];
  [headerBtn addTarget:self action:@selector(closeControlPopover) forControlEvents:UIControlEventTouchUpInside];
  [glassContent addSubview:headerBtn];

  UIView *separator = [[UIView alloc] initWithFrame:CGRectMake(16, 48, width - 32, 0.5)];
  separator.backgroundColor = UIColor.separatorColor;
  [glassContent addSubview:separator];

  UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(8, 50, width - 16, height - 50)];
  scroll.tag = 301;
  scroll.clipsToBounds = YES;
  scroll.contentSize = CGSizeMake(width - 16, contentHeight);
  [glassContent addSubview:scroll];

  CGFloat innerW = MAX(0, width - 24);
  NSString *session = [_sessionId copy]; NSUInteger generation = _viewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;

  void (^applyCardAppearance)(UIView *, BOOL, BOOL) = ^(UIView *card, BOOL active, BOOL secondary) {
    card.backgroundColor = active
        ? [UIColor colorWithWhite:1.0 alpha:0.24]
        : (secondary ? [UIColor colorWithWhite:1.0 alpha:0.10] : [UIColor colorWithWhite:0.06 alpha:0.68]);
    card.layer.cornerRadius = 12.0;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = (active
        ? [UIColor colorWithWhite:1.0 alpha:0.38]
        : (secondary ? [UIColor colorWithWhite:1.0 alpha:0.16] : [UIColor colorWithWhite:1.0 alpha:0.12])).CGColor;
    card.clipsToBounds = YES;
  };

  if ([kind isEqualToString:@"rate"]) {
    float currentRate = _player.rate > 0.05f ? _player.rate : (_preferredRate > 0.05f ? _preferredRate : 1.0f);
    OrvexSubtitleBarSlider *rateSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(4, 4, innerW, 42)];
    rateSlider.title = @"播放速度";
    rateSlider.minimumValue = 0.25f;
    rateSlider.maximumValue = 4.0f;
    rateSlider.stepValue = 0.05f;
    rateSlider.accessibilityIdentifier = @"popover-rate-slider";
    rateSlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%@×", OrvexFormatRateValue(v)]; };
    rateSlider.value = MAX(0.25f, MIN(4.0f, currentRate));
    rateSlider.onValueChanged = ^(float v, BOOL ended) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      if (ended) {
        [strongSelf applyNativePlaybackRate:v refreshPopover:YES];
      } else {
        strongSelf->_player.rate = v;
        [strongSelf->_speedButton setTitle:[NSString stringWithFormat:@"%@×", OrvexFormatRateValue(v)] forState:UIControlStateNormal];
      }
    };
    [scroll addSubview:rateSlider];

    NSArray<NSNumber *> *presets = @[@0.5, @0.75, @1.0, @1.25, @1.5, @2.0, @3.0, @4.0];
    CGFloat gap = 8.0;
    CGFloat btnW = (innerW - gap * 3.0) * 0.25;
    [presets enumerateObjectsUsingBlock:^(NSNumber *rateNum, NSUInteger idx, BOOL *stop) {
      NSUInteger row = idx / 4;
      NSUInteger col = idx % 4;
      float presetVal = rateNum.floatValue;
      BOOL isActive = (fabsf(currentRate - presetVal) < 0.02f);
      UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
      btn.frame = CGRectMake(4.0 + col * (btnW + gap), 54.0 + row * 48.0, btnW, 42.0);
      applyCardAppearance(btn, isActive, NO);
      NSString *btnTitle = [NSString stringWithFormat:@"%@×", OrvexFormatRateValue(presetVal)];
      [btn setTitle:btnTitle forState:UIControlStateNormal];
      [btn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
      btn.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.5 weight:isActive ? UIFontWeightBold : UIFontWeightMedium];
      btn.accessibilityTraits |= isActive ? UIAccessibilityTraitSelected : 0;
      [btn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        RCTOrvexVLCPlayer *strongSelf = weakSelf;
        if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
        [strongSelf applyNativePlaybackRate:presetVal refreshPopover:YES];
      }] forControlEvents:UIControlEventTouchUpInside];
      [scroll addSubview:btn];
    }];

    UIButton *resetBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    resetBtn.frame = CGRectMake(4, 152, innerW, 42);
    applyCardAppearance(resetBtn, NO, YES);
    UIButtonConfiguration *resetCfg = [UIButtonConfiguration plainButtonConfiguration];
    resetCfg.image = [UIImage systemImageNamed:@"arrow.counterclockwise"];
    resetCfg.title = @"重置为 1.0×";
    resetCfg.imagePadding = 6;
    resetCfg.baseForegroundColor = OrvexSubtitleForeground(NO);
    resetBtn.configuration = resetCfg;
    [resetBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf applyNativePlaybackRate:1.0f refreshPopover:YES];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:resetBtn];
  } else if ([kind isEqualToString:@"audio"]) {
    double audioDelay = (double)_player.currentAudioPlaybackDelay / 1000000.0;
    UIView *delayCard = [[UIView alloc] initWithFrame:CGRectMake(4, 4, innerW, 48)];
    applyCardAppearance(delayCard, NO, NO);
    UILabel *delayTitle = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, MAX(0, innerW - 156), 48)];
    delayTitle.text = @"音频延迟（秒）";
    delayTitle.textColor = OrvexSubtitleForeground(NO);
    delayTitle.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    [delayCard addSubview:delayTitle];

    UIButton *minusBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    minusBtn.frame = CGRectMake(innerW - 142, 0, 38, 48);
    [minusBtn setTitle:@"−" forState:UIControlStateNormal];
    [minusBtn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
    minusBtn.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightMedium];
    double nextMinus = MAX(-5.0, audioDelay - 0.1);
    [minusBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf applyNativeAudioDelaySeconds:nextMinus];
    }] forControlEvents:UIControlEventTouchUpInside];
    [delayCard addSubview:minusBtn];

    UIButton *resetDelayBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    resetDelayBtn.frame = CGRectMake(innerW - 104, 0, 62, 48);
    [resetDelayBtn setTitle:[NSString stringWithFormat:@"%+.1fs", audioDelay] forState:UIControlStateNormal];
    [resetDelayBtn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
    resetDelayBtn.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightSemibold];
    [resetDelayBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf applyNativeAudioDelaySeconds:0.0];
    }] forControlEvents:UIControlEventTouchUpInside];
    [delayCard addSubview:resetDelayBtn];

    UIButton *plusBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    plusBtn.frame = CGRectMake(innerW - 42, 0, 38, 48);
    [plusBtn setTitle:@"+" forState:UIControlStateNormal];
    [plusBtn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
    plusBtn.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightMedium];
    double nextPlus = MIN(5.0, audioDelay + 0.1);
    [plusBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf applyNativeAudioDelaySeconds:nextPlus];
    }] forControlEvents:UIControlEventTouchUpInside];
    [delayCard addSubview:plusBtn];
    [scroll addSubview:delayCard];

    UILabel *sectionLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 58, innerW - 8, 20)];
    sectionLabel.text = @"音轨选择";
    sectionLabel.textColor = OrvexSubtitleForeground(YES);
    sectionLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    [scroll addSubview:sectionLabel];

    [rows enumerateObjectsUsingBlock:^(NSDictionary *row, NSUInteger index, BOOL *stop) {
      BOOL selectedRow = [row[@"selected"] boolValue];
      NSString *label = row[@"title"] ?: @"音轨";
      BOOL isOff = [row[@"value"] isEqualToString:@"-1"];
      UIButton *cardBtn = [UIButton buttonWithType:UIButtonTypeSystem];
      cardBtn.frame = CGRectMake(4, 82.0 + (CGFloat)index * 52.0, innerW, 46.0);
      applyCardAppearance(cardBtn, selectedRow, NO);
      UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(isOff ? @"speaker.slash" : @"waveform")]];
      icon.tintColor = OrvexSubtitleForeground(NO);
      icon.contentMode = UIViewContentModeScaleAspectFit;
      icon.frame = CGRectMake(14, 14, 18, 18);
      icon.userInteractionEnabled = NO;
      [cardBtn addSubview:icon];
      UILabel *titleLbl = [[UILabel alloc] initWithFrame:CGRectMake(40, 0, MAX(0, innerW - 72), 46)];
      titleLbl.text = label;
      titleLbl.textColor = OrvexSubtitleForeground(NO);
      titleLbl.font = [UIFont systemFontOfSize:14 weight:selectedRow ? UIFontWeightSemibold : UIFontWeightMedium];
      titleLbl.lineBreakMode = NSLineBreakByTruncatingMiddle;
      titleLbl.userInteractionEnabled = NO;
      [cardBtn addSubview:titleLbl];
      if (selectedRow) {
        UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"]];
        check.tintColor = OrvexSubtitleForeground(NO);
        check.frame = CGRectMake(innerW - 28, 15, 15, 15);
        check.userInteractionEnabled = NO;
        [cardBtn addSubview:check];
      }
      cardBtn.accessibilityLabel = label;
      cardBtn.accessibilityTraits |= selectedRow ? UIAccessibilityTraitSelected : 0;
      [cardBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        RCTOrvexVLCPlayer *strongSelf = weakSelf;
        if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
        [strongSelf requestOverlayControl:row[@"type"] value:row[@"value"]];
      }] forControlEvents:UIControlEventTouchUpInside];
      [scroll addSubview:cardBtn];
    }];
  } else if ([kind isEqualToString:@"settings"]) {
    BOOL isFill = [_currentFit isEqualToString:@"fill"];
    BOOL isStretch = [_currentFit isEqualToString:@"stretch"];
    BOOL isAuto = !isFill && !isStretch;
    CGFloat colW = (innerW - 8.0) * 0.5;
    CGFloat col2X = 4.0 + colW + 8.0;

    UIButton *(^makeGridBtn)(CGRect, NSString *, NSString *, BOOL) = ^UIButton *(CGRect f, NSString *sym, NSString *lbl, BOOL act) {
      UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
      b.frame = f;
      applyCardAppearance(b, act, NO);
      UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
      cfg.image = [UIImage systemImageNamed:sym];
      cfg.title = lbl;
      cfg.imagePadding = 6;
      cfg.baseForegroundColor = OrvexSubtitleForeground(NO);
      b.configuration = cfg;
      b.accessibilityLabel = lbl;
      b.accessibilityTraits |= act ? UIAccessibilityTraitSelected : 0;
      return b;
    };

    UIButton *(^makeFitBtn)(CGRect, NSString *, NSString *, BOOL) = ^UIButton *(CGRect f, NSString *sym, NSString *lbl, BOOL act) {
      UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
      b.frame = f;
      applyCardAppearance(b, act, NO);
      UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
      cfg.image = [UIImage systemImageNamed:sym withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightMedium]];
      cfg.title = lbl;
      cfg.imagePadding = 4;
      cfg.contentInsets = NSDirectionalEdgeInsetsMake(0, 4, 0, 4);
      cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *incoming) {
        NSMutableDictionary *attrs = [incoming mutableCopy];
        attrs[NSFontAttributeName] = [UIFont systemFontOfSize:13 weight:act ? UIFontWeightSemibold : UIFontWeightMedium];
        return attrs;
      };
      cfg.baseForegroundColor = OrvexSubtitleForeground(NO);
      b.configuration = cfg;
      b.accessibilityLabel = lbl;
      b.accessibilityTraits |= act ? UIAccessibilityTraitSelected : 0;
      return b;
    };

    CGFloat fitGap = 6.0;
    CGFloat col3W = (innerW - fitGap * 2.0) / 3.0;
    NSArray<NSDictionary *> *fitModes = @[
      @{@"mode": @"full", @"sym": @"aspectratio", @"lbl": @"自动", @"act": @(isAuto)},
      @{@"mode": @"stretch", @"sym": @"arrow.left.and.right.square", @"lbl": @"拉伸", @"act": @(isStretch)},
      @{@"mode": @"fill", @"sym": @"rectangle.arrowtriangle.2.outward", @"lbl": @"填充", @"act": @(isFill)},
    ];
    [fitModes enumerateObjectsUsingBlock:^(NSDictionary *fm, NSUInteger idx, BOOL *stop) {
      UIButton *fb = makeFitBtn(CGRectMake(4.0 + (CGFloat)idx * (col3W + fitGap), 4, col3W, 48), fm[@"sym"], fm[@"lbl"], [fm[@"act"] boolValue]);
      NSString *m = fm[@"mode"];
      [fb addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        RCTOrvexVLCPlayer *strongSelf = weakSelf;
        if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
        [strongSelf applyNativeFitMode:m];
      }] forControlEvents:UIControlEventTouchUpInside];
      [scroll addSubview:fb];
    }];

    UIScreen *screen = [self currentDisplayScreen];
    double currentBrightnessPct = screen != nil ? MAX(5.0, MIN(100.0, screen.brightness * 100.0)) : 50.0;
    OrvexSubtitleBarSlider *brightnessSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(4, 60, innerW, 42)];
    brightnessSlider.title = @"画面亮度";
    brightnessSlider.minimumValue = 0.0f;
    brightnessSlider.maximumValue = 1.0f;
    brightnessSlider.stepValue = 0.05f;
    brightnessSlider.accessibilityIdentifier = @"popover-settings-brightness";
    brightnessSlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%.0f%%", v * 100.0f]; };
    brightnessSlider.value = (float)(currentBrightnessPct / 100.0);
    brightnessSlider.onValueChanged = ^(float v, BOOL ended) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      if ([strongSelf setDisplayBrightnessPercent:MAX(5.0, (double)v * 100.0)]) {
        [strongSelf emitDisplayLevels];
      }
    };
    [scroll addSubview:brightnessSlider];

    UIButton *subEntryBtn = makeGridBtn(CGRectMake(4, 110, colW, 48), @"textformat.size", @"字幕设置", NO);
    [subEntryBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      if (strongSelf->_isFullscreen && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
        [strongSelf showSubtitlePanelPage:@"style"];
      } else {
        [strongSelf showControlPopover:@"subtitle"];
      }
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:subEntryBtn];

    UIButton *audioEntryBtn = makeGridBtn(CGRectMake(col2X, 110, colW, 48), @"waveform", @"音轨设置", NO);
    [audioEntryBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf showControlPopover:@"audio"];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:audioEntryBtn];

    float currentRate = _player.rate > 0.05f ? _player.rate : (_preferredRate > 0.05f ? _preferredRate : 1.0f);
    UIButton *rateRowBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    rateRowBtn.frame = CGRectMake(4, 166, innerW, 46);
    applyCardAppearance(rateRowBtn, NO, NO);
    UIImageView *rateIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"speedometer"]];
    rateIcon.tintColor = OrvexSubtitleForeground(NO);
    rateIcon.contentMode = UIViewContentModeScaleAspectFit;
    rateIcon.frame = CGRectMake(14, 14, 18, 18);
    rateIcon.userInteractionEnabled = NO;
    [rateRowBtn addSubview:rateIcon];
    UILabel *rateTitle = [[UILabel alloc] initWithFrame:CGRectMake(40, 0, 88, 46)];
    rateTitle.text = @"播放速度";
    rateTitle.textColor = OrvexSubtitleForeground(NO);
    rateTitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    rateTitle.userInteractionEnabled = NO;
    [rateRowBtn addSubview:rateTitle];
    UILabel *rateVal = [[UILabel alloc] initWithFrame:CGRectMake(132, 0, MAX(0, innerW - 158), 46)];
    rateVal.text = [NSString stringWithFormat:@"%@×", OrvexFormatRateValue(currentRate)];
    rateVal.textColor = OrvexSubtitleForeground(YES);
    rateVal.font = [UIFont monospacedDigitSystemFontOfSize:13.5 weight:UIFontWeightMedium];
    rateVal.textAlignment = NSTextAlignmentRight;
    rateVal.userInteractionEnabled = NO;
    [rateRowBtn addSubview:rateVal];
    UIImageView *rateChevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    rateChevron.tintColor = UIColor.secondaryLabelColor;
    rateChevron.frame = CGRectMake(innerW - 20, 16, 8, 14);
    rateChevron.userInteractionEnabled = NO;
    [rateRowBtn addSubview:rateChevron];
    [rateRowBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf showControlPopover:@"rate"];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:rateRowBtn];

    NSArray<OrvexChapterInfo *> *chapters = OrvexExtractPlayerChapters(_player);
    _cachedChapterPlayer = _player;
    _cachedChapterMedia = _player.media;
    _cachedChapters = chapters;
    OrvexChapterInfo *curChapter = OrvexChapterAtMilliseconds(chapters, MAX(0, _player.time.intValue));
    NSString *chapterSummary = chapters.count > 0
        ? (curChapter ? curChapter.title : [NSString stringWithFormat:@"%lu 章节", (unsigned long)chapters.count])
        : @"无章节";
    NSInteger skipSeconds = OrvexSkipIntroSeconds();
    NSString *skipSummary = skipSeconds > 0 ? [NSString stringWithFormat:@"%ld 秒", (long)skipSeconds] : @"关闭";
    NSString *timerSummary = @"关闭";
    if (_sleepTimerMode == OrvexSleepTimerModeEndOfEpisode) {
      timerSummary = @"播完本集";
    } else if (_sleepTimerMode == OrvexSleepTimerModeCountdown) {
      NSInteger remSec = MAX(0, (NSInteger)ceil(_sleepTimerDeadline - CACurrentMediaTime()));
      timerSummary = OrvexFormatPlaybackClock(remSec);
    }
    NSString *endModeVal = OrvexPlaybackEndModeValue();
    NSString *endModeSummary = OrvexPlaybackEndModeLabel(endModeVal, YES);
    BOOL bgAudioOn = OrvexBackgroundAudioEnabled();
    BOOL autoMiniOn = OrvexAutoMiniWindowEnabled();

    UIButton *(^makeSettingRowBtn)(CGFloat, NSString *, NSString *, NSString *, BOOL) = ^UIButton *(CGFloat y, NSString *sym, NSString *ttl, NSString *val, BOOL active) {
      UIButton *rb = [UIButton buttonWithType:UIButtonTypeSystem];
      rb.frame = CGRectMake(4, y, innerW, 46);
      applyCardAppearance(rb, active, NO);
      UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sym]];
      ic.tintColor = OrvexSubtitleForeground(NO);
      ic.contentMode = UIViewContentModeScaleAspectFit;
      ic.frame = CGRectMake(14, 14, 18, 18);
      ic.userInteractionEnabled = NO;
      [rb addSubview:ic];
      UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(40, 0, 108, 46)];
      tLbl.text = ttl;
      tLbl.textColor = OrvexSubtitleForeground(NO);
      tLbl.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
      tLbl.userInteractionEnabled = NO;
      [rb addSubview:tLbl];
      UILabel *vLbl = [[UILabel alloc] initWithFrame:CGRectMake(148, 0, MAX(0, innerW - 172), 46)];
      vLbl.text = val;
      vLbl.textColor = OrvexSubtitleForeground(YES);
      vLbl.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
      vLbl.textAlignment = NSTextAlignmentRight;
      vLbl.lineBreakMode = NSLineBreakByTruncatingTail;
      vLbl.userInteractionEnabled = NO;
      [rb addSubview:vLbl];
      UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
      chev.tintColor = UIColor.secondaryLabelColor;
      chev.frame = CGRectMake(innerW - 20, 16, 8, 14);
      chev.userInteractionEnabled = NO;
      [rb addSubview:chev];
      rb.accessibilityLabel = [NSString stringWithFormat:@"%@：%@", ttl, val];
      return rb;
    };

    UIButton *chapterRowBtn = makeSettingRowBtn(218, @"list.bullet.rectangle", @"章节导航", chapterSummary, NO);
    [chapterRowBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf showControlPopover:@"chapters"];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:chapterRowBtn];

    UIButton *skipRowBtn = makeSettingRowBtn(270, @"forward.end", @"跳过片头", skipSummary, skipSeconds > 0);
    [skipRowBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      NSInteger nextSkip = OrvexNextCycledSkipIntroSeconds(OrvexSkipIntroSeconds());
      OrvexSetSkipIntroSeconds(nextSkip);
      [strongSelf updateSkipIntroButtonState];
      [strongSelf showControlPopover:@"settings" animated:NO toggleIfSame:NO];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:skipRowBtn];

    UIButton *endModeRowBtn = makeSettingRowBtn(322, @"repeat", @"播完后行为", endModeSummary, ![endModeVal isEqualToString:@"pause"]);
    [endModeRowBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf showControlPopover:@"playbackEndMode"];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:endModeRowBtn];

    UIButton *timerRowBtn = makeSettingRowBtn(374, @"timer", @"定时关闭", timerSummary, _sleepTimerMode != OrvexSleepTimerModeOff);
    [timerRowBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf showControlPopover:@"sleepTimer"];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:timerRowBtn];

    UIButton *bgAudioBtn = makeSettingRowBtn(426, @"headphones", @"后台播放声音", bgAudioOn ? @"已开启" : @"已关闭", bgAudioOn);
    [bgAudioBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      OrvexSetBackgroundAudioEnabled(!OrvexBackgroundAudioEnabled());
      [strongSelf showControlPopover:@"settings" animated:NO toggleIfSame:NO];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:bgAudioBtn];

    UIButton *autoMiniBtn = makeSettingRowBtn(478, @"pip", @"退出自动小窗", autoMiniOn ? @"已开启" : @"已关闭", autoMiniOn);
    [autoMiniBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      BOOL nextOn = !OrvexAutoMiniWindowEnabled();
      OrvexSetAutoMiniWindowEnabled(nextOn);
      strongSelf->_activeControlType = @"autoMiniWindow";
      [strongSelf emitControlEvent:@"controlRequested" requestId:@"" value:(nextOn ? @"true" : @"false") error:nil];
      [strongSelf showControlPopover:@"settings" animated:NO toggleIfSame:NO];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:autoMiniBtn];

    OrvexVideoAdjustConfig *adjustCfg = [OrvexVideoAdjustConfig loadFromDefaults];
    UIButton *colorRowBtn = makeSettingRowBtn(530, @"slider.horizontal.3", @"画面色彩与对比", [adjustCfg displayPresetName], ![adjustCfg isNeutral]);
    [colorRowBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      [strongSelf showControlPopover:@"videoAdjust"];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:colorRowBtn];

    BOOL hudOn = OrvexPlaybackStatsHudEnabled();
    UIButton *hudRowBtn = makeSettingRowBtn(582, @"gauge.with.dots.needle.33percent", @"播放信息 HUD", hudOn ? @"已开启" : @"已关闭", hudOn);
    [hudRowBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
      BOOL nextHud = !OrvexPlaybackStatsHudEnabled();
      OrvexSetPlaybackStatsHudEnabled(nextHud);
      [strongSelf updateStatsHUDVisibilityAndTimer];
      strongSelf->_activeControlType = @"statsHud";
      [strongSelf emitControlEvent:@"controlApplied" requestId:@"" value:(nextHud ? @"true" : @"false") error:nil];
      [strongSelf showControlPopover:@"settings" animated:NO toggleIfSame:NO];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:hudRowBtn];
  } else if ([kind isEqualToString:@"videoAdjust"]) {
    [self renderVideoAdjustPopoverInScroll:scroll innerWidth:innerW];
  } else {
    [rows enumerateObjectsUsingBlock:^(NSDictionary *row, NSUInteger index, BOOL *stop) {
      BOOL selectedRow = [row[@"selected"] boolValue];
      NSString *label = row[@"title"];
      BOOL disabledRow = [row[@"disabled"] boolValue];
      UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
      button.frame = CGRectMake(4, 4.0 + (CGFloat)index * 52.0, innerW, 46.0);
      button.enabled = !disabledRow;
      applyCardAppearance(button, selectedRow, NO);
      UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, MAX(0, innerW - 44), 46)];
      lbl.text = label;
      lbl.textColor = OrvexSubtitleForeground(NO);
      lbl.font = [UIFont systemFontOfSize:14.5 weight:selectedRow ? UIFontWeightSemibold : UIFontWeightMedium];
      lbl.lineBreakMode = NSLineBreakByTruncatingMiddle;
      lbl.userInteractionEnabled = NO;
      [button addSubview:lbl];
      if (selectedRow) {
        UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"]];
        check.tintColor = OrvexSubtitleForeground(NO);
        check.frame = CGRectMake(innerW - 28, 15, 15, 15);
        check.userInteractionEnabled = NO;
        [button addSubview:check];
      }
      button.accessibilityLabel = label;
      button.accessibilityTraits |= selectedRow ? UIAccessibilityTraitSelected : 0;
      [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        RCTOrvexVLCPlayer *strongSelf = weakSelf;
        if (!strongSelf || strongSelf->_viewGeneration != generation || ![strongSelf->_sessionId isEqualToString:session]) return;
        NSString *type = row[@"type"];
        if ([type isEqualToString:@"pickVideo"]) { [strongSelf closeControlPopover]; [strongSelf pickVideo]; }
        else if ([type isEqualToString:@"noop"]) { return; }
        else if ([type isEqualToString:@"jumpChapter"]) {
          NSInteger chIdx = [row[@"value"] integerValue];
          NSInteger startMs = [row[@"chapterStartMs"] integerValue];
          [strongSelf closeControlPopover];
          [strongSelf jumpToChapterIndex:chIdx fallbackMs:startMs label:label];
        } else if ([type isEqualToString:@"sleepTimerOption"]) {
          [strongSelf applySleepTimerOption:row[@"value"]];
          [strongSelf closeControlPopover];
        } else if ([type isEqualToString:@"playbackEndModeOption"]) {
          OrvexSetPlaybackEndModeValue(row[@"value"]);
          strongSelf->_activeControlType = @"playbackEndMode";
          [strongSelf emitControlEvent:@"controlRequested" requestId:@"" value:row[@"value"] error:nil];
          [strongSelf showGestureFeedback:OrvexPlaybackEndModeLabel(row[@"value"], YES) persistent:NO];
          [strongSelf closeControlPopover];
        } else if ([type isEqualToString:@"aiGenerate"]) { [strongSelf closeControlPopover]; [strongSelf startAISubtitleGenerationForRequestId:nil]; }
        else if ([type isEqualToString:@"aiCancel"]) { [OrvexAISubtitleBridge cancelCurrentGeneration]; [strongSelf closeControlPopover]; }
        else if ([type isEqualToString:@"subtitleSettings"]) {
          [strongSelf showControlPopover:@"delay"];
        } else [strongSelf requestOverlayControl:type value:row[@"value"]];
      }] forControlEvents:UIControlEventTouchUpInside];
      [scroll addSubview:button];
    }];
  }

  if (!toggleIfSame) {
    scroll.contentOffset = CGPointMake(0, MIN(MAX(0, oldScrollOffset.y), MAX(0, scroll.contentSize.height - CGRectGetHeight(scroll.bounds))));
  }
  [self updateControlGlass:_controlPopoverGlass];
  [host addSubview:_controlPopover];
  if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
    _controlPopoverGlass.alpha = 0;
    _controlPopoverGlass.transform = CGAffineTransformMakeScale(0.96, 0.96);
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
      self->_controlPopoverGlass.alpha = 1;
      self->_controlPopoverGlass.transform = CGAffineTransformIdentity;
    } completion:nil];
  }
  UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, heading);
}

@end
