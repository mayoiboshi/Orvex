#import "OrvexNativeCommon.h"
#import "../OrvexMountedGlassView.h"
#import "../OrvexSubtitleStyle.h"
#import <AVKit/AVKit.h>
#import <React/UIView+React.h>
#include <algorithm>
#include <cmath>
#include <cstring>
#include <numeric>

NSDictionary<NSString *, id> *OrvexSystemPiPCapabilities(void)
{
#if ORVEX_NATIVE_PIP_DRAWABLE
  BOOL supported = [AVPictureInPictureController isPictureInPictureSupported];
  return @{@"schemaVersion": @1, @"available": @(supported),
           @"backend": @"vlckit-4-pip",
           @"reason": supported ? @"ready" : @"unsupported"};
#else
  return @{@"schemaVersion": @1, @"available": @NO,
           @"backend": @"mobilevlckit-3.7.5",
           @"reason": @"renderer-not-integrated"};
#endif
}

// Renderer defaults only: libass still chooses available ASS/inline fonts first.
// Apply before assigning media; never rewrite subtitle text or select a track.
void OrvexConfigureASSFallback(VLCMedia *media)
{
  NSString *fontPath = [NSBundle.mainBundle pathForResource:@"NotoSansCJKsc-Regular"
                                                   ofType:@"otf" inDirectory:@"Fonts"];
  if (fontPath.length == 0 || ![NSFileManager.defaultManager isReadableFileAtPath:fontPath]) return;
  [media addOption:[@":ssa-fontsdir=" stringByAppendingString:fontPath.stringByDeletingLastPathComponent]];
  [media addOption:@":ssa-fallback-family=Noto Sans CJK SC"];
  [media addOption:[@":ssa-fallback-file=" stringByAppendingString:fontPath]];
}

// A full-width iPhone drag spans one fifth of the video in either orientation.
// Keep the existing fixed seek sensitivity on other devices.
int OrvexGestureSeekTargetMs(int startMs, int durationMs, double dx, double width, bool isPhone)
{
  if (durationMs <= 0) return 0;
  const double fraction = dx / std::max(1.0, width);
  const double delta = isPhone
      ? std::clamp(fraction, -1.0, 1.0) * durationMs * 0.20
      : fraction * 90000.0;
  return (int)std::llround(std::clamp(startMs + delta, 0.0, (double)durationMs));
}

// A sub-second bookmark still displays 00:00. Opening it from the beginning
// avoids retrying a tiny initial seek after VLC has already advanced past it.
// This only normalizes startup intent; stored history and manual seeks stay exact.
int OrvexStartupResumePositionMs(int requestedPositionMs)
{
  return requestedPositionMs >= OrvexMinimumStartupResumeMs ? requestedPositionMs : 0;
}
OrvexResumeObservation OrvexResumeObservationDecision(
    int target, int tolerance, int attempts, double observedAt,
    double lastAttemptAt, int observedPosition, int currentPosition)
{
  if (target <= 0) return OrvexResumeObservation::Pending;
  const int lowerBound = attempts > 0 ? std::max(1, target - tolerance) : target;
  const bool fresh = observedAt > 0 && (attempts == 0 || observedAt >= lastAttemptAt);
  if (fresh && observedPosition > 0 && observedPosition >= lowerBound)
    return OrvexResumeObservation::Confirmed;
  if (currentPosition > 0 && currentPosition >= lowerBound)
    return OrvexResumeObservation::AwaitTime;
  return OrvexResumeObservation::Pending;
}
// Keep in sync with folderLibrary.ts VIDEO_EXTENSIONS. Movie/video conformance
// remains accepted so the single-file picker does not narrow existing formats.
NSSet<NSString *> *OrvexVideoFilenameExtensions(void)
{
  static NSSet<NSString *> *extensions;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    extensions = [NSSet setWithArray:@[@"mp4", @"mkv", @"mov", @"m4v", @"webm", @"avi", @"ts"]];
  });
  return extensions;
}

