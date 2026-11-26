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

static NSString *const OrvexSubtitleStyleFontScaleKey = @"orvex.subtitleStyle.fontScale";
static NSString *const OrvexSubtitleStyleMarginBottomKey = @"orvex.subtitleStyle.positionPercent";
static NSString *const OrvexSubtitleStyleOpacityKey = @"orvex.subtitleStyle.opacity";
static NSString *const OrvexSubtitleStyleBoldKey = @"orvex.subtitleStyle.bold";
static NSString *const OrvexSubtitleStyleShadowEnabledKey = @"orvex.subtitleStyle.shadowEnabled.v2";
static NSString *const OrvexSubtitleStyleTextColorKey = @"orvex.subtitleStyle.textColorHex";
static NSString *const OrvexSubtitleStyleOutlineColorKey = @"orvex.subtitleStyle.outlineColorHex";
static NSString *const OrvexSubtitleStyleOutlineEnabledKey = @"orvex.subtitleStyle.outlineEnabled";
static NSString *const OrvexSubtitleStyleBackgroundEnabledKey = @"orvex.subtitleStyle.backgroundEnabled";
static NSString *const OrvexSubtitleStyleFontNameKey = @"orvex.subtitleStyle.fontName";
static NSString *const OrvexSubtitleStyleFontPathKey = @"orvex.subtitleStyle.fontPath";

static inline OrvexSubtitleStyle OrvexSubtitleStyleDefaults(void)
{
  OrvexSubtitleStyle style;
  style.fontScale = 1.0f;
  style.marginBottom = 0;
  style.opacity = 1.0f;
  style.bold = NO;
  style.shadowEnabled = NO;
  style.textColorHex = 0xFFFFFF;
  style.outlineColorHex = 0x000000;
  style.outlineEnabled = YES;
  style.backgroundEnabled = NO;
  return style;
}

