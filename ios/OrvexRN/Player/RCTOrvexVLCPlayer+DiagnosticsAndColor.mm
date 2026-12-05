#import "RCTOrvexVLCPlayer+Private.h"
#import "OrvexPlayerDiagnosticsAndColor.h"
#import "../OrvexSubtitleStyle.h"
#include <algorithm>
#include <cmath>

static NSString *OrvexThermalStateLabel(NSProcessInfoThermalState state)
{
  switch (state) {
    case NSProcessInfoThermalStateNominal:
      return @"正常";
    case NSProcessInfoThermalStateFair:
      return @"温热";
    case NSProcessInfoThermalStateSerious:
      return @"偏热";
    case NSProcessInfoThermalStateCritical:
      return @"过热";
    default:
      return @"正常";
  }
}

static NSString *OrvexFormatBitrateBitsPerSec(double bps)
{
  if (!std::isfinite(bps) || bps <= 1000.0) return @"--";
  double mbps = bps / 1000000.0;
  if (mbps >= 1.0) return [NSString stringWithFormat:@"%.1f Mbps", mbps];
  return [NSString stringWithFormat:@"%.0f Kbps", bps / 1000.0];
}

static NSString *OrvexCompactFallbackCodec(NSString *raw, NSString *fallback)
{
  NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (trimmed.length == 0) return fallback;
  NSRange paren = [trimmed rangeOfString:@" ("];
  if (paren.location != NSNotFound && paren.location > 0) {
    trimmed = [trimmed substringToIndex:paren.location];
  }
  NSRange dash = [trimmed rangeOfString:@" - "];
  if (dash.location != NSNotFound && dash.location > 0) {
    trimmed = [trimmed substringToIndex:dash.location];
  }
  trimmed = [trimmed stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  return trimmed.length > 0 ? trimmed : fallback;
}

static NSString *OrvexShortVideoCodecName(NSString *raw)
{
  NSString *upper = [raw uppercaseString];
  if (upper.length == 0) return @"Video";
  if ([upper containsString:@"H264"] || [upper containsString:@"H.264"] || [upper containsString:@"AVC"]) {
    return @"H.264";
  }
  if ([upper containsString:@"H265"] || [upper containsString:@"H.265"] || [upper containsString:@"HEVC"]) {
    return @"HEVC";
  }
  if ([upper containsString:@"AV1"] || [upper containsString:@"AV01"]) {
    return @"AV1";
  }
  if ([upper containsString:@"VP9"]) return @"VP9";
  if ([upper containsString:@"VP8"]) return @"VP8";
  if ([upper containsString:@"PRORES"]) return @"ProRes";
  if ([upper containsString:@"MPEG-4"] || [upper containsString:@"MP4V"]) return @"MPEG-4";
  if ([upper containsString:@"MPEG-2"] || [upper containsString:@"MPGV"]) return @"MPEG-2";
  return OrvexCompactFallbackCodec(raw, @"Video");
}

static NSString *OrvexShortAudioCodecName(NSString *raw)
{
  NSString *upper = [raw uppercaseString];
  if (upper.length == 0) return @"Audio";
  if ([upper containsString:@"AAC"] || [upper containsString:@"MP4A"]) return @"AAC";
  if ([upper containsString:@"OPUS"]) return @"Opus";
  if ([upper containsString:@"FLAC"]) return @"FLAC";
  if ([upper containsString:@"EAC3"] || [upper containsString:@"E-AC-3"]) return @"E-AC-3";
  if ([upper containsString:@"AC3"] || [upper containsString:@"AC-3"] || [upper containsString:@"A52"]) return @"AC-3";
  if ([upper containsString:@"TRUEHD"] || [upper containsString:@"MLP"]) return @"TrueHD";
  if ([upper containsString:@"DTS"]) return @"DTS";
  if ([upper containsString:@"VORBIS"]) return @"Vorbis";
  if ([upper containsString:@"MP3"] || [upper containsString:@"MPEG AUDIO"]) return @"MP3";
  if ([upper containsString:@"ALAC"]) return @"ALAC";
  if ([upper containsString:@"PCM"] || [upper containsString:@"LPCM"]) return @"PCM";
  return OrvexCompactFallbackCodec(raw, @"Audio");
}

static void StyleDiagnosticCardButton(UIView *view, BOOL selected, BOOL accent)
{
  view.layer.cornerRadius = 14.0;
  view.clipsToBounds = YES;
  if (accent) {
    view.backgroundColor = [UIColor colorWithRed:0.16 green:0.50 blue:0.96 alpha:0.32];
    view.layer.borderWidth = 0.75;
    view.layer.borderColor = [UIColor colorWithRed:0.42 green:0.72 blue:1.0 alpha:0.55].CGColor;
  } else if (selected) {
    view.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.22];
    view.layer.borderWidth = 0.75;
    view.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.36].CGColor;
  } else {
    view.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    view.layer.borderWidth = 0.5;
    view.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
  }
}

