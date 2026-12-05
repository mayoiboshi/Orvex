#import "RCTOrvexVLCPlayer+Private.h"
#import <objc/runtime.h>

@interface OrvexSubtitleRowsTableAdapter : NSObject <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy) NSArray<NSDictionary *> *rows;
@property (nonatomic, copy) void (^configureButton)(UIButton *button, NSDictionary *row);
@property (nonatomic, copy) void (^onSelectRow)(NSDictionary *row);
@end

@implementation OrvexSubtitleRowsTableAdapter

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
  (void)tableView;
  (void)section;
  return (NSInteger)_rows.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
  (void)tableView;
  NSDictionary *row = _rows[(NSUInteger)indexPath.row];
  if (row[@"candidate"]) return 78.0;
  if (row[@"onlineItem"]) return 74.0;
  return 50.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
  static NSString *const kReuseId = @"OrvexSubtitleRowCell";
  UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kReuseId];
  UIButton *button = nil;
  if (!cell) {
    cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kReuseId];
    cell.backgroundColor = UIColor.clearColor;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.tag = 9001;
    button.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [cell.contentView addSubview:button];
  } else {
    button = (UIButton *)[cell.contentView viewWithTag:9001];
  }
  NSDictionary *row = _rows[(NSUInteger)indexPath.row];
  CGFloat itemHeight = row[@"candidate"] ? 78 : (row[@"onlineItem"] ? 74 : 50);
  button.frame = CGRectMake(4, 0, MAX(0, CGRectGetWidth(tableView.bounds) - 24), itemHeight - 2);
  [button removeTarget:nil action:NULL forControlEvents:UIControlEventTouchUpInside];
  if (self.configureButton) {
    self.configureButton(button, row);
  }
  [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    (void)action;
    if (self.onSelectRow) self.onSelectRow(row);
  }] forControlEvents:UIControlEventTouchUpInside];
  return cell;
}

@end

@implementation RCTOrvexVLCPlayer (SubtitlePanel)

- (void)showSubtitlePanelPage:(NSString *)page
{
  [self resetTapTransportFeedback];
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    [self cancelActiveGestureRestoringRate:YES];
    [self hideVolumeFeedback];
  }
  if (!_isFullscreen || !_fullscreenPresented || _player.media == nil) return;
  if ([page isEqual:@"local"] && ![self subtitleExternalActionsAllowed]) return;
  if (![_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self closeControlPopover];
    [self closeEpisodePickerOverlay];
    [_fullscreenHideTimer invalidate];
    _fullscreenHideTimer = nil;
    UIView *host = _fullscreenController.view;
    OrvexSubtitlePopoverView *overlay = [[OrvexSubtitlePopoverView alloc] initWithFrame:host.bounds];
    __weak RCTOrvexVLCPlayer *weakOwner = self;
    overlay.onEscape = ^{
      RCTOrvexVLCPlayer *owner = weakOwner;
      if (!owner) return;
      if ([owner->_subtitlePanelPage isEqual:@"root"]) [owner closeControlPopover];
      else if ([owner->_subtitlePanelPage isEqual:@"textColor"] ||
               [owner->_subtitlePanelPage isEqual:@"outlineColor"] ||
               [owner->_subtitlePanelPage isEqual:@"font"]) [owner showSubtitlePanelPage:@"style"];
      else [owner showSubtitlePanelPage:@"root"];
    };
    _controlPopover = overlay;
    _controlPopover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _controlPopover.accessibilityViewIsModal = YES;
    _controlPopoverKind = @"subtitlePanel";
    _controlPopoverHostSize = host.bounds.size;
    UIButton *backdrop = [[UIButton alloc] initWithFrame:host.bounds];
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    backdrop.accessibilityLabel = @"关闭字幕菜单";
    [backdrop addTarget:self action:@selector(closeControlPopover) forControlEvents:UIControlEventTouchUpInside];
    [_controlPopover addSubview:backdrop];
    _controlPopoverGlass = [[UIVisualEffectView alloc] initWithEffect:OrvexSubtitleGlassEffect()];
    _controlPopoverGlass.layer.cornerRadius = 24;
    _controlPopoverGlass.clipsToBounds = YES;
    [_controlPopover addSubview:_controlPopoverGlass];
    [self updateControlGlass:_controlPopoverGlass];
    [host addSubview:_controlPopover];
  }
  BOOL openingPopover = (_subtitlePanelPage == nil);
  if ([_subtitlePanelPage isEqualToString:@"local"] && ![page isEqualToString:@"local"]) {
    [self settleAppliedManualSubtitleBeforeDismiss];
    [self invalidateSubtitleDirectoryContext:YES];
    _subtitleDirectoryToken = nil;
    if (_pendingSubtitleCandidate.length) {
      _subtitleIntentRevision += 1;
      [self cancelPendingExternalSubtitlePicker];
    }
  }
  if (!_subtitleParseRequested && !_subtitleInventoryResolved) {
    // A deliberate menu reopening may retry after the automatic bounded budget.
    if (_subtitleParseAttempts >= 3) {
      _subtitleParseAttempts = 0;
      _subtitleParseRetryAfter = 0;
    }
    [self requestSubtitleInventoryParseIfNeeded];
  }
  NSString *previousPage = _subtitlePanelPage;
  _subtitlePanelPage = page;
  if (!_subtitleInventoryResolved) {
    [self refreshEmbeddedSubtitleInventory];
  }
  [self renderSubtitlePanel];
  if (openingPopover && !UIAccessibilityIsReduceMotionEnabled()) {
    _controlPopoverGlass.alpha = 0;
    _controlPopoverGlass.transform = CGAffineTransformMakeScale(0.96, 0.96);
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
      self->_controlPopoverGlass.alpha = 1;
      self->_controlPopoverGlass.transform = CGAffineTransformIdentity;
    } completion:nil];
  }
  if (![previousPage isEqual:page]) {
    NSArray *pages = @[@"embedded", @"local", @"online", @"ai", @"style"];
    NSUInteger index = [pages indexOfObject:previousPage ?: @""];
    UIView *focus = [page isEqual:@"root"]
        ? [_controlPopoverGlass.contentView viewWithTag:100 + (index == NSNotFound ? 0 : index)]
        : [_subtitleChildGlass.contentView viewWithTag:200];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, focus);
  }
}

- (NSMutableArray<NSDictionary *> *)buildSubtitleChildRowsForPage:(NSString *)page
                                                  currentSlotToken:(NSNumber *)currentSlotToken
                                                    otherSlotToken:(NSNumber *)otherSlotToken
                                                 mountedLocalTokens:(NSArray<NSNumber *> *)mountedLocalTokens
                                                mountedOnlineTokens:(NSArray<NSNumber *> *)mountedOnlineTokens
                                                      cachedAIURL:(NSURL *)cachedAIURL
                                                         cachedAI:(NSDictionary *)cachedAI
                                                   cachedAIActive:(BOOL)cachedAIActive
                                                     aiGenerating:(BOOL)aiGenerating
                                                     aiBannerText:(NSString *)aiBannerText
{
  NSMutableArray<NSDictionary *> *rows = [NSMutableArray new];
  if ([page isEqualToString:@"embedded"]) {
    if (_embeddedSubtitleTracks.count == 0) {
      [rows addObject:@{
        @"title": _subtitleInventoryResolved ? @"当前视频未检测到内嵌字幕" : @"正在读取内嵌字幕轨…",
        @"info": @YES,
      }];
    } else {
      for (NSDictionary *track in _embeddedSubtitleTracks ?: @[]) {
        NSNumber *trackId = track[@"id"];
        BOOL isCurrent = [trackId isEqual:currentSlotToken];
        BOOL isOther = [trackId isEqual:otherSlotToken];
        NSString *suffix = isOther ? (_subtitleSlotIndex == 0 ? @"（副字幕使用中）" : @"（主字幕使用中）") : @"";
        [rows addObject:@{
          @"title": [NSString stringWithFormat:@"%@%@", track[@"name"] ?: @"内嵌字幕", suffix],
          @"track": trackId,
          @"selected": @(isCurrent),
        }];
      }
    }
    [rows addObject:@{@"title": @"重新检测内嵌字幕", @"action": @"rescanEmbedded"}];
  } else if ([page isEqualToString:@"local"]) {
    for (NSNumber *token in mountedLocalTokens) {
      NSDictionary *file = _subtitleTrackFiles[token];
      BOOL isCur = [token isEqual:currentSlotToken];
      BOOL isOth = [token isEqual:otherSlotToken];
      NSString *suffix = isOth ? (_subtitleSlotIndex == 0 ? @"（副字幕使用中）" : @"（主字幕使用中）") : @"";
      [rows addObject:@{
        @"title": [NSString stringWithFormat:@"%@%@", file[@"name"] ?: @"本地字幕", suffix],
        @"track": token,
        @"selected": @(isCur),
      }];
    }
    [rows addObject:@{@"title":@"重新扫描", @"action":@"scan"}];
    [rows addObject:@{@"title":@"智能匹配", @"action":@"smart"}];
    if (_subtitleDirectoryItems.count == 0) {
      [rows addObject:@{@"title":_subtitleDirectoryScanned ? @"没有可选同目录字幕，可从文件导入" : @"扫描当前视频所在目录，或从文件选择", @"info":@YES}];
    }
    for (NSDictionary *item in _subtitleDirectoryItems ?: @[]) {
      NSNumber *track = _subtitleDirectoryTracks[item[@"id"]];
      [rows addObject:@{
        @"title":item[@"name"],
        @"candidate":item[@"id"],
        @"reason":item[@"reason"] ?: @"",
        @"recommended":item[@"recommended"] ?: @NO,
        @"selected":@(track && [track isEqual:currentSlotToken]),
      }];
    }
    [rows addObject:@{@"title":@"从文件选择", @"action":@"import"}];
  } else if ([page isEqualToString:@"online"]) {
    NSString *effectiveQuery = [self effectiveOnlineSubtitleQuery];
    NSString *tokenState = OrvexOnlineSubtitleReadAssrtToken().length > 0 ? @"已配置" : @"未配置（可选）";
    if (_onlineSubtitleStatus.length > 0) {
      [rows addObject:@{@"title":_onlineSubtitleStatus, @"info":@YES}];
    }
    NSString *tokenStatus = OrvexOnlineSubtitleReadAssrtToken().length > 0 ? @"已配置" : @"未配置";
    [rows addObject:@{
      @"title":[NSString stringWithFormat:@"来源：迅雷公开字幕库（ASSRT %@）", tokenStatus],
      @"info":@YES,
    }];
    [rows addObject:@{
      @"title":[NSString stringWithFormat:@"关键词：%@", effectiveQuery.length > 0 ? effectiveQuery : @"未识别（点击输入）"],
      @"action":@"onlineEditQuery",
    }];
    [rows addObject:@{
      @"title":_onlineSubtitleSearching ? @"正在搜索…" : (_onlineSubtitleSearched ? @"重新搜索" : @"开始搜索"),
      @"action":@"onlineSearch",
      @"disabled":@(_onlineSubtitleSearching || _onlineSubtitleDownloading),
    }];
    NSMutableSet<NSNumber *> *displayedOnlineTokens = [NSMutableSet new];
    for (NSDictionary *item in _onlineSubtitleItems ?: @[]) {
      NSString *itemId = item[@"id"];
      NSNumber *track = itemId.length ? _onlineSubtitleTracks[itemId] : nil;
      if (track) [displayedOnlineTokens addObject:track];
      BOOL isCur = track && [track isEqual:currentSlotToken];
      BOOL isOth = track && [track isEqual:otherSlotToken];
      NSString *meta = item[@"meta"] ?: @"网络字幕";
      if (isOth) {
        meta = [meta stringByAppendingString:(_subtitleSlotIndex == 0 ? @" · 副字幕使用中" : @" · 主字幕使用中")];
      }
      [rows addObject:@{
        @"title":item[@"name"] ?: @"网络字幕",
        @"subtitle":meta,
        @"onlineItem":item,
        @"selected":@(isCur),
        @"disabled":@(_onlineSubtitleSearching || _onlineSubtitleDownloading),
      }];
    }
    for (NSNumber *token in mountedOnlineTokens) {
      if ([displayedOnlineTokens containsObject:token]) continue;
      NSDictionary *file = _subtitleTrackFiles[token];
      BOOL isCur = [token isEqual:currentSlotToken];
      BOOL isOth = [token isEqual:otherSlotToken];
      NSString *suffix = isOth ? (_subtitleSlotIndex == 0 ? @"（副字幕使用中）" : @"（主字幕使用中）") : @"";
      [rows addObject:@{
        @"title":[NSString stringWithFormat:@"%@%@", file[@"name"] ?: @"网络字幕", suffix],
        @"track":token,
        @"selected":@(isCur),
      }];
    }
    [rows addObject:@{
      @"title":[NSString stringWithFormat:@"ASSRT Token：%@", tokenState],
      @"action":@"onlineConfigAssrt",
    }];
  } else if ([page isEqualToString:@"ai"]) {
    if (aiBannerText.length > 0) [rows addObject:@{@"title":aiBannerText, @"info":@YES}];
    NSString *asrTitle = [OrvexAISubtitleBridge selectedModelTitle];
    NSString *transTitle = [OrvexAISubtitleBridge selectedTranslationModelTitle];
    NSString *langCode = [OrvexAISubtitleBridge sourceLanguage];
    NSString *langTitle = [langCode isEqualToString:@"ja"] ? @"日语" : ([langCode isEqualToString:@"en"] ? @"英语" : ([langCode isEqualToString:@"zh"] ? @"中文" : @"自动"));
    NSString *modeCode = [OrvexAISubtitleBridge outputMode];
    NSString *modeTitle = [modeCode isEqualToString:@"chinese"] ? @"仅中文" : ([modeCode isEqualToString:@"original"] ? @"原文" : @"双语");
    [rows addObject:@{@"title":[NSString stringWithFormat:@"识别模型：%@", asrTitle], @"action":@"aiCycleModel", @"disabled":@(aiGenerating)}];
    [rows addObject:@{@"title":[NSString stringWithFormat:@"翻译引擎：%@", transTitle], @"action":@"aiCycleTranslationModel", @"disabled":@(aiGenerating)}];
    [rows addObject:@{@"title":[NSString stringWithFormat:@"识别语言：%@", langTitle], @"action":@"aiCycleLanguage", @"disabled":@(aiGenerating)}];
    [rows addObject:@{@"title":[NSString stringWithFormat:@"输出格式：%@", modeTitle], @"action":@"aiCycleOutputMode", @"disabled":@(aiGenerating)}];
    if (cachedAIURL != nil) {
      NSString *cachedLabel = cachedAIActive
          ? [NSString stringWithFormat:@"已启用本地 AI 字幕（%@）", cachedAI[@"displayName"] ?: @"AI 字幕"]
          : [NSString stringWithFormat:@"启用已保存的 AI 字幕（%@）", cachedAI[@"displayName"] ?: @"AI 字幕"];
      [rows addObject:@{@"title":cachedLabel, @"action":@"aiAttachCached", @"selected":@(cachedAIActive), @"disabled":@(aiGenerating)}];
    }
    [rows addObject:@{@"title":aiGenerating ? @"取消生成" : (cachedAIURL != nil ? @"重新生成 AI 字幕" : @"开始生成 AI 字幕"), @"action":aiGenerating ? @"aiCancel" : @"aiGenerate"}];
    if (cachedAIURL != nil) {
      [rows addObject:@{@"title":@"删除本集 AI 字幕", @"action":@"aiDeleteCached", @"destructive":@YES, @"disabled":@(aiGenerating)}];
    }
  }
  return rows;
}

