#import "RCTOrvexVLCPlayer+Private.h"
#import "../OrvexSubtitleStyle.h"
#import "../Cast/OrvexLocalMediaServer.h"
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#include <cmath>

using namespace facebook::react;

static UIBlurEffect *OrvexCastPanelGlassEffect(void)
{
  if (@available(iOS 26.0, *)) {
    UIGlassEffect *effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
    effect.interactive = YES;
    return (UIBlurEffect *)effect;
  }
  return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialDark];
}

static UIColor *OrvexCastPanelForeground(BOOL secondary)
{
  if (UIAccessibilityIsReduceTransparencyEnabled()) {
    return secondary ? UIColor.secondaryLabelColor : UIColor.labelColor;
  }
  return secondary ? [UIColor colorWithWhite:1.0 alpha:0.74] : UIColor.whiteColor;
}

static void OrvexStyleCastCard(UIView *view, BOOL active)
{
  view.layer.cornerRadius = 12.0;
  view.layer.borderWidth = active ? 1.5 : 0.75;
  view.layer.borderColor = active
      ? [UIColor colorWithRed:0.43 green:0.61 blue:1.0 alpha:0.95].CGColor
      : [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
  view.backgroundColor = active
      ? [UIColor colorWithRed:0.24 green:0.45 blue:0.95 alpha:0.32]
      : [UIColor colorWithWhite:1.0 alpha:0.10];
}

@implementation RCTOrvexVLCPlayer (Cast)

- (void)setupCastViews
{
  if (_castRemoteOverlayView != nil) return;

  UIView *overlay = [[UIView alloc] initWithFrame:self.bounds];
  overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  overlay.backgroundColor = [UIColor colorWithRed:0.05 green:0.07 blue:0.11 alpha:0.94];
  overlay.hidden = YES;
  overlay.userInteractionEnabled = YES;

  UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 210)];
  card.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
      UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
  card.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.07];
  card.layer.cornerRadius = 20.0;
  card.layer.borderWidth = 0.8;
  card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
  card.center = CGPointMake(CGRectGetMidX(overlay.bounds), CGRectGetMidY(overlay.bounds));
  [overlay addSubview:card];

  UIImageView *tvIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"tv.fill"]];
  tvIcon.frame = CGRectMake(140, 18, 40, 32);
  tvIcon.contentMode = UIViewContentModeScaleAspectFit;
  tvIcon.tintColor = [UIColor colorWithRed:0.43 green:0.61 blue:1.0 alpha:1.0];
  [card addSubview:tvIcon];

  _castRemoteTitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 56, 288, 22)];
  _castRemoteTitleLabel.text = @"正在投屏";
  _castRemoteTitleLabel.textColor = UIColor.whiteColor;
  _castRemoteTitleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
  _castRemoteTitleLabel.textAlignment = NSTextAlignmentCenter;
  _castRemoteTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
  [card addSubview:_castRemoteTitleLabel];

  _castRemoteStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 80, 288, 18)];
  _castRemoteStatusLabel.text = @"正在连接设备…";
  _castRemoteStatusLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.72];
  _castRemoteStatusLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
  _castRemoteStatusLabel.textAlignment = NSTextAlignmentCenter;
  [card addSubview:_castRemoteStatusLabel];

  __weak RCTOrvexVLCPlayer *weakSelf = self;

  _castRemotePlayButton = [UIButton buttonWithType:UIButtonTypeSystem];
  _castRemotePlayButton.frame = CGRectMake(138, 106, 44, 34);
  [_castRemotePlayButton setImage:[UIImage systemImageNamed:@"pause.fill"] forState:UIControlStateNormal];
  _castRemotePlayButton.tintColor = UIColor.whiteColor;
  [_castRemotePlayButton addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
    [[OrvexDLNACastManager sharedManager] togglePlayPause];
  }] forControlEvents:UIControlEventTouchUpInside];
  [card addSubview:_castRemotePlayButton];

  UIImageView *volIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"speaker.wave.2.fill"]];
  volIcon.frame = CGRectMake(18, 147, 18, 18);
  volIcon.contentMode = UIViewContentModeScaleAspectFit;
  volIcon.tintColor = [UIColor colorWithWhite:1.0 alpha:0.75];
  [card addSubview:volIcon];

  _castRemoteVolumeSlider = [[UISlider alloc] initWithFrame:CGRectMake(42, 141, 224, 30)];
  _castRemoteVolumeSlider.minimumValue = 0;
  _castRemoteVolumeSlider.maximumValue = 100;
  _castRemoteVolumeSlider.value = 50;
  _castRemoteVolumeSlider.minimumTrackTintColor = [UIColor colorWithRed:0.43 green:0.61 blue:1.0 alpha:1.0];
  [_castRemoteVolumeSlider addAction:[UIAction actionWithHandler:^(__kindof UIAction *act) {
    NSInteger vol = llround(((UISlider *)act.sender).value);
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (owner) owner->_castRemoteVolumeLabel.text = [NSString stringWithFormat:@"%ld%%", (long)vol];
    [[OrvexDLNACastManager sharedManager] setRemoteVolume:vol];
  }] forControlEvents:UIControlEventValueChanged];
  [card addSubview:_castRemoteVolumeSlider];

  _castRemoteVolumeLabel = [[UILabel alloc] initWithFrame:CGRectMake(270, 147, 36, 18)];
  _castRemoteVolumeLabel.text = @"50%";
  _castRemoteVolumeLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.75];
  _castRemoteVolumeLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightMedium];
  [card addSubview:_castRemoteVolumeLabel];

  UIButton *switchBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  switchBtn.frame = CGRectMake(20, 173, 134, 28);
  switchBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
  switchBtn.layer.cornerRadius = 10;
  [switchBtn setTitle:@"切换设备" forState:UIControlStateNormal];
  [switchBtn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
  switchBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
  [switchBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
    [weakSelf showCastPopover];
  }] forControlEvents:UIControlEventTouchUpInside];
  [card addSubview:switchBtn];

  UIButton *stopBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  stopBtn.frame = CGRectMake(166, 173, 134, 28);
  stopBtn.backgroundColor = [UIColor colorWithRed:0.90 green:0.28 blue:0.30 alpha:0.34];
  stopBtn.layer.cornerRadius = 10;
  [stopBtn setTitle:@"结束投屏" forState:UIControlStateNormal];
  [stopBtn setTitleColor:[UIColor colorWithRed:1.0 green:0.65 blue:0.66 alpha:1.0] forState:UIControlStateNormal];
  stopBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
  [stopBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
    [weakSelf stopCastingAndRestoreLocal:YES];
  }] forControlEvents:UIControlEventTouchUpInside];
  [card addSubview:stopBtn];

  _castRemoteOverlayView = overlay;
  [self insertSubview:_castRemoteOverlayView aboveSubview:_videoView];

  __weak RCTOrvexVLCPlayer *weakEndOwner = self;
  [OrvexDLNACastManager sharedManager].onRemoteNaturalEnd = ^(NSString *endedSessionId) {
    RCTOrvexVLCPlayer *owner = weakEndOwner;
    if (!owner || !owner->_castActive) return;
    if (![endedSessionId isEqualToString:(owner->_sessionId ?: @"")]) return;
    if ([owner consumeSleepTimerAtNaturalEnd]) {
      [owner stopCastingAndRestoreLocal:NO];
      return;
    }
    [owner emitCastPlaybackEvent:@"ended" positionMs:owner->_castLastRemoteDurationMs durationMs:owner->_castLastRemoteDurationMs];
  };
}

