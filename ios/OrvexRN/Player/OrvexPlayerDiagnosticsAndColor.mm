#import "OrvexPlayerDiagnosticsAndColor.h"
#import "../Native/OrvexNativeCommon.h"
#include <cmath>

NSString *const OrvexVideoAdjustPresetStandard = @"standard";
NSString *const OrvexVideoAdjustPresetAnime = @"anime";
NSString *const OrvexVideoAdjustPresetCinema = @"cinema";
NSString *const OrvexVideoAdjustPresetSoft = @"soft";
NSString *const OrvexVideoAdjustPresetCustom = @"custom";

static NSString *const OrvexStatsHudEnabledKey = @"orvex.player.statsHudEnabled";
static NSString *const OrvexVideoAdjustPresetKey = @"orvex.videoAdjust.presetId";
static NSString *const OrvexVideoAdjustBrightnessKey = @"orvex.videoAdjust.brightness";
static NSString *const OrvexVideoAdjustContrastKey = @"orvex.videoAdjust.contrast";
static NSString *const OrvexVideoAdjustSaturationKey = @"orvex.videoAdjust.saturation";
static NSString *const OrvexVideoAdjustHueKey = @"orvex.videoAdjust.hue";
static NSString *const OrvexVideoAdjustGammaKey = @"orvex.videoAdjust.gamma";

static float ClampFloatValue(float v, float lo, float hi, float fallback)
{
  if (!std::isfinite(v)) return fallback;
  return MIN(hi, MAX(lo, v));
}

@implementation OrvexVideoAdjustConfig

+ (instancetype)standardConfig
{
  OrvexVideoAdjustConfig *cfg = [OrvexVideoAdjustConfig new];
  cfg.presetId = OrvexVideoAdjustPresetStandard;
  cfg.brightness = 1.0f;
  cfg.contrast = 1.0f;
  cfg.saturation = 1.0f;
  cfg.hue = 0.0f;
  cfg.gamma = 1.0f;
  return cfg;
}

+ (instancetype)configForPresetId:(NSString *)presetId
{
  OrvexVideoAdjustConfig *cfg = [self standardConfig];
  if ([presetId isEqualToString:OrvexVideoAdjustPresetAnime]) {
    cfg.presetId = OrvexVideoAdjustPresetAnime;
    cfg.brightness = 1.02f;
    cfg.contrast = 1.08f;
    cfg.saturation = 1.18f;
    cfg.hue = 0.0f;
    cfg.gamma = 0.96f;
  } else if ([presetId isEqualToString:OrvexVideoAdjustPresetCinema]) {
    cfg.presetId = OrvexVideoAdjustPresetCinema;
    cfg.brightness = 0.98f;
    cfg.contrast = 1.12f;
    cfg.saturation = 1.10f;
    cfg.hue = 0.0f;
    cfg.gamma = 1.05f;
  } else if ([presetId isEqualToString:OrvexVideoAdjustPresetSoft]) {
    cfg.presetId = OrvexVideoAdjustPresetSoft;
    cfg.brightness = 0.95f;
    cfg.contrast = 0.94f;
    cfg.saturation = 0.92f;
    cfg.hue = 0.0f;
    cfg.gamma = 1.08f;
  } else {
    cfg.presetId = OrvexVideoAdjustPresetStandard;
  }
  return cfg;
}

+ (instancetype)loadFromDefaults
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  NSString *rawPreset = [defaults stringForKey:OrvexVideoAdjustPresetKey];
  OrvexVideoAdjustConfig *cfg = [self configForPresetId:rawPreset];
  if (rawPreset.length > 0) {
    cfg.presetId = rawPreset;
  }
  if ([defaults objectForKey:OrvexVideoAdjustBrightnessKey] != nil) {
    cfg.brightness = ClampFloatValue([defaults floatForKey:OrvexVideoAdjustBrightnessKey], 0.5f, 1.5f, 1.0f);
  }
  if ([defaults objectForKey:OrvexVideoAdjustContrastKey] != nil) {
    cfg.contrast = ClampFloatValue([defaults floatForKey:OrvexVideoAdjustContrastKey], 0.5f, 1.5f, 1.0f);
  }
  if ([defaults objectForKey:OrvexVideoAdjustSaturationKey] != nil) {
    cfg.saturation = ClampFloatValue([defaults floatForKey:OrvexVideoAdjustSaturationKey], 0.0f, 2.0f, 1.0f);
  }
  if ([defaults objectForKey:OrvexVideoAdjustHueKey] != nil) {
    cfg.hue = ClampFloatValue([defaults floatForKey:OrvexVideoAdjustHueKey], -180.0f, 180.0f, 0.0f);
  }
  if ([defaults objectForKey:OrvexVideoAdjustGammaKey] != nil) {
    cfg.gamma = ClampFloatValue([defaults floatForKey:OrvexVideoAdjustGammaKey], 0.5f, 1.8f, 1.0f);
  }
  if ([cfg isNeutral]) {
    cfg.presetId = OrvexVideoAdjustPresetStandard;
  }
  return cfg;
}