static inline NSURL * _Nullable OrvexSubtitleCustomFontsDirectory(void)
{
  NSURL *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
  if (!docs) return nil;
  NSURL *dir = [docs URLByAppendingPathComponent:@"SubtitleFonts" isDirectory:YES];
  [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
  return dir;
}

static inline NSString * _Nullable OrvexSubtitleSanitizedFontFileName(NSString * _Nullable name)
{
  if (name.length == 0 || [name containsString:@"/"] || [name containsString:@"\\"] ||
      [name isEqualToString:@"."] || [name isEqualToString:@".."]) {
    return nil;
  }
  NSString *ext = name.pathExtension.lowercaseString;
  if (![@[@"ttf", @"otf", @"ttc"] containsObject:ext]) return nil;
  return name;
}

static inline NSString *OrvexSubtitleResolveFontPath(NSString * _Nullable rawPath)
{
  if (rawPath.length == 0) return @"";
  NSString *notoPath = [NSBundle.mainBundle pathForResource:@"NotoSansCJKsc-Regular" ofType:@"otf" inDirectory:@"Fonts"];
  if ([rawPath isEqualToString:@"BundleFonts/NotoSansCJKsc-Regular.otf"] ||
      (notoPath.length > 0 && [rawPath isEqualToString:notoPath])) {
    return (notoPath.length > 0 && [NSFileManager.defaultManager isReadableFileAtPath:notoPath]) ? notoPath : @"";
  }
  NSURL *fontsDir = OrvexSubtitleCustomFontsDirectory();
  if (!fontsDir) return @"";
  NSString *fileName = nil;
  if ([rawPath hasPrefix:@"SubtitleFonts/"]) {
    fileName = OrvexSubtitleSanitizedFontFileName([rawPath substringFromIndex:[@"SubtitleFonts/" length]]);
  } else {
    NSURL *candidateURL = [[NSURL fileURLWithPath:rawPath] URLByStandardizingPath];
    NSURL *stdDir = [fontsDir URLByStandardizingPath];
    NSString *dirPath = stdDir.path;
    if (dirPath.length > 0 && ![dirPath hasSuffix:@"/"]) dirPath = [dirPath stringByAppendingString:@"/"];
    if ([candidateURL.path hasPrefix:dirPath] || [rawPath containsString:@"/Documents/SubtitleFonts/"]) {
      fileName = OrvexSubtitleSanitizedFontFileName(candidateURL.lastPathComponent);
    }
  }
  if (fileName.length == 0) return @"";
  NSURL *resolved = [[fontsDir URLByAppendingPathComponent:fileName isDirectory:NO] URLByStandardizingPath];
  NSURL *stdDir = [fontsDir URLByStandardizingPath];
  NSString *dirPrefix = stdDir.path;
  if (dirPrefix.length > 0 && ![dirPrefix hasSuffix:@"/"]) dirPrefix = [dirPrefix stringByAppendingString:@"/"];
  if (![resolved.path hasPrefix:dirPrefix]) return @"";
  return [NSFileManager.defaultManager isReadableFileAtPath:resolved.path] ? resolved.path : @"";
}

static inline NSString * _Nullable OrvexSubtitlePortableFontPath(NSString * _Nullable rawPath)
{
  NSString *resolved = OrvexSubtitleResolveFontPath(rawPath);
  if (resolved.length == 0) return nil;
  NSString *notoPath = [NSBundle.mainBundle pathForResource:@"NotoSansCJKsc-Regular" ofType:@"otf" inDirectory:@"Fonts"];
  if (notoPath.length > 0 && [resolved isEqualToString:notoPath]) {
    return @"BundleFonts/NotoSansCJKsc-Regular.otf";
  }
  NSString *fileName = OrvexSubtitleSanitizedFontFileName(resolved.lastPathComponent);
  return fileName.length > 0 ? [@"SubtitleFonts/" stringByAppendingString:fileName] : nil;
}

static inline NSString *OrvexSubtitleStyleLoadFontName(void)
{
  NSString *val = [NSUserDefaults.standardUserDefaults stringForKey:OrvexSubtitleStyleFontNameKey];
  return [val isKindOfClass:NSString.class] ? val : @"";
}

static inline NSString *OrvexSubtitleStyleLoadFontPath(void)
{
  NSString *val = [NSUserDefaults.standardUserDefaults stringForKey:OrvexSubtitleStyleFontPathKey];
  return [val isKindOfClass:NSString.class] ? OrvexSubtitleResolveFontPath(val) : @"";
}

static inline void OrvexSubtitleStyleSaveFont(NSString * _Nullable fontName, NSString * _Nullable fontPath)
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  if (fontName.length > 0) {
    [defaults setObject:fontName forKey:OrvexSubtitleStyleFontNameKey];
  } else {
    [defaults removeObjectForKey:OrvexSubtitleStyleFontNameKey];
  }
  NSString *portable = OrvexSubtitlePortableFontPath(fontPath);
  if (portable.length > 0) {
    [defaults setObject:portable forKey:OrvexSubtitleStyleFontPathKey];
  } else {
    [defaults removeObjectForKey:OrvexSubtitleStyleFontPathKey];
  }
}

static inline OrvexSubtitleStyle OrvexSubtitleStyleLoad(void)
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  OrvexSubtitleStyle style = OrvexSubtitleStyleDefaults();
  if ([defaults objectForKey:OrvexSubtitleStyleFontScaleKey] != nil) {
    float raw = [defaults floatForKey:OrvexSubtitleStyleFontScaleKey];
    if (isfinite(raw)) style.fontScale = MAX(0.5f, MIN(2.0f, raw));
  }
  if ([defaults objectForKey:OrvexSubtitleStyleMarginBottomKey] != nil) {
    NSInteger raw = [defaults integerForKey:OrvexSubtitleStyleMarginBottomKey];
    style.marginBottom = MAX(0, MIN(100, raw));
  }
  if ([defaults objectForKey:OrvexSubtitleStyleOpacityKey] != nil) {
    float raw = [defaults floatForKey:OrvexSubtitleStyleOpacityKey];
    if (isfinite(raw)) style.opacity = MAX(0.3f, MIN(1.0f, raw));
  }
  if ([defaults objectForKey:OrvexSubtitleStyleBoldKey] != nil) {
    style.bold = [defaults boolForKey:OrvexSubtitleStyleBoldKey];
  }
  if ([defaults objectForKey:OrvexSubtitleStyleShadowEnabledKey] != nil) {
    style.shadowEnabled = [defaults boolForKey:OrvexSubtitleStyleShadowEnabledKey];
  }
  if ([defaults objectForKey:OrvexSubtitleStyleTextColorKey] != nil) {
    style.textColorHex = (uint32_t)([defaults integerForKey:OrvexSubtitleStyleTextColorKey] & 0xFFFFFF);
  }
  if ([defaults objectForKey:OrvexSubtitleStyleOutlineColorKey] != nil) {
    style.outlineColorHex = (uint32_t)([defaults integerForKey:OrvexSubtitleStyleOutlineColorKey] & 0xFFFFFF);
  }
  if ([defaults objectForKey:OrvexSubtitleStyleOutlineEnabledKey] != nil) {
    style.outlineEnabled = [defaults boolForKey:OrvexSubtitleStyleOutlineEnabledKey];
  }
  if ([defaults objectForKey:OrvexSubtitleStyleBackgroundEnabledKey] != nil) {
    style.backgroundEnabled = [defaults boolForKey:OrvexSubtitleStyleBackgroundEnabledKey];
  }
  return style;
}