- (void)showCastPopover
{
  if (_player == nil || _player.media == nil) return;
  if (_controlPopover != nil && [_controlPopoverKind isEqualToString:@"castPanel"]) {
    [self closeControlPopover];
    return;
  }
  [self closeControlPopover];
  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;

  UIView *host = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  OrvexSubtitlePopoverView *overlay = [[OrvexSubtitlePopoverView alloc] initWithFrame:host.bounds];
  __weak RCTOrvexVLCPlayer *weakOwner = self;
  overlay.onEscape = ^{
    RCTOrvexVLCPlayer *owner = weakOwner;
    if (owner) [owner closeControlPopover];
  };
  _controlPopover = overlay;
  _controlPopover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  _controlPopover.accessibilityViewIsModal = YES;
  _controlPopoverKind = @"castPanel";
  _controlPopoverHostSize = host.bounds.size;

  UIButton *backdrop = [[UIButton alloc] initWithFrame:host.bounds];
  backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  backdrop.accessibilityLabel = @"关闭投屏设备列表";
  [backdrop addTarget:self action:@selector(closeControlPopover) forControlEvents:UIControlEventTouchUpInside];
  [_controlPopover addSubview:backdrop];

  _controlPopoverGlass = [[UIVisualEffectView alloc] initWithEffect:OrvexCastPanelGlassEffect()];
  _controlPopoverGlass.layer.cornerRadius = 24;
  _controlPopoverGlass.clipsToBounds = YES;
  [_controlPopover addSubview:_controlPopoverGlass];
  [self updateControlGlass:_controlPopoverGlass];
  [host addSubview:_controlPopover];

  [[OrvexDLNACastManager sharedManager] startDiscovery];
  [self renderCastPanel];
}