- (void)renderSubtitleStylePageInScroll:(UIScrollView *)scroll
                             innerWidth:(CGFloat)innerW
                           delaySeconds:(double)delaySeconds
                              fontScale:(float)fontScale
                                session:(NSString *)session
                             generation:(NSUInteger)generation
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  UIView *(^makeCard)(CGRect, UIColor *) = ^UIView *(CGRect frame, UIColor *bg) {
    UIView *card = [[UIView alloc] initWithFrame:frame];
    card.backgroundColor = bg ?: [UIColor colorWithWhite:0.06 alpha:0.68];
    card.layer.cornerRadius = 12.0;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    card.clipsToBounds = YES;
    return card;
  };
  void (^sendDelayValue)(double) = ^(double nextSeconds) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    [owner applyNativeSubtitleDelaySeconds:nextSeconds];
  };

  // 1. 字幕延迟（秒）Stepper Card
  UIView *delayCard = makeCard(CGRectMake(4, 4, innerW, 48), nil);
  UILabel *delayTitle = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, MAX(0, innerW - 156), 48)];
  delayTitle.text = @"字幕延迟（秒）";
  delayTitle.textColor = OrvexSubtitleForeground(NO);
  delayTitle.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
  [delayCard addSubview:delayTitle];

  UIButton *minusBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  minusBtn.frame = CGRectMake(innerW - 142, 0, 38, 48);
  minusBtn.accessibilityIdentifier = @"subtitle-style-delay-minus";
  [minusBtn setTitle:@"−" forState:UIControlStateNormal];
  [minusBtn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
  minusBtn.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightMedium];
  double minusSeconds = MAX(-10.0, delaySeconds - 0.5);
  [minusBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) { sendDelayValue(minusSeconds); }]
     forControlEvents:UIControlEventTouchUpInside];
  [delayCard addSubview:minusBtn];

  UIButton *resetDelayBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  resetDelayBtn.frame = CGRectMake(innerW - 104, 0, 62, 48);
  resetDelayBtn.accessibilityIdentifier = @"subtitle-style-delay-reset";
  [resetDelayBtn setTitle:[NSString stringWithFormat:@"%+.1fs", delaySeconds] forState:UIControlStateNormal];
  [resetDelayBtn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
  resetDelayBtn.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightSemibold];
  [resetDelayBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) { sendDelayValue(0.0); }]
          forControlEvents:UIControlEventTouchUpInside];
  [delayCard addSubview:resetDelayBtn];

  UIButton *plusBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  plusBtn.frame = CGRectMake(innerW - 42, 0, 38, 48);
  plusBtn.accessibilityIdentifier = @"subtitle-style-delay-plus";
  [plusBtn setTitle:@"+" forState:UIControlStateNormal];
  [plusBtn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
  plusBtn.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightMedium];
  double plusSeconds = MIN(10.0, delaySeconds + 0.5);
  [plusBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) { sendDelayValue(plusSeconds); }]
    forControlEvents:UIControlEventTouchUpInside];
  [delayCard addSubview:plusBtn];
  [scroll addSubview:delayCard];

  // 2. 字幕尺寸 BarSlider
  OrvexSubtitleBarSlider *sizeSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(4, 60, innerW, 42)];
  sizeSlider.title = @"字幕尺寸";
  sizeSlider.minimumValue = 0.5f;
  sizeSlider.maximumValue = 2.0f;
  sizeSlider.stepValue = 0.05f;
  sizeSlider.accessibilityIdentifier = @"subtitle-style-size";
  sizeSlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%.1fx", v]; };
  sizeSlider.value = fontScale;
  sizeSlider.onValueChanged = ^(float v, BOOL ended) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    [owner applySubtitleFontScale:v];
    OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
    st.fontScale = owner->_subtitleFontScale;
    OrvexSubtitleStyleSave(st);
    OrvexPushLiveSubtitleStyle(st);
    if (ended) {
      [owner applyLiveStyleOptionsToCurrentMedia];
      [owner renderSubtitlePanel];
    }
  };
  [scroll addSubview:sizeSlider];

  // 3. 字幕位置 BarSlider (0% = 底部默认 ~ 100% = 屏幕顶部)
  OrvexSubtitleBarSlider *posSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(4, 110, innerW, 42)];
  posSlider.title = @"字幕位置";
  posSlider.minimumValue = 0.0f;
  posSlider.maximumValue = 100.0f;
  posSlider.stepValue = 5.0f;
  posSlider.accessibilityIdentifier = @"subtitle-style-position";
  posSlider.valueFormatter = ^NSString *(float v) {
    NSInteger pct = (NSInteger)llroundf(v);
    if (pct <= 0) return @"默认";
    if (pct >= 100) return @"顶部";
    return [NSString stringWithFormat:@"上移 %ld%%", (long)pct];
  };
  posSlider.value = (float)style.marginBottom;
  posSlider.onValueChanged = ^(float v, BOOL ended) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
    st.marginBottom = (NSInteger)llroundf(v);
    OrvexSubtitleStyleSave(st);
    OrvexPushLiveSubtitleStyle(st);
    if (ended) {
      [owner applyLiveStyleOptionsToCurrentMedia];
      [owner renderSubtitlePanel];
    }
  };
  [scroll addSubview:posSlider];

  // 4. 字幕透明度 BarSlider
  OrvexSubtitleBarSlider *alphaSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(4, 160, innerW, 42)];
  alphaSlider.title = @"字幕透明度";
  alphaSlider.minimumValue = 0.3f;
  alphaSlider.maximumValue = 1.0f;
  alphaSlider.stepValue = 0.05f;
  alphaSlider.accessibilityIdentifier = @"subtitle-style-opacity";
  alphaSlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%.0f%%", v * 100.0f]; };
  alphaSlider.value = style.opacity;
  alphaSlider.onValueChanged = ^(float v, BOOL ended) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
    st.opacity = v;
    OrvexSubtitleStyleSave(st);
    OrvexPushLiveSubtitleStyle(st);
    if (ended) {
      [owner applyLiveStyleOptionsToCurrentMedia];
      [owner renderSubtitlePanel];
    }
  };
  [scroll addSubview:alphaSlider];

  // 5. 2x2 Grid: 粗体 / 阴影 / 文字颜色 / 描边颜色
  CGFloat colW = (innerW - 8.0) * 0.5;
  CGFloat col2X = 4.0 + colW + 8.0;

  UIButton *boldBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  boldBtn.frame = CGRectMake(4, 210, colW, 44);
  boldBtn.accessibilityIdentifier = @"subtitle-style-bold";
  boldBtn.backgroundColor = style.bold ? [UIColor colorWithWhite:1.0 alpha:0.24] : [UIColor colorWithWhite:0.06 alpha:0.68];
  boldBtn.layer.cornerRadius = 12.0;
  boldBtn.layer.borderWidth = 0.5;
  boldBtn.layer.borderColor = (style.bold ? [UIColor colorWithWhite:1.0 alpha:0.38] : [UIColor colorWithWhite:1.0 alpha:0.12]).CGColor;
  NSMutableAttributedString *boldTitle = [[NSMutableAttributedString alloc] initWithString:@"B  "
      attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:16 weight:UIFontWeightBold],
                   NSForegroundColorAttributeName: OrvexSubtitleForeground(NO)}];
  [boldTitle appendAttributedString:[[NSAttributedString alloc] initWithString:@"粗体"
      attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:14 weight:UIFontWeightMedium],
                   NSForegroundColorAttributeName: OrvexSubtitleForeground(NO)}]];
  [boldBtn setAttributedTitle:boldTitle forState:UIControlStateNormal];
  [boldBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
    st.bold = !st.bold;
    OrvexSubtitleStyleSave(st);
    [owner applyLiveStyleOptionsToCurrentMedia];
    [owner renderSubtitlePanel];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:boldBtn];

  UIButton *shadowBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  shadowBtn.frame = CGRectMake(col2X, 210, colW, 44);
  shadowBtn.accessibilityIdentifier = @"subtitle-style-shadow";
  shadowBtn.backgroundColor = style.shadowEnabled ? [UIColor colorWithWhite:1.0 alpha:0.24] : [UIColor colorWithWhite:0.06 alpha:0.68];
  shadowBtn.layer.cornerRadius = 12.0;
  shadowBtn.layer.borderWidth = 0.5;
  shadowBtn.layer.borderColor = (style.shadowEnabled ? [UIColor colorWithWhite:1.0 alpha:0.38] : [UIColor colorWithWhite:1.0 alpha:0.12]).CGColor;
  UIButtonConfiguration *shadowCfg = [UIButtonConfiguration plainButtonConfiguration];
  shadowCfg.image = [UIImage systemImageNamed:@"shadow"];
  shadowCfg.title = @"阴影";
  shadowCfg.imagePadding = 6;
  shadowCfg.baseForegroundColor = OrvexSubtitleForeground(NO);
  shadowBtn.configuration = shadowCfg;
  [shadowBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
    st.shadowEnabled = !st.shadowEnabled;
    OrvexSubtitleStyleSave(st);
    [owner applyLiveStyleOptionsToCurrentMedia];
    [owner renderSubtitlePanel];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:shadowBtn];

  UIButton *textColorBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  textColorBtn.frame = CGRectMake(4, 262, colW, 44);
  textColorBtn.accessibilityIdentifier = @"subtitle-style-text-color";
  textColorBtn.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.68];
  textColorBtn.layer.cornerRadius = 12.0;
  textColorBtn.layer.borderWidth = 0.5;
  textColorBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
  UILabel *tcLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, MAX(0, colW - 44), 44)];
  tcLabel.text = @"文字颜色";
  tcLabel.textColor = OrvexSubtitleForeground(NO);
  tcLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
  tcLabel.userInteractionEnabled = NO;
  [textColorBtn addSubview:tcLabel];
  OrvexSubtitleColorSwatchView *tcSwatch = [[OrvexSubtitleColorSwatchView alloc] initWithFrame:CGRectMake(colW - 34, 10, 24, 24)];
  tcSwatch.swatchColor = OrvexUIColorFromRGBHex(style.textColorHex);
  [textColorBtn addSubview:tcSwatch];
  [textColorBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    [owner showSubtitlePanelPage:@"textColor"];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:textColorBtn];

  UIButton *outlineColorBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  outlineColorBtn.frame = CGRectMake(col2X, 262, colW, 44);
  outlineColorBtn.accessibilityIdentifier = @"subtitle-style-outline-color";
  outlineColorBtn.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.68];
  outlineColorBtn.layer.cornerRadius = 12.0;
  outlineColorBtn.layer.borderWidth = 0.5;
  outlineColorBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
  UILabel *ocLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, MAX(0, colW - 44), 44)];
  ocLabel.text = @"描边颜色";
  ocLabel.textColor = OrvexSubtitleForeground(NO);
  ocLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
  ocLabel.userInteractionEnabled = NO;
  [outlineColorBtn addSubview:ocLabel];
  OrvexSubtitleColorSwatchView *ocSwatch = [[OrvexSubtitleColorSwatchView alloc] initWithFrame:CGRectMake(colW - 34, 10, 24, 24)];
  ocSwatch.swatchColor = OrvexUIColorFromRGBHex(style.outlineColorHex);
  [outlineColorBtn addSubview:ocSwatch];
  [outlineColorBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    [owner showSubtitlePanelPage:@"outlineColor"];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:outlineColorBtn];

  // 6. 描边粗细 Switch Card
  UIView *outlineCard = makeCard(CGRectMake(4, 314, innerW, 48), nil);
  UIImageView *outlineIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"pencil.tip.crop.circle"]];
  outlineIcon.tintColor = OrvexSubtitleForeground(NO);
  outlineIcon.contentMode = UIViewContentModeScaleAspectFit;
  outlineIcon.frame = CGRectMake(14, 15, 18, 18);
  [outlineCard addSubview:outlineIcon];
  UILabel *outlineLabel = [[UILabel alloc] initWithFrame:CGRectMake(40, 0, MAX(0, innerW - 110), 48)];
  outlineLabel.text = @"描边粗细";
  outlineLabel.textColor = OrvexSubtitleForeground(NO);
  outlineLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
  [outlineCard addSubview:outlineLabel];
  UISwitch *outlineSwitch = [UISwitch new];
  outlineSwitch.on = style.outlineEnabled;
  outlineSwitch.accessibilityIdentifier = @"subtitle-style-outline-switch";
  outlineSwitch.frame = CGRectMake(innerW - 63, 8.5, 51, 31);
  [outlineSwitch addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
    st.outlineEnabled = ((UISwitch *)action.sender).isOn;
    OrvexSubtitleStyleSave(st);
    [owner applyLiveStyleOptionsToCurrentMedia];
    [owner renderSubtitlePanel];
  }] forControlEvents:UIControlEventValueChanged];
  [outlineCard addSubview:outlineSwitch];
  [scroll addSubview:outlineCard];

  // 7. 字幕背景 Switch Card
  UIView *bgCard = makeCard(CGRectMake(4, 370, innerW, 48), nil);
  UIImageView *bgIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"captions.bubble"]];
  bgIcon.tintColor = OrvexSubtitleForeground(NO);
  bgIcon.contentMode = UIViewContentModeScaleAspectFit;
  bgIcon.frame = CGRectMake(14, 15, 18, 18);
  [bgCard addSubview:bgIcon];
  UILabel *bgLabel = [[UILabel alloc] initWithFrame:CGRectMake(40, 0, MAX(0, innerW - 110), 48)];
  bgLabel.text = @"字幕背景";
  bgLabel.textColor = OrvexSubtitleForeground(NO);
  bgLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
  [bgCard addSubview:bgLabel];
  UISwitch *bgSwitch = [UISwitch new];
  bgSwitch.on = style.backgroundEnabled;
  bgSwitch.accessibilityIdentifier = @"subtitle-style-background-switch";
  bgSwitch.frame = CGRectMake(innerW - 63, 8.5, 51, 31);
  [bgSwitch addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
    st.backgroundEnabled = ((UISwitch *)action.sender).isOn;
    OrvexSubtitleStyleSave(st);
    [owner applyLiveStyleOptionsToCurrentMedia];
    [owner renderSubtitlePanel];
  }] forControlEvents:UIControlEventValueChanged];
  [bgCard addSubview:bgSwitch];
  [scroll addSubview:bgCard];

  // 8. 自定义字体 Card
  UIButton *fontCard = [UIButton buttonWithType:UIButtonTypeSystem];
  fontCard.frame = CGRectMake(4, 426, innerW, 48);
  fontCard.accessibilityIdentifier = @"subtitle-style-font";
  fontCard.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.68];
  fontCard.layer.cornerRadius = 12.0;
  fontCard.layer.borderWidth = 0.5;
  fontCard.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
  UIImageView *fontIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"textformat"]];
  fontIcon.tintColor = OrvexSubtitleForeground(NO);
  fontIcon.contentMode = UIViewContentModeScaleAspectFit;
  fontIcon.frame = CGRectMake(14, 15, 18, 18);
  fontIcon.userInteractionEnabled = NO;
  [fontCard addSubview:fontIcon];
  UILabel *fontTitle = [[UILabel alloc] initWithFrame:CGRectMake(40, 0, 72, 48)];
  fontTitle.text = @"自定义字体";
  fontTitle.textColor = OrvexSubtitleForeground(NO);
  fontTitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
  fontTitle.userInteractionEnabled = NO;
  [fontCard addSubview:fontTitle];
  UILabel *fontValue = [[UILabel alloc] initWithFrame:CGRectMake(116, 0, MAX(0, innerW - 142), 48)];
  fontValue.text = OrvexSubtitleFontDisplayName(OrvexSubtitleStyleLoadFontName());
  fontValue.textColor = OrvexSubtitleForeground(YES);
  fontValue.font = [UIFont systemFontOfSize:13];
  fontValue.textAlignment = NSTextAlignmentRight;
  fontValue.lineBreakMode = NSLineBreakByTruncatingTail;
  fontValue.userInteractionEnabled = NO;
  [fontCard addSubview:fontValue];
  UIImageView *fontChevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
  fontChevron.tintColor = UIColor.secondaryLabelColor;
  fontChevron.frame = CGRectMake(innerW - 20, 17, 8, 14);
  fontChevron.userInteractionEnabled = NO;
  [fontCard addSubview:fontChevron];
  [fontCard addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    [owner showSubtitlePanelPage:@"font"];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:fontCard];

  // 9. 重置 Card
  UIButton *resetCard = [UIButton buttonWithType:UIButtonTypeSystem];
  resetCard.frame = CGRectMake(4, 482, innerW, 42);
  resetCard.accessibilityIdentifier = @"subtitle-style-reset";
  resetCard.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
  resetCard.layer.cornerRadius = 12.0;
  resetCard.layer.borderWidth = 0.5;
  resetCard.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
  UIButtonConfiguration *resetCfg = [UIButtonConfiguration plainButtonConfiguration];
  resetCfg.image = [UIImage systemImageNamed:@"arrow.counterclockwise"];
  resetCfg.title = @"重置";
  resetCfg.imagePadding = 6;
  resetCfg.baseForegroundColor = OrvexSubtitleForeground(NO);
  resetCard.configuration = resetCfg;
  [resetCard addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    [owner resetAllSubtitleStyleSettings];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:resetCard];

  UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(8, 530, MAX(0, innerW - 8), 28)];
  hint.text = @"所有样式与字体对 SRT / AI / ASS 字幕均生效（保留 ASS 定位特效）";
  hint.font = [UIFont systemFontOfSize:11];
  hint.textColor = OrvexSubtitleForeground(YES);
  hint.numberOfLines = 2;
  [scroll addSubview:hint];
}