- (void)saveToDefaults
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  NSString *resolvedId = [self isNeutral]
      ? OrvexVideoAdjustPresetStandard
      : (self.presetId.length > 0 ? self.presetId : OrvexVideoAdjustPresetCustom);
  self.presetId = resolvedId;
  [defaults setObject:resolvedId forKey:OrvexVideoAdjustPresetKey];
  [defaults setFloat:ClampFloatValue(self.brightness, 0.5f, 1.5f, 1.0f) forKey:OrvexVideoAdjustBrightnessKey];
  [defaults setFloat:ClampFloatValue(self.contrast, 0.5f, 1.5f, 1.0f) forKey:OrvexVideoAdjustContrastKey];
  [defaults setFloat:ClampFloatValue(self.saturation, 0.0f, 2.0f, 1.0f) forKey:OrvexVideoAdjustSaturationKey];
  [defaults setFloat:ClampFloatValue(self.hue, -180.0f, 180.0f, 0.0f) forKey:OrvexVideoAdjustHueKey];
  [defaults setFloat:ClampFloatValue(self.gamma, 0.5f, 1.8f, 1.0f) forKey:OrvexVideoAdjustGammaKey];
}

- (id)copyWithZone:(NSZone *)zone
{
  OrvexVideoAdjustConfig *copy = [[[self class] allocWithZone:zone] init];
  copy.presetId = self.presetId;
  copy.brightness = self.brightness;
  copy.contrast = self.contrast;
  copy.saturation = self.saturation;
  copy.hue = self.hue;
  copy.gamma = self.gamma;
  return copy;
}

- (BOOL)isNeutral
{
  return fabs(self.brightness - 1.0f) < 0.005f &&
      fabs(self.contrast - 1.0f) < 0.005f &&
      fabs(self.saturation - 1.0f) < 0.005f &&
      fabs(self.hue) < 0.5f &&
      fabs(self.gamma - 1.0f) < 0.005f;
}

- (NSString *)displayPresetName
{
  if ([self isNeutral] || [self.presetId isEqualToString:OrvexVideoAdjustPresetStandard]) return @"标准";
  if ([self.presetId isEqualToString:OrvexVideoAdjustPresetAnime]) return @"清透动漫";
  if ([self.presetId isEqualToString:OrvexVideoAdjustPresetCinema]) return @"影院浓郁";
  if ([self.presetId isEqualToString:OrvexVideoAdjustPresetSoft]) return @"护眼柔光";
  return @"自定义";
}

@end

@implementation OrvexPlaybackPerfGuard {
  BOOL _hasWindowBaseline;
  NSTimeInterval _windowStartAt;
  uint64_t _windowStartDisplayed;
  uint64_t _windowStartLate;
  uint64_t _windowStartLost;
  NSInteger _consecutiveDegradedWindows;
  OrvexPerfHealthStatus _status;
}

- (NSInteger)consecutiveDegradedWindows
{
  return _consecutiveDegradedWindows;
}

- (OrvexPerfHealthStatus)status
{
  return _status;
}

- (void)resetForDiscontinuity
{
  _hasWindowBaseline = NO;
  _windowStartAt = 0;
  _windowStartDisplayed = 0;
  _windowStartLate = 0;
  _windowStartLost = 0;
  _consecutiveDegradedWindows = 0;
  _status = OrvexPerfHealthSmooth;
}