NSArray<UTType *> *OrvexVideoPickerTypes(void)
{
  NSMutableArray<UTType *> *types = [NSMutableArray arrayWithArray:@[UTTypeMovie, UTTypeVideo]];
  for (NSString *extension in OrvexVideoFilenameExtensions()) {
    UTType *type = [UTType typeWithFilenameExtension:extension];
    if (type != nil && ![types containsObject:type]) [types addObject:type];
  }
  return types;
}

BOOL OrvexIsVideoImportCandidate(NSURL *url)
{
  if (!url.isFileURL) return NO;
  NSNumber *regularFile = nil;
  NSError *error = nil;
  if (![url getResourceValue:&regularFile forKey:NSURLIsRegularFileKey error:&error] || !regularFile.boolValue) return NO;
  if ([OrvexVideoFilenameExtensions() containsObject:url.pathExtension.lowercaseString]) return YES;
  UTType *type = nil;
  if (![url getResourceValue:&type forKey:NSURLContentTypeKey error:&error]) return NO;
  return [type conformsToType:UTTypeMovie] || [type conformsToType:UTTypeVideo];
}

void *OrvexOutputVolumeObservationContext = &OrvexOutputVolumeObservationContext;

void OrvexTestDiagnostic(NSString *event)
{
#if ORVEX_TEST_DIAGNOSTICS
  static NSSet<NSString *> *allowedEvents;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    allowedEvents = [NSSet setWithArray:@[
      @"home_import_entry", @"player_host_created", @"video_picker_request",
      @"video_picker_already_importing", @"video_picker_presenter_missing", @"video_picker_presenter_busy", @"video_picker_presented",
      @"video_picker_cancelled", @"video_picker_selected", @"security_scope_started",
      @"security_scope_denied", @"copy_started", @"copy_completed", @"copy_failed",
      @"media_open_requested", @"media_open_unavailable", @"player_state_error",
      @"resume_restore_readback_confirmed", @"resume_restore_unconfirmed_checkpoint_preserved", @"resume_restore_seek_requested",
    ]];
  });
  if ([allowedEvents containsObject:event]) NSLog(@"[OrvexTestDiagnostic] %@", event);
#else
  (void)event;
#endif
}

@implementation OrvexTestDiagnosticsModule
RCT_EXPORT_MODULE(OrvexTestDiagnostics)
RCT_EXPORT_METHOD(logEvent:(NSString *)event)
{
  OrvexTestDiagnostic(event);
}
@end

UIImage *OrvexClearVolumeImage(void)
{
  static UIImage *image;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(2, 2)];
    image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {}];
  });
  return image;
}

UIColor *OrvexParseColor(NSString *raw, UIColor *fallback)
{
  if (raw == nil) return fallback;
  NSString *trimmed = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (trimmed.length == 0) return fallback;

  if ([trimmed hasPrefix:@"#"]) {
    NSString *hex = [trimmed substringFromIndex:1];
    NSCharacterSet *nonHex = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    if ([hex rangeOfCharacterFromSet:nonHex].location == NSNotFound && (hex.length == 6 || hex.length == 8)) {
      unsigned int value = 0;
      NSScanner *scanner = [NSScanner scannerWithString:hex];
      if ([scanner scanHexInt:&value] && scanner.isAtEnd) {
        if (hex.length == 6) {
          return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                                 green:((value >> 8) & 0xFF) / 255.0
                                  blue:(value & 0xFF) / 255.0
                                 alpha:1.0];
        }
        return [UIColor colorWithRed:((value >> 24) & 0xFF) / 255.0
                               green:((value >> 16) & 0xFF) / 255.0
                                blue:((value >> 8) & 0xFF) / 255.0
                               alpha:(value & 0xFF) / 255.0];
      }
    }
    return fallback;
  }

  NSString *lower = trimmed.lowercaseString;
  BOOL isRgba = [lower hasPrefix:@"rgba("];
  BOOL isRgb = !isRgba && [lower hasPrefix:@"rgb("];
  if ((isRgba || isRgb) && [lower hasSuffix:@")"]) {
    NSUInteger prefixLen = isRgba ? 5 : 4;
    NSString *inner = [lower substringWithRange:NSMakeRange(prefixLen, lower.length - prefixLen - 1)];
    NSScanner *scanner = [NSScanner scannerWithString:inner];
    double r = 0, g = 0, b = 0, a = 1.0;
    BOOL parsed = [scanner scanDouble:&r] &&
        [scanner scanString:@"," intoString:nil] &&
        [scanner scanDouble:&g] &&
        [scanner scanString:@"," intoString:nil] &&
        [scanner scanDouble:&b];
    if (parsed && isRgba) {
      parsed = [scanner scanString:@"," intoString:nil] && [scanner scanDouble:&a];
    }
    if (parsed && scanner.isAtEnd) {
      auto clampUnit = [](double v) { return fmin(1.0, fmax(0.0, v)); };
      return [UIColor colorWithRed:clampUnit(r / 255.0)
                             green:clampUnit(g / 255.0)
                              blue:clampUnit(b / 255.0)
                             alpha:clampUnit(a)];
    }
  }

  return fallback;
}