static inline void OrvexSubtitleStyleSave(OrvexSubtitleStyle style)
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  [defaults setFloat:MAX(0.5f, MIN(2.0f, style.fontScale)) forKey:OrvexSubtitleStyleFontScaleKey];
  [defaults setInteger:MAX(0, MIN(100, style.marginBottom)) forKey:OrvexSubtitleStyleMarginBottomKey];
  [defaults setFloat:MAX(0.3f, MIN(1.0f, style.opacity)) forKey:OrvexSubtitleStyleOpacityKey];
  [defaults setBool:style.bold forKey:OrvexSubtitleStyleBoldKey];
  [defaults setBool:style.shadowEnabled forKey:OrvexSubtitleStyleShadowEnabledKey];
  [defaults setInteger:(NSInteger)(style.textColorHex & 0xFFFFFF) forKey:OrvexSubtitleStyleTextColorKey];
  [defaults setInteger:(NSInteger)(style.outlineColorHex & 0xFFFFFF) forKey:OrvexSubtitleStyleOutlineColorKey];
  [defaults setBool:style.outlineEnabled forKey:OrvexSubtitleStyleOutlineEnabledKey];
  [defaults setBool:style.backgroundEnabled forKey:OrvexSubtitleStyleBackgroundEnabledKey];
}

static inline OrvexSubtitleStyle OrvexSubtitleStyleReset(void)
{
  OrvexSubtitleStyle defaults = OrvexSubtitleStyleDefaults();
  OrvexSubtitleStyleSave(defaults);
  OrvexSubtitleStyleSaveFont(nil, nil);
  return defaults;
}

static inline BOOL OrvexSubtitleStyleIsDefault(OrvexSubtitleStyle style)
{
  OrvexSubtitleStyle def = OrvexSubtitleStyleDefaults();
  return fabsf(style.fontScale - def.fontScale) < 0.01f &&
      style.marginBottom == def.marginBottom &&
      fabsf(style.opacity - def.opacity) < 0.01f &&
      style.bold == def.bold &&
      style.shadowEnabled == def.shadowEnabled &&
      style.textColorHex == def.textColorHex &&
      style.outlineColorHex == def.outlineColorHex &&
      style.outlineEnabled == def.outlineEnabled &&
      style.backgroundEnabled == def.backgroundEnabled &&
      OrvexSubtitleStyleLoadFontName().length == 0;
}

static inline NSInteger OrvexSubtitleMarginPixelsForPercent(NSInteger percent)
{
  NSInteger p = MAX(0, MIN(100, percent));
  if (p <= 0) return 0;
  CGSize native = UIScreen.mainScreen.nativeBounds.size;
  CGFloat shortSide = MIN(native.width, native.height);
  CGFloat maxPixels = shortSide >= 600.0 ? shortSide : 1080.0;
  return (NSInteger)llround((p / 100.0) * maxPixels);
}

static inline NSString *OrvexSubtitleFontFamilyForFileURL(NSURL *url)
{
  NSString *fallback = url.URLByDeletingPathExtension.lastPathComponent ?: @"Custom Font";
  CFArrayRef descs = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url);
  if (!descs) return fallback;
  NSString *family = nil;
  if (CFArrayGetCount(descs) > 0) {
    CTFontDescriptorRef desc = (CTFontDescriptorRef)CFArrayGetValueAtIndex(descs, 0);
    CFTypeRef attr = CTFontDescriptorCopyAttribute(desc, kCTFontFamilyNameAttribute);
    if (attr) {
      if (CFGetTypeID(attr) == CFStringGetTypeID()) {
        family = [(__bridge NSString *)attr copy];
      }
      CFRelease(attr);
    }
  }
  CFRelease(descs);
  return family.length > 0 ? family : fallback;
}