- (void)renderSubtitleColorPageInScroll:(UIScrollView *)scroll
                             innerWidth:(CGFloat)innerW
                         pickingOutline:(BOOL)pickingOutline
                                session:(NSString *)session
                             generation:(NSUInteger)generation
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  uint32_t currentHex = pickingOutline ? style.outlineColorHex : style.textColorHex;

  UIView *previewCard = [[UIView alloc] initWithFrame:CGRectMake(4, 4, innerW, 48)];
  previewCard.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.68];
  previewCard.layer.cornerRadius = 12.0;
  previewCard.layer.borderWidth = 0.5;
  previewCard.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
  UILabel *previewSample = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, MAX(0, innerW - 126), 48)];
  previewSample.attributedText = [[NSAttributedString alloc] initWithString:@"字幕颜色预览 Sample"
      attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:16 weight:UIFontWeightBold],
        NSForegroundColorAttributeName: OrvexUIColorFromRGBHex(style.textColorHex),
        NSStrokeColorAttributeName: OrvexUIColorFromRGBHex(style.outlineColorHex),
        NSStrokeWidthAttributeName: @(-3.0),
      }];
  [previewCard addSubview:previewSample];
  UILabel *hexLabel = [[UILabel alloc] initWithFrame:CGRectMake(MAX(14, innerW - 110), 0, 72, 48)];
  hexLabel.text = [NSString stringWithFormat:@"#%06X", (unsigned)(currentHex & 0xFFFFFF)];
  hexLabel.textColor = OrvexSubtitleForeground(YES);
  hexLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium];
  hexLabel.textAlignment = NSTextAlignmentRight;
  [previewCard addSubview:hexLabel];
  UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(innerW - 32, 13, 22, 22)];
  dot.backgroundColor = OrvexUIColorFromRGBHex(currentHex);
  dot.layer.cornerRadius = 11.0;
  dot.layer.borderWidth = 1.0;
  dot.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
  [previewCard addSubview:dot];
  [scroll addSubview:previewCard];

  static const uint32_t kPaletteHex[16] = {
    0xFFFFFF, 0xFFF3C4, 0xFFE04B, 0xFF9F0A,
    0xFF453A, 0xFF6482, 0xBF5AF2, 0x5E5CE6,
    0x0A84FF, 0x64D2FF, 0x30D158, 0xA8E063,
    0xD1D1D6, 0x8E8E93, 0x3A3A3C, 0x000000,
  };
  CGFloat gap = 8.0;
  CGFloat swW = (innerW - gap * 3.0) / 4.0;
  for (int idx = 0; idx < 16; idx++) {
    int row = idx / 4;
    int col = idx % 4;
    uint32_t swatchHex = kPaletteHex[idx];
    UIButton *swatch = [UIButton buttonWithType:UIButtonTypeCustom];
    swatch.frame = CGRectMake(4 + col * (swW + gap), 60 + row * 44, swW, 38);
    swatch.backgroundColor = OrvexUIColorFromRGBHex(swatchHex);
    swatch.layer.cornerRadius = 10.0;
    BOOL isSelected = ((currentHex & 0xFFFFFF) == swatchHex);
    swatch.layer.borderWidth = isSelected ? 2.5 : 0.5;
    swatch.layer.borderColor = (isSelected ? UIColor.whiteColor : [UIColor colorWithWhite:1.0 alpha:0.25]).CGColor;
    swatch.accessibilityLabel = [NSString stringWithFormat:@"颜色 #%06X", (unsigned)swatchHex];
    [swatch addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
      OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
      if (pickingOutline) st.outlineColorHex = swatchHex;
      else st.textColorHex = swatchHex;
      OrvexSubtitleStyleSave(st);
      [owner applyLiveStyleOptionsToCurrentMedia];
      [owner renderSubtitlePanel];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:swatch];
  }

  NSArray<NSString *> *rgbNames = @[@"红 R", @"绿 G", @"蓝 B"];
  int rgbVals[3] = { (int)((currentHex >> 16) & 0xFF), (int)((currentHex >> 8) & 0xFF), (int)(currentHex & 0xFF) };
  for (int ch = 0; ch < 3; ch++) {
    OrvexSubtitleBarSlider *rgbSlider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(4, 240 + ch * 46, innerW, 40)];
    rgbSlider.title = rgbNames[ch];
    rgbSlider.minimumValue = 0.0f;
    rgbSlider.maximumValue = 255.0f;
    rgbSlider.stepValue = 1.0f;
    rgbSlider.valueFormatter = ^NSString *(float v) { return [NSString stringWithFormat:@"%d", (int)llroundf(v)]; };
    rgbSlider.value = (float)rgbVals[ch];
    rgbSlider.onValueChanged = ^(float v, BOOL ended) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
      OrvexSubtitleStyle st = OrvexSubtitleStyleLoad();
      uint32_t hex = pickingOutline ? st.outlineColorHex : st.textColorHex;
      uint32_t byteVal = (uint32_t)MAX(0, MIN(255, (int)llroundf(v)));
      uint32_t shift = (uint32_t)((2 - ch) * 8);
      hex = (hex & ~(0xFFu << shift)) | (byteVal << shift);
      if (pickingOutline) st.outlineColorHex = hex;
      else st.textColorHex = hex;
      OrvexSubtitleStyleSave(st);
      OrvexPushLiveSubtitleStyle(st);
      if (ended) {
        [owner applyLiveStyleOptionsToCurrentMedia];
        [owner renderSubtitlePanel];
      } else {
        hexLabel.text = [NSString stringWithFormat:@"#%06X", (unsigned)(hex & 0xFFFFFF)];
        dot.backgroundColor = OrvexUIColorFromRGBHex(hex);
      }
    };
    [scroll addSubview:rgbSlider];
  }
}