- (void)renderCastPanel
{
  if (_controlPopover == nil || ![_controlPopoverKind isEqualToString:@"castPanel"] || _controlPopoverGlass == nil) {
    return;
  }
  UIView *host = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  CGRect safe = CGRectInset(UIEdgeInsetsInsetRect(host.bounds, host.safeAreaInsets), 10, 10);
  CGFloat width = MIN(328.0, CGRectGetWidth(safe));
  CGFloat maxHeight = CGRectGetHeight(safe);

  UIView *content = _controlPopoverGlass.contentView;
  UIScrollView *existingScroll = (UIScrollView *)[content viewWithTag:501];
  CGPoint preservedOffset = existingScroll ? existingScroll.contentOffset : CGPointZero;
  for (UIView *v in content.subviews) [v removeFromSuperview];

  CGFloat headerH = 48.0;
  UIButton *headerBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  headerBtn.frame = CGRectMake(6, 2, width - 64, 44);
  UIImageView *hIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"tv.badge.wifi"]];
  hIcon.frame = CGRectMake(10, 13, 20, 18);
  hIcon.contentMode = UIViewContentModeScaleAspectFit;
  hIcon.tintColor = OrvexCastPanelForeground(NO);
  hIcon.userInteractionEnabled = NO;
  [headerBtn addSubview:hIcon];

  OrvexDLNACastManager *mgr = [OrvexDLNACastManager sharedManager];
  UILabel *hLabel = [[UILabel alloc] initWithFrame:CGRectMake(38, 4, width - 108, 36)];
  hLabel.text = mgr.isDiscovering ? @"正在搜索 DLNA 设备…" : @"选择 DLNA 投屏设备";
  hLabel.textColor = OrvexCastPanelForeground(NO);
  hLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
  hLabel.userInteractionEnabled = NO;
  [headerBtn addSubview:hLabel];

  __weak RCTOrvexVLCPlayer *weakSelf = self;
  [headerBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
    [weakSelf closeControlPopover];
  }] forControlEvents:UIControlEventTouchUpInside];
  [content addSubview:headerBtn];

  UIButton *refreshBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  refreshBtn.frame = CGRectMake(width - 52, 6, 40, 36);
  [refreshBtn setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
  refreshBtn.tintColor = OrvexCastPanelForeground(NO);
  refreshBtn.accessibilityLabel = @"重新扫描 DLNA 设备";
  [refreshBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
    [[OrvexDLNACastManager sharedManager] startDiscovery];
  }] forControlEvents:UIControlEventTouchUpInside];
  [content addSubview:refreshBtn];

  UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(12, 47, width - 24, 0.5)];
  sep.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
  [content addSubview:sep];

  UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, headerH, width, 100)];
  scroll.tag = 501;
  scroll.showsVerticalScrollIndicator = YES;
  [content addSubview:scroll];

  CGFloat innerW = width - 24.0;
  CGFloat y = 10.0;

  if (_castActive && mgr.activeDevice != nil) {
    UIButton *stopRow = [UIButton buttonWithType:UIButtonTypeSystem];
    stopRow.frame = CGRectMake(12, y, innerW, 44);
    OrvexStyleCastCard(stopRow, NO);
    stopRow.backgroundColor = [UIColor colorWithRed:0.90 green:0.28 blue:0.30 alpha:0.28];
    [stopRow setTitle:[NSString stringWithFormat:@"结束投屏 · %@", mgr.activeDevice.friendlyName] forState:UIControlStateNormal];
    [stopRow setTitleColor:[UIColor colorWithRed:1.0 green:0.68 blue:0.69 alpha:1.0] forState:UIControlStateNormal];
    stopRow.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    [stopRow addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      [owner stopCastingAndRestoreLocal:YES];
      [owner closeControlPopover];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:stopRow];
    y += 52.0;
  }

  NSString *err = mgr.lastErrorMessage;
  if (err.length > 0) {
    UIView *errCard = [[UIView alloc] initWithFrame:CGRectMake(12, y, innerW, 66)];
    errCard.layer.cornerRadius = 12.0;
    errCard.backgroundColor = [UIColor colorWithRed:0.90 green:0.30 blue:0.30 alpha:0.22];
    errCard.layer.borderWidth = 0.8;
    errCard.layer.borderColor = [UIColor colorWithRed:1.0 green:0.5 blue:0.5 alpha:0.4].CGColor;
    UILabel *errLbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, innerW - 24, 34)];
    errLbl.text = err;
    errLbl.textColor = UIColor.whiteColor;
    errLbl.font = [UIFont systemFontOfSize:11.5];
    errLbl.numberOfLines = 2;
    [errCard addSubview:errLbl];
    if ([err containsString:@"本地网络"]) {
      UIButton *sysBtn = [UIButton buttonWithType:UIButtonTypeSystem];
      sysBtn.frame = CGRectMake(12, 42, 110, 20);
      sysBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
      [sysBtn setTitle:@"打开系统设置 ›" forState:UIControlStateNormal];
      [sysBtn setTitleColor:[UIColor colorWithRed:0.55 green:0.75 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
      sysBtn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
      [sysBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
        NSURL *settingsURL = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
        if (settingsURL) [UIApplication.sharedApplication openURL:settingsURL options:@{} completionHandler:nil];
      }] forControlEvents:UIControlEventTouchUpInside];
      [errCard addSubview:sysBtn];
    }
    [scroll addSubview:errCard];
    y += 74.0;
  }

  NSArray<OrvexDLNADevice *> *devices = mgr.discoveredDevices;
  if (devices.count == 0) {
    UILabel *emptyLbl = [[UILabel alloc] initWithFrame:CGRectMake(16, y, innerW - 8, 44)];
    emptyLbl.text = mgr.isDiscovering
        ? @"正在通过局域网单播发现设备，请稍候…"
        : @"未自动搜到电视（部分品牌屏蔽单播发现，请使用下方手动输入电视 IP）";
    emptyLbl.textColor = OrvexCastPanelForeground(YES);
    emptyLbl.font = [UIFont systemFontOfSize:12.5];
    emptyLbl.numberOfLines = 2;
    [scroll addSubview:emptyLbl];
    y += 50.0;
  } else {
    NSString *activeKey = mgr.activeDevice ? [mgr.activeDevice identifierKey] : @"";
    for (OrvexDLNADevice *dev in devices) {
      BOOL selected = _castActive && [[dev identifierKey] isEqualToString:activeKey];
      UIButton *row = [UIButton buttonWithType:UIButtonTypeSystem];
      row.frame = CGRectMake(12, y, innerW, 52);
      OrvexStyleCastCard(row, selected);
      UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 7, innerW - 44, 20)];
      tLbl.text = dev.friendlyName;
      tLbl.textColor = OrvexCastPanelForeground(NO);
      tLbl.font = [UIFont systemFontOfSize:14 weight:selected ? UIFontWeightBold : UIFontWeightMedium];
      tLbl.userInteractionEnabled = NO;
      [row addSubview:tLbl];

      UILabel *subLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 28, innerW - 44, 16)];
      NSString *badge = selected ? @"投屏中" : (dev.isCached ? @"最近设备" : @"局域网发现");
      subLbl.text = [NSString stringWithFormat:@"%@ · %@:%ld", badge, dev.host, (long)dev.port];
      subLbl.textColor = OrvexCastPanelForeground(YES);
      subLbl.font = [UIFont systemFontOfSize:11.5];
      subLbl.userInteractionEnabled = NO;
      [row addSubview:subLbl];

      UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(selected ? @"checkmark.circle.fill" : @"play.tv")]];
      chev.tintColor = selected ? [UIColor colorWithRed:0.43 green:0.61 blue:1.0 alpha:1.0] : OrvexCastPanelForeground(YES);
      chev.frame = CGRectMake(innerW - 30, 17, 18, 18);
      chev.contentMode = UIViewContentModeScaleAspectFit;
      chev.userInteractionEnabled = NO;
      [row addSubview:chev];

      NSUInteger rowGen = _viewGeneration;
      NSString *rowSession = [_sessionId copy];
      [row addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != rowGen ||
            (rowSession != nil && ![rowSession isEqualToString:owner->_sessionId]) ||
            owner->_player.media == nil) {
          return;
        }
        [owner startCastingToDevice:dev];
        [owner closeControlPopover];
      }] forControlEvents:UIControlEventTouchUpInside];
      [scroll addSubview:row];
      y += 58.0;
    }
  }

  UIButton *manualBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  manualBtn.frame = CGRectMake(12, y + 2.0, innerW, 42);
  OrvexStyleCastCard(manualBtn, NO);
  [manualBtn setTitle:@"手动输入电视 IP 或 URL…" forState:UIControlStateNormal];
  [manualBtn setTitleColor:[UIColor colorWithRed:0.55 green:0.75 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
  manualBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
  [manualBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused a) {
    [weakSelf promptManualDLNAHost];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:manualBtn];
  y += 52.0;

  CGFloat contentH = y + 8.0;
  CGFloat panelH = MIN(maxHeight, headerH + contentH);
  CGFloat scrollH = MAX(40.0, panelH - headerH);
  scroll.frame = CGRectMake(0, headerH, width, scrollH);
  scroll.contentSize = CGSizeMake(width, contentH);
  if (preservedOffset.y > 0 && preservedOffset.y < MAX(0, contentH - scrollH)) {
    scroll.contentOffset = preservedOffset;
  }

  CGFloat x = MIN(CGRectGetMaxX(safe) - width, MAX(CGRectGetMinX(safe), CGRectGetMidX(safe) - width * 0.5));
  CGFloat py = MAX(CGRectGetMinY(safe), MIN(CGRectGetMaxY(safe) - panelH,
      ([self usesPortraitChrome] ? CGRectGetMinY(safe) + 46.0 : CGRectGetMaxY(safe) - panelH - 56.0)));
  _controlPopoverGlass.frame = CGRectMake(x, py, width, panelH);
}

- (void)promptManualDLNAHost
{
  UIViewController *presenter = [self topViewController];
  if (!presenter) return;
  UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"手动添加 DLNA 电视"
                                                                 message:@"输入电视局域网 IP（例如 192.168.1.50），将自动探测可用投屏端口"
                                                          preferredStyle:UIAlertControllerStyleAlert];
  [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
    tf.placeholder = @"192.168.x.x";
    tf.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    tf.clearButtonMode = UITextFieldViewModeWhileEditing;
  }];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  NSUInteger probeGen = _viewGeneration;
  NSString *probeSession = [_sessionId copy];
  [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:@"探测并连接" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *act) {
    NSString *input = alert.textFields.firstObject.text ?: @"";
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || input.length == 0 || owner->_viewGeneration != probeGen ||
        (probeSession != nil && ![probeSession isEqualToString:owner->_sessionId])) {
      return;
    }
    [owner showGestureFeedback:@"正在探测电视端口…" persistent:NO];
    [[OrvexDLNACastManager sharedManager] probeManualHost:input completion:^(OrvexDLNADevice *device, NSString *err) {
      dispatch_block_t handleResult = ^{
        RCTOrvexVLCPlayer *inner = weakSelf;
        if (!inner || inner->_viewGeneration != probeGen ||
            (probeSession != nil && ![probeSession isEqualToString:inner->_sessionId]) ||
            inner->_player.media == nil) {
          return;
        }
        if (device) {
          [inner showGestureFeedback:[NSString stringWithFormat:@"已连接 %@", device.friendlyName] persistent:NO];
          [inner startCastingToDevice:device];
          [inner closeControlPopover];
        } else {
          [inner showGestureFeedback:(err ?: @"未找到 DLNA 设备") persistent:NO];
          [inner renderCastPanel];
        }
      };
      if (NSThread.isMainThread) handleResult();
      else dispatch_async(dispatch_get_main_queue(), handleResult);
    }];
  }]];
  [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)resolveIndependentCastMediaURL:(NSURL *__strong *)outURL
                                 scope:(OrvexFolderScope *__strong *)outScope
{
  const auto &p = *std::static_pointer_cast<const OrvexVLCPlayerProps>(_props);
  NSString *fileGrant = [NSString stringWithUTF8String:p.sourceFileGrant.c_str()];
  NSString *fileIdentity = [NSString stringWithUTF8String:p.sourceFileIdentity.c_str()];
  NSString *folderGrant = [NSString stringWithUTF8String:p.sourceFolderGrant.c_str()];
  NSString *folderPath = [NSString stringWithUTF8String:p.sourceFolderPath.c_str()];

  if (fileGrant.length > 0 || folderGrant.length > 0) {
    BOOL useRef = fileGrant.length > 0 || (folderGrant.length > 0 && fileIdentity.length > 0);
    OrvexFolderScope *scope = nil;
    NSError *err = nil;
    NSURL *url = useRef
        ? OrvexURLForAuthorizedReference(fileGrant, fileIdentity, folderGrant, folderPath, &scope, &err)
        : OrvexURLForFolderPath(folderGrant, folderPath, &scope, &err);
    if (url) {
      if (outURL) *outURL = url;
      if (outScope) *outScope = scope;
      return;
    }
  }
  if (outURL) *outURL = _castCurrentMediaURL;
  if (outScope) *outScope = nil;
}