static inline void OrvexRegisterAllCustomSubtitleFonts(void)
{
  NSURL *dir = OrvexSubtitleCustomFontsDirectory();
  if (!dir) return;
  NSArray<NSURL *> *items = [NSFileManager.defaultManager contentsOfDirectoryAtURL:dir
                                                        includingPropertiesForKeys:nil
                                                                           options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                             error:nil];
  NSSet<NSString *> *exts = [NSSet setWithArray:@[@"ttf", @"otf", @"ttc"]];
  for (NSURL *url in items) {
    if ([exts containsObject:url.pathExtension.lowercaseString]) {
      CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, NULL);
    }
  }
}

static inline NSString *OrvexSubtitleFontDisplayName(NSString * _Nullable fontName)
{
  if (fontName.length == 0) return @"默认";
  NSDictionary<NSString *, NSString *> *names = @{
    @"Noto Sans CJK SC": @"思源黑体",
    @"PingFang SC": @"苹方",
    @"Songti SC": @"宋体",
    @"Kaiti SC": @"楷体",
    @"Heiti SC": @"黑体",
    @"Yuanti SC": @"圆体",
    @"Hiragino Sans": @"冬青黑体",
  };
  return names[fontName] ?: fontName;
}

static inline NSArray<NSDictionary *> *OrvexAvailableSubtitleFontOptions(void)
{
  OrvexRegisterAllCustomSubtitleFonts();
  NSMutableArray<NSDictionary *> *items = [NSMutableArray new];
  [items addObject:@{@"title":@"默认", @"fontName":@"", @"fontPath":@"", @"custom":@NO, @"fileName":@""}];
  NSString *notoPath = [NSBundle.mainBundle pathForResource:@"NotoSansCJKsc-Regular" ofType:@"otf" inDirectory:@"Fonts"];
  if (notoPath.length > 0 && [NSFileManager.defaultManager isReadableFileAtPath:notoPath]) {
    [items addObject:@{@"title":@"思源黑体 (Noto Sans CJK)", @"fontName":@"Noto Sans CJK SC", @"fontPath":notoPath, @"custom":@NO, @"fileName":@""}];
  }
  for (NSString *family in @[@"PingFang SC", @"Songti SC", @"Kaiti SC", @"Heiti SC", @"Yuanti SC", @"Hiragino Sans"]) {
    if ([UIFont fontNamesForFamilyName:family].count > 0) {
      [items addObject:@{@"title":OrvexSubtitleFontDisplayName(family), @"fontName":family, @"fontPath":@"", @"custom":@NO, @"fileName":@""}];
    }
  }
  NSURL *dir = OrvexSubtitleCustomFontsDirectory();
  if (dir) {
    NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:dir
                                                          includingPropertiesForKeys:nil
                                                                             options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                               error:nil];
    files = [files sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
      return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
    }];
    NSSet<NSString *> *exts = [NSSet setWithArray:@[@"ttf", @"otf", @"ttc"]];
    for (NSURL *url in files) {
      if (![exts containsObject:url.pathExtension.lowercaseString]) continue;
      NSString *family = OrvexSubtitleFontFamilyForFileURL(url);
      [items addObject:@{
        @"title":family,
        @"fontName":family,
        @"fontPath":url.path ?: @"",
        @"custom":@YES,
        @"fileName":url.lastPathComponent ?: @"",
      }];
    }
  }
  return items;
}

static inline UIColor *OrvexUIColorFromRGBHex(uint32_t hex)
{
  CGFloat r = ((hex >> 16) & 0xFF) / 255.0;
  CGFloat g = ((hex >> 8) & 0xFF) / 255.0;
  CGFloat b = (hex & 0xFF) / 255.0;
  return [UIColor colorWithRed:r green:g blue:b alpha:1.0];
}