@implementation RCTOrvexVLCPlayer (DiagnosticsAndColor)

- (void)setupStatsHUDView
{
  if (_perfGuard == nil) {
    _perfGuard = [OrvexPlaybackPerfGuard new];
  }
  if (_statsHUDView == nil) {
    _statsHUDView = [[OrvexPlaybackStatsHUDView alloc] initWithFrame:CGRectMake(12, 60, 308, 92)];
    [_statsHUDView applyReduceTransparency:_reduceTransparency opaqueColor:_opaqueControlColor];
    [self addSubview:_statsHUDView];
  }
}

- (void)teardownStatsHUD
{
  [_statsHUDTimer invalidate];
  _statsHUDTimer = nil;
  [_perfGuard resetForDiscontinuity];
  _statsPrevSampleAt = 0;
  _statsPrevDisplayed = 0;
  _statsPrevDecoded = 0;
  _statsPrevLate = 0;
  _statsPrevLost = 0;
  _statsPrevDemuxBytes = 0;
  _statsPrevReadBytes = 0;
  _statsLastMeasuredFps = 0;
  _statsLastBitrateBps = 0;
  _statsHasMeasuredFps = NO;
  _videoAdjustComparingOriginal = NO;
  _statsHUDView.hidden = YES;
}

- (void)notifyPerfGuardDiscontinuity
{
  [_perfGuard resetForDiscontinuity];
  _statsPrevSampleAt = 0;
  _statsPrevDisplayed = 0;
  _statsPrevDecoded = 0;
  _statsPrevLate = 0;
  _statsPrevLost = 0;
  _statsPrevDemuxBytes = 0;
  _statsPrevReadBytes = 0;
  _statsLastMeasuredFps = 0;
  _statsLastBitrateBps = 0;
  _statsHasMeasuredFps = NO;
}

- (void)applyVideoAdjustConfig:(OrvexVideoAdjustConfig *)cfg bypass:(BOOL)bypass
{
  OrvexApplyVideoAdjustToPlayer(_player, cfg, bypass);
  OrvexApplyVideoAdjustToVideoView(_videoView, cfg, bypass);
}

- (void)applySavedVideoAdjustToPlayer
{
  OrvexVideoAdjustConfig *cfg = [OrvexVideoAdjustConfig loadFromDefaults];
  [self applyVideoAdjustConfig:cfg bypass:_videoAdjustComparingOriginal];
}

- (void)beginCompareOriginalVideo
{
  if (_videoAdjustComparingOriginal) return;
  _videoAdjustComparingOriginal = YES;
  OrvexVideoAdjustConfig *cfg = [OrvexVideoAdjustConfig loadFromDefaults];
  [self applyVideoAdjustConfig:cfg bypass:YES];
  [self showGestureFeedback:@"对比原画（松开恢复）" persistent:YES];
  [self refreshStatsHUDTick];
}

- (void)endCompareOriginalVideo
{
  if (!_videoAdjustComparingOriginal) return;
  _videoAdjustComparingOriginal = NO;
  OrvexVideoAdjustConfig *cfg = [OrvexVideoAdjustConfig loadFromDefaults];
  [self applyVideoAdjustConfig:cfg bypass:NO];
  [self showGestureFeedback:[NSString stringWithFormat:@"色彩：%@", [cfg displayPresetName]] persistent:NO];
  [self refreshStatsHUDTick];
}