- (nullable NSURL *)activeCastSubtitleURL
{
  NSArray<NSNumber *> *tokens = @[
    _primarySubtitleToken ?: @(-1),
    _secondarySubtitleToken ?: @(-1),
  ];
  for (NSNumber *token in tokens) {
    if (![token isKindOfClass:NSNumber.class] || token.integerValue < 0) continue;
    NSDictionary *fileInfo = _subtitleTrackFiles[token];
    NSURL *url = [fileInfo[@"url"] isKindOfClass:NSURL.class] ? fileInfo[@"url"] : nil;
    if (url.isFileURL && [NSFileManager.defaultManager fileExistsAtPath:url.path]) {
      return url;
    }
  }
  return nil;
}

- (void)startCastingToDevice:(OrvexDLNADevice *)device
{
  if (!device || _player == nil || _player.media == nil) return;
  if (_sourceHttpAuthKey.length > 0) {
    [self showGestureFeedback:@"需要鉴权的 WebDAV 流暂不支持直投 DLNA，请先缓存到本地" persistent:NO];
    return;
  }

  NSInteger startPosMs = MAX(0, _player.time.intValue);
  if (_castActive) {
    NSInteger remoteMs = (NSInteger)llround([OrvexDLNACastManager sharedManager].positionSec * 1000.0);
    startPosMs = MAX(0, MAX(_castLastRemotePositionMs, remoteMs));
  } else if (_naturalEndReached && _endedReplayPositionMs > 0) {
    startPosMs = _endedReplayPositionMs;
  }

  NSURL *mediaURL = nil;
  OrvexFolderScope *mediaScope = nil;
  [self resolveIndependentCastMediaURL:&mediaURL scope:&mediaScope];
  if (!mediaURL) {
    [self showGestureFeedback:@"当前视频文件无法获取投屏访问权限" persistent:NO];
    return;
  }

  if (_player.isPlaying) {
    [_player pause];
  }
#if ORVEX_NATIVE_PIP_DRAWABLE
  if ([_videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
    OrvexNativePiPDrawable *pipDrawable = (OrvexNativePiPDrawable *)_videoView;
    pipDrawable.castActive = YES;
    if (pipDrawable.pipActive) {
      [pipDrawable endNativePictureInPicture];
    }
  }
#endif
  [self cancelActiveGestureRestoringRate:YES];
  [self restoreBrightness];

  _castActive = YES;
  _castLastRemotePositionMs = startPosMs;
  _castLastRemoteDurationMs = MAX(_castLastRemoteDurationMs, MAX(0, _player.media.length.intValue));
  _castLastEmittedState = (NSInteger)[OrvexDLNACastManager sharedManager].state;
  [self updateCastUIState];
  [self updateDanmakuVisibilityAndChrome];
  [self updateStatsHUDVisibilityAndTimer];
#if ORVEX_NATIVE_PIP_DRAWABLE
  [self refreshNativePiPButton];
#endif

  NSString *title = _displayTitle.length > 0 ? _displayTitle : (_mediaName ?: @"Orvex 视频");
  NSURL *subURL = [self activeCastSubtitleURL];
  _castActiveSubtitleURL = [subURL copy];
  NSUInteger expectedGeneration = _viewGeneration;
  NSString *expectedSession = [_sessionId copy];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  [[OrvexDLNACastManager sharedManager] startCastingToDevice:device
                                                mediaFileURL:mediaURL
                                                  mediaScope:mediaScope
                                                 subtitleURL:subURL
                                               subtitleScope:nil
                                                   sessionId:(_sessionId ?: @"")
                                                       title:title
                                             startPositionMs:startPosMs
                                                  completion:^(BOOL ok, NSString *err) {
    dispatch_block_t handleCompletion = ^{
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != expectedGeneration ||
          (expectedSession != nil && ![expectedSession isEqualToString:owner->_sessionId])) {
        return;
      }
      if (!ok) {
        owner->_castActive = NO;
        owner->_castActiveSubtitleURL = nil;
        [owner updateCastUIState];
        [owner updateDanmakuVisibilityAndChrome];
        [owner updateStatsHUDVisibilityAndTimer];
#if ORVEX_NATIVE_PIP_DRAWABLE
        [owner refreshNativePiPButton];
#endif
        [owner showGestureFeedback:(err ?: @"投屏连接失败") persistent:NO];
      } else {
        [owner emitControlEvent:@"controlApplied" requestId:@"" value:device.friendlyName error:nil];
      }
    };
    if (NSThread.isMainThread) handleCompletion();
    else dispatch_async(dispatch_get_main_queue(), handleCompletion);
  }];
}