- (void)renderSubtitleFontPageInScroll:(UIScrollView *)scroll
                           fontOptions:(NSArray<NSDictionary *> *)fontOptions
                            innerWidth:(CGFloat)innerW
                               session:(NSString *)session
                            generation:(NSUInteger)generation
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  NSString *activeFontName = OrvexSubtitleStyleLoadFontName();
  NSString *activeFontPath = OrvexSubtitleStyleLoadFontPath();

  UIButton *importFontBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  importFontBtn.frame = CGRectMake(4, 4, innerW, 46);
  importFontBtn.accessibilityIdentifier = @"subtitle-style-font-import";
  importFontBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
  importFontBtn.layer.cornerRadius = 12.0;
  importFontBtn.layer.borderWidth = 0.5;
  importFontBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.20].CGColor;
  UIButtonConfiguration *impCfg = [UIButtonConfiguration plainButtonConfiguration];
  impCfg.image = [UIImage systemImageNamed:@"plus.circle"];
  impCfg.title = @"导入字体 (.ttf / .otf / .ttc)";
  impCfg.imagePadding = 8;
  impCfg.baseForegroundColor = OrvexSubtitleForeground(NO);
  importFontBtn.configuration = impCfg;
  [importFontBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    [owner pickCustomSubtitleFont];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:importFontBtn];

  [fontOptions enumerateObjectsUsingBlock:^(NSDictionary *opt, NSUInteger idx, BOOL *stop) {
    NSString *optName = opt[@"fontName"] ?: @"";
    NSString *optPath = opt[@"fontPath"] ?: @"";
    NSString *optTitle = opt[@"title"] ?: @"默认";
    BOOL isCustom = [opt[@"custom"] boolValue];
    BOOL isActive = (optName.length == 0 && activeFontName.length == 0) ||
        (optName.length > 0 && [optName isEqualToString:activeFontName] &&
         ((optPath.length == 0 && activeFontPath.length == 0) || [optPath isEqualToString:activeFontPath]));

    CGFloat rowY = 58.0 + (CGFloat)idx * 50.0;
    UIView *rowCard = [[UIView alloc] initWithFrame:CGRectMake(4, rowY, innerW, 44)];
    rowCard.backgroundColor = isActive ? [UIColor colorWithWhite:1.0 alpha:0.20] : [UIColor colorWithWhite:0.06 alpha:0.68];
    rowCard.layer.cornerRadius = 12.0;
    rowCard.layer.borderWidth = 0.5;
    rowCard.layer.borderColor = (isActive ? [UIColor colorWithWhite:1.0 alpha:0.38] : [UIColor colorWithWhite:1.0 alpha:0.12]).CGColor;
    [scroll addSubview:rowCard];

    CGFloat deleteW = isCustom ? 40.0 : 0.0;
    UIButton *pickBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    pickBtn.frame = CGRectMake(0, 0, MAX(0, innerW - deleteW), 44);
    UIFont *previewFont = nil;
    if (optName.length > 0) {
      previewFont = [UIFont fontWithName:optName size:14];
      if (!previewFont) {
        NSString *member = [UIFont fontNamesForFamilyName:optName].firstObject;
        if (member.length > 0) previewFont = [UIFont fontWithName:member size:14];
      }
    }
    if (!previewFont) previewFont = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    UILabel *nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, MAX(0, innerW - deleteW - 42), 44)];
    nameLabel.text = optTitle;
    nameLabel.font = previewFont;
    nameLabel.textColor = OrvexSubtitleForeground(NO);
    nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    nameLabel.userInteractionEnabled = NO;
    [pickBtn addSubview:nameLabel];
    if (isActive) {
      UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"]];
      check.tintColor = OrvexSubtitleForeground(NO);
      check.frame = CGRectMake(MAX(0, innerW - deleteW - 26), 14, 15, 15);
      check.userInteractionEnabled = NO;
      [pickBtn addSubview:check];
    }
    [pickBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
      OrvexSubtitleStyleSaveFont(optName, optPath);
      [owner applyLiveStyleOptionsToCurrentMedia];
      [owner renderSubtitlePanel];
    }] forControlEvents:UIControlEventTouchUpInside];
    [rowCard addSubview:pickBtn];

    if (isCustom && optPath.length > 0) {
      UIButton *delBtn = [UIButton buttonWithType:UIButtonTypeSystem];
      delBtn.frame = CGRectMake(innerW - 40, 0, 40, 44);
      delBtn.accessibilityLabel = [NSString stringWithFormat:@"删除字体 %@", optTitle];
      [delBtn setImage:[UIImage systemImageNamed:@"trash"] forState:UIControlStateNormal];
      delBtn.tintColor = UIColor.systemRedColor;
      [delBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
        [owner deleteCustomSubtitleFontAtPath:optPath];
      }] forControlEvents:UIControlEventTouchUpInside];
      [rowCard addSubview:delBtn];
    }
  }];
}