- (BOOL)shouldRunStatsHUD
{
  if (!OrvexPlaybackStatsHudEnabled()) return NO;
  if (!_playerVisible || _player == nil || _player.media == nil) return NO;
  if (_castActive || _episodePickerOverlay != nil || _portraitReturnAwaitingUIKit) return NO;
#if ORVEX_NATIVE_PIP_DRAWABLE
  OrvexNativePiPDrawable *drawable = [_videoView isKindOfClass:OrvexNativePiPDrawable.class]
      ? (OrvexNativePiPDrawable *)_videoView : nil;
  if (_nativePiPWasActive || drawable.pipActive) return NO;
#endif
  return YES;
}

- (void)updateStatsHUDVisibilityAndTimer
{
  if (_statsHUDView == nil) return;
  [_statsHUDView applyReduceTransparency:_reduceTransparency opaqueColor:_opaqueControlColor];

  BOOL visible = [self shouldRunStatsHUD];
  BOOL wasVisible = !_statsHUDView.hidden;
  _statsHUDView.hidden = !visible;
  if (!visible) {
    [_statsHUDTimer invalidate];
    _statsHUDTimer = nil;
    return;
  }

  BOOL createdTimer = NO;
  if (_statsHUDTimer == nil) {
    createdTimer = YES;
    __weak RCTOrvexVLCPlayer *weakSelf = self;
    _statsHUDTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(__unused NSTimer *timer) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner) return;
      [owner refreshStatsHUDTick];
    }];
  }
  if (!wasVisible || createdTimer) {
    [self setNeedsLayout];
    [self refreshStatsHUDTick];
  }
}