- (void)pushResolvedEpisodeWhileCastingWithURL:(NSURL *)url
                                         scope:(OrvexFolderScope *)scope
                               startPositionMs:(int)startPositionMs
{
  OrvexDLNADevice *device = [OrvexDLNACastManager sharedManager].activeDevice;
  if (!_castActive || !device || !url) return;

  _castLastRemotePositionMs = MAX(0, startPositionMs);
  _castLastRemoteDurationMs = 0;
  [self updateCastUIState];
  [self updateDanmakuVisibilityAndChrome];
  [self updateStatsHUDVisibilityAndTimer];
#if ORVEX_NATIVE_PIP_DRAWABLE
  [self refreshNativePiPButton];
#endif

  NSString *title = _displayTitle.length > 0 ? _displayTitle : (_mediaName ?: @"Orvex 视频");
  NSURL *subURL = [self activeCastSubtitleURL];
  _castActiveSubtitleURL = [subURL copy];
  [[OrvexDLNACastManager sharedManager] startCastingToDevice:device
                                                mediaFileURL:url
                                                  mediaScope:scope
                                                 subtitleURL:subURL
                                               subtitleScope:nil
                                                   sessionId:(_sessionId ?: @"")
                                                       title:title
                                             startPositionMs:startPositionMs
                                                  completion:nil];
}