- (void)recordSampleAt:(NSTimeInterval)nowTime
     displayedPictures:(uint64_t)displayed
          latePictures:(uint64_t)late
          lostPictures:(uint64_t)lost
           expectedFps:(double)expectedFps
{
  if (!std::isfinite(nowTime) || nowTime <= 0.0) return;

  if (!_hasWindowBaseline ||
      displayed < _windowStartDisplayed ||
      late < _windowStartLate ||
      lost < _windowStartLost) {
    _hasWindowBaseline = YES;
    _windowStartAt = nowTime;
    _windowStartDisplayed = displayed;
    _windowStartLate = late;
    _windowStartLost = lost;
    return;
  }

  double elapsed = nowTime - _windowStartAt;
  if (elapsed < 3.0) {
    return;
  }

  uint64_t deltaDisplayed = displayed - _windowStartDisplayed;
  uint64_t deltaLate = late - _windowStartLate;
  uint64_t deltaLost = lost - _windowStartLost;
  double measuredFps = (double)deltaDisplayed / elapsed;

  BOOL degraded = (expectedFps >= 10.0) &&
      (measuredFps < expectedFps * 0.90) &&
      (deltaLost > 0 || deltaLate >= 2);
  if (degraded) {
    _consecutiveDegradedWindows += 1;
  } else {
    _consecutiveDegradedWindows = 0;
  }

  if (_consecutiveDegradedWindows >= 2) {
    _status = OrvexPerfHealthDegraded;
  } else if (_consecutiveDegradedWindows == 1) {
    _status = OrvexPerfHealthCaution;
  } else {
    _status = OrvexPerfHealthSmooth;
  }

  _windowStartAt = nowTime;
  _windowStartDisplayed = displayed;
  _windowStartLate = late;
  _windowStartLost = lost;
}

- (NSString *)statusLabel
{
  switch (_status) {
    case OrvexPerfHealthDegraded:
      return @"持续掉帧";
    case OrvexPerfHealthCaution:
      return @"轻微抖动";
    case OrvexPerfHealthSmooth:
    default:
      return @"流畅";
  }
}

@end

@implementation OrvexPlaybackStatsSnapshot
@end

@implementation OrvexPlaybackStatsHUDView {
  UIVisualEffectView *_glassView;
  UIView *_opaqueSurface;
  UILabel *_titleBadgeLabel;
  UILabel *_videoLabel;
  UILabel *_cadenceLabel;
  UILabel *_audioLabel;
  UILabel *_pipelineLabel;
  BOOL _reduceTransparency;
  UIColor *_opaqueColor;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    self.userInteractionEnabled = NO;
    self.hidden = YES;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = 14.0;
    self.layer.borderWidth = 0.5;
    self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;

    _glassView = [[UIVisualEffectView alloc] initWithEffect:OrvexSubtitleGlassEffect()];
    _glassView.frame = self.bounds;
    _glassView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_glassView];

    _opaqueSurface = [[UIView alloc] initWithFrame:self.bounds];
    _opaqueSurface.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _opaqueSurface.backgroundColor = [UIColor colorWithRed:0.08 green:0.10 blue:0.13 alpha:0.90];
    _opaqueSurface.hidden = YES;
    [self insertSubview:_opaqueSurface belowSubview:_glassView];

    UIView *content = [UIView new];
    content.frame = CGRectInset(self.bounds, 10, 8);
    content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:content];

    _titleBadgeLabel = [self makeLineLabelWithFont:[UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold]
                                             color:[UIColor colorWithWhite:1.0 alpha:0.95]];
    _videoLabel = [self makeLineLabelWithFont:[UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightMedium]
                                        color:[UIColor colorWithWhite:1.0 alpha:0.90]];
    _cadenceLabel = [self makeLineLabelWithFont:[UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightMedium]
                                          color:[UIColor colorWithWhite:1.0 alpha:0.90]];
    _audioLabel = [self makeLineLabelWithFont:[UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightMedium]
                                        color:[UIColor colorWithWhite:1.0 alpha:0.84]];
    _pipelineLabel = [self makeLineLabelWithFont:[UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightMedium]
                                           color:[UIColor colorWithWhite:1.0 alpha:0.84]];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
      _titleBadgeLabel,
      _videoLabel,
      _cadenceLabel,
      _audioLabel,
      _pipelineLabel,
    ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 2.0;
    stack.alignment = UIStackViewAlignmentFill;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
      [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
      [stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
      [stack.topAnchor constraintEqualToAnchor:content.topAnchor],
      [stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor],
    ]];
  }
  return self;
}