static inline uint32_t OrvexRGBHexFromUIColor(UIColor *color)
{
  if (!color) return 0xFFFFFF;
  CGFloat r = 1.0, g = 1.0, b = 1.0, a = 1.0;
  if (![color getRed:&r green:&g blue:&b alpha:&a]) {
    CGFloat w = 1.0;
    if ([color getWhite:&w alpha:&a]) {
      r = w; g = w; b = w;
    }
  }
  uint32_t ri = (uint32_t)llround(MAX(0.0, MIN(1.0, r)) * 255.0);
  uint32_t gi = (uint32_t)llround(MAX(0.0, MIN(1.0, g)) * 255.0);
  uint32_t bi = (uint32_t)llround(MAX(0.0, MIN(1.0, b)) * 255.0);
  return ((ri & 0xFF) << 16) | ((gi & 0xFF) << 8) | (bi & 0xFF);
}

static inline NSArray<NSString *> *OrvexSubtitleStyleOptionsWithPrefix(OrvexSubtitleStyle style, NSString *prefix)
{
  OrvexRegisterAllCustomSubtitleFonts();
  int scalePct = (int)llroundf(MAX(0.5f, MIN(2.0f, style.fontScale)) * 100.0f);
  int opacityByte = (int)llroundf(MAX(0.3f, MIN(1.0f, style.opacity)) * 255.0f);
  NSInteger marginPx = OrvexSubtitleMarginPixelsForPercent(style.marginBottom);
  BOOL overrideColors = (style.textColorHex != 0xFFFFFF ||
                         style.outlineColorHex != 0x000000 ||
                         style.backgroundEnabled ||
                         style.shadowEnabled);
  BOOL overrideBorder = (!style.outlineEnabled ||
                         style.shadowEnabled ||
                         style.backgroundEnabled);
  int ssaBackOpacity = style.backgroundEnabled ? 160 : (style.shadowEnabled ? 180 : 0);
  NSMutableArray<NSString *> *opts = [@[
    [prefix stringByAppendingFormat:@"sub-margin=%ld", (long)marginPx],
    [prefix stringByAppendingFormat:@"secondary-sub-margin=%ld", (long)marginPx],
    [prefix stringByAppendingFormat:@"sub-text-scale=%d", scalePct],
    [prefix stringByAppendingString:(style.bold ? @"freetype-bold" : @"no-freetype-bold")],
    [prefix stringByAppendingFormat:@"freetype-color=%u", (unsigned)style.textColorHex],
    [prefix stringByAppendingFormat:@"freetype-outline-color=%u", (unsigned)style.outlineColorHex],
    [prefix stringByAppendingFormat:@"freetype-outline-thickness=%d", style.outlineEnabled ? 4 : 0],
    [prefix stringByAppendingFormat:@"freetype-outline-opacity=%d", style.outlineEnabled ? 255 : 0],
    [prefix stringByAppendingFormat:@"freetype-opacity=%d", opacityByte],
    [prefix stringByAppendingFormat:@"freetype-background-opacity=%d", style.backgroundEnabled ? 160 : 0],
    [prefix stringByAppendingString:@"freetype-background-color=0"],
    [prefix stringByAppendingFormat:@"freetype-shadow-opacity=%d", style.shadowEnabled ? 180 : 0],
    [prefix stringByAppendingFormat:@"freetype-shadow-distance=%d", style.shadowEnabled ? 3 : 0],
    [prefix stringByAppendingFormat:@"ssa-opacity=%d", opacityByte],
    [prefix stringByAppendingFormat:@"ssa-bold=%d", style.bold ? 1 : -1],
    [prefix stringByAppendingString:(overrideColors ? @"ssa-override-colors" : @"no-ssa-override-colors")],
    [prefix stringByAppendingFormat:@"ssa-primary-color=%u", (unsigned)(style.textColorHex & 0xFFFFFF)],
    [prefix stringByAppendingFormat:@"ssa-outline-color=%u", (unsigned)(style.outlineColorHex & 0xFFFFFF)],
    [prefix stringByAppendingString:@"ssa-back-color=0"],
    [prefix stringByAppendingFormat:@"ssa-back-opacity=%d", ssaBackOpacity],
    [prefix stringByAppendingString:(overrideBorder ? @"ssa-override-border" : @"no-ssa-override-border")],
    [prefix stringByAppendingFormat:@"ssa-border-style=%d", style.backgroundEnabled ? 4 : 1],
    [prefix stringByAppendingString:(style.outlineEnabled ? @"ssa-outline=1.8" : @"ssa-outline=0.0")],
    [prefix stringByAppendingString:(style.backgroundEnabled ? @"ssa-shadow=4.0" : (style.shadowEnabled ? @"ssa-shadow=2.0" : @"ssa-shadow=0.0"))],
  ] mutableCopy];
  NSString *fontName = OrvexSubtitleStyleLoadFontName();
  NSString *fontPath = OrvexSubtitleStyleLoadFontPath();
  if (fontName.length > 0) {
    [opts addObject:[prefix stringByAppendingFormat:@"freetype-font=%@", fontName]];
    [opts addObject:[prefix stringByAppendingFormat:@"ssa-font-name=%@", fontName]];
    if (fontPath.length > 0 && [NSFileManager.defaultManager isReadableFileAtPath:fontPath]) {
      [opts addObject:[prefix stringByAppendingFormat:@"ssa-font-file=%@", fontPath]];
    }
  }
  return opts;
}