- (void)refreshActiveCastSubtitleIfNeeded
{
  OrvexDLNADevice *device = [OrvexDLNACastManager sharedManager].activeDevice;
  if (!_castActive || !device || _player == nil || _player.media == nil) return;

  NSURL *nextSub = [self activeCastSubtitleURL];
  NSString *nextPath = nextSub.URLByStandardizingPath.path ?: @"";
  NSString *curPath = _castActiveSubtitleURL.URLByStandardizingPath.path ?: @"";
  if ([nextPath isEqualToString:curPath]) return;

  NSURL *mediaURL = nil;
  OrvexFolderScope *mediaScope = nil;
  [self resolveIndependentCastMediaURL:&mediaURL scope:&mediaScope];
  if (!mediaURL) return;

  _castActiveSubtitleURL = [nextSub copy];
  NSString *title = _displayTitle.length > 0 ? _displayTitle : (_mediaName ?: @"Orvex 视频");
  NSInteger posMs = MAX(0, _castLastRemotePositionMs);
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  [[OrvexDLNACastManager sharedManager] startCastingToDevice:device
                                                mediaFileURL:mediaURL
                                                  mediaScope:mediaScope
                                                 subtitleURL:nextSub
                                               subtitleScope:nil
                                                   sessionId:(_sessionId ?: @"")
                                                       title:title
                                             startPositionMs:posMs
                                                  completion:^(BOOL ok, NSString *err) {
    dispatch_block_t handleRefresh = ^{
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || !owner->_castActive) return;
      if (ok) {
        [owner showGestureFeedback:(nextSub ? @"已同步外置字幕到电视" : @"已更新投屏字幕设置") persistent:NO];
      } else if (err.length > 0) {
        [owner showGestureFeedback:err persistent:NO];
      }
    };
    if (NSThread.isMainThread) handleRefresh();
    else dispatch_async(dispatch_get_main_queue(), handleRefresh);
  }];
}