- (UILabel *)makeLineLabelWithFont:(UIFont *)font color:(UIColor *)color
{
  UILabel *label = [UILabel new];
  label.font = font;
  label.textColor = color;
  label.numberOfLines = 1;
  label.lineBreakMode = NSLineBreakByTruncatingTail;
  label.adjustsFontSizeToFitWidth = YES;
  label.minimumScaleFactor = 0.85;
  return label;
}

- (void)applyReduceTransparency:(BOOL)reduceTransparency opaqueColor:(UIColor *)opaqueColor
{
  _reduceTransparency = reduceTransparency;
  _opaqueColor = opaqueColor;
  BOOL opaque = _reduceTransparency || UIAccessibilityIsReduceTransparencyEnabled();
  _glassView.hidden = opaque;
  _opaqueSurface.hidden = !opaque;
  _opaqueSurface.backgroundColor = opaqueColor ?: [UIColor colorWithRed:0.08 green:0.10 blue:0.13 alpha:0.92];
}

- (void)updateWithSnapshot:(OrvexPlaybackStatsSnapshot *)snapshot
{
  if (!snapshot) return;
  NSString *badgePrefix = snapshot.comparingOriginal ? @"播放统计 · 原画对比中" : @"播放统计";
  NSString *suffix = snapshot.adjustSummary.length > 0
      ? [NSString stringWithFormat:@" · 色彩：%@", snapshot.adjustSummary]
      : @"";
  _titleBadgeLabel.text = [badgePrefix stringByAppendingString:suffix];
  if (snapshot.healthStatus == OrvexPerfHealthDegraded) {
    _titleBadgeLabel.textColor = [UIColor colorWithRed:1.0 green:0.46 blue:0.42 alpha:1.0];
  } else if (snapshot.healthStatus == OrvexPerfHealthCaution) {
    _titleBadgeLabel.textColor = [UIColor colorWithRed:1.0 green:0.80 blue:0.35 alpha:1.0];
  } else {
    _titleBadgeLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.96];
  }
  _videoLabel.text = snapshot.videoLine ?: @"视频 · 读取中";
  _cadenceLabel.text = snapshot.cadenceLine ?: @"帧率 · 读取中";
  _audioLabel.text = snapshot.audioLine ?: @"音频 · 读取中";
  _pipelineLabel.text = snapshot.pipelineLine ?: @"管线 · 读取中";
}

@end

BOOL OrvexPlaybackStatsHudEnabled(void)
{
  return [NSUserDefaults.standardUserDefaults boolForKey:OrvexStatsHudEnabledKey];
}

void OrvexSetPlaybackStatsHudEnabled(BOOL enabled)
{
  [NSUserDefaults.standardUserDefaults setBool:enabled forKey:OrvexStatsHudEnabledKey];
}

NSArray<NSDictionary<NSString *, NSString *> *> *OrvexAvailableVideoAdjustPresets(void)
{
  return @[
    @{@"id": OrvexVideoAdjustPresetStandard, @"label": @"标准"},
    @{@"id": OrvexVideoAdjustPresetAnime, @"label": @"清透动漫"},
    @{@"id": OrvexVideoAdjustPresetCinema, @"label": @"影院浓郁"},
    @{@"id": OrvexVideoAdjustPresetSoft, @"label": @"护眼柔光"},
  ];
}

static void AssignClampedFilterParam(id<VLCFilterParameter> param, float desired)
{
  if (param == nil) return;
  float lo = [param.minValue respondsToSelector:@selector(floatValue)] ? [param.minValue floatValue] : desired;
  float hi = [param.maxValue respondsToSelector:@selector(floatValue)] ? [param.maxValue floatValue] : desired;
  float clamped = MIN(hi, MAX(lo, desired));
  param.value = @(clamped);
}

void OrvexApplyVideoAdjustToPlayer(VLCMediaPlayer *player,
                                   OrvexVideoAdjustConfig *config,
                                   BOOL bypassForCompare)
{
  if (player == nil) return;
  VLCAdjustFilter *filter = player.adjustFilter;
  if (filter == nil) return;
  if (bypassForCompare || config == nil || [config isNeutral]) {
    [filter resetParametersIfNeeded];
    filter.enabled = NO;
    return;
  }
  AssignClampedFilterParam(filter.brightness, config.brightness);
  AssignClampedFilterParam(filter.contrast, config.contrast);
  AssignClampedFilterParam(filter.saturation, config.saturation);
  AssignClampedFilterParam(filter.hue, config.hue);
  AssignClampedFilterParam(filter.gamma, config.gamma);
  filter.enabled = YES;
}