- (void)renderSubtitleGenericRows:(NSArray<NSDictionary *> *)rows
                         inScroll:(UIScrollView *)scroll
                            width:(CGFloat)width
              cachedMountedAIToken:(NSNumber *)cachedMountedAIToken
                          session:(NSString *)session
                       generation:(NSUInteger)generation
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __block CGFloat rowY = 0;
  void (^applyRowPresentation)(UIButton *, NSDictionary *) = ^(UIButton *button, NSDictionary *row) {
    NSString *label = row[@"title"];
    NSString *prefix = [row[@"selected"] boolValue] ? @"✓  " : @"";
    [button setTitle:[NSString stringWithFormat:@"%@%@%@", prefix, label, row[@"page"] ? @"  ›" : @""] forState:UIControlStateNormal];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.titleLabel.font = [UIFont systemFontOfSize:15];
    button.titleLabel.numberOfLines = 2;
    button.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    button.configuration = nil;
    [button setTitleColor:([row[@"destructive"] boolValue] ? UIColor.systemRedColor : OrvexSubtitleForeground(NO)) forState:UIControlStateNormal];
    if ([row[@"destructive"] boolValue]) [button setTitleColor:UIColor.tertiaryLabelColor forState:UIControlStateDisabled];
    button.accessibilityIdentifier = [@"subtitle-child-" stringByAppendingString:row[@"onlineItem"] ? ([@"online-" stringByAppendingString:row[@"onlineItem"][@"id"] ?: @"item"]) : (row[@"track"] ? [NSString stringWithFormat:@"track-%@", row[@"track"]] : (row[@"candidate"] ?: row[@"action"] ?: row[@"page"] ?: @"info"))];
    if (row[@"candidate"]) {
      UIButtonConfiguration *candidate = [UIButtonConfiguration plainButtonConfiguration];
      candidate.title = [NSString stringWithFormat:@"%@%@%@", prefix, [row[@"recommended"] boolValue] ? @"推荐 · " : @"", label];
      candidate.subtitle = row[@"reason"];
      candidate.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
      candidate.baseForegroundColor = OrvexSubtitleForeground(NO);
      candidate.subtitleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *incoming) {
        NSMutableDictionary *attrs = [incoming mutableCopy];
        attrs[NSForegroundColorAttributeName] = OrvexSubtitleForeground(YES);
        return attrs;
      };
      candidate.contentInsets = NSDirectionalEdgeInsetsMake(6, 8, 6, 8);
      button.configuration = candidate;
      button.titleLabel.numberOfLines = 2;
    } else if (row[@"onlineItem"]) {
      UIButtonConfiguration *onlineCfg = [UIButtonConfiguration plainButtonConfiguration];
      onlineCfg.title = [NSString stringWithFormat:@"%@%@", prefix, label];
      onlineCfg.subtitle = row[@"subtitle"] ?: @"网络字幕";
      onlineCfg.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
      onlineCfg.baseForegroundColor = OrvexSubtitleForeground(NO);
      onlineCfg.subtitleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *incoming) {
        NSMutableDictionary *attrs = [incoming mutableCopy];
        attrs[NSForegroundColorAttributeName] = OrvexSubtitleForeground(YES);
        return attrs;
      };
      onlineCfg.contentInsets = NSDirectionalEdgeInsetsMake(6, 8, 6, 8);
      button.configuration = onlineCfg;
      button.titleLabel.numberOfLines = 2;
    }
    button.accessibilityLabel = row[@"candidate"] ? [NSString stringWithFormat:@"%@%@，%@", [row[@"recommended"] boolValue] ? @"推荐，" : @"", label, row[@"reason"]] : label;
    button.accessibilityTraits = UIAccessibilityTraitButton | ([row[@"selected"] boolValue] ? UIAccessibilityTraitSelected : 0);
    button.enabled = ![row[@"info"] boolValue] && ![row[@"disabled"] boolValue];
  };

  void (^handleRowAction)(NSDictionary *) = ^(NSDictionary *row) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
      if (row[@"track"]) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
        [owner selectSubtitleTokenForCurrentSlot:row[@"track"]];
#else
        [owner requestOverlayControl:@"subtitleTrack" value:[row[@"track"] stringValue]];
#endif
      } else if (row[@"page"]) [owner showSubtitlePanelPage:row[@"page"]];
      else if (row[@"onlineItem"]) [owner selectOnlineSubtitleItem:row[@"onlineItem"]];
      else if ([row[@"action"] isEqualToString:@"onlineEditQuery"]) [owner promptOnlineSubtitleQuery];
      else if ([row[@"action"] isEqualToString:@"onlineSearch"]) [owner searchOnlineSubtitlesWithQuery:nil];
      else if ([row[@"action"] isEqualToString:@"onlineConfigAssrt"]) [owner promptOnlineSubtitleAssrtToken];
      else if ([row[@"action"] isEqualToString:@"scan"]) [owner scanSubtitleDirectory];
      else if ([row[@"action"] isEqualToString:@"rescanEmbedded"]) {
        owner->_subtitleInventoryResolved = NO;
        owner->_embeddedSubtitleTracks = nil;
        owner->_subtitleParseRequested = NO;
        owner->_subtitleParseAttempts = 0;
        owner->_subtitleParseRetryAfter = 0;
        [owner refreshEmbeddedSubtitleInventory];
        [owner renderSubtitlePanel];
      } else if ([row[@"action"] isEqualToString:@"import"]) {
        [owner requestOverlayControl:@"externalSubtitlePick" value:@""];
      } else if ([row[@"action"] isEqualToString:@"cycleFontScale"]) {
        NSArray<NSNumber *> *scales = @[@0.75, @0.85, @1.0, @1.2, @1.4, @1.6];
        float cur = owner->_subtitleFontScale > 0 ? owner->_subtitleFontScale : 1.0f;
        NSUInteger closest = 2;
        float bestDiff = 99.0f;
        for (NSUInteger si = 0; si < scales.count; si++) {
          float diff = fabsf(scales[si].floatValue - cur);
          if (diff < bestDiff) { bestDiff = diff; closest = si; }
        }
        [owner applySubtitleFontScale:scales[(closest + 1) % scales.count].floatValue];
        [owner renderSubtitlePanel];
      } else if ([row[@"action"] isEqualToString:@"subtitleDelay"]) {
        owner->_activeControlType = @"subtitleDelay";
        [owner emitControlEvent:@"controlRequested" requestId:@"" value:row[@"delayValue"] error:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
          if (owner && owner->_viewGeneration == generation && [owner->_sessionId isEqualToString:session] &&
              [owner->_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
            [owner renderSubtitlePanel];
          }
        });
      } else if ([row[@"action"] isEqualToString:@"aiCycleModel"]) {
        NSArray *models = @[@"small-q5_1", @"kotoba-v2-q5_0", @"large-v3-turbo-q5_0"];
        NSUInteger mIdx = [models indexOfObject:[OrvexAISubtitleBridge selectedModelId] ?: @"small-q5_1"];
        NSString *nextModel = models[(mIdx == NSNotFound ? 0 : mIdx + 1) % models.count];
        [OrvexAISubtitleBridge updatePreferencesModelId:nextModel translationModelId:nil outputMode:nil sourceLanguage:nil mirrorSource:nil];
        [owner renderSubtitlePanel];
      } else if ([row[@"action"] isEqualToString:@"aiCycleTranslationModel"]) {
        NSArray *tModels = @[@"hy-mt-1.8b-q4", @"qwen2.5-3b-q4", @"apple-system"];
        NSUInteger tIdx = [tModels indexOfObject:[OrvexAISubtitleBridge selectedTranslationModelId] ?: @"hy-mt-1.8b-q4"];
        NSString *nextTrans = tModels[(tIdx == NSNotFound ? 0 : tIdx + 1) % tModels.count];
        [OrvexAISubtitleBridge updatePreferencesModelId:nil translationModelId:nextTrans outputMode:nil sourceLanguage:nil mirrorSource:nil];
        [owner renderSubtitlePanel];
      } else if ([row[@"action"] isEqualToString:@"aiCycleLanguage"]) {
        NSArray *langs = @[@"auto", @"ja", @"en", @"zh"];
        NSUInteger langIdx = [langs indexOfObject:[OrvexAISubtitleBridge sourceLanguage] ?: @"auto"];
        NSString *nextLang = langs[(langIdx == NSNotFound ? 0 : langIdx + 1) % langs.count];
        [OrvexAISubtitleBridge updatePreferencesModelId:nil translationModelId:nil outputMode:nil sourceLanguage:nextLang mirrorSource:nil];
        [owner renderSubtitlePanel];
      } else if ([row[@"action"] isEqualToString:@"aiCycleOutputMode"]) {
        NSArray *modes = @[@"bilingual", @"chinese", @"original"];
        NSUInteger modeIdx = [modes indexOfObject:[OrvexAISubtitleBridge outputMode] ?: @"bilingual"];
        NSString *nextMode = modes[(modeIdx == NSNotFound ? 0 : modeIdx + 1) % modes.count];
        [OrvexAISubtitleBridge updatePreferencesModelId:nil translationModelId:nil outputMode:nextMode sourceLanguage:nil mirrorSource:nil];
        [owner renderSubtitlePanel];
      } else if ([row[@"action"] isEqualToString:@"aiGenerate"]) {
        NSDictionary *cached = owner->_player.media.url ? [OrvexAISubtitleBridge cachedSubtitleForMediaURL:owner->_player.media.url] : nil;
        BOOL hasCachedAI = [cached[@"url"] isKindOfClass:NSURL.class];
        [owner startAISubtitleGenerationForRequestId:nil forceRegenerate:hasCachedAI];
      } else if ([row[@"action"] isEqualToString:@"aiCancel"]) {
        [OrvexAISubtitleBridge cancelCurrentGeneration];
      } else if ([row[@"action"] isEqualToString:@"aiAttachCached"]) {
        NSDictionary *cached = owner->_player.media.url ? [OrvexAISubtitleBridge cachedSubtitleForMediaURL:owner->_player.media.url] : nil;
        NSURL *cachedURL = [cached[@"url"] isKindOfClass:NSURL.class] ? cached[@"url"] : nil;
        if (cachedMountedAIToken != nil) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
          [owner selectSubtitleTokenForCurrentSlot:cachedMountedAIToken];
#else
          [owner requestOverlayControl:@"subtitleTrack" value:cachedMountedAIToken.stringValue];
#endif
        } else if (cachedURL) {
          BOOL attachSecondary = (owner->_subtitleSlotIndex == 1);
          [owner invalidateSubtitleDirectoryContext:YES];
          owner->_subtitleManualIntent = YES;
          owner->_subtitleIntentRevision += 1;
          owner->_aiSubtitleStatusNotice = @"正在启用本地已保存的 AI 字幕…";
          [owner renderSubtitlePanel];
          [owner attachGeneratedAISubtitleAtURL:cachedURL
                                     displayName:cached[@"displayName"] ?: @"AI 字幕"
                                        remember:!attachSecondary
                                 toSecondarySlot:attachSecondary];
        } else {
          owner->_aiSubtitleStatusNotice = @"未找到本地缓存的 AI 字幕";
          [owner renderSubtitlePanel];
        }
      } else if ([row[@"action"] isEqualToString:@"aiDeleteCached"]) {
        BOOL deleted = owner->_player.media.url
            ? [OrvexAISubtitleBridge deleteCachedSubtitleForMediaURL:owner->_player.media.url]
            : NO;
        NSMutableArray<NSNumber *> *aiTokens = [NSMutableArray new];
        for (NSNumber *token in owner->_subtitleTrackFiles) {
          NSDictionary *tracked = owner->_subtitleTrackFiles[token];
          if ([tracked[@"route"] isEqual:@"ai"]) [aiTokens addObject:token];
        }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
        BOOL aiInPrimary = owner->_primarySubtitleToken && [aiTokens containsObject:owner->_primarySubtitleToken];
        BOOL aiInSecondary = owner->_secondarySubtitleToken && [aiTokens containsObject:owner->_secondarySubtitleToken];
        for (NSNumber *token in aiTokens) [owner->_subtitleTrackFiles removeObjectForKey:token];
        [owner invalidateSubtitleDirectoryContext:YES];
        owner->_subtitleManualIntent = YES;
        owner->_subtitleIntentRevision += 1;
        if (aiInPrimary) [owner applySubtitleToken:nil toSecondarySlot:NO session:session generation:generation];
        if (aiInSecondary) [owner applySubtitleToken:nil toSecondarySlot:YES session:session generation:generation];
        NSDictionary *remembered = owner->_subtitleMemoryKey.length ? OrvexSubtitleMemoryRead(owner->_subtitleMemoryKey) : nil;
        if ([remembered[@"route"] isEqual:@"ai"]) {
          OrvexSubtitleMemoryWrite(owner->_subtitleMemoryKey, @{@"kind":@"default"}, nil);
        }
        if ([owner->_subtitleRestoreRecord[@"route"] isEqual:@"ai"]) {
          owner->_subtitleRestoreRecord = nil;
        }
#else
        int currentTrack = owner->_player.currentVideoSubTitleIndex;
        BOOL aiActive = currentTrack >= 0 && [aiTokens containsObject:@(currentTrack)];
        for (NSNumber *token in aiTokens) [owner->_subtitleTrackFiles removeObjectForKey:token];
        [owner invalidateSubtitleDirectoryContext:YES];
        owner->_subtitleManualIntent = YES;
        owner->_subtitleIntentRevision += 1;
        if (aiActive) {
          owner->_activeControlType = @"subtitleTrack";
          [owner emitControlEvent:@"controlRequested" requestId:@"" value:@"-1" error:nil];
        } else {
          NSDictionary *remembered = owner->_subtitleMemoryKey.length ? OrvexSubtitleMemoryRead(owner->_subtitleMemoryKey) : nil;
          if ([remembered[@"route"] isEqual:@"ai"]) {
            OrvexSubtitleMemoryWrite(owner->_subtitleMemoryKey, @{@"kind":@"default"}, nil);
          }
          if ([owner->_subtitleRestoreRecord[@"route"] isEqual:@"ai"]) {
            owner->_subtitleRestoreRecord = nil;
          }
        }
#endif
        owner->_lastTracksJSON = nil;
        [owner emitTrackSnapshot];
        owner->_aiSubtitleStatusNotice = deleted ? @"已删除本集 AI 字幕" : @"未找到可删除的 AI 字幕缓存";
        [owner renderSubtitlePanel];
      } else if (row[@"candidate"]) {
        [owner loadDirectorySubtitle:row[@"candidate"] automatic:NO];
      }
  };

  if (rows.count > 24) {
    NSUInteger firstCandidateIdx = [rows indexOfObjectPassingTest:^BOOL(NSDictionary *obj, NSUInteger idx, BOOL *stop) {
      (void)idx;
      (void)stop;
      return obj[@"candidate"] != nil;
    }];
    if (firstCandidateIdx != NSNotFound) {
      NSArray<NSDictionary *> *headerRows = [rows subarrayWithRange:NSMakeRange(0, firstCandidateIdx)];
      NSArray<NSDictionary *> *listRows = [rows subarrayWithRange:NSMakeRange(firstCandidateIdx, rows.count - firstCandidateIdx)];
      [headerRows enumerateObjectsUsingBlock:^(NSDictionary *row, NSUInteger index, BOOL *stop) {
        (void)index;
        (void)stop;
        CGFloat itemHeight = row[@"candidate"] ? 78 : 50;
        if (row[@"onlineItem"]) itemHeight = 74;
        CGRect frame = CGRectMake(4, rowY, width - 24, itemHeight - 2);
        rowY += itemHeight;
        if ([row[@"action"] isEqualToString:@"smart"]) {
          UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(frame.origin.x + 12, frame.origin.y, frame.size.width - 76, 48)];
          label.text = @"智能匹配";
          label.textColor = OrvexSubtitleForeground(NO);
          label.font = [UIFont systemFontOfSize:15];
          [scroll addSubview:label];
          UISwitch *toggle = [UISwitch new];
          toggle.frame = CGRectMake(width - 88, frame.origin.y + 8, 51, 31);
          toggle.on = self->_subtitleSmartMatching;
          toggle.accessibilityLabel = @"智能匹配";
          toggle.accessibilityIdentifier = @"subtitle-child-smart";
          [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            RCTOrvexVLCPlayer *owner = weakSelf;
            if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
            owner->_subtitleSmartMatching = [(UISwitch *)action.sender isOn];
            if (owner->_subtitleSmartMatching) [owner scanSubtitleDirectory];
            else {
              [owner invalidateSubtitleDirectoryContext:YES];
              owner->_subtitleDirectoryToken = nil;
              owner->_subtitleIntentRevision += 1;
              if (owner->_pendingSubtitleCandidate.length) [owner cancelPendingExternalSubtitlePicker];
              owner->_subtitleDirectoryStatus = @"智能匹配已关闭";
              [owner renderSubtitlePanel];
            }
          }] forControlEvents:UIControlEventValueChanged];
          [scroll addSubview:toggle];
          return;
        }
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.frame = frame;
        applyRowPresentation(button, row);
        [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
          (void)action;
          handleRowAction(row);
        }] forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:button];
      }];
      CGFloat tableHeight = MAX(140.0, CGRectGetHeight(scroll.bounds) - rowY);
      UITableView *table = [[UITableView alloc] initWithFrame:CGRectMake(0, rowY, CGRectGetWidth(scroll.bounds), tableHeight)
                                                      style:UITableViewStylePlain];
      table.tag = 202;
      table.backgroundColor = UIColor.clearColor;
      table.separatorStyle = UITableViewCellSeparatorStyleNone;
      table.showsVerticalScrollIndicator = YES;
      table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
      OrvexSubtitleRowsTableAdapter *adapter = [OrvexSubtitleRowsTableAdapter new];
      adapter.rows = listRows;
      adapter.configureButton = applyRowPresentation;
      adapter.onSelectRow = handleRowAction;
      objc_setAssociatedObject(table, "orvexSubtitleTableAdapter", adapter, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      table.dataSource = adapter;
      table.delegate = adapter;
      [scroll addSubview:table];
      scroll.contentSize = CGSizeMake(CGRectGetWidth(scroll.bounds), rowY + tableHeight);
      return;
    }
  }

  [rows enumerateObjectsUsingBlock:^(NSDictionary *row, NSUInteger index, BOOL *stop) {
    CGFloat itemHeight = row[@"candidate"] ? 78 : 50;
    if (row[@"onlineItem"]) itemHeight = 74;
    CGRect frame = CGRectMake(4, rowY, width - 24, itemHeight - 2);
    rowY += itemHeight;
    if ([row[@"action"] isEqualToString:@"smart"]) {
      UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(frame.origin.x + 12, frame.origin.y, frame.size.width - 76, 48)];
      label.text = @"智能匹配";
      label.textColor = OrvexSubtitleForeground(NO);
      label.font = [UIFont systemFontOfSize:15];
      [scroll addSubview:label];
      UISwitch *toggle = [UISwitch new];
      toggle.frame = CGRectMake(width - 88, frame.origin.y + 8, 51, 31);
      toggle.on = self->_subtitleSmartMatching;
      toggle.accessibilityLabel = @"智能匹配";
      toggle.accessibilityIdentifier = @"subtitle-child-smart";
      [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
        owner->_subtitleSmartMatching = [(UISwitch *)action.sender isOn];
        if (owner->_subtitleSmartMatching) [owner scanSubtitleDirectory];
        else {
          [owner invalidateSubtitleDirectoryContext:YES];
          owner->_subtitleDirectoryToken = nil;
          owner->_subtitleIntentRevision += 1;
          if (owner->_pendingSubtitleCandidate.length) [owner cancelPendingExternalSubtitlePicker];
          owner->_subtitleDirectoryStatus = @"智能匹配已关闭";
          [owner renderSubtitlePanel];
        }
      }] forControlEvents:UIControlEventValueChanged];
      [scroll addSubview:toggle];
      return;
    }
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = frame;
    applyRowPresentation(button, row);
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      (void)action;
      handleRowAction(row);
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:button];
  }];
}