UIColor *OrvexColorFromHex(NSString *hex)
{
  return OrvexParseColor(hex, UIColor.whiteColor);
}

UIInterfaceOrientationMask OrvexMaskForOrientation(UIInterfaceOrientation orientation)
{
  switch (orientation) {
    case UIInterfaceOrientationPortrait: return UIInterfaceOrientationMaskPortrait;
    case UIInterfaceOrientationPortraitUpsideDown: return UIInterfaceOrientationMaskPortraitUpsideDown;
    case UIInterfaceOrientationLandscapeLeft: return UIInterfaceOrientationMaskLandscapeLeft;
    case UIInterfaceOrientationLandscapeRight: return UIInterfaceOrientationMaskLandscapeRight;
    default: return UIInterfaceOrientationMaskAllButUpsideDown;
  }
}

void OrvexRequestSceneOrientation(UIWindowScene *scene, UIInterfaceOrientation orientation)
{
  if (scene == nil || orientation == UIInterfaceOrientationUnknown ||
      ![scene respondsToSelector:@selector(requestGeometryUpdateWithPreferences:errorHandler:)]) return;
  UIWindowSceneGeometryPreferencesIOS *preferences =
      [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:OrvexMaskForOrientation(orientation)];
  [scene requestGeometryUpdateWithPreferences:preferences errorHandler:^(NSError *error) {
    // Rejected rotation intentionally leaves the current interface orientation in place.
  }];
}

void OrvexRequestSceneOrientation(UIWindowScene *scene, UIInterfaceOrientationMask mask)
{
  if (scene == nil || ![scene respondsToSelector:@selector(requestGeometryUpdateWithPreferences:errorHandler:)]) return;
  UIWindowSceneGeometryPreferencesIOS *preferences =
      [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:mask];
  [scene requestGeometryUpdateWithPreferences:preferences errorHandler:^(NSError *error) {
    // A rejected request leaves the current scene orientation unchanged.
  }];
}

void OrvexRemoveDirectoryIfEmpty(NSURL *directory)
{
  if (directory == nil) return;
  NSError *error = nil;
  NSArray<NSURL *> *contents = [[NSFileManager defaultManager]
      contentsOfDirectoryAtURL:directory includingPropertiesForKeys:nil options:0 error:&error];
  if (error == nil && contents.count == 0) {
    [[NSFileManager defaultManager] removeItemAtURL:directory error:nil];
  }
}

#import "OrvexMountedGlassView.h"

// Subtitle parent and child popovers use dark-tinted native regular glass for readability over bright video.
UIVisualEffect *OrvexSubtitleGlassEffect(void)
{
  if (@available(iOS 26.0, *)) {
    UIGlassEffect *effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
    effect.interactive = NO;
    effect.tintColor = [UIColor colorWithWhite:0.08 alpha:0.68];
    return effect;
  }
  return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
}

UIVisualEffect *OrvexSubtitleChildGlassEffect(void)
{
  if (@available(iOS 26.0, *)) {
    UIGlassEffect *effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
    effect.interactive = NO;
    effect.tintColor = [UIColor colorWithWhite:0.06 alpha:0.78];
    return effect;
  }
  return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
}