- (void)refreshStatsHUDTick
{
  if (![self shouldRunStatsHUD] || _statsHUDView == nil) {
    [self updateStatsHUDVisibilityAndTimer];
    return;
  }

  VLCMedia *media = _player.media;
  if (media == nil) return;

  VLCMediaStats stats = media.statistics;
  NSTimeInterval now = CACurrentMediaTime();

  NSArray<VLCMediaTrack *> *videoTracks = _player.videoTracks.count > 0 ? _player.videoTracks : (media.videoTracks ?: @[]);
  VLCMediaTrack *activeVideo = nil;
  for (VLCMediaTrack *track in videoTracks) {
    activeVideo = track;
    if ([track isKindOfClass:VLCMediaPlayerTrack.class] && ((VLCMediaPlayerTrack *)track).isSelected) {
      break;
    }
  }
  NSArray<VLCMediaTrack *> *audioTracks = _player.audioTracks.count > 0 ? _player.audioTracks : (media.audioTracks ?: @[]);
  VLCMediaTrack *activeAudio = nil;
  for (VLCMediaTrack *track in audioTracks) {
    activeAudio = track;
    if ([track isKindOfClass:VLCMediaPlayerTrack.class] && ((VLCMediaPlayerTrack *)track).isSelected) {
      break;
    }
  }

  NSString *rawVCodec = activeVideo.codecName ?: @"";
  NSString *rawVUpper = rawVCodec.uppercaseString;
  NSString *vCodec = OrvexShortVideoCodecName(rawVCodec);
  unsigned vw = activeVideo.video.width;
  unsigned vh = activeVideo.video.height;
  double nominalFps = 0.0;
  if (activeVideo.video.frameRate > 0 && activeVideo.video.frameRateDenominator > 0) {
    nominalFps = (double)activeVideo.video.frameRate / (double)activeVideo.video.frameRateDenominator;
  }

  UIScreen *screen = [self currentDisplayScreen];
  NSInteger maxDisplayFps = screen != nil ? MAX(60, screen.maximumFramesPerSecond) : 60;
  BOOL hdrDisplayCapable = NO;
  if (@available(iOS 16.0, *)) {
    hdrDisplayCapable = screen != nil && screen.potentialEDRHeadroom > 1.05;
  }
  BOOL tenBitProfile = ([vCodec isEqualToString:@"HEVC"] || [vCodec isEqualToString:@"AV1"] ||
      [rawVUpper containsString:@"HEVC"] || [rawVUpper containsString:@"H265"] ||
      [rawVUpper containsString:@"AV1"]) && activeVideo.profile >= 2;
  NSString *drLabel = (tenBitProfile && hdrDisplayCapable)
      ? @"HDR / 10-bit"
      : (tenBitProfile ? @"10-bit SDR" : @"SDR");

  BOOL needsBaseline = (_statsPrevSampleAt <= 0 ||
      now <= _statsPrevSampleAt ||
      stats.displayedPictures < _statsPrevDisplayed ||
      stats.decodedVideo < _statsPrevDecoded ||
      stats.demuxReadBytes < _statsPrevDemuxBytes ||
      stats.readBytes < _statsPrevReadBytes);

  if (needsBaseline) {
    _statsPrevSampleAt = now;
    _statsPrevDisplayed = stats.displayedPictures;
    _statsPrevDecoded = stats.decodedVideo;
    _statsPrevLate = stats.latePictures;
    _statsPrevLost = stats.lostPictures;
    _statsPrevDemuxBytes = stats.demuxReadBytes;
    _statsPrevReadBytes = stats.readBytes;
    _statsHasMeasuredFps = NO;
  } else {
    double dt = now - _statsPrevSampleAt;
    if (dt >= 0.85) {
      uint64_t deltaDisplayed = stats.displayedPictures >= _statsPrevDisplayed
          ? (stats.displayedPictures - _statsPrevDisplayed) : 0;
      uint64_t deltaDecoded = stats.decodedVideo >= _statsPrevDecoded
          ? (stats.decodedVideo - _statsPrevDecoded) : 0;
      uint64_t deltaDemux = stats.demuxReadBytes >= _statsPrevDemuxBytes
          ? (stats.demuxReadBytes - _statsPrevDemuxBytes) : 0;
      uint64_t deltaRead = stats.readBytes >= _statsPrevReadBytes
          ? (stats.readBytes - _statsPrevReadBytes) : 0;
      uint64_t deltaFrames = deltaDisplayed > 0 ? deltaDisplayed : deltaDecoded;

      if (deltaFrames > 0 || deltaDemux > 0 || deltaRead > 0 || dt >= 2.2) {
        if (deltaFrames > 0) {
          double instFps = (double)deltaFrames / dt;
          if (_statsHasMeasuredFps && _statsLastMeasuredFps > 0.0) {
            _statsLastMeasuredFps = _statsLastMeasuredFps * 0.45 + instFps * 0.55;
          } else {
            _statsLastMeasuredFps = instFps;
          }
          _statsHasMeasuredFps = YES;
        } else if (dt >= 2.2) {
          _statsLastMeasuredFps = 0.0;
          _statsHasMeasuredFps = _player.isPlaying;
        }

        uint64_t deltaBytes = deltaDemux > 0 ? deltaDemux : deltaRead;
        if (deltaBytes > 0) {
          double instBps = (double)deltaBytes * 8.0 / dt;
          if (_statsLastBitrateBps > 1000.0) {
            _statsLastBitrateBps = _statsLastBitrateBps * 0.50 + instBps * 0.50;
          } else {
            _statsLastBitrateBps = instBps;
          }
        }

        _statsPrevSampleAt = now;
        _statsPrevDisplayed = stats.displayedPictures;
        _statsPrevDecoded = stats.decodedVideo;
        _statsPrevLate = stats.latePictures;
        _statsPrevLost = stats.lostPictures;
        _statsPrevDemuxBytes = stats.demuxReadBytes;
        _statsPrevReadBytes = stats.readBytes;

        uint64_t cumulativeFrames = stats.displayedPictures > 0 ? stats.displayedPictures : stats.decodedVideo;
        double expectedFps = nominalFps > 1.0 ? nominalFps : 24.0;
        if (_player.isPlaying) {
          [_perfGuard recordSampleAt:now
                   displayedPictures:cumulativeFrames
                        latePictures:stats.latePictures
                        lostPictures:stats.lostPictures
                         expectedFps:(expectedFps * MAX(0.25, (double)_player.rate))];
        }
      }
    }
  }

  NSString *resText = (vw > 0 && vh > 0) ? [NSString stringWithFormat:@"%u×%u", vw, vh] : @"--";
  NSString *aCodec = OrvexShortAudioCodecName(activeAudio.codecName);
  unsigned channels = activeAudio.audio.channelsNumber;
  unsigned sampleRate = activeAudio.audio.rate;
  NSString *audioDetail = (channels > 0 && sampleRate > 0)
      ? [NSString stringWithFormat:@"%@ %uch %.1fkHz", aCodec, channels, (double)sampleRate / 1000.0]
      : aCodec;

  double trackBps = (double)activeVideo.bitrate + (double)activeAudio.bitrate;
  double effectiveBps = _statsLastBitrateBps > 1000.0 ? _statsLastBitrateBps : trackBps;
  NSString *bitrateText = OrvexFormatBitrateBitsPerSec(effectiveBps);
  NSString *thermalText = OrvexThermalStateLabel(NSProcessInfo.processInfo.thermalState);
  NSString *fpsText = (_player.isPlaying && _statsHasMeasuredFps)
      ? [NSString stringWithFormat:@"%.1f", _statsLastMeasuredFps]
      : @"--";
  NSString *nominalText = nominalFps > 0.1
      ? [NSString stringWithFormat:@"%.1f", nominalFps]
      : @"--";

  OrvexVideoAdjustConfig *adjust = [OrvexVideoAdjustConfig loadFromDefaults];
  OrvexPlaybackStatsSnapshot *snap = [OrvexPlaybackStatsSnapshot new];
  snap.healthStatus = _perfGuard.status;
  snap.comparingOriginal = _videoAdjustComparingOriginal;
  snap.adjustSummary = [adjust isNeutral] ? @"标准" : [adjust displayPresetName];
  snap.videoLine = [NSString stringWithFormat:@"视频 · %@ %@ · %@", vCodec, resText, drLabel];
  snap.cadenceLine = [NSString stringWithFormat:@"帧率 · 实测 %@ / 源 %@ fps · 屏 %ldHz · %@",
                      fpsText, nominalText, (long)maxDisplayFps, [_perfGuard statusLabel]];
  snap.audioLine = [NSString stringWithFormat:@"音频 · %@ · 码率 %@", audioDetail, bitrateText];
  snap.pipelineLine = [NSString stringWithFormat:@"管线 · 丢帧 %llu · 延迟帧 %llu · 热状态 %@",
                         stats.lostPictures, stats.latePictures, thermalText];

  [_statsHUDView updateWithSnapshot:snap];
}