// The parent remains mounted while its selected row owns a separate child floating surface.
- (void)renderSubtitlePanel
{
  if (![_controlPopoverKind isEqualToString:@"subtitlePanel"]) return;
  UIView *host = _fullscreenController.view;
  CGRect safe = UIEdgeInsetsInsetRect(host.bounds, host.safeAreaInsets);
  safe = CGRectInset(safe, 10, 10);
  CGFloat width = MIN(300, CGRectGetWidth(safe));
  CGFloat rowHeight = MAX(50, MIN(62, [UIFont preferredFontForTextStyle:UIFontTextStyleBody].pointSize * 2.7));
  CGFloat slotHeaderHeight = 50.0;
  NSArray *pages = @[@"embedded", @"local", @"online", @"ai", @"style"];
  NSArray *titles = @[@"内嵌字幕", @"本地字幕", @"搜索字幕", @"AI 字幕", @"字幕设置"];
  NSArray *symbols = @[@"text.bubble", @"folder", @"magnifyingglass", @"sparkles", @"textformat.size"];

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  [self reconcileActiveSubtitleSlots];
  NSNumber *currentSlotToken = [self activeObservedSubtitleTokenForSlot:_subtitleSlotIndex];
  NSNumber *otherSlotToken = [self activeObservedSubtitleTokenForSlot:(_subtitleSlotIndex == 1 ? 0 : 1)];
#else
  int legacySelected = _player.currentVideoSubTitleIndex;
  NSNumber *currentSlotToken = (_subtitleSlotIndex == 0 && legacySelected >= 0) ? @(legacySelected) : nil;
  NSNumber *otherSlotToken = (_subtitleSlotIndex == 1 && legacySelected >= 0) ? @(legacySelected) : nil;
#endif
  BOOL currentSlotOff = (currentSlotToken == nil);

  NSMutableArray<NSNumber *> *mountedLocalTokens = [NSMutableArray new];
  NSMutableArray<NSNumber *> *mountedOnlineTokens = [NSMutableArray new];
  NSArray<NSNumber *> *sortedTrackTokens = [_subtitleTrackFiles.allKeys sortedArrayUsingSelector:@selector(compare:)];
  NSDictionary *cachedAI = _player.media.url ? [OrvexAISubtitleBridge cachedSubtitleForMediaURL:_player.media.url] : nil;
  NSURL *cachedAIURL = [cachedAI[@"url"] isKindOfClass:NSURL.class] ? cachedAI[@"url"] : nil;
  NSNumber *cachedMountedAIToken = nil;
  for (NSNumber *token in sortedTrackTokens) {
    NSDictionary *tracked = _subtitleTrackFiles[token];
    NSString *route = tracked[@"route"];
    if ([route isEqual:@"ai"]) {
      NSURL *trackedURL = [tracked[@"url"] isKindOfClass:NSURL.class] ? tracked[@"url"] : nil;
      if (cachedAIURL && trackedURL && [trackedURL.URLByStandardizingPath isEqual:cachedAIURL.URLByStandardizingPath]) {
        cachedMountedAIToken = token;
      }
    } else if ([route isEqual:@"import"] || [route isEqual:@"directory"]) {
      [mountedLocalTokens addObject:token];
    } else if ([route isEqual:@"online"]) {
      [mountedOnlineTokens addObject:token];
    }
  }
  BOOL cachedAIActive = cachedMountedAIToken && [cachedMountedAIToken isEqual:currentSlotToken];
  BOOL aiGenerating = [OrvexAISubtitleBridge isGenerating];
  NSDictionary *aiJob = [OrvexAISubtitleBridge jobStateDictionary];
  NSString *aiStatusMessage = [aiJob[@"statusMessage"] isKindOfClass:NSString.class] ? aiJob[@"statusMessage"] : @"";
  NSString *aiLastError = [aiJob[@"lastError"] isKindOfClass:NSString.class] ? aiJob[@"lastError"] : @"";
  NSString *aiBannerText = aiGenerating
      ? (aiStatusMessage.length ? aiStatusMessage : @"正在生成 AI 字幕…")
      : (_aiSubtitleStatusNotice.length ? _aiSubtitleStatusNotice : aiLastError);
  NSString *aiMenuSubtitle = aiGenerating
      ? (aiStatusMessage.length ? aiStatusMessage : @"正在生成中…")
      : (cachedAIURL != nil
          ? [NSString stringWithFormat:@"%@ · 本地已保存", [OrvexAISubtitleBridge selectedModelTitle]]
          : [OrvexAISubtitleBridge selectedModelTitle]);

  NSString *embeddedSubtitle = @"未检测到内嵌字幕";
  if (!_subtitleInventoryResolved) {
    embeddedSubtitle = @"正在读取字幕轨…";
  } else if (currentSlotToken && _subtitleTrackFiles[currentSlotToken] == nil) {
    for (NSDictionary *track in _embeddedSubtitleTracks ?: @[]) {
      if ([track[@"id"] isEqual:currentSlotToken]) {
        embeddedSubtitle = track[@"name"] ?: @"内嵌字幕已启用";
        break;
      }
    }
  } else if (_embeddedSubtitleTracks.count > 0) {
    embeddedSubtitle = [NSString stringWithFormat:@"%lu 个可用轨道", (unsigned long)_embeddedSubtitleTracks.count];
  }

  NSString *localSubtitle = @"扫描同目录或导入文件";
  if (!_subtitleInventoryResolved) {
    localSubtitle = @"正在读取字幕轨…";
  } else if (currentSlotToken && [mountedLocalTokens containsObject:currentSlotToken]) {
    localSubtitle = _subtitleTrackFiles[currentSlotToken][@"name"] ?: @"本地字幕已启用";
  } else if (_subtitleSmartMatching) {
    localSubtitle = @"智能匹配已开启";
  } else if (mountedLocalTokens.count > 0) {
    localSubtitle = [NSString stringWithFormat:@"已加载 %lu 个本地字幕", (unsigned long)mountedLocalTokens.count];
  }

  NSString *onlineSubtitle = @"按剧集名搜索下载";
  if (currentSlotToken && [mountedOnlineTokens containsObject:currentSlotToken]) {
    onlineSubtitle = _subtitleTrackFiles[currentSlotToken][@"name"] ?: @"网络字幕已启用";
  } else if (_onlineSubtitleSearching) {
    onlineSubtitle = @"正在搜索网络字幕…";
  } else if (_onlineSubtitleItems.count > 0) {
    onlineSubtitle = [NSString stringWithFormat:@"共 %lu 条结果", (unsigned long)_onlineSubtitleItems.count];
  } else if (mountedOnlineTokens.count > 0) {
    onlineSubtitle = [NSString stringWithFormat:@"已加载 %lu 个网络字幕", (unsigned long)mountedOnlineTokens.count];
  }

  double delaySeconds = (double)_player.currentVideoSubTitleDelay / 1000000.0;
  float fontScale = _subtitleFontScale > 0 ? _subtitleFontScale : 1.0f;
  NSString *styleSubtitle = [NSString stringWithFormat:@"%.1fx · %+.1fs", fontScale, delaySeconds];

  NSMutableArray<NSDictionary *> *rootRows = [NSMutableArray new];
  [rootRows addObject:@{
    @"title": @"字幕开关",
    @"subtitle": (currentSlotOff ? @"当前已关闭" : @"当前已开启"),
    @"symbol": @"captions.bubble",
    @"action": @"toggleSlot",
    @"selected": @(!currentSlotOff),
    @"enabled": @YES,
  }];
  NSArray<NSString *> *pageSubtitles = @[embeddedSubtitle, localSubtitle, onlineSubtitle, aiMenuSubtitle, styleSubtitle];
  for (NSUInteger i = 0; i < pages.count; i++) {
    NSString *pageId = pages[i];
    BOOL enabled = [pageId isEqual:@"local"] ? [self subtitleExternalActionsAllowed] : (_player.media != nil);
    [rootRows addObject:@{
      @"title": titles[i],
      @"subtitle": pageSubtitles[i],
      @"symbol": symbols[i],
      @"page": pageId,
      @"pageIndex": @(i),
      @"sectionStart": @(i == 0),
      @"enabled": @(enabled),
    }];
  }

  CGFloat rootHeight = MIN(slotHeaderHeight + rowHeight * rootRows.count + 12, CGRectGetHeight(safe));
  CGRect anchor = [_subtitleGlass convertRect:_subtitleGlass.bounds toView:host];
  CGFloat rootX = MIN(MAX(CGRectGetMidX(anchor) - width * .65, CGRectGetMinX(safe)), CGRectGetMaxX(safe) - width);
  CGFloat rootY = MIN(MAX(CGRectGetMinY(anchor) - rootHeight - 8, CGRectGetMinY(safe)), CGRectGetMaxY(safe) - rootHeight);
  _controlPopoverGlass.frame = CGRectMake(rootX, rootY, width, rootHeight);
  [self updateControlGlass:_controlPopoverGlass];
  BOOL root = [_subtitlePanelPage isEqualToString:@"root"];
  _controlPopoverGlass.alpha = 1;
  _controlPopoverGlass.contentView.alpha = root ? 1 : .64;
  _controlPopoverGlass.accessibilityElementsHidden = !root;

  __weak RCTOrvexVLCPlayer *weakSelf = self;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;

  UISegmentedControl *slotControl = (UISegmentedControl *)[_controlPopoverGlass.contentView viewWithTag:88];
  if (!slotControl) {
    slotControl = [[UISegmentedControl alloc] initWithItems:@[@"主", @"副"]];
    slotControl.tag = 88;
    slotControl.accessibilityIdentifier = @"subtitle-slot-segmented";
    slotControl.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    slotControl.selectedSegmentTintColor = [UIColor colorWithWhite:1.0 alpha:0.26];
    [slotControl setTitleTextAttributes:@{NSForegroundColorAttributeName: OrvexSubtitleForeground(YES),
                                          NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightMedium]}
                               forState:UIControlStateNormal];
    [slotControl setTitleTextAttributes:@{NSForegroundColorAttributeName: OrvexSubtitleForeground(NO),
                                          NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]}
                               forState:UIControlStateSelected];
    [slotControl addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || !owner->_player.media || ![owner->_controlPopoverKind isEqual:@"subtitlePanel"]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      BOOL slotBusy = owner->_pendingSubtitleRequestId.length > 0 || [owner modernSubtitleMutationInProgress];
#else
      BOOL slotBusy = owner->_pendingSubtitleRequestId.length > 0;
#endif
      if (slotBusy) {
        ((UISegmentedControl *)action.sender).selectedSegmentIndex = (owner->_subtitleSlotIndex == 1) ? 1 : 0;
        return;
      }
      owner->_subtitleSlotIndex = ((UISegmentedControl *)action.sender).selectedSegmentIndex == 1 ? 1 : 0;
      [owner renderSubtitlePanel];
    }] forControlEvents:UIControlEventValueChanged];
    [_controlPopoverGlass.contentView addSubview:slotControl];
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  slotControl.enabled = !(_pendingSubtitleRequestId.length > 0 || [self modernSubtitleMutationInProgress]);
#else
  slotControl.enabled = (_pendingSubtitleRequestId.length == 0);