- (void)stopCastingAndRestoreLocal:(BOOL)resumeLocal
{
  NSInteger resumeMs = _castLastRemotePositionMs;
  BOOL wasActive = _castActive;
  _castActive = NO;
  _castActiveSubtitleURL = nil;
#if ORVEX_NATIVE_PIP_DRAWABLE
  if ([_videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
    ((OrvexNativePiPDrawable *)_videoView).castActive = NO;
  }
#endif
  [self updateCastUIState];

  [[OrvexDLNACastManager sharedManager] stopCastingSendingRemoteStop:YES completion:nil];

  if (wasActive && _player != nil && _player.media != nil) {
    NSInteger durMs = _player.media.length.intValue;
    if (resumeMs > 1000 && (durMs <= 0 || resumeMs < durMs - 1500)) {
      if (_player.isSeekable && durMs > 0) {
        _player.time = [VLCTime timeWithInt:(int)resumeMs];
      }
      _startPositionMs = (int)resumeMs;
      _startPositionApplied = NO;
      _resumeRestoreFailed = NO;
      _resumeSeekAttempts = 0;
      _resumeTargetMs = 0;
      _resumeManualAwaitingTime = NO;
      _resumeManualSubmittedAt = 0;
      _resumeRestoreStartedAt = CACurrentMediaTime();
      _resumeLastAttemptAt = 0;
      _resumePausedAt = 0;
    }
    if (resumeLocal && !_naturalEndReached) {
      [_player play];
    }
  }
  [self updateDanmakuVisibilityAndChrome];
  [self updateStatsHUDVisibilityAndTimer];
  [self syncDanmakuPlaybackForceSeek:YES];
#if ORVEX_NATIVE_PIP_DRAWABLE
  [self refreshNativePiPButton];
#endif
  [self updatePlaybackIcon];
  [self setNeedsLayout];
  [self layoutOverlayControls];
}

- (void)updateCastUIState
{
  OrvexDLNACastManager *mgr = [OrvexDLNACastManager sharedManager];
  BOOL showOverlay = _castActive && mgr.activeDevice != nil;
  _castRemoteOverlayView.hidden = !showOverlay;
  if (showOverlay) {
    _castRemoteTitleLabel.text = [NSString stringWithFormat:@"正在投屏至 %@", mgr.activeDevice.friendlyName];
    NSString *stateTxt = mgr.state == OrvexDLNACastStateConnecting ? @"正在连接电视并推送媒体…"
        : (mgr.state == OrvexDLNACastStateBuffering ? @"电视缓冲中…"
        : (mgr.state == OrvexDLNACastStatePaused ? @"电视已暂停" : @"电视播放中"));
    _castRemoteStatusLabel.text = mgr.lastErrorMessage.length > 0 ? mgr.lastErrorMessage : stateTxt;
    NSString *playSym = mgr.state == OrvexDLNACastStatePlaying ? @"pause.fill" : @"play.fill";
    [_castRemotePlayButton setImage:[UIImage systemImageNamed:playSym] forState:UIControlStateNormal];
    _castRemoteVolumeSlider.value = (float)mgr.volume;
    _castRemoteVolumeLabel.text = [NSString stringWithFormat:@"%ld%%", (long)mgr.volume];
  }

  if (_castButton != nil) {
    NSString *sym = showOverlay ? @"tv.badge.wifi.fill" : @"tv.badge.wifi";
    [_castButton setImage:[UIImage systemImageNamed:sym] forState:UIControlStateNormal];
    _castButton.tintColor = showOverlay
        ? [UIColor colorWithRed:0.43 green:0.61 blue:1.0 alpha:1.0]
        : UIColor.whiteColor;
  }
}

- (void)handleCastStateNotification:(__unused NSNotification *)notification
{
  OrvexDLNACastManager *mgr = [OrvexDLNACastManager sharedManager];
  if ([_controlPopoverKind isEqualToString:@"castPanel"]) {
    [self renderCastPanel];
  }
  if (!_castActive) return;

  if (mgr.state == OrvexDLNACastStateError || mgr.state == OrvexDLNACastStateDisconnected) {
    NSString *err = mgr.lastErrorMessage ?: @"投屏连接已断开";
    [self stopCastingAndRestoreLocal:NO];
    [self showGestureFeedback:err persistent:NO];
    return;
  }

  NSInteger posMs = MAX(0, (NSInteger)llround(mgr.positionSec * 1000.0));
  NSInteger durMs = MAX(0, (NSInteger)llround(mgr.durationSec * 1000.0));
  if (durMs == 0 && _player.media != nil) {
    durMs = MAX(0, _player.media.length.intValue);
  }
  _castLastRemotePositionMs = posMs;
  if (durMs > 0) _castLastRemoteDurationMs = durMs;

  if (!_isSeeking) {
    if (durMs > 0) _timeline.value = MIN(1.0f, MAX(0.0f, (float)posMs / (float)durMs));
    NSInteger posSec = posMs / 1000;
    NSInteger durSec = durMs / 1000;
    _timeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(posSec / 60), (long)(posSec % 60)];
    _durationLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(durSec / 60), (long)(durSec % 60)];
    _portraitProgressFill.frame = CGRectMake(0, 0, CGRectGetWidth(_portraitProgressTrack.bounds) * _timeline.value,
                                             CGRectGetHeight(_portraitProgressTrack.bounds));
  }

  [self updateCastUIState];
  [self updatePlaybackIcon];

  NSTimeInterval now = CACurrentMediaTime();
  NSInteger curState = (NSInteger)mgr.state;
  BOOL stateChanged = (curState != _castLastEmittedState);
  if (stateChanged || now - _castLastEventEmitAt >= 0.9) {
    _castLastEventEmitAt = now;
    _castLastEmittedState = curState;
    NSString *evtType = mgr.state == OrvexDLNACastStatePlaying ? @"progress" : @"paused";
    [self emitCastPlaybackEvent:evtType positionMs:posMs durationMs:durMs];
  }
}