#ifdef __cplusplus
extern "C" {
#endif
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
#ifdef __cplusplus
}
#endif

static inline void OrvexPushLiveSubtitleStyle(OrvexSubtitleStyle style)
{
  orvex_live_subtitle_style_t live;
  memset(&live, 0, sizeof(live));
  live.active = 1;
  live.margin_px = (int)OrvexSubtitleMarginPixelsForPercent(style.marginBottom);
  live.font_scale_pct = (int)llroundf(MAX(0.5f, MIN(2.0f, style.fontScale)) * 100.0f);
  live.opacity = (int)llroundf(MAX(0.3f, MIN(1.0f, style.opacity)) * 255.0f);
  live.bold = style.bold ? 1 : -1;
  live.override_colors = (style.textColorHex != 0xFFFFFF ||
                          style.outlineColorHex != 0x000000 ||
                          style.backgroundEnabled ||
                          style.shadowEnabled) ? 1 : 0;
  live.primary_color = (uint32_t)(style.textColorHex & 0xFFFFFF);
  live.outline_color = (uint32_t)(style.outlineColorHex & 0xFFFFFF);
  live.back_color = 0;
  live.back_opacity = style.backgroundEnabled ? 160 : (style.shadowEnabled ? 180 : 0);
  live.override_border = (!style.outlineEnabled ||
                          style.shadowEnabled ||
                          style.backgroundEnabled) ? 1 : 0;
  live.border_style = style.backgroundEnabled ? 4 : 1;
  live.outline_width = style.outlineEnabled ? 1.8f : 0.0f;
  live.shadow_depth = style.backgroundEnabled ? 4.0f : (style.shadowEnabled ? 2.0f : 0.0f);
  live.ft_outline_thickness = style.outlineEnabled ? 4 : 0;
  live.ft_outline_opacity = style.outlineEnabled ? 255 : 0;
  live.ft_bg_opacity = style.backgroundEnabled ? 160 : 0;
  live.ft_shadow_opacity = style.shadowEnabled ? 180 : 0;
  live.ft_shadow_distance = style.shadowEnabled ? 0.06f : 0.0f;
  NSString *fontName = OrvexSubtitleStyleLoadFontName();
  NSString *fontPath = OrvexSubtitleStyleLoadFontPath();
  if (fontName.length > 0 && fontName.UTF8String != NULL) {
    strlcpy(live.font_name, fontName.UTF8String, sizeof(live.font_name));
  }
  if (fontPath.length > 0 && fontPath.UTF8String != NULL &&
      [NSFileManager.defaultManager isReadableFileAtPath:fontPath]) {
    strlcpy(live.font_file, fontPath.UTF8String, sizeof(live.font_file));
  }
  orvex_vlc_set_live_subtitle_style(&live);
}

static inline NSArray<NSString *> *OrvexSubtitleStylePlayerOptions(void)
{
  NSMutableArray<NSString *> *opts = [@[
    @"--no-snapshot-preview",
    @"--http-reconnect",
    @"--text-renderer=freetype",
    @"--avi-index=3",
    @"--audio-resampler=soxr",
  ] mutableCopy];
  [opts addObjectsFromArray:OrvexSubtitleStyleOptionsWithPrefix(OrvexSubtitleStyleLoad(), @"--")];
  return opts;
}