#endif
  slotControl.selectedSegmentIndex = (_subtitleSlotIndex == 1) ? 1 : 0;
  slotControl.frame = CGRectMake(12, 10, width - 24, 32);

  UIView *headerDivider = [_controlPopoverGlass.contentView viewWithTag:89];
  if (!headerDivider) {
    headerDivider = [UIView new];
    headerDivider.tag = 89;
    headerDivider.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    [_controlPopoverGlass.contentView addSubview:headerDivider];
  }
  headerDivider.frame = CGRectMake(12, 48, width - 24, 0.5);

  UIScrollView *parentScroll = (UIScrollView *)[_controlPopoverGlass.contentView viewWithTag:90];
  CGPoint parentOldOffset = parentScroll ? parentScroll.contentOffset : CGPointZero;
  if (!parentScroll) {
    parentScroll = [UIScrollView new];
    parentScroll.tag = 90;
    [_controlPopoverGlass.contentView addSubview:parentScroll];
  }
  for (UIView *subview in parentScroll.subviews) [subview removeFromSuperview];
  parentScroll.frame = CGRectMake(0, slotHeaderHeight, width, MAX(0, rootHeight - slotHeaderHeight));
  parentScroll.contentSize = CGSizeMake(width, rowHeight * rootRows.count + 12);

  [rootRows enumerateObjectsUsingBlock:^(NSDictionary *row, NSUInteger idx, BOOL *stop) {
    CGRect rowFrame = CGRectMake(8, 6 + idx * rowHeight, width - 16, rowHeight);
    if ([row[@"sectionStart"] boolValue]) {
      UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(14, rowFrame.origin.y - 1, width - 28, 0.5)];
      sep.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
      [parentScroll addSubview:sep];
    }
    if ([row[@"action"] isEqualToString:@"toggleSlot"]) {
      UIView *rowView = [[UIView alloc] initWithFrame:rowFrame];
      UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:row[@"symbol"]]];
      iconView.tintColor = OrvexSubtitleForeground(NO);
      iconView.contentMode = UIViewContentModeScaleAspectFit;
      iconView.frame = CGRectMake(12, (rowHeight - 20) / 2, 22, 20);
      [rowView addSubview:iconView];

      UILabel *titleLbl = [[UILabel alloc] initWithFrame:CGRectMake(44, (rowHeight - 22) / 2, rowFrame.size.width - 110, 22)];
      titleLbl.text = row[@"title"];
      titleLbl.textColor = OrvexSubtitleForeground(NO);
      titleLbl.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightRegular];
      [rowView addSubview:titleLbl];

      UISwitch *slotToggle = [UISwitch new];
      slotToggle.on = [row[@"selected"] boolValue];
      slotToggle.accessibilityIdentifier = @"subtitle-root-toggle";
      slotToggle.accessibilityLabel = @"字幕开关";
      slotToggle.frame = CGRectMake(rowFrame.size.width - 61, (rowHeight - 31) / 2, 51, 31);
      [slotToggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqual:session] ||
            ![owner->_controlPopoverKind isEqual:@"subtitlePanel"]) return;
        [owner toggleCurrentSlotSubtitleEnabled:((UISwitch *)action.sender).isOn];
      }] forControlEvents:UIControlEventValueChanged];
      [rowView addSubview:slotToggle];
      [parentScroll addSubview:rowView];
      return;
    }
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = rowFrame;
    if (row[@"pageIndex"]) button.tag = 100 + [row[@"pageIndex"] unsignedIntegerValue];
    NSString *idSuffix = row[@"page"] ?: (row[@"track"] ? [NSString stringWithFormat:@"track-%@", row[@"track"]] : row[@"action"]);
    button.accessibilityIdentifier = [@"subtitle-root-" stringByAppendingString:idSuffix ?: @"row"];
    button.enabled = [row[@"enabled"] boolValue];
    BOOL isSelected = [row[@"selected"] boolValue];
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.image = [UIImage systemImageNamed:row[@"symbol"]];
    config.imagePadding = 12;
    config.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:19];
    config.title = [NSString stringWithFormat:@"%@%@", isSelected ? @"✓  " : @"", row[@"title"]];
    config.subtitle = row[@"subtitle"];
    config.baseForegroundColor = OrvexSubtitleForeground(NO);
    config.subtitleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *incoming) {
      NSMutableDictionary *attrs = [incoming mutableCopy];
      attrs[NSForegroundColorAttributeName] = OrvexSubtitleForeground(YES);
      return attrs;
    };
    config.contentInsets = NSDirectionalEdgeInsetsMake(6, 10, 6, row[@"page"] ? 30 : 12);
    config.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
    button.configuration = config;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.accessibilityTraits |= isSelected ? UIAccessibilityTraitSelected : 0;
    button.accessibilityLabel = config.subtitle.length ? [NSString stringWithFormat:@"%@，%@", row[@"title"], config.subtitle] : row[@"title"];
    if (row[@"page"]) {
      UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
      chevron.tag = 110;
      chevron.userInteractionEnabled = NO;
      chevron.tintColor = UIColor.secondaryLabelColor;
      chevron.frame = CGRectMake(CGRectGetWidth(button.bounds) - 22, (rowHeight - 14) / 2, 9, 14);
      [button addSubview:chevron];
    }
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqual:session] ||
          ![owner->_controlPopoverKind isEqual:@"subtitlePanel"]) return;
      if (row[@"page"]) {
        NSString *targetPage = row[@"page"];
        [owner showSubtitlePanelPage:[owner->_subtitlePanelPage isEqual:targetPage] ? @"root" : targetPage];
      } else if (row[@"track"]) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
        [owner selectSubtitleTokenForCurrentSlot:row[@"track"]];