// Local glyph shadows keep light foregrounds distinguishable over bright video.
// No panel-wide tint/black wash and no reduction of the effect view's alpha.
void OrvexSubtitleGlyphContrast(UIView *view, BOOL clearMaterial)
{
  if ([view isKindOfClass:OrvexSubtitleBarSlider.class]) return;
  if ([view isKindOfClass:UILabel.class] || [view isKindOfClass:UIImageView.class]) {
    view.layer.shadowColor = UIColor.blackColor.CGColor;
    view.layer.shadowOpacity = clearMaterial ? 0.85f : 0;
    view.layer.shadowRadius = clearMaterial ? 1.5 : 0;
    view.layer.shadowOffset = CGSizeMake(0, 1);
  }
  for (UIView *child in view.subviews) OrvexSubtitleGlyphContrast(child, clearMaterial);
}

// Clear-only foreground adaptation. Opaque/pre-26 stay semantic; increased
// contrast retains the system label colors. No effect/container alpha change.
UIColor *OrvexSubtitleForeground(BOOL secondary)
{
  return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
    if (traits.userInterfaceStyle == UIUserInterfaceStyleDark && traits.accessibilityContrast != UIAccessibilityContrastHigh)
      return [UIColor colorWithWhite:(secondary ? 191.0 : 230.0)/255.0 alpha:1];
    return [(secondary ? UIColor.secondaryLabelColor : UIColor.labelColor) resolvedColorWithTraitCollection:traits];
  }];
}

NSURL *OrvexURLForRelativePath(NSString *relativePath)
{
  NSArray<NSString *> *parts = [relativePath componentsSeparatedByString:@"/"];
  NSCharacterSet *controls = NSCharacterSet.controlCharacterSet;
  NSString *fileName = parts.count == 3 ? parts[2] : @"";
  BOOL hasControlCharacter = [fileName rangeOfCharacterFromSet:controls].location != NSNotFound;
  if (parts.count != 3 || ![parts[0] isEqualToString:@"Imports"] ||
      parts[1].length != 36 || parts[2].length == 0 ||
      [parts[2] isEqualToString:@"."] || [parts[2] isEqualToString:@".."] ||
      [parts[2] containsString:@"\\"] || hasControlCharacter) {
    return nil;
  }
  NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:parts[1]];
  if (uuid == nil) return nil;

  NSURL *documents = [[NSFileManager defaultManager]
      URLForDirectory:NSDocumentDirectory
             inDomain:NSUserDomainMask
    appropriateForURL:nil
               create:NO
                error:nil];
  NSURL *imports = [documents URLByAppendingPathComponent:@"Imports" isDirectory:YES];
  NSURL *file = [[imports URLByAppendingPathComponent:parts[1] isDirectory:YES]
      URLByAppendingPathComponent:parts[2] isDirectory:NO];
  NSString *rootPath = imports.URLByStandardizingPath.path;
  NSString *filePath = file.URLByStandardizingPath.path;
  if (![filePath hasPrefix:[rootPath stringByAppendingString:@"/"]]) return nil;
  return [[NSFileManager defaultManager] fileExistsAtPath:filePath] ? file : nil;
}

@class OrvexFolderScope;

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
int64_t OrvexModernThumbnailTimeMs(int64_t durationMs)
{
  return durationMs > 0 ? (int64_t)MAX(1.0, MIN(durationMs * 0.15, 90000.0)) : 0;
}
BOOL OrvexModernFillRatio(double width, double height, unsigned &numerator, unsigned &denominator)
{
  if (!isfinite(width) || !isfinite(height) || width <= 0 || height <= 0 ||
      width > UINT_MAX / 100.0 || height > UINT_MAX / 100.0) return NO;
  unsigned widthUnits = MAX(1L, lround(width * 100));
  unsigned heightUnits = MAX(1L, lround(height * 100));
  unsigned divisor = std::gcd(widthUnits, heightUnits);
  numerator = widthUnits / divisor;
  denominator = heightUnits / divisor;
  return YES;
}
#endif