- (void)emitCastPlaybackEvent:(NSString *)type positionMs:(NSInteger)posMs durationMs:(NSInteger)durMs
{
  if (_eventEmitter == nullptr || _sessionId.length == 0) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  BOOL playing = [OrvexDLNACastManager sharedManager].state == OrvexDLNACastStatePlaying;
  std::string evtType(type.UTF8String);
  std::string sid(_sessionId.UTF8String);
  std::string mid((_mediaId ?: @"").UTF8String);
  std::string rel((_relativePath ?: @"").UTF8String);
  std::string name((_mediaName ?: @"").UTF8String);
  emitter->onPlaybackEvent(OrvexVLCPlayerEventEmitter::OnPlaybackEvent{
    .type = evtType,
    .sessionId = sid,
    .mediaId = mid,
    .relativePath = rel,
    .name = name,
    .positionMs = (int)MAX(0, posMs),
    .durationMs = (int)MAX(0, durMs),
    .isPlaying = playing,
    .error = "",
    .controlRequestId = "",
    .controlType = "",
    .controlValue = "",
    .controlError = "",
    .tracksJson = "",
    .generation = std::to_string(_viewGeneration),
  });
}

- (BOOL)handleCastControlCommand:(NSString *)type value:(id)value requestId:(NSString *)requestId
{
  if ([type isEqualToString:@"castOpenPicker"]) {
    [self showCastPopover];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:@"opened" error:nil];
    return YES;
  }
  if ([type isEqualToString:@"castDisconnect"]) {
    [self stopCastingAndRestoreLocal:YES];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:@"disconnected" error:nil];
    return YES;
  }
  if ([type isEqualToString:@"castPlayPause"]) {
    if (_castActive) [[OrvexDLNACastManager sharedManager] togglePlayPause];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:@"toggled" error:nil];
    return YES;
  }
  if ([type isEqualToString:@"castSeekMs"]) {
    double ms = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0.0;
    if (_castActive) [[OrvexDLNACastManager sharedManager] seekToSeconds:(ms / 1000.0)];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:@"seeked" error:nil];
    return YES;
  }
  if ([type isEqualToString:@"castVolume"]) {
    NSInteger vol = [value isKindOfClass:NSNumber.class] ? [value integerValue] : 50;
    if (_castActive) [[OrvexDLNACastManager sharedManager] setRemoteVolume:vol];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:[NSString stringWithFormat:@"%ld", (long)vol] error:nil];
    return YES;
  }
  return NO;
}

@end