#else
        [owner requestOverlayControl:@"subtitleTrack" value:[row[@"track"] stringValue]];
#endif
      }
    }] forControlEvents:UIControlEventTouchUpInside];
    [parentScroll addSubview:button];
  }];
  parentScroll.contentOffset = CGPointMake(0, MIN(MAX(0, parentOldOffset.y), MAX(0, parentScroll.contentSize.height - CGRectGetHeight(parentScroll.bounds))));
  [self updateControlGlass:_controlPopoverGlass];

  if (root) {
    [_subtitleChildGlass removeFromSuperview];
    _subtitleChildGlass = nil;
    return;
  }
  BOOL isStyleSubPage = ([_subtitlePanelPage isEqualToString:@"textColor"] ||
                         [_subtitlePanelPage isEqualToString:@"outlineColor"] ||
                         [_subtitlePanelPage isEqualToString:@"font"]);
  NSUInteger pageIndex = isStyleSubPage ? [pages indexOfObject:@"style"] : [pages indexOfObject:_subtitlePanelPage];
  if (pageIndex == NSNotFound) return;
  if (!_subtitleChildGlass) {
    _subtitleChildGlass = [[UIVisualEffectView alloc] initWithEffect:OrvexSubtitleChildGlassEffect()];
    _subtitleChildGlass.layer.cornerRadius = 24;
    _subtitleChildGlass.clipsToBounds = YES;
    _subtitleChildGlass.contentView.clipsToBounds = YES;
    _subtitleChildGlass.accessibilityViewIsModal = YES;
    [_controlPopover addSubview:_subtitleChildGlass];
  }
  BOOL sameChildPage = [_subtitleChildGlass.accessibilityIdentifier isEqual:_subtitlePanelPage];
  UIScrollView *oldScroll = (UIScrollView *)[_subtitleChildGlass.contentView viewWithTag:201];
  CGPoint oldOffset = sameChildPage ? oldScroll.contentOffset : CGPointZero;
  id focused = UIAccessibilityFocusedElement(UIAccessibilityNotificationVoiceOverIdentifier);
  NSString *focusedID = sameChildPage && [focused isKindOfClass:UIView.class] && [(UIView *)focused isDescendantOfView:_subtitleChildGlass] ? [(UIView *)focused accessibilityIdentifier] : nil;
  _subtitleChildGlass.accessibilityIdentifier = _subtitlePanelPage;
  for (UIView *child in _subtitleChildGlass.contentView.subviews) [child removeFromSuperview];
  UIView *content = _subtitleChildGlass.contentView;

  NSMutableArray<NSDictionary *> *rows = [self buildSubtitleChildRowsForPage:_subtitlePanelPage
                                                           currentSlotToken:currentSlotToken
                                                             otherSlotToken:otherSlotToken
                                                         mountedLocalTokens:mountedLocalTokens
                                                        mountedOnlineTokens:mountedOnlineTokens
                                                                cachedAIURL:cachedAIURL
                                                                   cachedAI:cachedAI
                                                             cachedAIActive:cachedAIActive
                                                               aiGenerating:aiGenerating
                                                               aiBannerText:aiBannerText];

  NSArray<NSDictionary *> *fontOptions = [_subtitlePanelPage isEqualToString:@"font"] ? OrvexAvailableSubtitleFontOptions() : @[];
  CGFloat totalContentHeight = 0;
  if ([_subtitlePanelPage isEqualToString:@"style"]) {
    totalContentHeight = 566.0;
  } else if ([_subtitlePanelPage isEqualToString:@"textColor"] || [_subtitlePanelPage isEqualToString:@"outlineColor"]) {
    totalContentHeight = 376.0;
  } else if ([_subtitlePanelPage isEqualToString:@"font"]) {
    totalContentHeight = 58.0 + (CGFloat)fontOptions.count * 50.0 + 10.0;
  } else {
    for (NSDictionary *r in rows) totalContentHeight += (r[@"candidate"] ? 78.0 : (r[@"onlineItem"] ? 74.0 : 50.0));
  }
  CGFloat statusHeight = ([_subtitlePanelPage isEqualToString:@"local"] && _subtitleDirectoryStatus.length) ? 44.0 : 0.0;
  CGFloat height = MIN(50.0 + statusHeight + totalContentHeight + 10.0, CGRectGetHeight(safe));
  // Even a full-height local child leaves a visible parent strip, never a page replacement.
  CGFloat childRight = CGRectGetMaxX(_controlPopoverGlass.frame) - 36;
  BOOL useStyleWidth = ([_subtitlePanelPage isEqualToString:@"style"] || isStyleSubPage);
  CGFloat targetChildWidth = useStyleWidth ? 316.0 : (width + 16.0);
  CGFloat childWidth = MIN(targetChildWidth, childRight - CGRectGetMinX(safe));
  CGFloat childX = childRight - childWidth;
  NSUInteger rootPageRowIndex = 1 + pageIndex;
  CGFloat childY = rootY + slotHeaderHeight + 6 + rootPageRowIndex * rowHeight - parentScroll.contentOffset.y;
  childY = MIN(MAX(childY, CGRectGetMinY(safe)), CGRectGetMaxY(safe) - height);
  _subtitleChildGlass.frame = CGRectMake(childX, childY, childWidth, height);
  width = childWidth;

  UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
  back.tag = 200;
  back.accessibilityIdentifier = @"subtitle-child-collapse";
  back.frame = CGRectMake(6, 3, width - 12, 44);
  UIButtonConfiguration *header = [UIButtonConfiguration plainButtonConfiguration];
  BOOL showSlotSuffix = ([_subtitlePanelPage isEqual:@"embedded"] || [_subtitlePanelPage isEqual:@"local"] || [_subtitlePanelPage isEqual:@"online"] || [_subtitlePanelPage isEqual:@"ai"]);
  NSString *headerTitle = isStyleSubPage
      ? ([_subtitlePanelPage isEqualToString:@"textColor"] ? @"文字颜色"
         : ([_subtitlePanelPage isEqualToString:@"outlineColor"] ? @"描边颜色" : @"自定义字体"))
      : (showSlotSuffix
         ? [NSString stringWithFormat:@"%@ · %@", titles[pageIndex], _subtitleSlotIndex == 1 ? @"副字幕" : @"主字幕"]
         : titles[pageIndex]);
  NSString *headerSymbol = isStyleSubPage
      ? ([_subtitlePanelPage isEqualToString:@"font"] ? @"textformat" : @"paintpalette")
      : symbols[pageIndex];
  header.title = headerTitle;
  header.image = [UIImage systemImageNamed:headerSymbol];
  header.imagePadding = 10;
  header.baseForegroundColor = OrvexSubtitleForeground(NO);
  header.contentInsets = NSDirectionalEdgeInsetsMake(4, 10, 4, 34);
  back.configuration = header;
  back.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
  back.accessibilityLabel = isStyleSubPage ? @"返回字幕设置" : [NSString stringWithFormat:@"收起%@", titles[pageIndex]];
  UIImageView *collapse = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(isStyleSubPage ? @"chevron.left" : @"chevron.down")]];
  collapse.tintColor = UIColor.secondaryLabelColor;
  collapse.frame = isStyleSubPage ? CGRectMake(width - 36, 15, 9, 14) : CGRectMake(width - 42, 16, 14, 9);
  [back addSubview:collapse];
  [back addAction:[UIAction actionWithHandler:^(UIAction *action) {
    [weakSelf showSubtitlePanelPage:(isStyleSubPage ? @"style" : @"root")];
  }] forControlEvents:UIControlEventTouchUpInside];
  [content addSubview:back];
  UIView *separator = [[UIView alloc] initWithFrame:CGRectMake(16, 48, width - 32, .5)];
  separator.backgroundColor = UIColor.separatorColor;
  [content addSubview:separator];
  if (statusHeight) {
    UILabel *status = [[UILabel alloc] initWithFrame:CGRectMake(16, 50, width - 32, statusHeight)];
    status.text = _subtitleDirectoryStatus;
    status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    status.textColor = OrvexSubtitleForeground(YES);
    status.numberOfLines = 2;
    [content addSubview:status];
  }
  UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(8, 50 + statusHeight, width - 16, height - 50 - statusHeight)];
  scroll.tag = 201;
  scroll.clipsToBounds = YES;
  [content addSubview:scroll];
  scroll.contentSize = CGSizeMake(width - 16, totalContentHeight);

  CGFloat innerW = MAX(0, width - 24);
  if ([_subtitlePanelPage isEqualToString:@"style"]) {
    [self renderSubtitleStylePageInScroll:scroll
                               innerWidth:innerW
                             delaySeconds:delaySeconds
                                fontScale:fontScale
                                  session:session
                               generation:generation];
  } else if ([_subtitlePanelPage isEqualToString:@"textColor"] || [_subtitlePanelPage isEqualToString:@"outlineColor"]) {
    [self renderSubtitleColorPageInScroll:scroll
                               innerWidth:innerW
                           pickingOutline:[_subtitlePanelPage isEqualToString:@"outlineColor"]
                                  session:session
                               generation:generation];
  } else if ([_subtitlePanelPage isEqualToString:@"font"]) {
    [self renderSubtitleFontPageInScroll:scroll
                             fontOptions:fontOptions
                              innerWidth:innerW
                                 session:session
                              generation:generation];
  } else {
    [self renderSubtitleGenericRows:rows
                           inScroll:scroll
                              width:width
               cachedMountedAIToken:cachedMountedAIToken
                            session:session
                         generation:generation];
  }

  [self updateControlGlass:_subtitleChildGlass];
  scroll.contentOffset = CGPointMake(0, MIN(MAX(0, oldOffset.y), MAX(0, scroll.contentSize.height - CGRectGetHeight(scroll.bounds))));
  if (focusedID.length) {
    UIView *restored = [back.accessibilityIdentifier isEqual:focusedID] ? back : nil;
    for (UIView *view in scroll.subviews) if ([view.accessibilityIdentifier isEqual:focusedID]) restored = view;
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, restored ?: back);
  }
}

@end