static inline void OrvexApplySubtitleStyleOptions(id _Nullable media)
{
  OrvexPushLiveSubtitleStyle(OrvexSubtitleStyleLoad());
  if (!media) return;
  NSArray<NSString *> *options = OrvexSubtitleStyleOptionsWithPrefix(OrvexSubtitleStyleLoad(), @":");
  SEL trustedSel = @selector(addOption:withFlags:);
  if ([media respondsToSelector:trustedSel]) {
    NSMethodSignature *sig = [media methodSignatureForSelector:trustedSel];
    if (sig) {
      for (NSString *opt in options) {
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        inv.target = media;
        inv.selector = trustedSel;
        NSString *arg0 = opt;
        unsigned arg1 = 0x2; // VLCMediaOptionTrusted
        [inv setArgument:&arg0 atIndex:2];
        [inv setArgument:&arg1 atIndex:3];
        [inv invoke];
      }
      return;
    }
  }
  if (![media respondsToSelector:@selector(addOption:)]) return;
  for (NSString *opt in options) {
    [media performSelector:@selector(addOption:) withObject:opt];
  }
}

@interface OrvexSubtitleColorSwatchView : UIView
@property (nonatomic, strong) UIColor *swatchColor;
@end

@implementation OrvexSubtitleColorSwatchView {
  CAGradientLayer *_ringLayer;
  CAShapeLayer *_ringMask;
  UIView *_innerDot;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    self.userInteractionEnabled = NO;
    _ringLayer = [CAGradientLayer layer];
    _ringLayer.type = kCAGradientLayerConic;
    _ringLayer.startPoint = CGPointMake(0.5, 0.5);
    _ringLayer.endPoint = CGPointMake(0.5, 0.0);
    _ringLayer.colors = @[
      (id)UIColor.systemRedColor.CGColor,
      (id)UIColor.systemYellowColor.CGColor,
      (id)UIColor.systemGreenColor.CGColor,
      (id)UIColor.systemCyanColor.CGColor,
      (id)UIColor.systemBlueColor.CGColor,
      (id)UIColor.systemPurpleColor.CGColor,
      (id)UIColor.systemRedColor.CGColor,
    ];
    _ringMask = [CAShapeLayer layer];
    _ringMask.fillColor = UIColor.clearColor.CGColor;
    _ringMask.strokeColor = UIColor.whiteColor.CGColor;
    _ringMask.lineWidth = 2.0;
    _ringLayer.mask = _ringMask;
    [self.layer addSublayer:_ringLayer];

    _innerDot = [UIView new];
    _innerDot.userInteractionEnabled = NO;
    _innerDot.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    _innerDot.layer.borderWidth = 0.5;
    [self addSubview:_innerDot];
  }
  return self;
}

- (void)setSwatchColor:(UIColor *)swatchColor
{
  _swatchColor = swatchColor;
  _innerDot.backgroundColor = swatchColor ?: UIColor.whiteColor;
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  CGRect b = self.bounds;
  _ringLayer.frame = b;
  _ringMask.frame = b;
  CGRect ringRect = CGRectInset(b, 1.5, 1.5);
  _ringMask.path = [UIBezierPath bezierPathWithOvalInRect:ringRect].CGPath;
  CGRect dotRect = CGRectInset(b, 4.0, 4.0);
  _innerDot.frame = dotRect;
  _innerDot.layer.cornerRadius = CGRectGetWidth(dotRect) * 0.5;
}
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

@implementation OrvexSubtitleBarSlider {
  UIView *_fillClipView;
  UILabel *_darkTitleLabel;
  UILabel *_darkValueLabel;
  UILabel *_lightTitleLabel;
  UILabel *_lightValueLabel;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    _minimumValue = 0.0f;
    _maximumValue = 1.0f;
    _stepValue = 0.05f;
    self.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.68];
    self.layer.cornerRadius = 12.0;
    self.layer.borderWidth = 0.5;
    self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    self.clipsToBounds = YES;

    _lightTitleLabel = [self makeLabelAligned:NSTextAlignmentLeft color:[UIColor colorWithWhite:0.96 alpha:0.95] weight:UIFontWeightMedium];
    _lightValueLabel = [self makeLabelAligned:NSTextAlignmentRight color:[UIColor colorWithWhite:0.92 alpha:0.92] weight:UIFontWeightMedium];
    [self addSubview:_lightTitleLabel];
    [self addSubview:_lightValueLabel];

    _fillClipView = [UIView new];
    _fillClipView.userInteractionEnabled = NO;
    _fillClipView.backgroundColor = [UIColor colorWithWhite:0.98 alpha:0.95];
    _fillClipView.clipsToBounds = YES;
    [self addSubview:_fillClipView];

    _darkTitleLabel = [self makeLabelAligned:NSTextAlignmentLeft color:[UIColor colorWithWhite:0.08 alpha:1.0] weight:UIFontWeightSemibold];
    _darkValueLabel = [self makeLabelAligned:NSTextAlignmentRight color:[UIColor colorWithWhite:0.08 alpha:1.0] weight:UIFontWeightSemibold];
    [_fillClipView addSubview:_darkTitleLabel];
    [_fillClipView addSubview:_darkValueLabel];
  }
  return self;
}