- (void)renderVideoAdjustPopoverInScroll:(UIScrollView *)scroll innerWidth:(CGFloat)innerW
{
  OrvexVideoAdjustConfig *cfg = [OrvexVideoAdjustConfig loadFromDefaults];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];

  __block CGFloat y = 6.0;
  UILabel *presetHeader = [[UILabel alloc] initWithFrame:CGRectMake(6, y, innerW - 8, 18)];
  presetHeader.text = @"预设风格（标准档零滤镜损耗）";
  presetHeader.textColor = OrvexSubtitleForeground(YES);
  presetHeader.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
  [scroll addSubview:presetHeader];
  y += 24.0;

  NSArray<NSDictionary<NSString *, NSString *> *> *presets = OrvexAvailableVideoAdjustPresets();
  CGFloat gap = 6.0;
  CGFloat pillW = (innerW - gap) * 0.5;
  for (NSUInteger i = 0; i < presets.count; i++) {
    NSString *pid = presets[i][@"id"];
    NSString *label = presets[i][@"label"];
    BOOL active = [cfg.presetId isEqualToString:pid] &&
        !([pid isEqualToString:OrvexVideoAdjustPresetStandard] && ![cfg isNeutral]);
    if ([pid isEqualToString:OrvexVideoAdjustPresetStandard] && [cfg isNeutral]) {
      active = YES;
    }
    CGFloat colX = (i % 2 == 0) ? 4.0 : (4.0 + pillW + gap);
    CGFloat rowY = y + (CGFloat)(i / 2) * 44.0;
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake(colX, rowY, pillW, 38.0);
    StyleDiagnosticCardButton(btn, active, NO);
    [btn setTitle:label forState:UIControlStateNormal];
    [btn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:13 weight:active ? UIFontWeightSemibold : UIFontWeightMedium];
    btn.accessibilityLabel = [NSString stringWithFormat:@"画面预设：%@", label];
    btn.accessibilityTraits |= active ? UIAccessibilityTraitSelected : 0;
    [btn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused act) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
      OrvexVideoAdjustConfig *next = [OrvexVideoAdjustConfig configForPresetId:pid];
      [next saveToDefaults];
      [owner applyVideoAdjustConfig:next bypass:NO];
      [owner showGestureFeedback:[NSString stringWithFormat:@"画面预设：%@", [next displayPresetName]] persistent:NO];
      owner->_activeControlType = @"videoAdjustPreset";
      [owner emitControlEvent:@"controlApplied" requestId:@"" value:pid error:nil];
      [owner showControlPopover:@"videoAdjust" animated:NO toggleIfSame:NO];
    }] forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:btn];
  }
  y += 96.0;

  void (^addAdjustSlider)(NSString *, NSString *, float, float, float, float, NSString *(^)(float), void (^)(OrvexVideoAdjustConfig *, float)) =
      ^(NSString *title, NSString *accId, float minV, float maxV, float stepV, float curV,
        NSString *(^fmt)(float), void (^setter)(OrvexVideoAdjustConfig *, float)) {
    OrvexSubtitleBarSlider *slider = [[OrvexSubtitleBarSlider alloc] initWithFrame:CGRectMake(4, y, innerW, 42)];
    slider.title = title;
    slider.minimumValue = minV;
    slider.maximumValue = maxV;
    slider.stepValue = stepV;
    slider.value = curV;
    slider.accessibilityIdentifier = accId;
    slider.valueFormatter = fmt;
    slider.onValueChanged = ^(float v, BOOL ended) {
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
      OrvexVideoAdjustConfig *next = [OrvexVideoAdjustConfig loadFromDefaults];
      next.presetId = OrvexVideoAdjustPresetCustom;
      setter(next, v);
      [owner applyVideoAdjustConfig:next bypass:owner->_videoAdjustComparingOriginal];
      if (ended) {
        [next saveToDefaults];
      }
    };
    [scroll addSubview:slider];
    y += 48.0;
  };

  addAdjustSlider(@"亮度", @"video-adjust-brightness", 0.50f, 1.50f, 0.02f, cfg.brightness,
      ^NSString *(float v) { return [NSString stringWithFormat:@"%.2f", v]; },
      ^(OrvexVideoAdjustConfig *c, float v) { c.brightness = v; });

  addAdjustSlider(@"对比度", @"video-adjust-contrast", 0.50f, 1.50f, 0.02f, cfg.contrast,
      ^NSString *(float v) { return [NSString stringWithFormat:@"%.2f", v]; },
      ^(OrvexVideoAdjustConfig *c, float v) { c.contrast = v; });

  addAdjustSlider(@"饱和度", @"video-adjust-saturation", 0.00f, 2.00f, 0.05f, cfg.saturation,
      ^NSString *(float v) { return [NSString stringWithFormat:@"%.2f", v]; },
      ^(OrvexVideoAdjustConfig *c, float v) { c.saturation = v; });

  addAdjustSlider(@"色相", @"video-adjust-hue", -180.0f, 180.0f, 5.0f, cfg.hue,
      ^NSString *(float v) { return [NSString stringWithFormat:@"%+.0f°", v]; },
      ^(OrvexVideoAdjustConfig *c, float v) { c.hue = v; });

  addAdjustSlider(@"Gamma", @"video-adjust-gamma", 0.50f, 1.80f, 0.02f, cfg.gamma,
      ^NSString *(float v) { return [NSString stringWithFormat:@"%.2f", v]; },
      ^(OrvexVideoAdjustConfig *c, float v) { c.gamma = v; });

  y += 4.0;
  CGFloat actionW = (innerW - 8.0) * 0.5;
  UIButton *resetBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  resetBtn.frame = CGRectMake(4.0, y, actionW, 42.0);
  StyleDiagnosticCardButton(resetBtn, NO, NO);
  [resetBtn setTitle:@"重置默认" forState:UIControlStateNormal];
  [resetBtn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
  resetBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
  [resetBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction * __unused act) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    OrvexVideoAdjustConfig *stdCfg = [OrvexVideoAdjustConfig standardConfig];
    [stdCfg saveToDefaults];
    owner->_videoAdjustComparingOriginal = NO;
    [owner applyVideoAdjustConfig:stdCfg bypass:NO];
    [owner showGestureFeedback:@"画面色彩已还原默认" persistent:NO];
    owner->_activeControlType = @"videoAdjustReset";
    [owner emitControlEvent:@"controlApplied" requestId:@"" value:OrvexVideoAdjustPresetStandard error:nil];
    [owner showControlPopover:@"videoAdjust" animated:NO toggleIfSame:NO];
  }] forControlEvents:UIControlEventTouchUpInside];
  [scroll addSubview:resetBtn];

  UIButton *compareBtn = [UIButton buttonWithType:UIButtonTypeSystem];
  compareBtn.frame = CGRectMake(4.0 + actionW + 8.0, y, actionW, 42.0);
  StyleDiagnosticCardButton(compareBtn, NO, YES);
  [compareBtn setTitle:@"按住对比原画" forState:UIControlStateNormal];
  [compareBtn setTitleColor:OrvexSubtitleForeground(NO) forState:UIControlStateNormal];
  compareBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
  compareBtn.accessibilityIdentifier = @"video-adjust-compare-original";
  [compareBtn addTarget:self action:@selector(beginCompareOriginalVideo) forControlEvents:UIControlEventTouchDown];
  [compareBtn addTarget:self
                 action:@selector(endCompareOriginalVideo)
       forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
  [scroll addSubview:compareBtn];
}

