#pragma once
#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
  float fontScale;
  NSInteger marginBottom;
  float opacity;
  BOOL bold;
  BOOL shadowEnabled;
  uint32_t textColorHex;
  uint32_t outlineColorHex;
  BOOL outlineEnabled;
  BOOL backgroundEnabled;
} OrvexSubtitleStyle;

#ifdef __cplusplus
extern "C" {
#endif

extern NSString *const OrvexSubtitleStyleFontScaleKey;
extern NSString *const OrvexSubtitleStyleMarginBottomKey;
extern NSString *const OrvexSubtitleStyleOpacityKey;
extern NSString *const OrvexSubtitleStyleBoldKey;
extern NSString *const OrvexSubtitleStyleShadowEnabledKey;
extern NSString *const OrvexSubtitleStyleTextColorKey;
extern NSString *const OrvexSubtitleStyleOutlineColorKey;
extern NSString *const OrvexSubtitleStyleOutlineEnabledKey;
extern NSString *const OrvexSubtitleStyleBackgroundEnabledKey;
extern NSString *const OrvexSubtitleStyleFontNameKey;
extern NSString *const OrvexSubtitleStyleFontPathKey;

OrvexSubtitleStyle OrvexSubtitleStyleDefaults(void);
NSURL * _Nullable OrvexSubtitleCustomFontsDirectory(void);
NSString * _Nullable OrvexSubtitleSanitizedFontFileName(NSString * _Nullable name);
NSString *OrvexSubtitleResolveFontPath(NSString * _Nullable rawPath);
NSString * _Nullable OrvexSubtitlePortableFontPath(NSString * _Nullable rawPath);
NSString *OrvexSubtitleStyleLoadFontName(void);
NSString *OrvexSubtitleStyleLoadFontPath(void);
void OrvexSubtitleStyleSaveFont(NSString * _Nullable fontName, NSString * _Nullable fontPath);
OrvexSubtitleStyle OrvexSubtitleStyleLoad(void);
void OrvexSubtitleStyleSave(OrvexSubtitleStyle style);
OrvexSubtitleStyle OrvexSubtitleStyleReset(void);
BOOL OrvexSubtitleStyleIsDefault(OrvexSubtitleStyle style);
NSInteger OrvexSubtitleMarginPixelsForPercent(NSInteger percent);
NSString *OrvexSubtitleFontFamilyForFileURL(NSURL *url);
void OrvexRegisterAllCustomSubtitleFonts(void);
NSString *OrvexSubtitleFontDisplayName(NSString * _Nullable fontName);
NSArray<NSDictionary *> *OrvexAvailableSubtitleFontOptions(void);
UIColor *OrvexUIColorFromRGBHex(uint32_t hex);
uint32_t OrvexRGBHexFromUIColor(UIColor *color);
NSArray<NSString *> *OrvexSubtitleStyleOptionsWithPrefix(OrvexSubtitleStyle style, NSString *prefix);

typedef struct orvex_live_subtitle_style_t
{
  uint64_t generation;
  int      active;
  int      margin_px;
  int      font_scale_pct;
  int      opacity;
  int      bold;
  int      override_colors;
  uint32_t primary_color;
  uint32_t outline_color;
  uint32_t back_color;
  int      back_opacity;
  int      override_border;
  int      border_style;
  float    outline_width;
  float    shadow_depth;
  int      ft_outline_thickness;
  int      ft_outline_opacity;
  int      ft_bg_opacity;
  int      ft_shadow_opacity;
  float    ft_shadow_distance;
  char     font_name[128];
  char     font_file[512];
} orvex_live_subtitle_style_t;
void orvex_vlc_set_live_subtitle_style(const orvex_live_subtitle_style_t *style);

void OrvexPushLiveSubtitleStyle(OrvexSubtitleStyle style);
NSArray<NSString *> *OrvexSubtitleStylePlayerOptions(void);
void OrvexApplySubtitleStyleOptions(id _Nullable media);

#ifdef __cplusplus
}
#endif

@interface OrvexSubtitleColorSwatchView : UIView
@property (nonatomic, strong) UIColor *swatchColor;
@end

@interface OrvexSubtitleBarSlider : UIControl
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) float minimumValue;
@property (nonatomic, assign) float maximumValue;
@property (nonatomic, assign) float stepValue;
@property (nonatomic, assign) float value;
@property (nonatomic, copy, nullable) NSString *(^valueFormatter)(float value);
@property (nonatomic, copy, nullable) void (^onValueChanged)(float value, BOOL ended);
@end

NS_ASSUME_NONNULL_END