- (UILabel *)makeLabelAligned:(NSTextAlignment)alignment color:(UIColor *)color weight:(UIFontWeight)weight
{
  UILabel *label = [UILabel new];
  label.userInteractionEnabled = NO;
  label.textAlignment = alignment;
  label.textColor = color;
  label.font = [UIFont systemFontOfSize:13.5 weight:weight];
  label.layer.shadowOpacity = 0;
  return label;
}

- (void)setTitle:(NSString *)title
{
  _title = [title copy];
  _lightTitleLabel.text = title;
  _darkTitleLabel.text = title;
}

- (void)setValue:(float)value
{
  float clamped = MAX(_minimumValue, MIN(_maximumValue, value));
  _value = clamped;
  [self updateTextAndFill];
}

- (void)updateTextAndFill
{
  NSString *text = _valueFormatter ? _valueFormatter(_value) : [NSString stringWithFormat:@"%.1f", _value];
  _lightValueLabel.text = text;
  _darkValueLabel.text = text;
  CGRect b = self.bounds;
  CGFloat w = CGRectGetWidth(b), h = CGRectGetHeight(b);
  CGFloat span = MAX(0.0001f, _maximumValue - _minimumValue);
  CGFloat fraction = MAX(0.0, MIN(1.0, (_value - _minimumValue) / span));
  CGFloat fillW = w > 0 ? MAX(10.0, fraction * w) : 10.0;
  _fillClipView.frame = CGRectMake(0, 0, fillW, h);
  CGRect leftFrame = CGRectMake(14, 0, MAX(0, w - 108), h);
  CGRect rightFrame = CGRectMake(MAX(14, w - 102), 0, 88, h);
  _lightTitleLabel.frame = leftFrame;
  _lightValueLabel.frame = rightFrame;
  _darkTitleLabel.frame = leftFrame;
  _darkValueLabel.frame = rightFrame;
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  [self updateTextAndFill];
}

- (void)updateFromTouch:(UITouch *)touch ended:(BOOL)ended
{
  CGFloat w = MAX(1.0, CGRectGetWidth(self.bounds));
  CGFloat x = [touch locationInView:self].x;
  CGFloat fraction = MAX(0.0, MIN(1.0, x / w));
  float raw = _minimumValue + (float)fraction * (_maximumValue - _minimumValue);
  if (_stepValue > 0.0001f) {
    raw = roundf((raw - _minimumValue) / _stepValue) * _stepValue + _minimumValue;
  }
  self.value = raw;
  [self sendActionsForControlEvents:UIControlEventValueChanged];
  if (_onValueChanged) _onValueChanged(_value, ended);
}

- (UIScrollView * _Nullable)enclosingScrollView
{
  UIView *view = self.superview;
  while (view) {
    if ([view isKindOfClass:UIScrollView.class]) return (UIScrollView *)view;
    view = view.superview;
  }
  return nil;
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(nullable UIEvent *)event
{
  [self enclosingScrollView].scrollEnabled = NO;
  [self updateFromTouch:touch ended:NO];
  return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(nullable UIEvent *)event
{
  [self updateFromTouch:touch ended:NO];
  return YES;
}

- (void)endTrackingWithTouch:(nullable UITouch *)touch withEvent:(nullable UIEvent *)event
{
  if (touch) [self updateFromTouch:touch ended:YES];
  else if (_onValueChanged) _onValueChanged(_value, YES);
  [self enclosingScrollView].scrollEnabled = YES;
}

- (void)cancelTrackingWithEvent:(nullable UIEvent *)event
{
  if (_onValueChanged) _onValueChanged(_value, YES);
  [self enclosingScrollView].scrollEnabled = YES;
}
@end

NS_ASSUME_NONNULL_END