- (BOOL)handleDiagnosticsAndColorControlCommand:(NSString *)type
                                          value:(id)value
                                      requestId:(NSString *)requestId
{
  if ([type isEqualToString:@"statsHud"]) {
    BOOL next = [value isKindOfClass:NSNumber.class] ? [value boolValue] : !OrvexPlaybackStatsHudEnabled();
    OrvexSetPlaybackStatsHudEnabled(next);
    [self updateStatsHUDVisibilityAndTimer];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:(next ? @"true" : @"false") error:nil];
    return YES;
  }
  if ([type isEqualToString:@"videoAdjustPreset"]) {
    NSString *presetId = [value isKindOfClass:NSString.class] ? value : OrvexVideoAdjustPresetStandard;
    OrvexVideoAdjustConfig *cfg = [OrvexVideoAdjustConfig configForPresetId:presetId];
    [cfg saveToDefaults];
    _videoAdjustComparingOriginal = NO;
    [self applyVideoAdjustConfig:cfg bypass:NO];
    [self showGestureFeedback:[NSString stringWithFormat:@"画面预设：%@", [cfg displayPresetName]] persistent:NO];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:cfg.presetId error:nil];
    return YES;
  }
  if ([type isEqualToString:@"videoAdjustReset"]) {
    OrvexVideoAdjustConfig *cfg = [OrvexVideoAdjustConfig standardConfig];
    [cfg saveToDefaults];
    _videoAdjustComparingOriginal = NO;
    [self applyVideoAdjustConfig:cfg bypass:NO];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:OrvexVideoAdjustPresetStandard error:nil];
    return YES;
  }
  if ([type isEqualToString:@"openVideoAdjust"]) {
    [self showControlPopover:@"videoAdjust"];
    [self emitControlEvent:@"controlApplied" requestId:requestId value:@"opened" error:nil];
    return YES;
  }
  return NO;
}

@end
