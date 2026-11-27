#import <React/UIView+React.h>
#import <React/RCTViewComponentView.h>
#import <React/RCTScrollViewComponentView.h>
#import "OrvexRNDependencyProvider.h"
#import <react/renderer/components/OrvexNativeSpec/ComponentDescriptors.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#import <react/renderer/components/OrvexNativeSpec/RCTComponentViewHelpers.h>
#ifndef ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#define ORVEX_MODERN_PRODUCTION_MEDIA_PARSE 0
#endif
#ifndef ORVEX_NATIVE_PIP_DRAWABLE
#define ORVEX_NATIVE_PIP_DRAWABLE 0
#endif
#ifndef ORVEX_CANONICAL_ASS_SEEK
#define ORVEX_CANONICAL_ASS_SEEK 0
#endif
#ifndef ORVEX_CANONICAL_ASS_DRAWABLE
#define ORVEX_CANONICAL_ASS_DRAWABLE 0
#endif
#ifndef ORVEX_CANONICAL_ASS_BINDER
#define ORVEX_CANONICAL_ASS_BINDER 0
#endif
#ifndef ORVEX_CANONICAL_ASS_MANUAL
#define ORVEX_CANONICAL_ASS_MANUAL 0
#endif
#ifndef ORVEX_CANONICAL_ASS_COLD_STAGING
#define ORVEX_CANONICAL_ASS_COLD_STAGING 0
#endif
#ifndef ORVEX_CANONICAL_ASS_COLD_CONTINUOUS
#define ORVEX_CANONICAL_ASS_COLD_CONTINUOUS 0
#endif
#if ORVEX_CANONICAL_ASS_COLD_CONTINUOUS && !ORVEX_CANONICAL_ASS_COLD_STAGING
#error Canonical cold continuity requires the exact candidate cold staging lane
#endif
#if ORVEX_CANONICAL_ASS_COLD_STAGING && !ORVEX_CANONICAL_ASS_BINDER
#error Canonical cold scratch requires exact candidate drawable/audio ownership
#endif
#ifndef ORVEX_CANONICAL_ASS_DIAGNOSTICS
#define ORVEX_CANONICAL_ASS_DIAGNOSTICS 0
#endif
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS && !ORVEX_CANONICAL_ASS_MANUAL
#error Canonical PiP diagnostic icon requires candidate manual controls
#endif
#if ORVEX_CANONICAL_ASS_MANUAL && (!ORVEX_CANONICAL_ASS_BINDER || !ORVEX_FORMAL_PIP_SCENE_RESTORE)
#error Canonical manual PiP requires typed binding and passive scene restore
#endif
#if ORVEX_CANONICAL_ASS_BINDER && !ORVEX_CANONICAL_ASS_DRAWABLE
#error Canonical PiP binder requires the exact prepared drawable
#endif
#if ORVEX_CANONICAL_ASS_DRAWABLE && (!ORVEX_CANONICAL_ASS_SEEK || !ORVEX_PREPARED_ASS_OWNER_INTENT || !ORVEX_ASS_WARM_ACTIVE_SEEK)
#error Canonical ASS drawable requires the retained seek and exact prepared renderer lanes
#endif
#if ORVEX_CANONICAL_ASS_SEEK && (!ORVEX_MODERN_PRODUCTION_MEDIA_PARSE || !ORVEX_ASS_RENDERER_SEEK_MATCH || !ORVEX_ASS_SEEK_RESERVATION || !ORVEX_ASS_SEEK_RECOVERY)
#error Canonical seek bridge requires the modern production and retained seek recovery lanes
#endif
#if ORVEX_CANONICAL_ASS_SEEK
#import "OrvexCanonicalASSSeek.h"
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#import "OrvexModernProductionMediaParse.h"
#import "OrvexModernProductionTracks.h"
#import "OrvexModernProductionTrackCommands.h"
#else
#import <MobileVLCKit/MobileVLCKit.h>
#endif
#import <AVFoundation/AVFoundation.h>
#if ORVEX_CANONICAL_ASS_DRAWABLE
#import "OrvexCanonicalASSDrawable.h"
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
#import "OrvexNativePiPDrawable.h"
#endif
#import <MediaPlayer/MediaPlayer.h>
#import <React/RCTBridgeModule.h>
#import <CommonCrypto/CommonDigest.h>
#import "OrvexSubtitleMemory.h"
#import "OrvexOnlineSubtitleService.h"
#import "OrvexSubtitleStyle.h"
#import "OrvexPlaybackEnhancements.h"
#import "OrvexGesturePolicy.h"
#import "OrvexLandscapeStatus.h"
#import "OrvexSubtitleSelectionPolicy.h"
#import "OrvexSubtitleMediaIdentity.h"
#import "AISubtitles/OrvexAISubtitleTypes.h"
#import "AISubtitles/OrvexAISubtitleBridge.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <AsyncStorage/AsyncStorage.h>
#import <ReactCommon/RCTTurboModule.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#include <climits>
#endif
#include <cstdlib>
#include <numeric>
#include <cstring>
#import <TargetConditionals.h>

using namespace facebook::react;

// The stable adapter still owns a MobileVLCKit 3.7.5 UIView drawable. System
// support alone must never expose a PiP control: no compatible same-player
// sample-buffer/controller owner is integrated in this target yet.
static NSDictionary<NSString *, id> *OrvexSystemPiPCapabilities(void)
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
static void OrvexConfigureASSFallback(VLCMedia *media)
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
static int OrvexGestureSeekTargetMs(int startMs, int durationMs, double dx, double width, bool isPhone)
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
static constexpr int OrvexMinimumStartupResumeMs = 1000;
static int OrvexStartupResumePositionMs(int requestedPositionMs)
{
  return requestedPositionMs >= OrvexMinimumStartupResumeMs ? requestedPositionMs : 0;
}

// Pure startup policy: a real time observation confirms arrival, while cached
// setter/timer readback can only suppress a backward seek, never checkpoint it.
enum class OrvexResumeObservation { Pending, AwaitTime, Confirmed };
static OrvexResumeObservation OrvexResumeObservationDecision(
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

typedef NS_ENUM(NSInteger, OrvexDocumentPickerPurpose) {
  OrvexDocumentPickerPurposeNone = 0,
  OrvexDocumentPickerPurposeVideo,
  OrvexDocumentPickerPurposeExternalSubtitle,
  OrvexDocumentPickerPurposeSubtitleFont,
};

typedef NS_ENUM(NSInteger, OrvexGestureAxis) {
  OrvexGestureAxisUndecided = 0,
  OrvexGestureAxisUnsupported,
  OrvexGestureAxisSeek,
  OrvexGestureAxisBrightness,
  OrvexGestureAxisVolume,
};

// Keep in sync with folderLibrary.ts VIDEO_EXTENSIONS. Movie/video conformance
// remains accepted so the single-file picker does not narrow existing formats.
static NSSet<NSString *> *OrvexVideoFilenameExtensions(void)
{
  static NSSet<NSString *> *extensions;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    extensions = [NSSet setWithArray:@[@"mp4", @"mkv", @"mov", @"m4v", @"webm", @"avi", @"ts"]];
  });
  return extensions;
}

static NSArray<UTType *> *OrvexVideoPickerTypes(void)
{
  NSMutableArray<UTType *> *types = [NSMutableArray arrayWithArray:@[UTTypeMovie, UTTypeVideo]];
  for (NSString *extension in OrvexVideoFilenameExtensions()) {
    UTType *type = [UTType typeWithFilenameExtension:extension];
    if (type != nil && ![types containsObject:type]) [types addObject:type];
  }
  return types;
}

static BOOL OrvexIsVideoImportCandidate(NSURL *url)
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

static void *OrvexOutputVolumeObservationContext = &OrvexOutputVolumeObservationContext;

static void OrvexTestDiagnostic(NSString *event)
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

@interface OrvexTestDiagnosticsModule : NSObject <RCTBridgeModule>
@end

@implementation OrvexTestDiagnosticsModule
RCT_EXPORT_MODULE(OrvexTestDiagnostics)
RCT_EXPORT_METHOD(logEvent:(NSString *)event)
{
  OrvexTestDiagnostic(event);
}
@end

static UIImage *OrvexClearVolumeImage(void)
{
  static UIImage *image;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(2, 2)];
    image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {}];
  });
  return image;
}

static UIColor *OrvexParseColor(NSString *raw, UIColor *fallback)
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

static UIColor *OrvexColorFromHex(NSString *hex)
{
  return OrvexParseColor(hex, UIColor.whiteColor);
}

static UIInterfaceOrientationMask OrvexMaskForOrientation(UIInterfaceOrientation orientation)
{
  switch (orientation) {
    case UIInterfaceOrientationPortrait: return UIInterfaceOrientationMaskPortrait;
    case UIInterfaceOrientationPortraitUpsideDown: return UIInterfaceOrientationMaskPortraitUpsideDown;
    case UIInterfaceOrientationLandscapeLeft: return UIInterfaceOrientationMaskLandscapeLeft;
    case UIInterfaceOrientationLandscapeRight: return UIInterfaceOrientationMaskLandscapeRight;
    default: return UIInterfaceOrientationMaskAllButUpsideDown;
  }
}

static void OrvexRequestSceneOrientation(UIWindowScene *scene, UIInterfaceOrientation orientation)
{
  if (scene == nil || orientation == UIInterfaceOrientationUnknown ||
      ![scene respondsToSelector:@selector(requestGeometryUpdateWithPreferences:errorHandler:)]) return;
  UIWindowSceneGeometryPreferencesIOS *preferences =
      [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:OrvexMaskForOrientation(orientation)];
  [scene requestGeometryUpdateWithPreferences:preferences errorHandler:^(NSError *error) {
    // Rejected rotation intentionally leaves the current interface orientation in place.
  }];
}

static void OrvexRequestSceneOrientation(UIWindowScene *scene, UIInterfaceOrientationMask mask)
{
  if (scene == nil || ![scene respondsToSelector:@selector(requestGeometryUpdateWithPreferences:errorHandler:)]) return;
  UIWindowSceneGeometryPreferencesIOS *preferences =
      [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:mask];
  [scene requestGeometryUpdateWithPreferences:preferences errorHandler:^(NSError *error) {
    // A rejected request leaves the current scene orientation unchanged.
  }];
}

static void OrvexRemoveDirectoryIfEmpty(NSURL *directory)
{
  if (directory == nil) return;
  NSError *error = nil;
  NSArray<NSURL *> *contents = [[NSFileManager defaultManager]
      contentsOfDirectoryAtURL:directory includingPropertiesForKeys:nil options:0 error:&error];
  if (error == nil && contents.count == 0) {
    [[NSFileManager defaultManager] removeItemAtURL:directory error:nil];
  }
}

static UIGlassEffect *OrvexRegularGlassEffect(void)
{
  UIGlassEffect *effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
  effect.interactive = YES;
  return effect;
}

#import "OrvexMountedGlassView.h"

// Subtitle parent and child popovers use dark-tinted native regular glass for readability over bright video.
static UIVisualEffect *OrvexSubtitleGlassEffect(void)
{
  if (@available(iOS 26.0, *)) {
    UIGlassEffect *effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
    effect.interactive = NO;
    effect.tintColor = [UIColor colorWithWhite:0.08 alpha:0.68];
    return effect;
  }
  return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
}

static UIVisualEffect *OrvexSubtitleChildGlassEffect(void)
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
static void OrvexSubtitleGlyphContrast(UIView *view, BOOL clearMaterial)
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
static UIColor *OrvexSubtitleForeground(BOOL secondary)
{
  return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
    if (traits.userInterfaceStyle == UIUserInterfaceStyleDark && traits.accessibilityContrast != UIAccessibilityContrastHigh)
      return [UIColor colorWithWhite:(secondary ? 191.0 : 230.0)/255.0 alpha:1];
    return [(secondary ? UIColor.secondaryLabelColor : UIColor.labelColor) resolvedColorWithTraitCollection:traits];
  }];
}

static NSURL *OrvexURLForRelativePath(NSString *relativePath)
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
static int64_t OrvexModernThumbnailTimeMs(int64_t durationMs)
{
  return durationMs > 0 ? (int64_t)MAX(1.0, MIN(durationMs * 0.15, 90000.0)) : 0;
}
static BOOL OrvexModernFillRatio(double width, double height, unsigned &numerator, unsigned &denominator)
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

@interface OrvexThumbnailWaiter : NSObject <VLCMediaThumbnailerDelegate>
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
@property(nonatomic, assign) int64_t parsedDurationMs;
#endif
@property(nonatomic, strong) dispatch_semaphore_t semaphore;
@property(nonatomic, strong) NSLock *lock;
@property(nonatomic, strong) OrvexFolderScope *folderScope;
@property(nonatomic, strong) AVAssetImageGenerator *assetGenerator;
@property(nonatomic, assign) CGImageRef image;
@property(nonatomic, assign) BOOL completed;
- (void)finishWithThumbnail:(CGImageRef)thumbnail;
- (CGImageRef)copyThumbnail;
@end

@interface OrvexFolderScope : NSObject
@property(nonatomic, strong) NSURL *rootURL;
@property(nonatomic, assign) BOOL accessing;
- (instancetype)initWithURL:(NSURL *)url;
@end

@implementation OrvexFolderScope
- (instancetype)initWithURL:(NSURL *)url
{
  if (self = [super init]) {
    _rootURL = url;
    _accessing = [url startAccessingSecurityScopedResource];
  }
  return self;
}
- (void)dealloc
{
  if (_accessing) [_rootURL stopAccessingSecurityScopedResource];
}
@end

// Versioned file identity shared by single-file selections and fresh folder scans.
// Legacy folder entry identity is unchanged; never substitute a path/hash here.
static NSString *OrvexCanonicalFileIdentity(NSURL *url)
{
  NSDictionary *values = [url resourceValuesForKeys:@[NSURLDocumentIdentifierKey, NSURLVolumeUUIDStringKey] error:nil];
  NSNumber *document = values[NSURLDocumentIdentifierKey];
  NSString *volume = values[NSURLVolumeUUIDStringKey];
  if (![document isKindOfClass:NSNumber.class] || ![volume isKindOfClass:NSString.class] || volume.length == 0) return nil;
  return [NSString stringWithFormat:@"v1:document:%@:%@", volume, document.stringValue];
}
static NSError *OrvexFileReferenceError(NSInteger code)
{
  return [NSError errorWithDomain:@"OrvexFileReference" code:code
      userInfo:@{NSLocalizedDescriptionKey:@"文件引用不可用，请重新授权原文件"}];
}
static NSDictionary *OrvexInspectFileURL(NSURL *url, NSString *expectedIdentity, BOOL createBookmark, NSError **error)
{
  __block NSMutableDictionary *result = nil;
  __block NSError *validationError = nil;
  NSError *coordinationError = nil;
  NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
  [coordinator coordinateReadingItemAtURL:url
      options:NSFileCoordinatorReadingWithoutChanges | NSFileCoordinatorReadingImmediatelyAvailableMetadataOnly
      error:&coordinationError byAccessor:^(NSURL *readURL) {
    // A coordinated provider remap is not proof about the URL VLC will open.
    if(![readURL.URLByStandardizingPath isEqual:url.URLByStandardizingPath]) {
      validationError=OrvexFileReferenceError(5); return;
    }
    NSDictionary *values = [readURL resourceValuesForKeys:@[NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey] error:nil];
    if (![values[NSURLIsRegularFileKey] isEqual:@YES] || ![values[NSURLIsSymbolicLinkKey] isEqual:@NO] ||
        !OrvexIsVideoImportCandidate(readURL)) { validationError=OrvexFileReferenceError(3); return; }
    NSString *identity = OrvexCanonicalFileIdentity(readURL);
    if (expectedIdentity.length > 0 && ![identity isEqualToString:expectedIdentity]) {
      validationError=OrvexFileReferenceError(4); return;
    }
    result=[@{@"name":readURL.lastPathComponent ?: @"Video"} mutableCopy];
    if(identity) result[@"canonicalIdentity"]=identity;
    if(createBookmark) {
      NSData *bookmark=[url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark includingResourceValuesForKeys:nil relativeToURL:nil error:nil];
      if(!bookmark) { result=nil; validationError=OrvexFileReferenceError(1); return; }
      result[@"grant"]=[bookmark base64EncodedStringWithOptions:0];
    }
  }];
  if(coordinationError) result=nil;
  if(!result && error) *error=validationError ?: OrvexFileReferenceError(coordinationError ? 5 : 3);
  return result;
}
static NSURL *OrvexURLForFileGrant(NSString *grant, NSString *expectedIdentity, BOOL allowRefresh,
                                  OrvexFolderScope **scopeOut, NSDictionary **inspectionOut, NSError **error)
{
  NSData *bookmark = grant.length <= 2 * 1024 * 1024 ? [[NSData alloc] initWithBase64EncodedString:grant options:0] : nil;
  BOOL stale=NO;
  NSURL *url=bookmark ? [NSURL URLByResolvingBookmarkData:bookmark options:NSURLBookmarkResolutionWithoutUI relativeToURL:nil bookmarkDataIsStale:&stale error:nil] : nil;
  if(!url || !url.isFileURL || (stale && !allowRefresh)) { if(error) *error=OrvexFileReferenceError(1); return nil; }
  OrvexFolderScope *scope=[[OrvexFolderScope alloc] initWithURL:url];
  if(!scope.accessing) { if(error) *error=OrvexFileReferenceError(2); return nil; }
  NSDictionary *inspection=OrvexInspectFileURL(url,expectedIdentity,stale,error);
  if(!inspection) return nil;
  NSMutableDictionary *result=[inspection mutableCopy];
  if(!stale) result[@"grant"]=grant;
  if(scopeOut) *scopeOut=scope;
  if(inspectionOut) *inspectionOut=result;
  return url;
}

static NSURL *OrvexURLForFolderPath(NSString *grant, NSString *relativePath, OrvexFolderScope **scopeOut, NSError **error)
{
  if (grant.length == 0 || relativePath.length == 0 || relativePath.length > 4096 ||
      [relativePath hasPrefix:@"/"] || [relativePath containsString:@"\\"] ||
      [relativePath rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"无效的文件夹相对路径"}];
    return nil;
  }
  NSArray<NSString *> *parts = [relativePath componentsSeparatedByString:@"/"];
  for (NSString *part in parts) {
    if (part.length == 0 || [part isEqualToString:@"."] || [part isEqualToString:@".."] ) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"文件夹路径包含无效部分"}];
      return nil;
    }
  }
  NSData *bookmark = [[NSData alloc] initWithBase64EncodedString:grant options:0];
  if (bookmark == nil) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"文件夹书签无效"}];
    return nil;
  }
  BOOL stale = NO;
  NSURL *root = [NSURL URLByResolvingBookmarkData:bookmark options:NSURLBookmarkResolutionWithoutUI
                                   relativeToURL:nil bookmarkDataIsStale:&stale error:error];
  if (root == nil) return nil;
  OrvexFolderScope *scope = [[OrvexFolderScope alloc] initWithURL:root];
  NSString *containerPath = [[NSHomeDirectory() stringByResolvingSymlinksInPath] stringByStandardizingPath];
  NSString *rootPath = root.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  BOOL isAppContainer = rootPath.length > containerPath.length &&
      [rootPath hasPrefix:[containerPath stringByAppendingString:@"/"]];
  if (!scope.accessing && !isAppContainer) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"文件夹授权已失效"}];
    return nil;
  }
  NSNumber *rootIsLink = nil;
  NSError *resourceError = nil;
  if (![root getResourceValue:&rootIsLink forKey:NSURLIsSymbolicLinkKey error:&resourceError] || rootIsLink == nil) {
    if (error != nil) *error = resourceError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取根目录符号链接元数据"}];
    return nil;
  }
  if (rootIsLink.boolValue) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"根目录是符号链接"}];
    return nil;
  }
  NSNumber *isDirectory = nil;
  resourceError = nil;
  if (![root getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&resourceError] || isDirectory == nil) {
    if (error != nil) *error = resourceError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取根目录类型元数据"}];
    return nil;
  }
  if (!isDirectory.boolValue) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"授权目标不是目录"}];
    return nil;
  }
  NSURL *target = root;
  for (NSString *part in parts) {
    target = [target URLByAppendingPathComponent:part isDirectory:NO];
    NSNumber *isLink = nil;
    resourceError = nil;
    if (![target getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&resourceError] || isLink == nil) {
      if (error != nil) *error = resourceError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取路径组件符号链接元数据"}];
      return nil;
    }
    if (isLink.boolValue) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"路径包含符号链接"}];
      return nil;
    }
  }
  NSString *targetPath = target.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  if (rootPath.length == 0 || targetPath.length == 0 ||
      ![targetPath hasPrefix:[rootPath stringByAppendingString:@"/"]] ||
      ![[NSFileManager defaultManager] isReadableFileAtPath:targetPath]) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"文件夹文件不可读取或已移除"}];
    return nil;
  }
  if (scopeOut != NULL) *scopeOut = scope;
  return target;
}

// Both consumers use the same fail-closed alternate-source policy. A folder
// locator may replace a failed file grant only with a known matching identity.
static NSURL *OrvexURLForAuthorizedReference(NSString *fileGrant, NSString *identity,
    NSString *folderGrant, NSString *folderPath, OrvexFolderScope **scopeOut, NSError **error)
{
  if(fileGrant.length) {
    NSURL *file=OrvexURLForFileGrant(fileGrant,identity,NO,scopeOut,NULL,error);
    if(file) return file;
    if(!identity.length || !folderGrant.length || !folderPath.length) return nil;
  }
  if(!folderGrant.length) return nil;
  OrvexFolderScope *scope=nil;
  NSURL *folderFile=OrvexURLForFolderPath(folderGrant,folderPath,&scope,error);
  if(!folderFile || (identity.length && !OrvexInspectFileURL(folderFile,identity,NO,error))) return nil;
  if(scopeOut) *scopeOut=scope;
  if(error) *error=nil;
  return folderFile;
}

@interface OrvexFolderAccessModule : NSObject <RCTBridgeModule, RCTInvalidating, UIDocumentPickerDelegate>
@end

@implementation OrvexFolderAccessModule {
  dispatch_queue_t _folderQueue;
  NSMutableDictionary<NSString *, OrvexFolderScope *> *_scopes;
  UIDocumentPickerViewController *_picker;
  BOOL _pickingFileReference;
  RCTPromiseResolveBlock _pendingResolve;
  RCTPromiseRejectBlock _pendingReject;
}

RCT_EXPORT_MODULE(OrvexFolderAccess)

- (instancetype)init
{
  if (self = [super init]) {
    _folderQueue = dispatch_queue_create("dev.orvex.rn.folder-access", DISPATCH_QUEUE_SERIAL);
    _scopes = [NSMutableDictionary new];
  }
  return self;
}

- (void)invalidate
{
  if (_folderQueue != nil) {
    dispatch_async(_folderQueue, ^{
      [self->_scopes removeAllObjects];
    });
  }
  dispatch_async(dispatch_get_main_queue(), ^{
    self->_picker.delegate = nil;
    self->_picker = nil;
    self->_pendingResolve = nil;
    self->_pendingReject = nil;
  });
}

- (dispatch_queue_t)methodQueue { return _folderQueue; }
+ (BOOL)requiresMainQueueSetup { return NO; }

- (UIViewController *)topPresenter
{
  for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
    if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
    UIWindow *window = nil;
    for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
      if (candidate.isKeyWindow) { window = candidate; break; }
    }
    if (window == nil) window = ((UIWindowScene *)scene).windows.firstObject;
    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController != nil) controller = controller.presentedViewController;
    if ([controller isKindOfClass:UINavigationController.class]) {
      controller = ((UINavigationController *)controller).visibleViewController ?: controller;
    }
    if ([controller isKindOfClass:UITabBarController.class]) {
      controller = ((UITabBarController *)controller).selectedViewController ?: controller;
    }
    return controller;
  }
  return nil;
}

- (NSString *)identityForURL:(NSURL *)url
{
  NSArray<NSURLResourceKey> *keys = @[NSURLDocumentIdentifierKey, NSURLVolumeUUIDStringKey];
  NSDictionary<NSURLResourceKey, id> *values = [url resourceValuesForKeys:keys error:nil];
  id document = values[NSURLDocumentIdentifierKey];
  NSString *volume = [values[NSURLVolumeUUIDStringKey] isKindOfClass:NSString.class]
      ? values[NSURLVolumeUUIDStringKey] : nil;
  if (document == nil || volume.length == 0) return nil;
  return [NSString stringWithFormat:@"%@:%@", volume, [document description]];
}

- (NSString *)locationIdentityForURL:(NSURL *)url
{
  NSString *path = url.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  if (path.length == 0) return nil;
  NSData *data = [path dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
  NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
  for (NSUInteger index = 0; index < CC_SHA256_DIGEST_LENGTH; index++) {
    [hex appendFormat:@"%02x", digest[index]];
  }
  return [NSString stringWithFormat:@"location:%@", hex];
}

- (NSDictionary *)selectionForURL:(NSURL *)url error:(NSError **)error
{
  BOOL accessing = [url startAccessingSecurityScopedResource];
  @try {
    NSString *containerPath = [[NSHomeDirectory() stringByResolvingSymlinksInPath] stringByStandardizingPath];
    NSString *urlPath = url.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
    BOOL isAppContainer = urlPath.length > containerPath.length &&
        [urlPath hasPrefix:[containerPath stringByAppendingString:@"/"]];
    if (!accessing && !isAppContainer) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"无法启动文件夹安全授权"}];
      return nil;
    }

    NSError *metadataError = nil;
    NSNumber *isDirectory = nil;
    if (![url getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&metadataError] || isDirectory == nil) {
      if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取文件夹类型元数据"}];
      return nil;
    }
    if (!isDirectory.boolValue) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"请选择文件夹"}];
      return nil;
    }
    NSNumber *isLink = nil;
    metadataError = nil;
    if (![url getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&metadataError] || isLink == nil) {
      if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取符号链接元数据"}];
      return nil;
    }
    if (isLink.boolValue) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"不能选择符号链接"}];
      return nil;
    }

    NSData *bookmark = [url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark
                       includingResourceValuesForKeys:nil relativeToURL:nil error:error];
    if (bookmark == nil) return nil;
    NSString *localizedName = nil;
    [url getResourceValue:&localizedName forKey:NSURLLocalizedNameKey error:nil];
    NSString *displayName = localizedName.length > 0 ? localizedName : (url.lastPathComponent ?: @"Videos");
    NSMutableDictionary *result = [@{
      @"name": displayName,
      @"grant": [bookmark base64EncodedStringWithOptions:0],
    } mutableCopy];
    NSString *identity = [self identityForURL:url] ?: [self locationIdentityForURL:url];
    if (identity != nil) result[@"identity"] = identity;
    return result;
  } @finally {
    if (accessing) [url stopAccessingSecurityScopedResource];
  }
}

RCT_EXPORT_METHOD(pickFolder:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_pendingResolve != nil) {
      reject(@"busy", @"目录选择器已打开", nil);
      return;
    }
    UIViewController *presenter = [self topPresenter];
    if (presenter == nil || presenter.presentedViewController != nil) {
      reject(@"no_window", @"无法打开目录选择器", nil);
      return;
    }
    self->_pickingFileReference = NO;
    self->_pendingResolve = [resolve copy];
    self->_pendingReject = [reject copy];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    self->_picker = picker;
    [presenter presentViewController:picker animated:YES completion:nil];
  });
}

RCT_EXPORT_METHOD(pickFileReference:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    if(self->_pendingResolve) { reject(@"busy", @"文件选择器已打开", nil); return; }
    UIViewController *presenter=[self topPresenter];
    if(!presenter || presenter.presentedViewController) { reject(@"no_window", @"无法打开文件选择器", nil); return; }
    self->_pickingFileReference=YES;
    self->_pendingResolve=[resolve copy]; self->_pendingReject=[reject copy];
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc] initForOpeningContentTypes:OrvexVideoPickerTypes() asCopy:NO];
    picker.delegate=self; picker.allowsMultipleSelection=NO; self->_picker=picker;
    [presenter presentViewController:picker animated:YES completion:nil];
  });
}

RCT_EXPORT_METHOD(inspectFileReference:(NSString *)grant expectedIdentity:(NSString *)expectedIdentity
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  __attribute__((objc_precise_lifetime)) OrvexFolderScope *scope=nil; NSDictionary *inspection=nil; NSError *error=nil;
  NSURL *url=OrvexURLForFileGrant(grant,expectedIdentity,YES,&scope,&inspection,&error);
  if(url) resolve(inspection);
  else reject(error.code==4 ? @"identity_changed" : @"reference_unavailable", @"文件引用不可用，请重新授权原文件", nil);
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller
{
  if (controller != _picker) return;
  RCTPromiseResolveBlock resolve = _pendingResolve;
  _pendingResolve = nil;
  _pendingReject = nil;
  _picker = nil;
  if (resolve != nil) resolve(nil);
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls
{
  if (controller != _picker) return;
  RCTPromiseResolveBlock resolve = _pendingResolve;
  RCTPromiseRejectBlock reject = _pendingReject;
  _pendingResolve = nil;
  _pendingReject = nil;
  _picker = nil;
  NSURL *url = urls.firstObject;
  if (url == nil) { if (resolve != nil) resolve(nil); return; }
  BOOL fileReference=_pickingFileReference;
  if(fileReference) {
    dispatch_async(_folderQueue, ^{
      __attribute__((objc_precise_lifetime)) OrvexFolderScope *scope=[[OrvexFolderScope alloc] initWithURL:url];
      NSError *error=nil;
      NSDictionary *selection=scope.accessing ? OrvexInspectFileURL(url,@"",YES,&error) : nil;
      if(selection) { if(resolve) resolve(selection); }
      else if(reject) reject(@"reference_unavailable", @"无法保存所选视频授权", nil);
    });
    return;
  }
  __weak __typeof__(self) weakSelf = self;
  dispatch_async(_folderQueue, ^{
    __strong __typeof__(weakSelf) strongSelf = weakSelf;
    if (strongSelf == nil) {
      if (reject != nil) reject(@"invalidated", @"目录模块已释放", nil);
      return;
    }
    NSError *error = nil;
    NSDictionary *selection = [strongSelf selectionForURL:url error:&error];
    if (selection != nil) { if (resolve != nil) resolve(selection); }
    else if (reject != nil) reject(@"folder_bookmark", error.localizedDescription ?: @"无法保存文件夹授权", error);
  });
}

- (NSURL *)resolveFolderPath:(NSString *)path scope:(OrvexFolderScope *)scope error:(NSError **)error
{
  if (path.length > 4096 || [path hasPrefix:@"/"] || [path containsString:@"\\"] ||
      [path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"无效的目录相对路径"}];
    return nil;
  }
  if (path.length > 0) {
    NSArray<NSString *> *parts = [path componentsSeparatedByString:@"/"];
    for (NSString *part in parts) {
      if (part.length == 0 || [part isEqualToString:@"."] || [part isEqualToString:@".."] ) {
        if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"无效的目录相对路径"}];
        return nil;
      }
    }
  }
  NSURL *target = path.length == 0 ? scope.rootURL : [scope.rootURL URLByAppendingPathComponent:path isDirectory:NO];
  NSURL *component = scope.rootURL;
  for (NSString *part in [path componentsSeparatedByString:@"/"]) {
    if (part.length == 0) continue;
    component = [component URLByAppendingPathComponent:part isDirectory:NO];
    NSNumber *isLink = nil;
    NSError *metadataError = nil;
    if (![component getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&metadataError] || isLink == nil) {
      if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取子项符号链接元数据"}];
      return nil;
    }
    if (isLink.boolValue) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"目录包含符号链接，已拒绝访问"}];
      return nil;
    }
  }
  NSString *rootPath = scope.rootURL.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  NSString *targetPath = target.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  if (rootPath.length == 0 || targetPath.length == 0 ||
      !([targetPath isEqualToString:rootPath] || [targetPath hasPrefix:[rootPath stringByAppendingString:@"/"]])) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"文件超出授权目录"}];
    return nil;
  }
  return target;
}

- (NSDictionary *)scopeForGrant:(NSString *)grant error:(NSError **)error
{
  NSData *data = [[NSData alloc] initWithBase64EncodedString:grant options:0];
  if (data == nil) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"目录书签无效，请重新授权"}];
    return nil;
  }
  BOOL stale = NO;
  NSError *resolveError = nil;
  NSURL *root = [NSURL URLByResolvingBookmarkData:data options:NSURLBookmarkResolutionWithoutUI
                  relativeToURL:nil bookmarkDataIsStale:&stale error:&resolveError];
  if (root == nil) {
    if (error != nil) {
      BOOL notFound = [resolveError.domain isEqualToString:NSCocoaErrorDomain] &&
          (resolveError.code == NSFileNoSuchFileError || resolveError.code == NSFileReadNoSuchFileError);
      *error = notFound
          ? [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"原文件夹不存在或已被移动，请重新授权或移除"}]
          : resolveError;
    }
    return nil;
  }
  OrvexFolderScope *scope = [[OrvexFolderScope alloc] initWithURL:root];
  NSString *containerPath = [[NSHomeDirectory() stringByResolvingSymlinksInPath] stringByStandardizingPath];
  NSString *rootPath = root.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  BOOL isAppContainer = rootPath.length > containerPath.length &&
      [rootPath hasPrefix:[containerPath stringByAppendingString:@"/"]];
  if (!scope.accessing && !isAppContainer) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"文件夹授权已失效，请重新授权"}];
    return nil;
  }
  NSError *metadataError = nil;
  NSNumber *rootIsLink = nil;
  if (![root getResourceValue:&rootIsLink forKey:NSURLIsSymbolicLinkKey error:&metadataError] || rootIsLink == nil) {
    if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取符号链接元数据"}];
    return nil;
  }
  if (rootIsLink.boolValue) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"目录授权指向符号链接"}];
    return nil;
  }
  NSNumber *directory = nil;
  metadataError = nil;
  if (![root getResourceValue:&directory forKey:NSURLIsDirectoryKey error:&metadataError] || directory == nil) {
    if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取文件夹类型元数据"}];
    return nil;
  }
  if (!directory.boolValue) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"授权目标不是文件夹"}];
    return nil;
  }
  if (![[NSFileManager defaultManager] isReadableFileAtPath:root.path]) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"目录无法读取，请重新授权"}];
    return nil;
  }
  NSMutableDictionary *result = [@{@"scope": scope} mutableCopy];
  if (stale) {
    NSData *fresh = [root bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark includingResourceValuesForKeys:nil relativeToURL:nil error:nil];
    if (fresh != nil) result[@"grant"] = [fresh base64EncodedStringWithOptions:0];
  }
  NSString *identity = [self identityForURL:root] ?: [self locationIdentityForURL:root];
  if (identity != nil) result[@"identity"] = identity;
  return result;
}

RCT_EXPORT_METHOD(acquireFolder:(NSString *)grant resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  NSError *error = nil;
  NSDictionary *result = [self scopeForGrant:grant error:&error];
  if (result == nil) { reject(@"folder_access", error.localizedDescription ?: @"目录无法访问", error); return; }
  NSString *handle = NSUUID.UUID.UUIDString.lowercaseString;
  _scopes[handle] = result[@"scope"];
  NSMutableDictionary *reply = [@{@"handle": handle} mutableCopy];
  if (result[@"grant"] != nil) reply[@"grant"] = result[@"grant"];
  if (result[@"identity"] != nil) reply[@"identity"] = result[@"identity"];
  resolve(reply);
}

RCT_EXPORT_METHOD(listFolder:(NSString *)handle path:(NSString *)path resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  if (![handle isKindOfClass:NSString.class] || handle.length == 0) {
    if (reject != nil) reject(@"folder_handle", @"目录授权已失效，请重新授权", nil);
    return;
  }
  OrvexFolderScope *scope = _scopes[handle];
  if (scope == nil) { reject(@"folder_handle", @"目录授权已失效，请重新授权", nil); return; }
  NSString *safePath = [path isKindOfClass:NSString.class] ? path : @"";
  NSError *error = nil;
  NSURL *directory = [self resolveFolderPath:safePath scope:scope error:&error];
  if (directory == nil) { reject(@"folder_path", error.localizedDescription ?: @"目录位置无效", error); return; }
  NSSet<NSURLResourceKey> *keys = [NSSet setWithObjects:NSURLIsDirectoryKey, NSURLIsRegularFileKey,
      NSURLIsSymbolicLinkKey, NSURLIsPackageKey, NSURLFileSizeKey, NSURLContentModificationDateKey,
      NSURLDocumentIdentifierKey, NSURLVolumeUUIDStringKey, nil];
  NSError *coordinationError = nil;
  __block NSError *readError = nil;
  __block NSMutableArray<NSDictionary *> *output = [NSMutableArray new];
  NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
  [coordinator coordinateReadingItemAtURL:directory options:0 error:&coordinationError byAccessor:^(NSURL *readable) {
    NSArray<NSURL *> *children = [[NSFileManager defaultManager] contentsOfDirectoryAtURL:readable
        includingPropertiesForKeys:keys.allObjects options:NSDirectoryEnumerationSkipsHiddenFiles error:&readError];
    for (NSURL *child in children ?: @[]) {
      NSError *childError = nil;
      NSNumber *isDirectory = nil;
      NSNumber *isRegular = nil;
      NSNumber *isLink = nil;
      NSNumber *isPackage = nil;
      NSNumber *size = nil;
      NSDate *modified = nil;
      [child getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&childError];
      [child getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:&childError];
      [child getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&childError];
      [child getResourceValue:&isPackage forKey:NSURLIsPackageKey error:&childError];
      if (childError != nil) {
        [output addObject:@{@"name": child.lastPathComponent ?: @"", @"error": childError.localizedDescription ?: @"读取失败"}];
        continue;
      }
      if (isLink.boolValue || isPackage.boolValue || (!isDirectory.boolValue && !isRegular.boolValue)) continue;
      [child getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
      [child getResourceValue:&modified forKey:NSURLContentModificationDateKey error:nil];
      NSString *identity = [self identityForURL:child];
      NSMutableDictionary *entry = [@{
        @"name": child.lastPathComponent ?: @"",
        @"directory": @(isDirectory.boolValue),
        @"size": @(MAX(0, size.longLongValue)),
        @"modifiedAtMs": @((long long)llround(MAX(0, modified.timeIntervalSince1970) * 1000.0)),
      } mutableCopy];
      if (identity != nil) entry[@"identity"] = identity;
      NSString *canonicalIdentity=OrvexCanonicalFileIdentity(child);
      if(canonicalIdentity && isRegular.boolValue) entry[@"canonicalIdentity"]=canonicalIdentity;
      [output addObject:entry];
    }
  }];
  if (coordinationError != nil || readError != nil) {
    NSError *failure = coordinationError ?: readError;
    reject(@"folder_read", failure.localizedDescription ?: @"无法读取目录", failure);
    return;
  }
  resolve(output);
}

RCT_EXPORT_METHOD(releaseFolder:(NSString *)handle resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  if ([handle isKindOfClass:NSString.class] && handle.length > 0) {
    [_scopes removeObjectForKey:handle];
  }
  if (resolve != nil) resolve(nil);
}

@end

@implementation OrvexThumbnailWaiter

- (instancetype)init
{
  if (self = [super init]) {
    _semaphore = dispatch_semaphore_create(0);
    _lock = [NSLock new];
  }
  return self;
}

- (void)finishWithThumbnail:(CGImageRef)thumbnail
{
  [_lock lock];
  if (!_completed) {
    _completed = YES;
    _image = thumbnail ? CGImageRetain(thumbnail) : nil;
    dispatch_semaphore_signal(_semaphore);
  }
  [_lock unlock];
}

- (void)mediaThumbnailerDidTimeOut:(VLCMediaThumbnailer *)mediaThumbnailer
{
  [self finishWithThumbnail:nil];
}

- (void)mediaThumbnailer:(VLCMediaThumbnailer *)mediaThumbnailer
       didFinishThumbnail:(CGImageRef)thumbnail
{
  [self finishWithThumbnail:thumbnail];
}

- (CGImageRef)copyThumbnail
{
  [_lock lock];
  CGImageRef result = _image ? CGImageRetain(_image) : nil;
  [_lock unlock];
  return result;
}

- (void)dealloc
{
  if (_image) CGImageRelease(_image);
}

@end

// The producer owns the security lease, not its weak delegate. In VLCKit 3.x,
// success/timeout delegates fire before stopAsync has finished reading. Releasing
// scope in either callback is therefore too early. The producer's normal lifetime
// includes its timers and asynchronous stop; these properties release at dealloc.
// No back-reference from scope/waiter to thumbnailer and no artificial self-retain.
@interface OrvexScopedThumbnailer : VLCMediaThumbnailer
@property(nonatomic, strong) OrvexFolderScope *sourceScope;
@property(nonatomic, strong) OrvexThumbnailWaiter *completionOwner;
@end
@implementation OrvexScopedThumbnailer
- (void)dealloc
{
#if ORVEX_TEST_DIAGNOSTICS
  NSLog(@"[OrvexTestDiagnostic] scoped_thumbnail_producer_released");
#endif
}
@end

@interface OrvexThumbnailCache : NSObject
@property(nonatomic, strong) dispatch_queue_t queue;
@property(nonatomic, copy) NSString *directoryPath;
@property(nonatomic, copy) NSString *indexPath;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *> *index;
@property(nonatomic, assign) BOOL indexLoaded;
@property(nonatomic, assign) BOOL savePending;
+ (instancetype)sharedCache;
- (void)requestMediaId:(NSString *)mediaId
          relativePath:(NSString *)relativePath
           folderGrant:(NSString *)folderGrant
            folderPath:(NSString *)folderPath
             fileGrant:(NSString *)fileGrant
          fileIdentity:(NSString *)fileIdentity
            completion:(void (^)(UIImage * _Nullable image))completion;
@end

@implementation OrvexThumbnailCache

+ (instancetype)sharedCache
{
  static OrvexThumbnailCache *cache;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    cache = [OrvexThumbnailCache new];
  });
  return cache;
}

- (instancetype)init
{
  if (self = [super init]) {
    _queue = dispatch_queue_create("dev.orvex.thumbnail-cache", DISPATCH_QUEUE_SERIAL);
    NSURL *caches = [[NSFileManager defaultManager]
        URLForDirectory:NSCachesDirectory
               inDomain:NSUserDomainMask
      appropriateForURL:nil
                 create:YES
                  error:nil];
    NSURL *directory = [caches URLByAppendingPathComponent:@"OrvexThumbnails" isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:directory
                             withIntermediateDirectories:YES
                                              attributes:nil
                                                   error:nil];
    _directoryPath = directory.path;
    _indexPath = [directory URLByAppendingPathComponent:@"index.plist"].path;
    _index = [NSMutableDictionary new];
  }
  return self;
}

- (NSString *)digestForMediaId:(NSString *)mediaId
                  relativePath:(NSString *)relativePath
                          size:(unsigned long long)size
                 modifiedAtSec:(NSTimeInterval)modifiedAtSec
{
  NSString *material = [NSString stringWithFormat:@"orvex-thumbnail-v1\n%@\n%@\n%llu\n%.6f",
      mediaId, relativePath, size, modifiedAtSec];
  NSData *data = [material dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
  NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
  for (NSUInteger index = 0; index < CC_SHA256_DIGEST_LENGTH; index++) {
    [hex appendFormat:@"%02x", digest[index]];
  }
  return hex;
}

- (void)loadIndexIfNeeded
{
  if (_indexLoaded) return;
  _indexLoaded = YES;
  NSData *data = [NSData dataWithContentsOfFile:_indexPath];
  if (data != nil) {
    NSPropertyListFormat format = NSPropertyListBinaryFormat_v1_0;
    id decoded = [NSPropertyListSerialization propertyListWithData:data
                                                           options:NSPropertyListMutableContainersAndLeaves
                                                            format:&format
                                                             error:nil];
    if ([decoded isKindOfClass:NSDictionary.class]) {
      [_index addEntriesFromDictionary:decoded];
    }
  }
  NSArray<NSString *> *files = [[NSFileManager defaultManager]
      contentsOfDirectoryAtPath:_directoryPath
                           error:nil];
  NSSet<NSString *> *knownFiles = [NSSet setWithArray:_index.allKeys];
  for (NSString *name in files) {
    if ([name.pathExtension.lowercaseString isEqualToString:@"jpg"] &&
        ![knownFiles containsObject:name]) {
      [[NSFileManager defaultManager] removeItemAtPath:[_directoryPath stringByAppendingPathComponent:name] error:nil];
    }
  }
}

- (void)saveIndex
{
  _savePending = NO;
  NSData *data = [NSPropertyListSerialization dataWithPropertyList:_index
                                                           format:NSPropertyListBinaryFormat_v1_0
                                                          options:0
                                                            error:nil];
  [data writeToFile:_indexPath options:NSDataWritingAtomic error:nil];
}

- (void)scheduleSaveIndex
{
  if (_savePending) return;
  _savePending = YES;
  __weak __typeof__(self) weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), _queue, ^{
    __strong __typeof__(weakSelf) strongSelf = weakSelf;
    if (strongSelf == nil || !strongSelf->_savePending) return;
    [strongSelf saveIndex];
  });
}

- (void)pruneCache
{
  unsigned long long totalBytes = 0;
  NSMutableArray<NSDictionary *> *entries = [NSMutableArray new];
  for (NSString *fileName in _index.allKeys) {
    NSString *path = [_directoryPath stringByAppendingPathComponent:fileName];
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    if (attributes == nil) {
      [_index removeObjectForKey:fileName];
      continue;
    }
    NSDictionary *entry = _index[fileName];
    unsigned long long size = [attributes[NSFileSize] unsignedLongLongValue];
    totalBytes += size;
    [entries addObject:@{ @"name": fileName,
                          @"access": entry[@"access"] ?: @0,
                          @"size": @(size) }];
  }
  [entries sortUsingComparator:^NSComparisonResult(NSDictionary *left, NSDictionary *right) {
    return [left[@"access"] compare:right[@"access"]];
  }];
  NSUInteger index = 0;
  while ((totalBytes > 128ULL * 1024ULL * 1024ULL || _index.count > 2000) && index < entries.count) {
    NSDictionary *entry = entries[index++];
    NSString *name = entry[@"name"];
    totalBytes -= [entry[@"size"] unsignedLongLongValue];
    [[NSFileManager defaultManager] removeItemAtPath:[_directoryPath stringByAppendingPathComponent:name] error:nil];
    [_index removeObjectForKey:name];
  }
  [self saveIndex];
}

- (UIImage *)imageForURL:(NSURL *)url
             folderScope:(OrvexFolderScope *)folderScope
        allowVLCFallback:(BOOL)allowVLCFallback
{
  AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
  double durationSeconds = CMTimeGetSeconds(asset.duration);
  UIImage *image = nil;
  if (isfinite(durationSeconds) && durationSeconds > 0) {
    double seconds = MIN(durationSeconds * 0.15, 90.0);
    AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:asset];
    generator.appliesPreferredTrackTransform = YES;
    generator.maximumSize = CGSizeMake(480, 270);
    OrvexThumbnailWaiter *waiter = [OrvexThumbnailWaiter new];
    waiter.folderScope = folderScope;
    waiter.assetGenerator = generator;
    [generator generateCGImageAsynchronouslyForTime:CMTimeMakeWithSeconds(seconds, 600)
                                  completionHandler:^(CGImageRef frame, CMTime actualTime, NSError *error) {
      [waiter finishWithThumbnail:frame];
      waiter.folderScope = nil;
      waiter.assetGenerator = nil;
    }];
    dispatch_time_t deadline = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC));
    if (dispatch_semaphore_wait(waiter.semaphore, deadline) != 0) {
      [generator cancelAllCGImageGeneration];
      if (!allowVLCFallback) return nil;
    }
    CGImageRef frame = [waiter copyThumbnail];
    if (frame != nil) {
      image = [UIImage imageWithCGImage:frame];
      CGImageRelease(frame);
    }
  }
  if (image != nil) return image;
  if (!allowVLCFallback) return nil;

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (!url.isFileURL) return nil;
  // Keep the established one-second duration probe. A separate media instance
  // means a timed-out parser cannot race thumbnail generation on the same VLCMedia.
  OrvexThumbnailWaiter *parseWaiter = [OrvexThumbnailWaiter new];
  OrvexModernProductionMediaParse *parser = [OrvexModernProductionMediaParse new];
  dispatch_async(dispatch_get_main_queue(), ^{
    VLCMedia *probe = [VLCMedia mediaWithURL:url];
    BOOL started = [parser startLocalParse:probe scope:folderScope result:^(VLCMedia *parsed, VLCMediaParsedStatus status) {
      if (parsed == probe && status == VLCMediaParsedStatusDone)
        parseWaiter.parsedDurationMs = parsed.length.value.longLongValue;
      dispatch_semaphore_signal(parseWaiter.semaphore);
    }];
    if (!started) dispatch_semaphore_signal(parseWaiter.semaphore);
  });
  int64_t durationMs = dispatch_semaphore_wait(parseWaiter.semaphore,
      dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) == 0 ? parseWaiter.parsedDurationMs : 0;
  dispatch_async(dispatch_get_main_queue(), ^{ [parser retire]; });
  VLCMedia *media = [VLCMedia mediaWithURL:url];
#else
  VLCMedia *media = [VLCMedia mediaWithURL:url];
  VLCTime *length = [media lengthWaitUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
  double durationMs = length.intValue;
#endif
  OrvexThumbnailWaiter *waiter = [OrvexThumbnailWaiter new];
  VLCMediaThumbnailer *rawThumbnailer = [OrvexScopedThumbnailer thumbnailerWithMedia:media andDelegate:waiter];
  OrvexScopedThumbnailer *thumbnailer = [rawThumbnailer isKindOfClass:OrvexScopedThumbnailer.class]
      ? (OrvexScopedThumbnailer *)rawThumbnailer : nil;
  if (thumbnailer != nil) {
    thumbnailer.sourceScope = folderScope;
    thumbnailer.completionOwner = waiter;
  }
  rawThumbnailer.thumbnailWidth = 480;
  rawThumbnailer.thumbnailHeight = 270;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  // Prefer the precise bounded time over a float position for long media.
  int64_t snapshotTimeMs = OrvexModernThumbnailTimeMs(durationMs);
  if (snapshotTimeMs > 0)
    rawThumbnailer.snapshotTime = [VLCTime timeWithNumber:@(snapshotTimeMs)];
  else rawThumbnailer.snapshotPosition = 0.15f;
#else
  rawThumbnailer.snapshotPosition = durationMs > 0 ? MIN(0.15, 90000.0 / durationMs) : 0.15;
#endif
  // VLC's own parse/thumbnail timeout NSTimers need a live run loop. Only
  // startup runs on main; decoding remains in VLC and waiting stays on our queue.
  dispatch_async(dispatch_get_main_queue(), ^{
    [rawThumbnailer fetchThumbnail];
  });
  // Bounded caller wait; a timed-out caller never revokes an in-flight producer's
  // source access. The producer completes its own success/failure cleanup.
  dispatch_time_t timeout = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(23 * NSEC_PER_SEC));
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (dispatch_semaphore_wait(waiter.semaphore, timeout) != 0) {
    // Serial with fetch, including if the main queue was stalled. The real
    // producer keeps the file scope until its parser is destroyed.
    dispatch_async(dispatch_get_main_queue(), ^{ [rawThumbnailer cancel]; });
    return nil;
  }
#else
  dispatch_semaphore_wait(waiter.semaphore, timeout);
#endif
  CGImageRef frame = [waiter copyThumbnail];
  if (frame != nil) {
    image = [UIImage imageWithCGImage:frame];
    CGImageRelease(frame);
  }
  return image;
}

- (void)requestMediaId:(NSString *)mediaId
          relativePath:(NSString *)relativePath
           folderGrant:(NSString *)folderGrant
            folderPath:(NSString *)folderPath
             fileGrant:(NSString *)fileGrant
          fileIdentity:(NSString *)fileIdentity
            completion:(void (^)(UIImage * _Nullable image))completion
{
  OrvexThumbnailCache *cache = self;
  dispatch_async(cache.queue, ^{
    OrvexFolderScope *folderScope = nil;
    NSURL *url = (fileGrant.length || folderGrant.length)
        ? OrvexURLForAuthorizedReference(fileGrant,fileIdentity,folderGrant,folderPath,&folderScope,nil)
        : OrvexURLForRelativePath(relativePath);
    UIImage *image = nil;
    if (url != nil) {
      NSString *extension = url.pathExtension.lowercaseString;
      NSSet<NSString *> *audioExtensions = [NSSet setWithArray:@[@"mp3", @"m4a", @"aac", @"flac", @"wav", @"ogg", @"opus"]];
      if (![audioExtensions containsObject:extension]) {
        NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:nil];
        unsigned long long size = [attributes[NSFileSize] unsignedLongLongValue];
        NSTimeInterval modified = [attributes[NSFileModificationDate] timeIntervalSince1970];
        NSString *digest = [self digestForMediaId:mediaId relativePath:relativePath size:size modifiedAtSec:modified];
        NSString *fileName = [digest stringByAppendingPathExtension:@"jpg"];
        NSString *cachedPath = [cache.directoryPath stringByAppendingPathComponent:fileName];
        [cache loadIndexIfNeeded];
        UIImage *cached = [UIImage imageWithContentsOfFile:cachedPath];
        if (cached != nil) {
          NSDictionary *cachedAttributes = [[NSFileManager defaultManager] attributesOfItemAtPath:cachedPath error:nil];
          cache.index[fileName] = @{ @"size": cachedAttributes[NSFileSize] ?: @0,
                                     @"access": @([NSDate date].timeIntervalSince1970) };
          [cache scheduleSaveIndex];
          image = cached;
        } else {
          [cache.index removeObjectForKey:fileName];
          UIImage *generated = [cache imageForURL:url
                                       folderScope:folderScope
                                  allowVLCFallback:YES];
          NSData *jpeg = generated ? UIImageJPEGRepresentation(generated, 0.82) : nil;
          if (jpeg != nil && [jpeg writeToFile:cachedPath options:NSDataWritingAtomic error:nil]) {
            cache.index[fileName] = @{ @"size": @(jpeg.length),
                                       @"access": @([NSDate date].timeIntervalSince1970) };
            [cache pruneCache];
            image = generated;
          } else {
            [cache scheduleSaveIndex];
          }
        }
      }
    }
    if (completion != nil) {
      dispatch_async(dispatch_get_main_queue(), ^{
        completion(image);
      });
    }
  });
}

@end

@implementation OrvexRNDependencyProvider

- (NSDictionary<NSString *, id<RCTModuleProvider>> *)moduleProviders
{
  NSMutableDictionary<NSString *, id<RCTModuleProvider>> *providers =
      [[super moduleProviders] mutableCopy];
  providers[@"RNAsyncStorage"] = [AsyncStorage new];
  return providers;
}

@end

// System tab bar controller owns all bar geometry/material. RN content remains a sibling.
@interface OrvexSystemTabController : UITabBarController
@property (nonatomic, copy) void (^onLayout)(void);
@end
@implementation OrvexSystemTabController
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; if (self.onLayout) self.onLayout(); }
- (void)viewSafeAreaInsetsDidChange { [super viewSafeAreaInsetsDidChange]; if (self.onLayout) self.onLayout(); }
@end

static UIImage *OrvexTabGlyph(NSNumber *number)
{
  uint32_t scalar = number.unsignedIntValue;
  NSString *glyph = nil;
  if (scalar > 0 && scalar <= 0xFFFF && (scalar < 0xD800 || scalar > 0xDFFF)) {
    unichar character = (unichar)scalar;
    glyph = [NSString stringWithCharacters:&character length:1];
  } else if (scalar > 0xFFFF && scalar <= 0x10FFFF) {
    scalar -= 0x10000;
    unichar pair[] = {(unichar)(0xD800 + (scalar >> 10)), (unichar)(0xDC00 + (scalar & 0x3FF))};
    glyph = [NSString stringWithCharacters:pair length:2];
  }
  UIFont *font = [UIFont fontWithName:@"MaterialIcons-Regular" size:26];
  if (!glyph || !font) return nil;
  NSDictionary *attributes = @{NSFontAttributeName:font, NSForegroundColorAttributeName:UIColor.blackColor};
  CGSize size = [glyph sizeWithAttributes:attributes];
  UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(28, 28)];
  UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
    [glyph drawAtPoint:CGPointMake((28-size.width)/2, (28-size.height)/2) withAttributes:attributes];
  }];
  return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@interface RCTOrvexSystemTabs : RCTViewComponentView <RCTOrvexSystemTabsViewProtocol, UITabBarControllerDelegate>
@end
@implementation RCTOrvexSystemTabs {
  OrvexSystemTabController *_tabsController;
  NSString *_itemsJSON;
  BOOL _barHidden;
  BOOL _geometryScheduled;
  CGFloat _lastInset;
}
- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexSystemTabsProps>();
    _props = defaultProps;
    _lastInset = -1;
    self.backgroundColor = UIColor.clearColor;
    self.isAccessibilityElement = NO;
    _tabsController = [OrvexSystemTabController new];
    _tabsController.delegate = self;
    _tabsController.mode = UITabBarControllerModeTabBar;
    _tabsController.tabBarMinimizeBehavior = UITabBarMinimizeBehaviorNever;
    _tabsController.view.backgroundColor = UIColor.clearColor;
    __weak RCTOrvexSystemTabs *weakSelf = self;
    _tabsController.onLayout = ^{ [weakSelf scheduleGeometry]; };
  }
  return self;
}
- (void)attachController
{
  if (!self.window || _tabsController.parentViewController) return;
  UIViewController *parent = [self reactViewController];
  if (!parent || parent == _tabsController) return;
  [parent addChildViewController:_tabsController];
  _tabsController.view.frame = self.bounds;
  _tabsController.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [self addSubview:_tabsController.view];
  [_tabsController didMoveToParentViewController:parent];
  [self scheduleGeometry];
}
- (void)detachController
{
  if (!_tabsController.parentViewController) return;
  [_tabsController willMoveToParentViewController:nil];
  [_tabsController.view removeFromSuperview];
  [_tabsController removeFromParentViewController];
}
- (void)didMoveToWindow
{
  [super didMoveToWindow];
  if (self.window) [self attachController]; else [self detachController];
}
- (void)layoutSubviews
{
  [super layoutSubviews];
  [self attachController];
  _tabsController.view.frame = self.bounds;
  [self scheduleGeometry];
}
- (void)scheduleGeometry
{
  if (_geometryScheduled) return;
  _geometryScheduled = YES;
  __weak RCTOrvexSystemTabs *weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    RCTOrvexSystemTabs *strongSelf = weakSelf;
    if (!strongSelf) return;
    strongSelf->_geometryScheduled = NO;
    if (!strongSelf.window || !strongSelf->_eventEmitter) return;
    UITabBar *bar = strongSelf->_tabsController.tabBar;
    CGRect rect = [bar convertRect:bar.bounds toView:strongSelf];
    CGFloat inset = strongSelf->_barHidden ? 0 : MAX(0, CGRectGetMaxY(strongSelf.bounds) - CGRectGetMinY(rect));
    if (!isfinite(inset) || inset > 400 || fabs(inset-strongSelf->_lastInset) < 0.5) return;
    strongSelf->_lastInset = inset;
    auto emitter = std::static_pointer_cast<const OrvexSystemTabsEventEmitter>(strongSelf->_eventEmitter);
    emitter->onTabEvent({.type="layout", .index=(int)strongSelf->_tabsController.selectedIndex, .bottomInset=inset});
  });
}
- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &p = static_cast<const OrvexSystemTabsProps &>(*props);
  NSString *json = [NSString stringWithUTF8String:p.itemsJson.c_str()];
  if (![_itemsJSON isEqualToString:json]) {
    id decoded = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if ([decoded isKindOfClass:NSArray.class] && [decoded count] == 4) {
      NSMutableArray<UIViewController *> *controllers = [NSMutableArray new];
      for (NSDictionary *item in decoded) {
        if (![item isKindOfClass:NSDictionary.class] || ![item[@"title"] isKindOfClass:NSString.class]) { [controllers removeAllObjects]; break; }
        UIViewController *controller = [UIViewController new];
        controller.view.backgroundColor = UIColor.clearColor;
        controller.view.accessibilityElementsHidden = YES;
        controller.tabBarItem = [[UITabBarItem alloc] initWithTitle:item[@"title"] image:OrvexTabGlyph(item[@"icon"]) selectedImage:OrvexTabGlyph(item[@"selectedIcon"])];
        controller.tabBarItem.accessibilityIdentifier = [NSString stringWithFormat:@"system-tab-%lu", (unsigned long)controllers.count];
        [controllers addObject:controller];
      }
      if (controllers.count == 4) { _tabsController.viewControllers = controllers; _itemsJSON = json; }
    }
  }
  if (p.selectedIndex >= 0 && p.selectedIndex < _tabsController.viewControllers.count) _tabsController.selectedIndex = p.selectedIndex;
  _barHidden = p.barHidden;
  _tabsController.tabBarHidden = _barHidden;
  self.hidden = _barHidden;
  self.accessibilityElementsHidden = _barHidden;
  _tabsController.overrideUserInterfaceStyle = p.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
  NSString *hex = [NSString stringWithUTF8String:p.tintHex.c_str()];
  if ([hex hasPrefix:@"#"]) hex = [hex substringFromIndex:1];
  unsigned int value = 0;
  NSScanner *scanner = [NSScanner scannerWithString:hex];
  if (hex.length == 6 && [scanner scanHexInt:&value] && scanner.isAtEnd) {
    _tabsController.tabBar.tintColor = [UIColor colorWithRed:((value>>16)&255)/255.0 green:((value>>8)&255)/255.0 blue:(value&255)/255.0 alpha:1];
  }
  [self scheduleGeometry];
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
  if (_barHidden || self.hidden || !self.window) return nil;
  UITabBar *bar = _tabsController.tabBar;
  CGPoint local = [self convertPoint:point toView:bar];
  if (bar.hidden || ![bar pointInside:local withEvent:event]) return nil;
  return [bar hitTest:local withEvent:event];
}
- (void)tabBarController:(UITabBarController *)controller didSelectViewController:(UIViewController *)viewController
{
  if (_barHidden || !_eventEmitter) return;
  auto emitter = std::static_pointer_cast<const OrvexSystemTabsEventEmitter>(_eventEmitter);
  emitter->onTabEvent({.type="select", .index=(int)controller.selectedIndex, .bottomInset=MAX(0, _lastInset)});
}
- (void)prepareForRecycle
{
  [self detachController];
  _lastInset = -1;
  [super prepareForRecycle];
}
+ (ComponentDescriptorProvider)componentDescriptorProvider
{ return concreteComponentDescriptorProvider<OrvexSystemTabsComponentDescriptor>(); }
@end

#include "NativeSettings.inc"

@interface RCTOrvexGlassSurface : RCTViewComponentView <RCTOrvexGlassSurfaceViewProtocol>
@end

@implementation RCTOrvexGlassSurface {
  OrvexMountedGlassView *_glassView;
}

- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexGlassSurfaceProps>();
    _props = defaultProps;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = YES;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;

    _glassView = [OrvexMountedGlassView new];
    _glassView.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    [_glassView setRegularGlassEnabled:YES];
    _glassView.userInteractionEnabled = NO;
    [self addSubview:_glassView];
  }
  return self;
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &newProps = static_cast<const OrvexGlassSurfaceProps &>(*props);
  UIUserInterfaceStyle interfaceStyle = newProps.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
  self.overrideUserInterfaceStyle = interfaceStyle;
  _glassView.overrideUserInterfaceStyle = interfaceStyle;
#if ORVEX_TEST_DIAGNOSTICS
  OrvexGlassTraceRole traceRole = OrvexGlassTraceNone;
  if ([self.nativeId isEqualToString:@"orvex-glass-playlist-search"]) traceRole = OrvexGlassTraceSearch;
  else if ([self.nativeId isEqualToString:@"orvex-glass-playlist-filter"]) traceRole = OrvexGlassTraceFilter;
  [_glassView setGlassTraceRole:traceRole];
#endif
  if (newProps.reduceTransparency) {
    [_glassView setRegularGlassEnabled:NO];
    NSString *opaqueColor = [NSString stringWithUTF8String:newProps.opaqueColor.c_str()];
    self.backgroundColor = OrvexColorFromHex(opaqueColor);
  } else {
    self.backgroundColor = UIColor.clearColor;
    [_glassView setRegularGlassEnabled:YES];
  }
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  _glassView.frame = self.bounds;
  CGFloat radius = self.layer.cornerRadius > 0 ? self.layer.cornerRadius : self.superview.layer.cornerRadius;
  CGFloat maxRadius = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) * 0.5;
  if (maxRadius > 0) {
    if (@available(iOS 26.0, *)) {
      if (radius >= maxRadius - 0.5) {
        _glassView.cornerConfiguration = [UICornerConfiguration capsuleConfiguration];
      } else if (radius > 0) {
        _glassView.cornerConfiguration = [UICornerConfiguration configurationWithRadius:[UICornerRadius fixedRadius:radius]];
      }
    } else if (radius > 0) {
      _glassView.layer.cornerRadius = MIN(radius, maxRadius);
      _glassView.layer.cornerCurve = kCACornerCurveContinuous;
      _glassView.clipsToBounds = YES;
    }
  }
  if (self.subviews.count > 1 && self.subviews.lastObject == _glassView) {
    [self sendSubviewToBack:_glassView];
  }
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexGlassSurfaceComponentDescriptor>();
}

@end

@interface RCTOrvexThumbnail : RCTViewComponentView <RCTOrvexThumbnailViewProtocol>
@end

@implementation RCTOrvexThumbnail {
  UIImageView *_imageView;
  NSString *_mediaId;
  NSString *_relativePath;
  NSString *_folderGrant;
  NSString *_folderPath;
  NSString *_fileGrant;
  NSString *_fileIdentity;
  BOOL _visible;
  BOOL _requestPending;
  NSUInteger _requestGeneration;
}

- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexThumbnailProps>();
    _props = defaultProps;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = YES;
    _imageView = [[UIImageView alloc] initWithFrame:CGRectZero];
    _imageView.contentMode = UIViewContentModeScaleAspectFill;
    _imageView.clipsToBounds = YES;
    _imageView.userInteractionEnabled = NO;
    self.contentView = _imageView;
  }
  return self;
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &newProps = static_cast<const OrvexThumbnailProps &>(*props);
  NSString *mediaId = [NSString stringWithUTF8String:newProps.mediaId.c_str()];
  NSString *relativePath = [NSString stringWithUTF8String:newProps.relativePath.c_str()];
  NSString *folderGrant = [NSString stringWithUTF8String:newProps.folderGrant.c_str()];
  NSString *folderPath = [NSString stringWithUTF8String:newProps.folderPath.c_str()];
  NSString *fileGrant = [NSString stringWithUTF8String:newProps.fileGrant.c_str()];
  NSString *fileIdentity = [NSString stringWithUTF8String:newProps.fileIdentity.c_str()];
  BOOL mediaChanged = ![_mediaId isEqualToString:mediaId] || ![_relativePath isEqualToString:relativePath] ||
      ![_folderGrant isEqualToString:folderGrant] || ![_folderPath isEqualToString:folderPath] ||
      ![_fileGrant isEqualToString:fileGrant] || ![_fileIdentity isEqualToString:fileIdentity];
  if (mediaChanged) {
    _requestGeneration += 1;
    _requestPending = NO;
    _imageView.image = nil;
    _mediaId = mediaId;
    _relativePath = relativePath;
    _folderGrant = folderGrant;
    _folderPath = folderPath;
    _fileGrant=fileGrant; _fileIdentity=fileIdentity;
  }
  _visible = newProps.visible;
  if (_visible) {
    [self requestThumbnailIfNeeded];
  } else {
    _imageView.image = nil;
  }
}

- (void)requestThumbnailIfNeeded
{
  if (!_visible || _requestPending || _imageView.image != nil || _mediaId.length == 0 || _relativePath.length == 0) return;
  _requestPending = YES;
  NSUInteger generation = ++_requestGeneration;
  NSString *mediaId = [_mediaId copy];
  NSString *relativePath = [_relativePath copy];
  NSString *folderGrant = [_folderGrant copy];
  NSString *folderPath = [_folderPath copy];
  NSString *fileGrant = [_fileGrant copy], *fileIdentity = [_fileIdentity copy];
  __weak RCTOrvexThumbnail *weakSelf = self;
  [[OrvexThumbnailCache sharedCache] requestMediaId:mediaId
                                       relativePath:relativePath
                                        folderGrant:folderGrant
                                         folderPath:folderPath
                                          fileGrant:fileGrant
                                       fileIdentity:fileIdentity
                                         completion:^(UIImage *image) {
    RCTOrvexThumbnail *strongSelf = weakSelf;
    if (strongSelf == nil || strongSelf->_requestGeneration != generation) return;
    strongSelf->_requestPending = NO;
    if (image == nil || !strongSelf->_visible) return;
    strongSelf->_imageView.image = image;
    if (strongSelf->_eventEmitter != nullptr) {
      auto emitter = std::dynamic_pointer_cast<const OrvexThumbnailEventEmitter>(strongSelf->_eventEmitter);
      if (emitter) emitter->onThumbnailReady({mediaId.UTF8String ?: ""});
    }
  }];
}

- (void)prepareForRecycle
{
  _requestGeneration += 1;
  _requestPending = NO;
  _visible = NO;
  _imageView.image = nil;
  _mediaId = nil;
  _relativePath = nil;
  _folderGrant = nil;
  _folderPath = nil;
  _fileGrant = nil;
  _fileIdentity = nil;
  [super prepareForRecycle];
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexThumbnailComponentDescriptor>();
}

@end

@interface RCTOrvexSymbol : RCTViewComponentView <RCTOrvexSymbolViewProtocol>
@end

@implementation RCTOrvexSymbol {
  UILabel *_glyphLabel;
}

- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexSymbolProps>();
    _props = defaultProps;
    self.backgroundColor = UIColor.clearColor;

    _glyphLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _glyphLabel.textAlignment = NSTextAlignmentCenter;
    _glyphLabel.adjustsFontSizeToFitWidth = NO;
    _glyphLabel.userInteractionEnabled = NO;
    _glyphLabel.accessibilityElementsHidden = YES;
    [self addSubview:_glyphLabel];
  }
  return self;
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &newProps = static_cast<const OrvexSymbolProps &>(*props);
  NSString *tintHex = [NSString stringWithUTF8String:newProps.tintHex.c_str()];
  const CGFloat pointSize = std::max(1, newProps.pointSize);
  const int32_t glyphCodePoint = newProps.glyphCodePoint;
  UIFont *materialIcons = [UIFont fontWithName:@"MaterialIcons-Regular" size:pointSize];
  NSString *glyph = nil;
  if (glyphCodePoint > 0 && glyphCodePoint <= 0xFFFF &&
      (glyphCodePoint < 0xD800 || glyphCodePoint > 0xDFFF)) {
    unichar character = (unichar)glyphCodePoint;
    glyph = [NSString stringWithCharacters:&character length:1];
  } else if (glyphCodePoint > 0xFFFF && glyphCodePoint <= 0x10FFFF) {
    // Some Flutter Material Icons use supplementary private-use code points
    // (for example view_list_rounded at U+F028A), which require a surrogate pair.
    uint32_t scalar = (uint32_t)glyphCodePoint - 0x10000;
    unichar characters[2] = {
      (unichar)(0xD800 + (scalar >> 10)),
      (unichar)(0xDC00 + (scalar & 0x3FF)),
    };
    glyph = [NSString stringWithCharacters:characters length:2];
  }
  if (materialIcons != nil && glyph != nil) {
    _glyphLabel.text = glyph;
    _glyphLabel.hidden = NO;
  } else {
    // Unknown icon names are blank rather than silently switching icon sets.
    _glyphLabel.text = @"";
    _glyphLabel.hidden = YES;
  }
  _glyphLabel.font = materialIcons;

  UIColor *parsed = OrvexParseColor(tintHex, nil);
  if (parsed == nil && tintHex.length == 6 && ![tintHex hasPrefix:@"#"]) {
    parsed = OrvexParseColor([@"#" stringByAppendingString:tintHex], nil);
  }
  _glyphLabel.textColor = parsed != nil ? parsed : UIColor.labelColor;
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  _glyphLabel.frame = self.bounds;
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexSymbolComponentDescriptor>();
}

@end

@interface OrvexFullscreenControlsContainer : UIView <OrvexGlassPresentationOwner>
@end

@implementation OrvexFullscreenControlsContainer

- (BOOL)orvexAllowsMountedGlass { return OrvexGlassViewOpacityReady(self, YES); }

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
  UIView *hit = [super hitTest:point withEvent:event];
  return hit == self ? nil : hit;
}

@end

// Ephemeral on-device presentation only. Never serializes pixels or media metadata.
@interface OrvexPortraitReturnProjection : NSObject
@property(nonatomic, strong) UIView *snapshot;
@property(nonatomic, weak) UIView *surface;
@property(nonatomic, weak) UIView *playerHost;
@property(nonatomic, weak) UIScrollView *scroll;
@property(nonatomic, weak) UIWindow *window;
@property(nonatomic, copy) NSString *revision;
@property(nonatomic) CGRect stageRect;
@property(nonatomic) CGRect snapshotRect;
@property(nonatomic) CGRect windowBounds;
@property(nonatomic) CGRect scrollRect;
@property(nonatomic) CGPoint offset;
@property(nonatomic) UIEdgeInsets insets;
@property(nonatomic) UIEdgeInsets adjustedInsets;
@property(nonatomic, strong) NSMapTable<UIImageView *, id> *images;
@property(nonatomic) NSUInteger imageCount;
+ (instancetype)capturePlayer:(UIView *)player;
- (BOOL)contentUnchanged;
- (BOOL)landingMatchesPlayer:(UIView *)player;
@end

static NSString *OrvexProjectionNativeID(UIView *view) {
  return [view isKindOfClass:RCTViewComponentView.class] ? ((RCTViewComponentView *)view).nativeId : nil;
}
static NSString *OrvexProjectionRevision(UIView *view) {
  NSString *identifier=OrvexProjectionNativeID(view);
  if([identifier hasPrefix:@"orvex-player-projection-model:"]) return identifier;
  NSString *found=nil;
  for(UIView *child in view.subviews) {
    NSString *revision=OrvexProjectionRevision(child);
    if(revision) { if(found) return @""; found=revision; }
  }
  return found;
}
static BOOL OrvexProjectionClose(CGFloat a,CGFloat b) { return std::isfinite(a)&&std::isfinite(b)&&fabs(a-b)<0.75; }
static BOOL OrvexProjectionRectClose(CGRect a,CGRect b) {
  return OrvexProjectionClose(a.origin.x,b.origin.x)&&OrvexProjectionClose(a.origin.y,b.origin.y)&&OrvexProjectionClose(a.size.width,b.size.width)&&OrvexProjectionClose(a.size.height,b.size.height);
}
static void OrvexProjectionImages(UIView *view,UIView *exclude,NSMapTable *images) {
  if(view==exclude) return;
  if([view isKindOfClass:UIImageView.class]) [images setObject:((UIImageView *)view).image ?: NSNull.null forKey:view];
  for(UIView *child in view.subviews) OrvexProjectionImages(child,exclude,images);
}
@implementation OrvexPortraitReturnProjection
+ (instancetype)capturePlayer:(UIView *)player {
  UIWindow *window=player.window;
  if(!window||window.windowScene.activationState!=UISceneActivationStateForegroundActive||
      window.windowScene.effectiveGeometry.interfaceOrientation!=UIInterfaceOrientationPortrait) return nil;
  UIView *surface=player.superview;
  while(surface && ![OrvexProjectionNativeID(surface) isEqual:@"orvex-player-projection-surface"]) surface=surface.superview;
  RCTScrollViewComponentView *component=[RCTScrollViewComponentView findScrollViewComponentViewForView:player];
  UIScrollView *scroll=component.scrollView;
  if(!surface||surface.window!=window||scroll.window!=window||
      ![OrvexProjectionNativeID(component) isEqual:@"orvex-player-projection-scroll"]||
      scroll.dragging||scroll.tracking||scroll.decelerating||scroll.zoomScale!=1) return nil;
  NSString *revision=OrvexProjectionRevision(surface);
  if(revision.length==0) return nil;
  CGRect stage=[player convertRect:player.bounds toView:window];
  CGRect scrollInWindow=[scroll convertRect:scroll.bounds toView:window];
  if(!OrvexProjectionRectClose(stage,stage)||stage.size.width<=0||stage.size.height<=0||
      !CGRectContainsRect(window.bounds,stage)||!CGRectContainsRect(scrollInWindow,stage)) return nil;
  CGRect stageInSurface=[player convertRect:player.bounds toView:surface];
  CGRect crop=CGRectMake(0,CGRectGetMaxY(stageInSurface),surface.bounds.size.width,surface.bounds.size.height-CGRectGetMaxY(stageInSurface));
  if(crop.size.width<=0||crop.size.height<=0||!CGRectContainsRect(surface.bounds,crop)||
      !CGRectContainsRect(window.bounds,[surface convertRect:crop toView:window])) return nil;
  // Cropping excludes the live VLC stage, controls and all unrelated app surfaces.
  UIView *snapshot=[surface resizableSnapshotViewFromRect:crop afterScreenUpdates:YES withCapInsets:UIEdgeInsetsZero];
  if(!snapshot) return nil;
  snapshot.userInteractionEnabled=NO; snapshot.accessibilityElementsHidden=YES;
  OrvexPortraitReturnProjection *result=[self new]; result.snapshot=snapshot; result.surface=surface; result.playerHost=player;
  result.scroll=scroll; result.window=window; result.revision=revision; result.stageRect=stage;
  result.snapshotRect=[surface convertRect:crop toView:window]; result.windowBounds=window.bounds;
  result.scrollRect=[scroll convertRect:scroll.bounds toView:window]; result.offset=scroll.contentOffset;
  result.insets=scroll.contentInset; result.adjustedInsets=scroll.adjustedContentInset;
  result.images=[NSMapTable weakToStrongObjectsMapTable]; OrvexProjectionImages(surface,player,result.images); result.imageCount=result.images.count;
  return result;
}
- (BOOL)contentUnchanged {
  if(!self.snapshot||!self.surface||!self.playerHost||![self.revision isEqual:OrvexProjectionRevision(self.surface)]) return NO;
  NSMapTable *current=[NSMapTable weakToStrongObjectsMapTable]; OrvexProjectionImages(self.surface,self.playerHost,current);
  if(current.count!=self.imageCount||self.images.count!=self.imageCount) return NO;
  for(UIImageView *view in self.images) if([current objectForKey:view]!=[self.images objectForKey:view]) return NO;
  return YES;
}
- (BOOL)landingMatchesPlayer:(UIView *)player {
  UIScrollView *scroll=self.scroll; UIWindow *window=self.window;
  if(![self contentUnchanged]||player!=self.playerHost||!window||player.window!=window||self.surface.window!=window||scroll.window!=window||
      window.windowScene.activationState!=UISceneActivationStateForegroundActive||window.windowScene.effectiveGeometry.interfaceOrientation!=UIInterfaceOrientationPortrait||
      scroll.dragging||scroll.tracking||scroll.decelerating||scroll.zoomScale!=1) return NO;
  return OrvexProjectionRectClose(window.bounds,self.windowBounds)&&OrvexProjectionRectClose([player convertRect:player.bounds toView:window],self.stageRect)&&
      OrvexProjectionRectClose([scroll convertRect:scroll.bounds toView:window],self.scrollRect)&&
      OrvexProjectionClose(scroll.contentOffset.x,self.offset.x)&&OrvexProjectionClose(scroll.contentOffset.y,self.offset.y)&&
      UIEdgeInsetsEqualToEdgeInsets(scroll.contentInset,self.insets)&&UIEdgeInsetsEqualToEdgeInsets(scroll.adjustedContentInset,self.adjustedInsets);
}
@end

@interface OrvexFullscreenViewController : UIViewController
@property(nonatomic, copy) dispatch_block_t layoutDidChange;
@property(nonatomic, copy) dispatch_block_t episodePickerEscapeHandler;
@property(nonatomic) UIInterfaceOrientationMask orientationMask;
@property(nonatomic) UIInterfaceOrientation entryOrientation;
@property(nonatomic, copy) dispatch_block_t rotationCompletion;
@property(nonatomic, copy) void (^portraitReturnRotation)(CGSize,id<UIViewControllerTransitionCoordinator>);
@end

@implementation OrvexFullscreenViewController

- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)canBecomeFirstResponder { return YES; }
- (UIStatusBarAnimation)preferredStatusBarUpdateAnimation { return UIStatusBarAnimationFade; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
  return self.orientationMask ?: UIInterfaceOrientationMaskAllButUpsideDown;
}
- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation
{
  if (self.entryOrientation != UIInterfaceOrientationUnknown) return self.entryOrientation;
  return (UIInterfaceOrientation)[super preferredInterfaceOrientationForPresentation];
}
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator
{
  [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
  if (self.portraitReturnRotation) self.portraitReturnRotation(size,coordinator);
  __weak OrvexFullscreenViewController *weakSelf = self;
  [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
    if (weakSelf.rotationCompletion) weakSelf.rotationCompletion();
  }];
}
- (void)viewDidLayoutSubviews
{
  [super viewDidLayoutSubviews];
  if (self.layoutDidChange) self.layoutDidChange();
}

- (NSArray<UIKeyCommand *> *)keyCommands
{
  return @[ [UIKeyCommand keyCommandWithInput:UIKeyInputEscape modifierFlags:0 action:@selector(handleEpisodePickerEscape:)] ];
}

- (void)handleEpisodePickerEscape:(UIKeyCommand *)command
{
  if (self.episodePickerEscapeHandler) self.episodePickerEscapeHandler();
}

@end

@interface OrvexEpisodeBackdrop : UIView
@end
@implementation OrvexEpisodeBackdrop
+ (Class)layerClass { return CAGradientLayer.class; }
- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor,
                        (id)[UIColor colorWithWhite:0 alpha:0.7].CGColor];
    self.userInteractionEnabled = NO;
  }
  return self;
}
@end

@interface OrvexPlayerScrimView : UIView
- (instancetype)initWithTopAlpha:(CGFloat)topAlpha bottomAlpha:(CGFloat)bottomAlpha;
@end
@implementation OrvexPlayerScrimView
+ (Class)layerClass { return CAGradientLayer.class; }
- (instancetype)initWithTopAlpha:(CGFloat)topAlpha bottomAlpha:(CGFloat)bottomAlpha
{
  if (self = [super initWithFrame:CGRectZero]) {
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.colors = @[(id)[UIColor colorWithWhite:0 alpha:topAlpha].CGColor,
                        (id)[UIColor colorWithWhite:0 alpha:bottomAlpha].CGColor];
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
  }
  return self;
}
@end

@interface OrvexEpisodePickerCell : UICollectionViewCell
@property(nonatomic, strong) UIImageView *thumbnailView;
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic, strong) UILabel *currentLabel;
@property(nonatomic, strong) UILabel *episodeLabel;
@property(nonatomic, copy) NSString *representedMediaId;
- (void)configureWithTitle:(NSString *)title
              episodeLabel:(NSString *)episodeLabel
                  selected:(BOOL)selected
                    accent:(UIColor *)accent;
@end

@implementation OrvexEpisodePickerCell

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.contentView.clipsToBounds = NO;
    self.accessibilityTraits = UIAccessibilityTraitButton;

    _thumbnailView = [UIImageView new];
    _thumbnailView.translatesAutoresizingMaskIntoConstraints = NO;
    _thumbnailView.contentMode = UIViewContentModeScaleAspectFill;
    _thumbnailView.clipsToBounds = YES;
    _thumbnailView.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1.0];
    _thumbnailView.layer.cornerRadius = 10;
    _thumbnailView.layer.borderWidth = 0;
    [self.contentView addSubview:_thumbnailView];

    _titleLabel = [UILabel new];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _titleLabel.textColor = UIColor.whiteColor;
    _titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _titleLabel.numberOfLines = 1;
    _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.contentView addSubview:_titleLabel];

    _episodeLabel = [UILabel new];
    _episodeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _episodeLabel.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    _episodeLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    _episodeLabel.numberOfLines = 1;
    [self.contentView addSubview:_episodeLabel];

    _currentLabel = [UILabel new];
    _currentLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _currentLabel.text = @"  当前集  ";
    _currentLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
    _currentLabel.layer.cornerRadius = 5;
    _currentLabel.clipsToBounds = YES;
    _currentLabel.textColor = UIColor.whiteColor;
    _currentLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption2];
    _currentLabel.numberOfLines = 1;
    [self.contentView addSubview:_currentLabel];

    [NSLayoutConstraint activateConstraints:@[
      [_thumbnailView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
      [_thumbnailView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
      [_thumbnailView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
      [_thumbnailView.heightAnchor constraintEqualToAnchor:_thumbnailView.widthAnchor multiplier:9.0 / 16.0],
      [_titleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
      [_titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
      [_titleLabel.topAnchor constraintEqualToAnchor:_thumbnailView.bottomAnchor constant:6],
      [_episodeLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
      [_episodeLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
      [_episodeLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:3],
      [_currentLabel.leadingAnchor constraintEqualToAnchor:_thumbnailView.leadingAnchor constant:8],
      [_currentLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_thumbnailView.trailingAnchor constant:-8],
      [_currentLabel.bottomAnchor constraintEqualToAnchor:_thumbnailView.bottomAnchor constant:-6],
    ]];
  }
  return self;
}

- (void)configureWithTitle:(NSString *)title episodeLabel:(NSString *)episodeLabel selected:(BOOL)selected accent:(UIColor *)accent
{
  _titleLabel.text = title;
  _episodeLabel.text = episodeLabel;
  _currentLabel.hidden = !selected;
  _thumbnailView.layer.borderWidth = selected ? 2 : 0;
  _thumbnailView.layer.borderColor = accent.CGColor;
  self.accessibilityLabel = [@[title ?: @"", episodeLabel ?: @""] componentsJoinedByString:@"，"];
  self.accessibilityValue = selected ? @"当前集" : nil;
  self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
  self.isAccessibilityElement = YES;
}

- (void)prepareForReuse
{
  [super prepareForReuse];
  self.representedMediaId = nil;
  _thumbnailView.image = nil;
  _titleLabel.text = nil;
  _episodeLabel.text = nil;
  _currentLabel.hidden = YES;
}

@end

// A dedicated accessibility escape path without changing player or other popovers.
@interface OrvexSubtitlePopoverView : UIView
@property(nonatomic, copy) void (^onEscape)(void);
@end
@implementation OrvexSubtitlePopoverView
- (BOOL)accessibilityPerformEscape { if (!self.onEscape) return NO; self.onEscape(); return YES; }
@end

static NSString *OrvexFormatRateValue(float rate)
{
  double rounded = round((double)(rate > 0 ? rate : 1.0f) * 100.0) / 100.0;
  return [NSString stringWithFormat:@"%.3g", rounded];
}

// Dynamic long-press speed HUD with animated alternating double arrows and lock state.
@interface OrvexSpeedBoostHUD : UIView
- (void)updateSelectedIndex:(NSInteger)index lockArmed:(BOOL)lockArmed;
- (void)stopAnimations;
@end

@implementation OrvexSpeedBoostHUD {
  UIStackView *_pillStack;
  UILabel *_hintLabel;
  NSArray<NSNumber *> *_rates;
  NSMutableArray<UIView *> *_pills;
  NSMutableArray<UILabel *> *_rateLabels;
  NSMutableArray<UIView *> *_arrowContainers;
  NSMutableArray<UIImageView *> *_leftArrows;
  NSMutableArray<UIImageView *> *_rightArrows;
  NSInteger _activeIndex;
  BOOL _lockArmed;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (!(self = [super initWithFrame:frame])) return nil;
  self.userInteractionEnabled = NO;
  self.accessibilityElementsHidden = YES;
  _rates = @[@1.25, @1.5, @2.0, @3.0, @4.0];
  NSArray<NSString *> *labels = @[@"1.25x", @"1.5x", @"2.0x", @"3.0x", @"4.0x"];
  _pills = [NSMutableArray new];
  _rateLabels = [NSMutableArray new];
  _arrowContainers = [NSMutableArray new];
  _leftArrows = [NSMutableArray new];
  _rightArrows = [NSMutableArray new];
  _activeIndex = -1;

  _pillStack = [UIStackView new];
  _pillStack.translatesAutoresizingMaskIntoConstraints = NO;
  _pillStack.axis = UILayoutConstraintAxisHorizontal;
  _pillStack.alignment = UIStackViewAlignmentCenter;
  _pillStack.distribution = UIStackViewDistributionFill;
  _pillStack.spacing = 6;
  [self addSubview:_pillStack];

  UIImageSymbolConfiguration *arrowConfig = [UIImageSymbolConfiguration configurationWithPointSize:8.5 weight:UIImageSymbolWeightBold];
  UIImage *arrowImage = [UIImage systemImageNamed:@"play.fill" withConfiguration:arrowConfig];

  [labels enumerateObjectsUsingBlock:^(NSString *text, NSUInteger idx, BOOL *stop) {
    UIView *pill = [UIView new];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.layer.cornerRadius = 14;
    pill.clipsToBounds = YES;
    [pill.heightAnchor constraintEqualToConstant:28].active = YES;

    UIStackView *inner = [UIStackView new];
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    inner.axis = UILayoutConstraintAxisHorizontal;
    inner.alignment = UIStackViewAlignmentCenter;
    inner.spacing = 4;
    inner.layoutMarginsRelativeArrangement = YES;
    inner.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 10, 0, 10);
    [pill addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
      [inner.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor],
      [inner.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor],
      [inner.topAnchor constraintEqualToAnchor:pill.topAnchor],
      [inner.bottomAnchor constraintEqualToAnchor:pill.bottomAnchor],
    ]];

    UIStackView *arrowBox = [UIStackView new];
    arrowBox.axis = UILayoutConstraintAxisHorizontal;
    arrowBox.alignment = UIStackViewAlignmentCenter;
    arrowBox.spacing = 1;
    arrowBox.hidden = YES;

    UIImageView *leftArrow = [[UIImageView alloc] initWithImage:arrowImage];
    leftArrow.tintColor = UIColor.whiteColor;
    leftArrow.contentMode = UIViewContentModeScaleAspectFit;
    UIImageView *rightArrow = [[UIImageView alloc] initWithImage:arrowImage];
    rightArrow.tintColor = UIColor.whiteColor;
    rightArrow.contentMode = UIViewContentModeScaleAspectFit;
    [arrowBox addArrangedSubview:leftArrow];
    [arrowBox addArrangedSubview:rightArrow];

    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightMedium];
    label.textAlignment = NSTextAlignmentCenter;

    [inner addArrangedSubview:arrowBox];
    [inner addArrangedSubview:label];

    [_pillStack addArrangedSubview:pill];
    [_pills addObject:pill];
    [_rateLabels addObject:label];
    [_arrowContainers addObject:arrowBox];
    [_leftArrows addObject:leftArrow];
    [_rightArrows addObject:rightArrow];
  }];

  _hintLabel = [UILabel new];
  _hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
  _hintLabel.text = @"下滑锁定";
  _hintLabel.textColor = [UIColor colorWithWhite:0.96 alpha:0.92];
  _hintLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
  _hintLabel.textAlignment = NSTextAlignmentCenter;
  _hintLabel.layer.shadowColor = UIColor.blackColor.CGColor;
  _hintLabel.layer.shadowOpacity = 0.85;
  _hintLabel.layer.shadowRadius = 2.5;
  _hintLabel.layer.shadowOffset = CGSizeMake(0, 1);
  [self addSubview:_hintLabel];

  [NSLayoutConstraint activateConstraints:@[
    [_pillStack.topAnchor constraintEqualToAnchor:self.topAnchor],
    [_pillStack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
    [_pillStack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
    [_hintLabel.topAnchor constraintEqualToAnchor:_pillStack.bottomAnchor constant:6],
    [_hintLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
    [_hintLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
  ]];
  [self updateSelectedIndex:2 lockArmed:NO];
  return self;
}

- (void)applyArrowAnimationsAtIndex:(NSInteger)index
{
  for (NSUInteger i = 0; i < _pills.count; i++) {
    UIImageView *left = _leftArrows[i];
    UIImageView *right = _rightArrows[i];
    [left.layer removeAllAnimations];
    [right.layer removeAllAnimations];
    left.alpha = 1.0;
    right.alpha = 1.0;
  }
  if (index < 0 || index >= (NSInteger)_pills.count || UIAccessibilityIsReduceMotionEnabled()) return;
  CAKeyframeAnimation *leftAnim = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
  leftAnim.values = @[@1.0, @0.25, @0.25, @1.0];
  leftAnim.keyTimes = @[@0.0, @0.45, @0.55, @1.0];
  leftAnim.duration = 0.72;
  leftAnim.repeatCount = HUGE_VALF;
  leftAnim.removedOnCompletion = NO;
  [_leftArrows[index].layer addAnimation:leftAnim forKey:@"orvexSpeedPulseLeft"];

  CAKeyframeAnimation *rightAnim = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
  rightAnim.values = @[@0.25, @1.0, @1.0, @0.25];
  rightAnim.keyTimes = @[@0.0, @0.45, @0.55, @1.0];
  rightAnim.duration = 0.72;
  rightAnim.repeatCount = HUGE_VALF;
  rightAnim.removedOnCompletion = NO;
  [_rightArrows[index].layer addAnimation:rightAnim forKey:@"orvexSpeedPulseRight"];
}

- (void)stopAnimations
{
  for (NSUInteger i = 0; i < _pills.count; i++) {
    [_leftArrows[i].layer removeAllAnimations];
    [_rightArrows[i].layer removeAllAnimations];
    _leftArrows[i].alpha = 1.0;
    _rightArrows[i].alpha = 1.0;
  }
}

- (void)updateSelectedIndex:(NSInteger)index lockArmed:(BOOL)lockArmed
{
  NSInteger clamped = MAX(0, MIN((NSInteger)_pills.count - 1, index));
  BOOL indexChanged = (_activeIndex != clamped);
  _activeIndex = clamped;
  _lockArmed = lockArmed;
  for (NSUInteger i = 0; i < _pills.count; i++) {
    BOOL active = ((NSInteger)i == clamped);
    UIView *pill = _pills[i];
    UILabel *label = _rateLabels[i];
    _arrowContainers[i].hidden = !active;
    if (active) {
      pill.backgroundColor = lockArmed
          ? [UIColor colorWithRed:0.18 green:0.48 blue:0.96 alpha:0.86]
          : [UIColor colorWithWhite:0.95 alpha:0.34];
      pill.layer.borderWidth = 1.0;
      pill.layer.borderColor = lockArmed
          ? [UIColor colorWithWhite:1.0 alpha:0.5].CGColor
          : [UIColor colorWithWhite:1.0 alpha:0.32].CGColor;
      label.textColor = UIColor.whiteColor;
      label.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightSemibold];
    } else {
      pill.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.68];
      pill.layer.borderWidth = 0.5;
      pill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
      label.textColor = [UIColor colorWithWhite:0.92 alpha:0.9];
      label.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightMedium];
    }
  }
  double chosenRate = _rates[clamped].doubleValue;
  _hintLabel.text = lockArmed ? [NSString stringWithFormat:@"松手锁定 %.3gx", chosenRate] : @"下滑锁定";
  _hintLabel.textColor = lockArmed
      ? [UIColor colorWithRed:0.48 green:0.82 blue:1.0 alpha:1.0]
      : [UIColor colorWithWhite:0.96 alpha:0.92];
  _hintLabel.font = [UIFont systemFontOfSize:12 weight:lockArmed ? UIFontWeightSemibold : UIFontWeightMedium];
  if (indexChanged || _leftArrows[clamped].layer.animationKeys.count == 0) {
    [self applyArrowAnimationsAtIndex:clamped];
  }
  [self invalidateIntrinsicContentSize];
}

@end

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
// One relay per exact player. Do not expose the VLC 3 notification-shaped
// state selector to VLC 4, which invokes the same selector with an integer.
@interface OrvexModernProductionTransportRelay : NSObject <VLCMediaPlayerDelegate>
@property(nonatomic, copy) void (^onState)(VLCMediaPlayerState);
@property(nonatomic, copy) void (^onTime)(NSNotification *);
@property(nonatomic, copy) void (^onStopping)(VLCMediaPlayer *, VLCMedia *, VLCMediaPlayerStoppingReason);
@end
@implementation OrvexModernProductionTransportRelay
- (void)mediaPlayerStateChanged:(VLCMediaPlayerState)state { self.onState(state); }
- (void)mediaPlayerTimeChanged:(NSNotification *)notification { self.onTime(notification); }
- (void)mediaPlayer:(VLCMediaPlayer *)player stoppingMedia:(VLCMedia *)media reason:(VLCMediaPlayerStoppingReason)reason
{ self.onStopping(player, media, reason); }
@end
#endif
@interface RCTOrvexVLCPlayer : RCTViewComponentView <RCTOrvexVLCPlayerViewProtocol, UIDocumentPickerDelegate,
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  VLCMediaPlayerDelegate,
#endif
  VLCMediaDelegate, UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout, UIGestureRecognizerDelegate, UIColorPickerViewControllerDelegate>
@property (nonatomic, assign) BOOL portraitEdgeTransitionActive;
- (void)updateTouchGestureAvailability;
- (void)restoreBrightness;
- (void)cancelActiveGestureRestoringRate:(BOOL)restoreRate;
- (BOOL)gestureSessionIsCurrent;
- (void)startSystemVolumeObservation;
- (void)stopSystemVolumeObservation;
- (BOOL)systemVolumeAvailable;
- (BOOL)phoneVolumeObservationAllowed;
- (BOOL)phoneGestureBlocked;
- (void)phoneAudioInterrupted:(NSNotification *)notification;
- (UIScreen *)currentDisplayScreen;
- (void)ensureSystemVolumeViewAttached;
- (BOOL)setSystemVolumePercent:(double)percent;
- (BOOL)setDisplayBrightnessPercent:(double)percent;
- (void)emitDisplayLevels;
- (void)emitDisplayLevelChanged:(NSString *)controlType value:(NSString *)value;
- (void)handleGesturePan:(UIPanGestureRecognizer *)recognizer;
- (void)handleGestureDoubleTap:(UITapGestureRecognizer *)recognizer;
- (void)handleGestureLongPress:(UILongPressGestureRecognizer *)recognizer;
- (void)handleInlineVideoTap:(UITapGestureRecognizer *)recognizer;
- (void)showGestureFeedback:(NSString *)text persistent:(BOOL)persistent;
- (void)layoutGestureFeedback;
- (NSString *)togglePlaybackWithRequestedAction;
- (void)showInlineControlsAndScheduleHide;
- (void)hideInlineControlsIfPlaying;
- (void)setPortraitControlsVisible:(BOOL)visible;
- (BOOL)usesPortraitChrome;
- (void)updatePortraitPersistentChrome;
- (void)requestPortraitClose;
- (void)requestPortraitSettings;
- (NSString *)portraitEdgeCloseIdentity;
- (void)requestPortraitEdgeCloseWithIdentity:(NSString *)identity;
- (BOOL)portraitEdgeShouldPrecedeGesture:(UIGestureRecognizer *)gesture;
- (void)showVolumeFeedback:(NSString *)text;
- (void)hideVolumeFeedback;
- (void)layoutVolumeFeedback;
#if ORVEX_CANONICAL_ASS_MANUAL
- (void)refreshCanonicalPictureInPictureButton;
- (void)requestCanonicalPictureInPicture;
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
- (void)refreshNativePiPButton;
- (void)handleNativePiPStateChangedReady:(BOOL)ready active:(BOOL)active;
- (void)requestNativePictureInPicture;
#endif
@end

@implementation RCTOrvexVLCPlayer {
#if ORVEX_CANONICAL_ASS_SEEK
  OrvexCanonicalASSSeek *_canonicalASSSeek;
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  OrvexModernProductionTransportRelay *_modernTransportRelay;
  NSNumber *_modernPendingSubtitleTarget;
  CFTimeInterval _modernPendingSubtitleReadbackNotBefore;
  NSString *_modernRememberedSubtitleRequest;
  __weak VLCMediaPlayer *_modernPendingSubtitlePlayer;
  __weak VLCMedia *_modernPendingSubtitleMedia;
#endif
  UIView *_videoView;
#if ORVEX_CANONICAL_ASS_MANUAL
  UIVisualEffectView *_canonicalPiPGlass;
  UIButton *_canonicalPiPButton;
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
  UIVisualEffectView *_pipGlass;
  UIButton *_pipButton;
  BOOL _pipLastObservedPlaying;
  BOOL _nativePiPWasActive;
#endif
  UILabel *_titleLabel;
  OrvexLandscapeStatus *_landscapeStatus;
  NSString *_displayTitle;
  UIButton *_pickButton;
  UIButton *_playButton;
  UISlider *_timeline;
  UILabel *_timeLabel;
  VLCMediaPlayer *_player;
  NSString *_mediaId;
  NSString *_relativePath;
  OrvexFolderScope *_folderPlaybackScope;
  NSUInteger _sourceOpenRequest;
  NSString *_sessionId;
  NSString *_mediaName;
  NSTimer *_progressTimer;
  BOOL _isSeeking;
  BOOL _isImporting;
  BOOL _startPositionApplied;
  BOOL _resumeRestoreFailed;
  BOOL _naturalEndReached;
  BOOL _playbackErrorObserved;
  NSInteger _endedReplayPositionMs;
  BOOL _resumeManualAwaitingTime;
  NSTimeInterval _resumeManualSubmittedAt;
  NSUInteger _resumeSeekAttempts;
  int _resumeTargetMs;
  NSTimeInterval _resumeRestoreStartedAt;
  NSTimeInterval _resumeLastAttemptAt;
  NSTimeInterval _resumePausedAt;
  NSUInteger _viewGeneration;
  int _startPositionMs;
  NSTimeInterval _lastProgressEvent;
  BOOL _reduceTransparency;
  UIColor *_opaqueControlColor;
  BOOL _touchGesturesEnabled;
  BOOL _playerVisible;
  BOOL _portraitChrome;
  BOOL _portraitSettingsOpen;
  UIVisualEffectView *_portraitReturnGlass;
  UIVisualEffectView *_portraitMoreGlass;
  UIButton *_portraitMoreButton;
  UIView *_portraitProgressTrack;
  UIView *_portraitProgressFill;
  AVAudioSession *_audioSession;
  MPVolumeView *_systemVolumeView;
  UILabel *_volumeFeedbackLabel;
  NSTimer *_volumeFeedbackTimer;
  NSTimeInterval _ignoreVolumeFeedbackUntil;
  BOOL _observingSystemVolume;
  id _volumeRouteObserver;
  BOOL _brightnessAvailable;
  UIScreen *_brightnessScreen;
  CGFloat _originalBrightness;
  BOOL _hasOriginalBrightness;
  UIPanGestureRecognizer *_gesturePanRecognizer;
  UITapGestureRecognizer *_gestureDoubleTapRecognizer;
  UILongPressGestureRecognizer *_gestureLongPressRecognizer;
  OrvexTransportFeedbackPolicy _tapFeedbackPolicy;
  UILabel *_tapFeedbackLabel;
  NSTimer *_tapFeedbackTimer;
  BOOL _phonePauseRequested;
  BOOL _phoneAudioInterrupted;
  NSTimeInterval _volumeRouteFeedbackUntil;
  NSUInteger _volumeObservationEpoch;
  NSUInteger _volumeHUDGeneration;
  CGSize _gestureLayoutSize;
  BOOL _gestureLongPressActive;
  BOOL _gestureTemporaryRateActive;
  float _gestureRestoreRate;
  OrvexSpeedBoostHUD *_speedBoostHUD;
  CGPoint _gestureLongPressStartPoint;
  NSInteger _gestureSpeedBaseIndex;
  NSInteger _gestureSpeedCurrentIndex;
  BOOL _gestureSpeedLockArmed;
  NSUInteger _avResyncGeneration;
  UISelectionFeedbackGenerator *_speedSelectionFeedback;
  NSInteger _gestureAxis;
  CGPoint _gestureStartPoint;
  NSString *_gestureSessionId;
  NSUInteger _gestureViewGeneration;
  NSInteger _gestureStartTimeMs;
  NSInteger _gesturePendingTimeMs;
  float _gestureStartVolume;
  double _gestureCurrentLevel;
  CGFloat _gestureStartBrightness;
  UILabel *_gestureFeedbackLabel;
  NSTimer *_gestureFeedbackTimer;
  NSString *_gestureVolumeType;
  UIVisualEffectView *_pickGlass;
  UIVisualEffectView *_playGlass;
  UIButton *_fullscreenButton;
  UIVisualEffectView *_fullscreenGlass;
  UIButton *_episodesButton;
  UIVisualEffectView *_episodesGlass;
  UIView *_controlsContainer;
  UIView *_topScrimView;
  UIView *_bottomScrimView;
  UILabel *_durationLabel;
  UILabel *_seekTargetLabel;
  NSNumber *_pausedSeekTargetMs;
  UIVisualEffectView *_previousGlass;
  UIVisualEffectView *_nextGlass;
  UIVisualEffectView *_backGlass;
  UIVisualEffectView *_forwardGlass;
  UIVisualEffectView *_speedGlass;
  UIVisualEffectView *_subtitleGlass;
  UIVisualEffectView *_audioGlass;
  UIVisualEffectView *_settingsGlass;
  UIVisualEffectView *_fitGlass;
  UIButton *_previousButton;
  UIButton *_nextButton;
  UIButton *_speedButton;
  UIVisualEffectView *_lockGlass;
  UIButton *_lockButton;
  BOOL _controlsLocked;
  UIView *_controlPopover;
  UIVisualEffectView *_controlPopoverGlass;
  UIVisualEffectView *_subtitleChildGlass;
  NSString *_controlPopoverKind;
  CGSize _controlPopoverHostSize;
  NSArray<UIVisualEffectView *> *_overlayGlasses;
  BOOL _flatFullscreenControls;
  OrvexFullscreenViewController *_fullscreenController;
  NSArray<NSLayoutConstraint *> *_fullscreenConstraints;
  UITapGestureRecognizer *_fullscreenTapRecognizer;
  UITapGestureRecognizer *_inlineTapRecognizer;
  NSTimer *_fullscreenHideTimer;
  UIInterfaceOrientation _orientationBeforeFullscreen;
  BOOL _isFullscreen;
  BOOL _isExitingFullscreen;
  BOOL _fullscreenExitPending;
  BOOL _fullscreenPresented;
  BOOL _fullscreenAnnounced;
  BOOL _portraitFullscreenTransition;
  OrvexPortraitReturnProjection *_portraitReturnProjection;
  NSString *_portraitReturnSession;
  NSUInteger _portraitReturnGeneration;
  NSUInteger _portraitReturnAttempt;
  UIView *_portraitReturnCover;
  dispatch_block_t _portraitReturnAbort;
  BOOL _portraitReturnAwaitingUIKit;
  CGSize _lastFullscreenVideoSize;
  NSUInteger _fullscreenControlsAnimationGeneration;
  NSString *_episodeQueueJSON;
  NSString *_episodeQueueSessionId;
  NSArray<NSDictionary<NSString *, id> *> *_episodeQueueItems;
  NSInteger _episodeQueueCurrentIndex;
  UIColor *_episodeAccentColor;
  UIView *_episodePickerOverlay;
  UICollectionView *_episodePickerCollectionView;
  UIButton *_episodePickerCloseButton;
  NSUInteger _episodePickerRevision;
  NSMutableSet<NSString *> *_episodeThumbnailRequests;
  NSString *_episodePickerSessionId;
  NSUInteger _episodePickerViewGeneration;
  float _preferredRate;
  NSString *_preferredFit;
  NSString *_currentFit;
  NSString *_lastControlCommand;
  NSInteger _lastControlRequestId;
  NSString *_lastTracksJSON;
  NSString *_activeControlType;
  int _defaultAudioTrackIndex;
  int _defaultSubtitleTrackIndex;
  BOOL _audioTracksReady;
  BOOL _subtitleTracksReady;
  BOOL _audioDefaultCaptured;
  BOOL _subtitleDefaultCaptured;
  OrvexDocumentPickerPurpose _documentPickerPurpose;
  UIDocumentPickerViewController *_subtitleDocumentPicker;
  NSHashTable<UIDocumentPickerViewController *> *_cancelledSubtitlePickers;
  NSString *_pendingSubtitleRequestId;
  NSString *_pendingSubtitleSessionId;
  NSUInteger _pendingSubtitleGeneration;
  NSURL *_externalSubtitleDirectoryURL;
  NSString *_externalSubtitleSessionFolderName;
  NSMutableArray<NSURL *> *_externalSubtitleURLs;
  NSString *_subtitlePanelPage;
  NSString *_subtitleDirectoryToken;
  NSString *_subtitleDirectoryStatus;
  NSArray<NSDictionary *> *_subtitleDirectoryItems;
  NSMutableDictionary<NSString *, NSNumber *> *_subtitleDirectoryTracks;
  BOOL _subtitleDirectoryScanned;
  BOOL _subtitleSmartMatching;
  BOOL _subtitleManualIntent;
  NSUInteger _subtitleIntentRevision;
  NSUInteger _pendingSubtitleIntent;
  NSString *_pendingSubtitleCandidate;
  int _pendingSubtitlePreviousTrack;
  BOOL _pendingSubtitleApplied;
  BOOL _pendingSubtitleRegistered;
  BOOL _subtitleDirectoryQuarantined;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  OrvexModernProductionMediaParse *_modernSubtitleParse;
  OrvexModernProductionTracks *_modernProductionTracks;
  OrvexModernProductionTrackCommands *_modernProductionTrackCommands;
#endif
  BOOL _subtitleParseRequested;
  NSUInteger _subtitleParseAttempts;
  NSTimeInterval _subtitleParseRetryAfter;
  NSTimeInterval _subtitleParseStartedAt;
  BOOL _subtitlePlaybackPaused;
  NSString *_subtitleMemoryKey;
  NSString *_subtitleMemoryWarning;
  NSDictionary *_subtitleRestoreRecord;
  BOOL _subtitleRestorePending;
  BOOL _subtitleInventoryResolved;
  NSArray<NSDictionary *> *_embeddedSubtitleTracks;
  NSMutableDictionary<NSNumber *, NSDictionary *> *_subtitleTrackFiles;
  BOOL _pendingSubtitleRemember;
  BOOL _pendingSubtitleRestore;
  NSURL *_pendingSubtitleFileURL;
  NSArray *_pendingSubtitleBaseline;
  NSString *_pendingSubtitleFileName;
  NSString *_pendingSubtitleRoute;
  NSString *_aiSubtitleStatusNotice;
  NSInteger _subtitleSlotIndex;
  NSInteger _pendingSubtitleSlotIndex;
  NSNumber *_primarySubtitleToken;
  NSNumber *_secondarySubtitleToken;
  NSArray<NSNumber *> *_lastSyncedObservedSubtitles;
  float _subtitleFontScale;
  NSString *_onlineSubtitleQuery;
  NSString *_onlineSubtitleStatus;
  NSArray<NSDictionary *> *_onlineSubtitleItems;
  NSMutableDictionary<NSString *, NSNumber *> *_onlineSubtitleTracks;
  NSString *_pendingOnlineSubtitleId;
  BOOL _onlineSubtitleSearched;
  BOOL _onlineSubtitleSearching;
  BOOL _onlineSubtitleDownloading;
  NSUInteger _onlineSubtitleSearchGeneration;
  NSUInteger _onlineSubtitleDownloadGeneration;
  NSNumber *_lastEnabledPrimaryToken;
  NSNumber *_lastEnabledSecondaryToken;
  BOOL _pickingOutlineColor;
  NSDictionary *_lastOpenMemoryScope;
  NSUInteger _subtitleStyleReloadGeneration;
  UIButton *_skipIntroButton;
  NSInteger _skipIntroTargetMs;
  BOOL _skipIntroTriggersNext;
  BOOL _skipIntroDismissedForSession;
  BOOL _skipIntroStartedNearBeginning;
  BOOL _skipIntroFallbackShown;
  BOOL _skipIntroActiveIsFallback;
  NSInteger _skipIntroShownChapterIndex;
  NSTimeInterval _skipIntroAutoHideDeadline;
  NSString *_skipIntroBaseTitle;
  OrvexScrubPreviewView *_scrubPreviewView;
  OrvexScrubPreviewEngine *_scrubPreviewEngine;
  OrvexSleepTimerMode _sleepTimerMode;
  NSInteger _sleepTimerMinutes;
  NSTimeInterval _sleepTimerDeadline;
  BOOL _detachedDrawableForBackground;
  BOOL _pausedForBackground;
  NSTimeInterval _lastNowPlayingUpdateAt;
  __weak VLCMediaPlayer *_cachedChapterPlayer;
  __weak VLCMedia *_cachedChapterMedia;
  NSArray<OrvexChapterInfo *> *_cachedChapters;
  NSTimeInterval _lastChapterScanAt;

}

- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexVLCPlayerProps>();
    _props = defaultProps;
    _preferredFit = @"full";
    _currentFit = @"full";
    _subtitleFontScale = OrvexSubtitleStyleLoad().fontScale;
    _touchGesturesEnabled = YES;
    _playerVisible = YES;
    _audioSession = AVAudioSession.sharedInstance;
    OrvexTestDiagnostic(@"player_host_created");
    _gestureAxis = OrvexGestureAxisUndecided;
    _episodeQueueItems = @[];
    _episodeQueueCurrentIndex = -1;
    _episodeAccentColor = OrvexColorFromHex(@"#366DC2");
    _episodeThumbnailRequests = [NSMutableSet new];
    _cancelledSubtitlePickers = [NSHashTable weakObjectsHashTable];
    self.backgroundColor = UIColor.blackColor;
    self.clipsToBounds = YES;

#if ORVEX_CANONICAL_ASS_DRAWABLE
    _videoView = [[OrvexCanonicalASSDrawable alloc] initWithFrame:CGRectZero];
#elif ORVEX_NATIVE_PIP_DRAWABLE
    OrvexNativePiPDrawable *pipDrawable = [[OrvexNativePiPDrawable alloc] initWithFrame:CGRectZero];
    __weak RCTOrvexVLCPlayer *weakPiPViewHost = self;
    pipDrawable.onPiPStateChanged = ^(BOOL ready, BOOL active) {
      dispatch_async(dispatch_get_main_queue(), ^{
        [weakPiPViewHost handleNativePiPStateChangedReady:ready active:active];
      });
    };
    _videoView = pipDrawable;
#else
    _videoView = [[UIView alloc] initWithFrame:CGRectZero];
#endif
    _videoView.backgroundColor = UIColor.blackColor;
    _videoView.userInteractionEnabled = YES;
    [self addSubview:_videoView];

    _inlineTapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleInlineVideoTap:)];
    _inlineTapRecognizer.cancelsTouchesInView = NO;
    _inlineTapRecognizer.delegate = self;
    [_videoView addGestureRecognizer:_inlineTapRecognizer];
    _gestureDoubleTapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleGestureDoubleTap:)];
    _gestureDoubleTapRecognizer.numberOfTapsRequired = 2;
    _gestureDoubleTapRecognizer.cancelsTouchesInView = NO;
    _gestureDoubleTapRecognizer.delegate = self;
    [_videoView addGestureRecognizer:_gestureDoubleTapRecognizer];
    [_inlineTapRecognizer requireGestureRecognizerToFail:_gestureDoubleTapRecognizer];
    _gesturePanRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleGesturePan:)];
    _gesturePanRecognizer.maximumNumberOfTouches = 1;
    _gesturePanRecognizer.cancelsTouchesInView = NO;
    _gesturePanRecognizer.delegate = self;
    [_videoView addGestureRecognizer:_gesturePanRecognizer];
    _gestureLongPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleGestureLongPress:)];
    _gestureLongPressRecognizer.minimumPressDuration = 0.5;
    _gestureLongPressRecognizer.cancelsTouchesInView = NO;
    _gestureLongPressRecognizer.delegate = self;
    [_videoView addGestureRecognizer:_gestureLongPressRecognizer];

    [self createPlayerForCurrentSession];

    [self buildControls];
    [self startProgressTimerIfNeeded];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(phoneAudioInterrupted:)
                   name:AVAudioSessionInterruptionNotification object:_audioSession];
    [center addObserver:self selector:@selector(fullscreenWillResignActive)
                   name:UIApplicationWillResignActiveNotification object:nil];
    [center addObserver:self selector:@selector(subtitleTransparencyChanged:)
                   name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(fullscreenDidBecomeActive)
                   name:UIApplicationDidBecomeActiveNotification object:nil];
    [center addObserver:self selector:@selector(playerDidEnterBackground)
                   name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:self selector:@selector(playerWillEnterForeground)
                   name:UIApplicationWillEnterForegroundNotification object:nil];
    [center addObserver:self selector:@selector(aiSubtitleStateDidChange:)
                   name:OrvexAISubtitleBridge.jobStateChangedNotification object:nil];
    [center addObserver:self selector:@selector(aiSubtitleStateDidChange:)
                   name:OrvexAISubtitleBridge.modelStateChangedNotification object:nil];
  }
  return self;
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  // Fabric may pass an empty oldProps shared_ptr on the first mount. Prefer
  // that snapshot when present, otherwise compare against the cached/default
  // props captured before the superclass installs the new props.
  Props::Shared previousPropsSnapshot = oldProps ? oldProps : _props;
  if (!previousPropsSnapshot) {
    static const auto fallbackProps = std::make_shared<const OrvexVLCPlayerProps>();
    previousPropsSnapshot = fallbackProps;
  }
  [super updateProps:props oldProps:oldProps];
  const auto &newProps = static_cast<const OrvexVLCPlayerProps &>(*props);
  const auto &previousProps = static_cast<const OrvexVLCPlayerProps &>(*previousPropsSnapshot);
  // Metadata-only changes must never reopen the source or reset playback.
  _displayTitle = [NSString stringWithUTF8String:newProps.displayTitle.c_str()];
  _landscapeStatus.displayTitle = _displayTitle.length > 0 ? _displayTitle : _mediaName;
  const BOOL preferredRateChanged = fabs(newProps.preferredRate - previousProps.preferredRate) > 0.001;
  const BOOL preferredFitChanged = newProps.preferredFit != previousProps.preferredFit;
  const BOOL sourceChanged = newProps.sourcePath != previousProps.sourcePath ||
      newProps.sourceFolderGrant != previousProps.sourceFolderGrant ||
      newProps.sourceFolderPath != previousProps.sourceFolderPath ||
      newProps.sourceFolderRootId != previousProps.sourceFolderRootId ||
      newProps.sourceFolderEntryId != previousProps.sourceFolderEntryId ||
      newProps.sourceFileGrant != previousProps.sourceFileGrant ||
      newProps.sourceFileIdentity != previousProps.sourceFileIdentity ||
      newProps.sessionId != previousProps.sessionId ||
      newProps.startPositionMs != previousProps.startPositionMs;
  if(sourceChanged) _sourceOpenRequest += 1;
  if(sourceChanged) [self invalidateSubtitleDirectoryContext:YES];
  _reduceTransparency = newProps.reduceTransparency;
  BOOL wasPlayerVisible = _playerVisible;
  _playerVisible = newProps.playerVisible;
  if (!_playerVisible) _landscapeStatus.enabled = NO;
  BOOL portraitChanged = _portraitChrome != newProps.portraitChrome;
  BOOL portraitSettingsChanged = _portraitSettingsOpen != newProps.portraitSettingsOpen;
  _portraitChrome = newProps.portraitChrome;
  _portraitSettingsOpen = newProps.portraitSettingsOpen;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && portraitSettingsChanged && _portraitSettingsOpen) {
    [self resetTapTransportFeedback];
    [self cancelActiveGestureRestoringRate:YES];
    [self hideVolumeFeedback];
  }
  if (portraitChanged || portraitSettingsChanged || (_portraitChrome && wasPlayerVisible != _playerVisible)) {
    [self showInlineControlsAndScheduleHide];
    [self setNeedsLayout];
  }
  _touchGesturesEnabled = newProps.touchGestures;
  [self updateTouchGestureAvailability];
  if (wasPlayerVisible && !_playerVisible) {
    [self resetTapTransportFeedback];
    [self restoreBrightness];
    [self cancelActiveGestureRestoringRate:YES];
    [self stopSystemVolumeObservation];
    [self hideVolumeFeedback];
    _skipIntroButton.hidden = YES;
  } else if (!wasPlayerVisible && _playerVisible && _player.media != nil) {
    [self startSystemVolumeObservation];
    [self emitDisplayLevels];
  }
  _preferredRate = newProps.preferredRate > 0 ? newProps.preferredRate : 1.0f;
  _preferredFit = newProps.preferredFit.empty()
      ? @"full"
      : [NSString stringWithUTF8String:newProps.preferredFit.c_str()];
  NSString *controlCommand = newProps.controlCommand.empty()
      ? @""
      : [NSString stringWithUTF8String:newProps.controlCommand.c_str()];
  NSString *opaqueColor = [NSString stringWithUTF8String:newProps.opaqueColor.c_str()];
  _opaqueControlColor = OrvexColorFromHex(opaqueColor);
  NSString *episodeAccentColor = [NSString stringWithUTF8String:newProps.episodeAccentColor.c_str()];
  if (episodeAccentColor.length > 0) _episodeAccentColor = OrvexColorFromHex(episodeAccentColor);
  NSString *episodeQueueJSON = [NSString stringWithUTF8String:newProps.episodeQueueJson.c_str()];
  if (![_episodeQueueJSON isEqualToString:episodeQueueJSON]) {
    _episodeQueueJSON = [episodeQueueJSON copy];
    [self updateEpisodeQueueFromJSON:episodeQueueJSON];
  }
  [self updateControlGlassEffects];
  if (newProps.sourcePath != previousProps.sourcePath ||
      newProps.sourceFolderGrant != previousProps.sourceFolderGrant ||
      newProps.sourceFolderPath != previousProps.sourceFolderPath ||
      newProps.sourceFolderRootId != previousProps.sourceFolderRootId ||
      newProps.sourceFolderEntryId != previousProps.sourceFolderEntryId ||
      newProps.sourceFileGrant != previousProps.sourceFileGrant ||
      newProps.sourceFileIdentity != previousProps.sourceFileIdentity ||
      newProps.sessionId != previousProps.sessionId ||
      newProps.startPositionMs != previousProps.startPositionMs) {
    if (!newProps.sourcePath.empty()) {
      NSString *path = [NSString stringWithUTF8String:newProps.sourcePath.c_str()];
      NSString *mediaId = newProps.sourceMediaId.empty()
          ? @""
          : [NSString stringWithUTF8String:newProps.sourceMediaId.c_str()];
      NSString *sessionId = newProps.sessionId.empty()
          ? NSUUID.UUID.UUIDString.lowercaseString
          : [NSString stringWithUTF8String:newProps.sessionId.c_str()];
      NSString *folderGrant = newProps.sourceFolderGrant.empty()
          ? @""
          : [NSString stringWithUTF8String:newProps.sourceFolderGrant.c_str()];
      NSString *folderPath = newProps.sourceFolderPath.empty()
          ? @""
          : [NSString stringWithUTF8String:newProps.sourceFolderPath.c_str()];
      [self openRelativePath:path
                    mediaId:mediaId
                  sessionId:sessionId
             startPositionMs:newProps.startPositionMs
                 folderGrant:folderGrant
                  folderPath:folderPath
                   fileGrant:[NSString stringWithUTF8String:newProps.sourceFileGrant.c_str()]
                fileIdentity:[NSString stringWithUTF8String:newProps.sourceFileIdentity.c_str()]
                folderRootId:[NSString stringWithUTF8String:newProps.sourceFolderRootId.c_str()]
               folderEntryId:[NSString stringWithUTF8String:newProps.sourceFolderEntryId.c_str()]];
    }
  }
  [self updateEpisodePickerButton];
  if (![controlCommand isEqualToString:_lastControlCommand]) {
    _lastControlCommand = [controlCommand copy];
    [self applyControlCommand:controlCommand];
  }
  if (!sourceChanged && _player.media != nil && (preferredRateChanged || preferredFitChanged)) {
    NSUInteger generation = _viewGeneration;
    NSString *sessionId = [_sessionId copy];
    dispatch_async(dispatch_get_main_queue(), ^{
      if (generation != self->_viewGeneration || ![sessionId isEqualToString:self->_sessionId] || self->_player.media == nil) return;
      if (preferredRateChanged) {
        self->_activeControlType = @"rate";
        if (fabs(self->_player.rate - self->_preferredRate) > 0.01f) {
          self->_player.rate = self->_preferredRate;
        }
        float actualRate = self->_player.rate;
        BOOL applied = fabs(actualRate - self->_preferredRate) <= 0.01;
        [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                     requestId:@"" value:OrvexFormatRateValue(actualRate)
                         error:applied ? nil : @"VLC 未应用保存的播放速度"];
      }
      if (preferredFitChanged) {
        self->_activeControlType = @"fit";
        self->_currentFit = self->_preferredFit;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      [self updateNowPlayingInfo];
#endif
        BOOL applied = [self applyFit:self->_preferredFit requestId:nil];
        [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                     requestId:@"" value:self->_preferredFit
                         error:applied ? nil : @"VLC 未应用保存的画面适配"];
      }
    });
  }
}

- (void)updateTouchGestureAvailability
{
  BOOL active = _playerVisible && _player.media != nil && !_controlsLocked;
  _inlineTapRecognizer.enabled = _playerVisible && !_isFullscreen;
  _gestureDoubleTapRecognizer.enabled = active && _touchGesturesEnabled;
  _gesturePanRecognizer.enabled = active && _touchGesturesEnabled;
  _gestureLongPressRecognizer.enabled = active && _touchGesturesEnabled;
  _fullscreenTapRecognizer.enabled = _playerVisible && _isFullscreen;
  _videoView.userInteractionEnabled = YES;
  if (!_touchGesturesEnabled || !_playerVisible) {
    [self cancelActiveGestureRestoringRate:YES];
  }
}

- (void)handleInlineVideoTap:(UITapGestureRecognizer *)recognizer
{
  if (recognizer.state != UIGestureRecognizerStateRecognized || !_playerVisible || _isFullscreen ||
      _episodePickerOverlay != nil || _controlPopover != nil || _portraitSettingsOpen) return;
  [self resetTapTransportFeedback];
  if ([self usesPortraitChrome] && (!_player.isPlaying || _isSeeking)) {
    [self showInlineControlsAndScheduleHide];
    return;
  }
  if ([self usesPortraitChrome] ? _controlsContainer.hidden : _controlsContainer.alpha < 0.05) {
    [self showInlineControlsAndScheduleHide];
  } else {
    [_fullscreenHideTimer invalidate];
    _fullscreenHideTimer = nil;
    if ([self usesPortraitChrome]) {
      [self setPortraitControlsVisible:NO];
    } else {
      _controlsContainer.userInteractionEnabled = NO;
      _controlsContainer.accessibilityElementsHidden = YES;
      _fullscreenControlsAnimationGeneration += 1;
      [UIView animateWithDuration:0.2 animations:^{ self->_controlsContainer.alpha = 0; }];
    }
    [self updatePortraitPersistentChrome];
  }
}

- (void)handleGestureDoubleTap:(UITapGestureRecognizer *)recognizer
{
  if (recognizer.state != UIGestureRecognizerStateRecognized || !_touchGesturesEnabled ||
      !_playerVisible || _player == nil || _player.media == nil) return;
  if ([self phoneGestureBlocked]) return;
  UIEdgeInsets safe = _videoView.safeAreaInsets;
  // The recognizer belongs to the drawable video view. Controls are sibling
  // overlays with their own UIKit hit targets, so only their actual buttons
  // intercept touches; do not reserve the lock's entire vertical column.
  const int direction = OrvexReachableDoubleTap([recognizer locationInView:_videoView].x,
      CGRectGetWidth(_videoView.bounds), safe.left, safe.right,
      UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone);
  if (direction == 2) return; // Reserved system/navigation gutter, not play/pause.
  if (direction != 0) {
    if ((_naturalEndReached || _player.isSeekable) && _player.media.length.intValue > 0) {
      [self skipBy:direction * 10000];
      [self showGestureFeedback:direction < 0 ? @"后退 10 秒" : @"前进 10 秒" persistent:NO];
    }
    return;
  }
  BOOL phone = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone;
  if (phone) {
    [self cancelActiveGestureRestoringRate:YES];
    _tapFeedbackPolicy.begin();
    [_fullscreenHideTimer invalidate]; _fullscreenHideTimer = nil;
    // Freeze only the controls' current presentation; an old fade completion must
    // not undo the visibility the user saw before the double tap.
    if ([self usesPortraitChrome]) {
      // Double tap preserves the user's semantic visibility, not a stale fade.
      [self setPortraitControlsVisible:!_controlsContainer.hidden];
    } else {
      CALayer *presentation = _controlsContainer.layer.presentationLayer;
      CGFloat alpha = presentation ? presentation.opacity : _controlsContainer.alpha;
      _fullscreenControlsAnimationGeneration += 1;
      [_controlsContainer.layer removeAllAnimations];
      _controlsContainer.alpha = alpha < 0.05 ? 0 : 1;
      _controlsContainer.userInteractionEnabled = _controlsContainer.alpha > 0;
      _controlsContainer.accessibilityElementsHidden = _controlsContainer.alpha == 0;
    }
  }
  NSString *requestedAction = [self togglePlaybackWithRequestedAction];
  if (phone) [self showTapTransportFeedback:requestedAction];
  else [self showGestureFeedback:requestedAction persistent:NO];
}

- (NSArray<NSNumber *> *)dynamicSpeedPresets
{
  return @[@1.25, @1.5, @2.0, @3.0, @4.0];
}

- (void)showSpeedBoostHUDWithIndex:(NSInteger)index lockArmed:(BOOL)lockArmed
{
  if (_speedBoostHUD == nil) {
    _speedBoostHUD = [OrvexSpeedBoostHUD new];
  }
  _speedBoostHUD.hidden = NO;
  [_speedBoostHUD updateSelectedIndex:index lockArmed:lockArmed];
  [self layoutSpeedBoostHUD];
}

- (void)layoutSpeedBoostHUD
{
  if (_speedBoostHUD == nil || _speedBoostHUD.hidden) return;
  UIView *host = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  if (_speedBoostHUD.superview != host) {
    [_speedBoostHUD removeFromSuperview];
    [host addSubview:_speedBoostHUD];
  }
  _speedBoostHUD.transform = CGAffineTransformIdentity;
  CGSize size = [_speedBoostHUD systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
  CGFloat hostW = CGRectGetWidth(host.bounds);
  CGFloat maxW = MAX(120.0, hostW - 16.0);
  CGFloat scale = (size.width > maxW && size.width > 0) ? (maxW / size.width) : 1.0;
  CGFloat topY = MAX(10.0, host.safeAreaInsets.top + 8.0);
  if (_controlsContainer.superview == host && CGRectGetHeight(_controlsContainer.bounds) > 0) {
    UIView *topRefView = _isFullscreen ? _fullscreenGlass : _portraitReturnGlass;
    if (topRefView != nil && CGRectGetHeight(topRefView.frame) > 0) {
      CGPoint bottomPt = [_controlsContainer convertPoint:CGPointMake(0, CGRectGetMaxY(topRefView.frame)) toView:host];
      topY = MAX(topY, bottomPt.y + 8.0);
    } else if (_isFullscreen) {
      topY = MAX(topY, host.safeAreaInsets.top + 80.0);
    }
  } else if (_isFullscreen) {
    topY = MAX(topY, host.safeAreaInsets.top + 80.0);
  }
  _speedBoostHUD.bounds = CGRectMake(0, 0, size.width, size.height);
  _speedBoostHUD.center = CGPointMake(hostW / 2.0, topY + (size.height * scale) / 2.0);
  _speedBoostHUD.transform = CGAffineTransformMakeScale(scale, scale);
  [host bringSubviewToFront:_speedBoostHUD];
}

- (void)hideSpeedBoostHUD
{
  [_speedBoostHUD stopAnimations];
  _speedBoostHUD.hidden = YES;
}

- (void)handleGestureLongPress:(UILongPressGestureRecognizer *)recognizer
{
  if (!_touchGesturesEnabled || !_playerVisible || _player == nil || _player.media == nil) return;
  if (recognizer.state == UIGestureRecognizerStateBegan) {
    [self resetTapTransportFeedback];
    if (!_player.isPlaying || _gestureTemporaryRateActive || [self phoneGestureBlocked] ||
        (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && _gestureAxis != OrvexGestureAxisUndecided)) return;
    _gestureSessionId = [_sessionId copy];
    _gestureViewGeneration = _viewGeneration;
    _gestureLongPressActive = YES;
    _gestureTemporaryRateActive = YES;
    _gestureRestoreRate = _player.rate > 0 ? _player.rate : _preferredRate;
    _gestureLongPressStartPoint = [recognizer locationInView:_videoView];
    NSArray<NSNumber *> *presets = [self dynamicSpeedPresets];
    NSInteger initialIndex = 2;
    if (_gestureRestoreRate >= 2.99f) initialIndex = 4;
    else if (_gestureRestoreRate >= 1.99f) initialIndex = 3;
    _gestureSpeedBaseIndex = initialIndex;
    _gestureSpeedCurrentIndex = initialIndex;
    _gestureSpeedLockArmed = NO;
    _player.rate = presets[initialIndex].floatValue;
    if (_speedSelectionFeedback == nil) _speedSelectionFeedback = [UISelectionFeedbackGenerator new];
    [_speedSelectionFeedback prepare];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self showSpeedBoostHUDWithIndex:initialIndex lockArmed:NO];
    return;
  }
  if (![self gestureSessionIsCurrent]) {
    [self cancelActiveGestureRestoringRate:YES];
    return;
  }
  if (recognizer.state == UIGestureRecognizerStateChanged) {
    if (!_gestureLongPressActive || !_gestureTemporaryRateActive) return;
    NSArray<NSNumber *> *presets = [self dynamicSpeedPresets];
    CGPoint location = [recognizer locationInView:_videoView];
    CGFloat dx = location.x - _gestureLongPressStartPoint.x;
    CGFloat dy = location.y - _gestureLongPressStartPoint.y;
    NSInteger targetIndex = MAX(0, MIN((NSInteger)presets.count - 1,
        _gestureSpeedBaseIndex + (NSInteger)llround(dx / 44.0)));
    if (targetIndex != _gestureSpeedCurrentIndex) {
      _gestureSpeedCurrentIndex = targetIndex;
      _player.rate = presets[targetIndex].floatValue;
      [_speedSelectionFeedback selectionChanged];
      [self showSpeedBoostHUDWithIndex:targetIndex lockArmed:_gestureSpeedLockArmed];
    }
    BOOL nextLocked = _gestureSpeedLockArmed ? (dy > 32.0) : (dy >= 56.0);
    if (nextLocked != _gestureSpeedLockArmed) {
      _gestureSpeedLockArmed = nextLocked;
      if (nextLocked) {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
      }
      [self showSpeedBoostHUDWithIndex:_gestureSpeedCurrentIndex lockArmed:_gestureSpeedLockArmed];
    }
    return;
  }
  if (recognizer.state == UIGestureRecognizerStateCancelled ||
      recognizer.state == UIGestureRecognizerStateFailed) {
    [self cancelActiveGestureRestoringRate:YES];
    return;
  }
  if (recognizer.state == UIGestureRecognizerStateEnded) {
    NSArray<NSNumber *> *presets = [self dynamicSpeedPresets];
    NSInteger safeIndex = MAX(0, MIN((NSInteger)presets.count - 1, _gestureSpeedCurrentIndex));
    float chosenRate = presets[safeIndex].floatValue;
    BOOL shouldLock = _gestureSpeedLockArmed && _gestureTemporaryRateActive;
    _gestureLongPressActive = NO;
    _gestureSpeedLockArmed = NO;
    [self hideSpeedBoostHUD];
    if (shouldLock) {
      _gestureTemporaryRateActive = NO;
      if (fabs(_player.rate - chosenRate) > 0.01f) _player.rate = chosenRate;
      _preferredRate = chosenRate;
      [_speedButton setTitle:[NSString stringWithFormat:@"%@×", OrvexFormatRateValue(chosenRate)] forState:UIControlStateNormal];
      self->_activeControlType = @"rate";
      [self emitControlEvent:@"controlRequested" requestId:@"" value:OrvexFormatRateValue(chosenRate) error:nil];
      NSString *lockedText = [NSString stringWithFormat:@"已锁定 %@×", OrvexFormatRateValue(chosenRate)];
      if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showTapTransportFeedback:lockedText];
      else [self showGestureFeedback:lockedText persistent:NO];
      [self scheduleAudioVideoResyncIfNeeded];
    } else if (_gestureTemporaryRateActive) {
      float restoreRate = _gestureRestoreRate > 0 ? _gestureRestoreRate : 1.0f;
      if (fabs(_player.rate - restoreRate) > 0.01f) _player.rate = restoreRate;
      _gestureTemporaryRateActive = NO;
      NSString *restoredText = [NSString stringWithFormat:@"%@×", OrvexFormatRateValue(self->_player.rate)];
      if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showTapTransportFeedback:restoredText];
      else [self showGestureFeedback:restoredText persistent:NO];
      [self scheduleAudioVideoResyncIfNeeded];
    }
  }
}

- (void)scheduleAudioVideoResyncIfNeeded
{
  _avResyncGeneration += 1;
  NSUInteger resyncGen = _avResyncGeneration;
  NSUInteger viewGen = _viewGeneration;
  NSString *session = [_sessionId copy];
  VLCMediaPlayer *player = _player;
  NSTimeInterval manualSeekAt = _resumeManualSubmittedAt;
  if (!player || !session.length) return;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_avResyncGeneration != resyncGen ||
        owner->_viewGeneration != viewGen || ![owner->_sessionId isEqualToString:session] ||
        owner->_player != player || player.media == nil || !player.isPlaying || !player.isSeekable ||
        owner->_isSeeking || owner->_gestureLongPressActive || owner->_naturalEndReached ||
        owner->_resumeManualSubmittedAt != manualSeekAt) {
      return;
    }
    int curMs = player.time.intValue;
    if (curMs > 0) {
      player.time = [VLCTime timeWithInt:curMs];
    }
  });
}

- (void)handleGesturePan:(UIPanGestureRecognizer *)recognizer
{
  if (!_touchGesturesEnabled || !_playerVisible || _player == nil || _player.media == nil ||
      _episodePickerOverlay != nil) return;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone &&
      (_controlsLocked || _episodePickerOverlay != nil || _controlPopover != nil ||
       _portraitSettingsOpen || self.portraitEdgeTransitionActive ||
       (recognizer.state == UIGestureRecognizerStateBegan && _isSeeking))) {
    [self cancelActiveGestureRestoringRate:YES];
    return;
  }
  if (recognizer.state != UIGestureRecognizerStateBegan && ![self gestureSessionIsCurrent]) {
    [self cancelActiveGestureRestoringRate:YES];
    return;
  }
  if (_gestureLongPressActive) {
    if (recognizer.state == UIGestureRecognizerStateEnded ||
        recognizer.state == UIGestureRecognizerStateCancelled ||
        recognizer.state == UIGestureRecognizerStateFailed) {
      _gestureAxis = OrvexGestureAxisUndecided;
      _isSeeking = NO;
    }
    return;
  }
  CGPoint translation = [recognizer translationInView:_videoView];
  CGPoint location = [recognizer locationInView:_videoView];
  CGFloat width = MAX(1.0, CGRectGetWidth(_videoView.bounds));
  CGFloat height = MAX(1.0, CGRectGetHeight(_videoView.bounds));

  if (recognizer.state == UIGestureRecognizerStateBegan) {
    [self resetTapTransportFeedback];
    _gestureSessionId = [_sessionId copy];
    _gestureViewGeneration = _viewGeneration;
    _gestureAxis = OrvexGestureAxisUndecided;
    _gestureStartPoint = location;
    _gestureStartTimeMs = _pausedSeekTargetMs ? _pausedSeekTargetMs.integerValue : MAX(0, _player.time.intValue);
    _gesturePendingTimeMs = _gestureStartTimeMs;
    _gestureStartVolume = [self currentOutputVolumePercent];
    _gestureCurrentLevel = _gestureStartVolume;
    UIScreen *screen = [self currentDisplayScreen];
    _gestureStartBrightness = screen != nil ? screen.brightness * 100.0 : 0;
    _isSeeking = NO;
    return;
  }

  if (recognizer.state == UIGestureRecognizerStateChanged) {
    if (_gestureAxis == OrvexGestureAxisUndecided &&
        (fabs(translation.x) > 10.0 || fabs(translation.y) > 10.0)) {
      if (fabs(translation.x) > fabs(translation.y) * 1.2) {
        _gestureAxis = OrvexGestureAxisSeek;
      _pausedSeekTargetMs = nil; _seekTargetLabel.hidden = YES;
        _isSeeking = YES;
        [_fullscreenHideTimer invalidate];
        _fullscreenHideTimer = nil;
      } else if (_gestureStartPoint.x < width / 2.0) {
        if ([self currentDisplayScreen] == nil) {
          _gestureAxis = OrvexGestureAxisUnsupported;
          [self showGestureFeedback:@"亮度请使用系统控制" persistent:NO];
        } else {
          _gestureAxis = OrvexGestureAxisBrightness;
          if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showVolumeFeedback:[NSString stringWithFormat:@"亮度 %.0f%%", _gestureStartBrightness]];
          else [self showGestureFeedback:[NSString stringWithFormat:@"亮度 %.0f%%", _gestureStartBrightness] persistent:YES];
        }
      } else {
        _gestureAxis = OrvexGestureAxisVolume;
        _gestureVolumeType = [self systemVolumeAvailable] ? @"systemVolume" : @"playerVolume";
        [self showVolumeFeedback:[NSString stringWithFormat:@"%@ %.0f%%",
            [_gestureVolumeType isEqualToString:@"systemVolume"] ? @"系统音量" : @"音量",
            _gestureStartVolume]];
      }
    }
    if (_gestureAxis == OrvexGestureAxisSeek) {
      NSInteger durationMs = MAX(0, _player.media.length.intValue);
      _gesturePendingTimeMs = OrvexGestureSeekTargetMs((int)_gestureStartTimeMs, (int)durationMs,
          translation.x, width, UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone);
      if (durationMs > 0) _timeline.value = (float)_gesturePendingTimeMs / (float)durationMs;
      [self showGestureFeedback:[NSString stringWithFormat:@"%02ld:%02ld / %02ld:%02ld",
          (long)(_gesturePendingTimeMs / 60000), (long)((_gesturePendingTimeMs / 1000) % 60),
          (long)(durationMs / 60000), (long)((durationMs / 1000) % 60)] persistent:YES];
    } else if (_gestureAxis == OrvexGestureAxisBrightness) {
      UIScreen *screen = [self currentDisplayScreen];
      if (screen != nil) {
        double target = MAX(5.0, MIN(100.0, _gestureStartBrightness - translation.y / height * 100.0));
        if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
          if (![self setDisplayBrightnessPercent:target]) return;
          _gestureCurrentLevel = screen.brightness * 100.0;
          [self emitDisplayLevelChanged:@"brightness" value:[NSString stringWithFormat:@"%.0f", _gestureCurrentLevel]];
          [self showVolumeFeedback:[NSString stringWithFormat:@"亮度 %.0f%%", _gestureCurrentLevel]];
        } else {
          screen.brightness = target / 100.0;
          _gestureCurrentLevel = target;
          _brightnessScreen = screen;
          if (!_hasOriginalBrightness) {
            _originalBrightness = _gestureStartBrightness / 100.0;
            _hasOriginalBrightness = YES;
          }
          _brightnessAvailable = YES;
          [self emitDisplayLevelChanged:@"brightness" value:[NSString stringWithFormat:@"%.0f", target]];
          [self showGestureFeedback:[NSString stringWithFormat:@"亮度 %.0f%%", target] persistent:YES];
        }
      }
    } else if (_gestureAxis == OrvexGestureAxisVolume) {
      double target = MAX(0.0, MIN(100.0, _gestureStartVolume - translation.y / height * 100.0));
      if ([_gestureVolumeType isEqualToString:@"systemVolume"]) {
        if (![self setSystemVolumePercent:target]) {
          _gestureAxis = OrvexGestureAxisUnsupported;
          [self showVolumeFeedback:@"系统音量调节不可用，请使用系统控制"];
          _gestureCurrentLevel = _gestureStartVolume;
          return;
        }
      } else if (_player != nil) {
        _player.audio.volume = (int)llround(target);
        [self emitDisplayLevelChanged:@"playerVolume" value:[NSString stringWithFormat:@"%.0f", (double)_player.audio.volume]];
      }
      _gestureCurrentLevel = [self currentOutputVolumePercent];
      [self showVolumeFeedback:[NSString stringWithFormat:@"%@ %.0f%%",
          [_gestureVolumeType isEqualToString:@"systemVolume"] ? @"系统音量" : @"音量",
          [self currentOutputVolumePercent]]];
    }
    return;
  }

  if (recognizer.state == UIGestureRecognizerStateEnded ||
      recognizer.state == UIGestureRecognizerStateCancelled ||
      recognizer.state == UIGestureRecognizerStateFailed) {
    if (_gestureAxis == OrvexGestureAxisSeek && recognizer.state == UIGestureRecognizerStateEnded && (_naturalEndReached || _player.isSeekable)) {
      if (_naturalEndReached) [self stageEndedReplayPosition:_gesturePendingTimeMs];
      else {
        [self cancelPendingResumeForManualSeek];
#if ORVEX_CANONICAL_ASS_SEEK
        if ([_canonicalASSSeek seekToMilliseconds:_gesturePendingTimeMs allowOrdinaryFallback:YES] != OrvexCanonicalASSSeekRejected) {
#else
        _player.time = [VLCTime timeWithInt:(int)_gesturePendingTimeMs];
#endif
        _resumeManualSubmittedAt=CACurrentMediaTime();
        [self emitEvent:@"progress" error:@""];
#if ORVEX_CANONICAL_ASS_SEEK
        }
#endif
      }
    }
    if (_gestureAxis == OrvexGestureAxisSeek) {
      _isSeeking = NO;
      _timeline.value = _naturalEndReached && _player.media.length.intValue > 0
          ? (float)((double)_endedReplayPositionMs / _player.media.length.intValue) : _player.position;
    }
    OrvexGestureAxis completedAxis = (OrvexGestureAxis)_gestureAxis;
    NSString *completedVolumeType = [_gestureVolumeType copy];
    double completedLevel = _gestureCurrentLevel;
    BOOL changedLevel = completedAxis == OrvexGestureAxisVolume ||
        (completedAxis == OrvexGestureAxisBrightness && _gestureStartBrightness >= 5.0);
    BOOL didRecognizeGesture = completedAxis != OrvexGestureAxisUndecided;
    _gestureAxis = OrvexGestureAxisUndecided;
    _gestureVolumeType = nil;
    // A paused finger adjustment may mount the public slider temporarily. Do
    // not leave it in the foreground when hardware observation is not allowed.
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && ![self phoneVolumeObservationAllowed])
      [_systemVolumeView removeFromSuperview];
    if (changedLevel && recognizer.state == UIGestureRecognizerStateEnded) {
      NSString *label = completedAxis == OrvexGestureAxisBrightness
          ? [NSString stringWithFormat:@"亮度 %.0f%%", completedLevel]
          : [NSString stringWithFormat:@"%@ %.0f%%",
              [completedVolumeType isEqualToString:@"systemVolume"] ? @"系统音量" : @"音量",
              completedLevel];
      if (completedAxis == OrvexGestureAxisVolume || UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showVolumeFeedback:label];
      else [self showGestureFeedback:label persistent:NO];
    } else if (didRecognizeGesture && completedAxis != OrvexGestureAxisUnsupported &&
        recognizer.state == UIGestureRecognizerStateEnded) {
      [self showGestureFeedback:@"" persistent:NO];
    }
    if (didRecognizeGesture) {
      if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
      else [self showInlineControlsAndScheduleHide];
    }
  }
}

- (BOOL)gestureSessionIsCurrent
{
  return _gestureSessionId.length > 0 && [_gestureSessionId isEqualToString:_sessionId] &&
      _gestureViewGeneration == _viewGeneration;
}

- (void)cancelActiveGestureRestoringRate:(BOOL)restoreRate
{
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && ![self phoneVolumeObservationAllowed])
    [_systemVolumeView removeFromSuperview];
  [_gestureFeedbackTimer invalidate];
  _gestureFeedbackTimer = nil;
  _gestureFeedbackLabel.hidden = YES;
  if (_gestureAxis == OrvexGestureAxisSeek && _player != nil && _player.media != nil) {
    _isSeeking = NO;
    _timeline.value = _player.position;
  }
  _gestureAxis = OrvexGestureAxisUndecided;
  _gestureVolumeType = nil;
  _gestureLongPressActive = NO;
  _gestureSpeedLockArmed = NO;
  [self hideSpeedBoostHUD];
  BOOL ownsCurrentSession = [self gestureSessionIsCurrent];
  if (restoreRate && ownsCurrentSession && _gestureTemporaryRateActive && _player != nil && _player.media != nil) {
    float restoreTarget = _gestureRestoreRate > 0 ? _gestureRestoreRate : 1.0f;
    if (fabs(_player.rate - restoreTarget) > 0.01f) {
      _player.rate = restoreTarget;
    }
    _gestureTemporaryRateActive = NO;
    [self scheduleAudioVideoResyncIfNeeded];
  } else {
    _gestureTemporaryRateActive = NO;
  }
  _gestureSessionId = nil;
  _gestureViewGeneration = 0;
}

- (void)resetTapTransportFeedback
{
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone) return;
  _tapFeedbackPolicy.reset();
  [_tapFeedbackTimer invalidate]; _tapFeedbackTimer = nil;
  _tapFeedbackLabel.hidden = YES;
}

- (CGRect)centeredFeedbackFrameInHost:(UIView *)host width:(CGFloat)width height:(CGFloat)height
{
  return CGRectMake((CGRectGetWidth(host.bounds) - width) / 2.0,
      MAX(0, (CGRectGetHeight(host.bounds) - height) / 2.0), width, height);
}

- (void)layoutTapTransportFeedback
{
  if (!_tapFeedbackLabel) return;
  UIView *host = (_isFullscreen && _fullscreenController) ? _fullscreenController.view : self;
  if (_tapFeedbackLabel.superview != host) {
    [_tapFeedbackLabel removeFromSuperview];
    [host addSubview:_tapFeedbackLabel];
  }
  CGSize size = [_tapFeedbackLabel sizeThatFits:CGSizeMake(240, 48)];
  CGFloat width = MIN(MAX(0, host.bounds.size.width - 24), MAX(64, ceil(size.width) + 28));
  _tapFeedbackLabel.frame = [self centeredFeedbackFrameInHost:host width:width height:40];
  [host bringSubviewToFront:_tapFeedbackLabel];
}

- (void)showTapTransportFeedback:(NSString *)text
{
  if (!_tapFeedbackLabel) {
    _tapFeedbackLabel = [UILabel new];
    _tapFeedbackLabel.userInteractionEnabled = NO;
    _tapFeedbackLabel.textColor = UIColor.whiteColor;
    _tapFeedbackLabel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.86];
    _tapFeedbackLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _tapFeedbackLabel.textAlignment = NSTextAlignmentCenter;
    _tapFeedbackLabel.layer.cornerRadius = 12; _tapFeedbackLabel.clipsToBounds = YES;
    _tapFeedbackLabel.accessibilityIdentifier = @"player-double-tap-feedback";
  }
  [_tapFeedbackTimer invalidate];
  _tapFeedbackLabel.text = text;
  _tapFeedbackLabel.hidden = NO;
  [self layoutTapTransportFeedback];
  unsigned long sequence = _tapFeedbackPolicy.sequence;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  _tapFeedbackTimer = [NSTimer scheduledTimerWithTimeInterval:0.9 repeats:NO block:^(NSTimer *timer) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || !owner->_tapFeedbackPolicy.acceptsTimer(sequence)) return;
    owner->_tapFeedbackLabel.hidden = YES;
    owner->_tapFeedbackTimer = nil;
  }];
}

- (void)showGestureFeedback:(NSString *)text persistent:(BOOL)persistent
{
  if (_gestureFeedbackLabel == nil) return;
  [_gestureFeedbackTimer invalidate];
  _gestureFeedbackTimer = nil;
  _gestureFeedbackLabel.text = text;
  [self layoutGestureFeedback];
  _gestureFeedbackLabel.hidden = text.length == 0;
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
  if (!persistent && text.length > 0) {
    __weak __typeof__(self) weakSelf = self;
    _gestureFeedbackTimer = [NSTimer scheduledTimerWithTimeInterval:1.1 repeats:NO block:^(NSTimer * _Nonnull timer) {
      __strong __typeof__(weakSelf) owner = weakSelf;
      if (!owner) { [timer invalidate]; return; }
      [owner hideGestureFeedback];
    }];
  }
}

- (void)layoutGestureFeedback
{
  if (_gestureFeedbackLabel == nil) return;
  CGFloat w = CGRectGetWidth(_controlsContainer.bounds);
  CGFloat h = CGRectGetHeight(_controlsContainer.bounds);
  CGFloat maxWidth = MAX(0, MIN(280, w - 24));
  CGSize content = [_gestureFeedbackLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
  CGFloat width = MIN(maxWidth, ceil(content.width) + 24);
  CGFloat height = MIN(MAX(0, h - 12), MAX(32, ceil(content.height) + 12));
  _gestureFeedbackLabel.frame = CGRectMake((w - width) / 2, (h - height) / 2, width, height);
}

- (void)hideGestureFeedback
{
  _gestureFeedbackTimer = nil;
  _gestureFeedbackLabel.hidden = YES;
}

- (void)layoutVolumeFeedback
{
  if (_volumeFeedbackLabel == nil) return;
  UIView *host = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  if (_volumeFeedbackLabel.superview != host) {
    [_volumeFeedbackLabel removeFromSuperview];
    [host addSubview:_volumeFeedbackLabel];
  }
  UIEdgeInsets insets = host.safeAreaInsets;
  CGFloat width = MIN(260.0, MAX(180.0, CGRectGetWidth(host.bounds) - 32.0));
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    // Keep the existing centered, 38-point badge; only its horizontal padding
    // follows content like the pause/play feedback. Long fallback text truncates.
    CGFloat textWidth = [_volumeFeedbackLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 38)].width;
    width = OrvexCompactFeedbackWidth(CGRectGetWidth(host.bounds), insets.left, insets.right, textWidth);
  }
  _volumeFeedbackLabel.frame = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone
      ? [self centeredFeedbackFrameInHost:host width:width height:38]
      : CGRectMake((CGRectGetWidth(host.bounds) - width) / 2.0, insets.top + 8.0, width, 38.0);
  [host bringSubviewToFront:_volumeFeedbackLabel];
}

- (void)showVolumeFeedback:(NSString *)text
{
  if (!_playerVisible || text.length == 0 || _volumeFeedbackLabel == nil) return;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (OrvexHUDDuplicate(_volumeFeedbackLabel.hidden, _volumeFeedbackTimer != nil, [_volumeFeedbackLabel.text isEqualToString:text])) return;
    _volumeHUDGeneration += 1;
    [_volumeFeedbackLabel.layer removeAllAnimations];
  }
  [_volumeFeedbackTimer invalidate];
  _volumeFeedbackLabel.text = text;
  _volumeFeedbackLabel.accessibilityLabel = text;
  _volumeFeedbackLabel.hidden = NO;
  _volumeFeedbackLabel.alpha = 1;
  [self layoutVolumeFeedback];
  __weak __typeof__(self) weakSelf = self;
  _volumeFeedbackTimer = [NSTimer scheduledTimerWithTimeInterval:1.1 repeats:NO block:^(NSTimer * _Nonnull timer) {
    __strong __typeof__(weakSelf) owner = weakSelf;
    if (!owner) { [timer invalidate]; return; }
    [owner fadeVolumeFeedback];
  }];
}

- (void)fadeVolumeFeedback
{
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone) { [self hideVolumeFeedback]; return; }
  _volumeFeedbackTimer = nil;
  NSUInteger generation = _volumeHUDGeneration;
  [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.18 animations:^{
    self->_volumeFeedbackLabel.alpha = 0;
  } completion:^(BOOL finished) {
    if (finished && generation == self->_volumeHUDGeneration) self->_volumeFeedbackLabel.hidden = YES;
  }];
}

- (void)hideVolumeFeedback
{
  _volumeHUDGeneration += 1;
  [_volumeFeedbackTimer invalidate];
  [_volumeFeedbackLabel.layer removeAllAnimations];
  _volumeFeedbackTimer = nil;
  _volumeFeedbackLabel.alpha = 0;
  _volumeFeedbackLabel.hidden = YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer
{
  BOOL panLongPressPair = (gestureRecognizer == _gesturePanRecognizer && otherGestureRecognizer == _gestureLongPressRecognizer) ||
      (gestureRecognizer == _gestureLongPressRecognizer && otherGestureRecognizer == _gesturePanRecognizer);
  return panLongPressPair;
}

- (BOOL)phoneGestureBlocked
{
  return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone &&
      OrvexGestureBlocked(_controlsLocked, _episodePickerOverlay != nil || _controlPopover != nil,
          _portraitSettingsOpen, _isSeeking, self.portraitEdgeTransitionActive);
}

- (BOOL)phoneVolumeObservationAllowed
{
  return !_phoneAudioInterrupted &&
      OrvexVolumeHUDAllowed(_playerVisible, _player != nil && _player.media != nil,
      UIApplication.sharedApplication.applicationState == UIApplicationStateActive,
      [self activePlaybackDisplayHost] != nil, _sessionId.length > 0);
}

- (void)phoneAudioInterrupted:(NSNotification *)notification
{
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone) return;
  BOOL began = [notification.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue] == AVAudioSessionInterruptionTypeBegan;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *strongSelf = weakSelf;
    if (!strongSelf) return;
    strongSelf->_phoneAudioInterrupted = began;
    if (began) {
      [strongSelf resetTapTransportFeedback];
      [strongSelf cancelActiveGestureRestoringRate:YES];
      [strongSelf stopSystemVolumeObservation];
      [strongSelf hideVolumeFeedback];
    } else if ([strongSelf phoneVolumeObservationAllowed]) {
      [strongSelf startSystemVolumeObservation];
    }
  });
}

- (BOOL)systemVolumeAvailable
{
#if TARGET_OS_SIMULATOR
  return NO;
#else
  return YES;
#endif
}

- (UIView *)activePlaybackDisplayHost
{
  if (!_playerVisible || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return nil;
  UIView *host = (_isFullscreen && !_isExitingFullscreen) ? _fullscreenController.view : self;
  UIWindow *window = host.window;
  UIWindowScene *scene = window.windowScene;
  if (!window || window.hidden || host.hidden || !scene || scene.activationState != UISceneActivationStateForegroundActive) return nil;
  return host;
}

- (UIScreen *)currentDisplayScreen
{
#if TARGET_OS_SIMULATOR
  return nil;
#else
  // Fullscreen video lives in the presented controller, not necessarily the RN
  // source window. Never substitute a global/foreign window when detached.
  UIView *host = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone ? [self activePlaybackDisplayHost] : self;
  UIScreen *screen = host.window.windowScene.screen;
  return screen == UIScreen.mainScreen ? screen : nil;
#endif
}

- (void)ensureSystemVolumeViewAttached
{
  if (![self systemVolumeAvailable]) return;
  UIView *volumeHost = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone ? [self activePlaybackDisplayHost] : self;
  if (!volumeHost.window) return;
  if (_systemVolumeView == nil) {
    _systemVolumeView = [[MPVolumeView alloc] initWithFrame:CGRectMake(0, 0, 160, 44)];
    UIImage *clearImage = OrvexClearVolumeImage();
    [_systemVolumeView setMinimumVolumeSliderImage:clearImage forState:UIControlStateNormal];
    [_systemVolumeView setMaximumVolumeSliderImage:clearImage forState:UIControlStateNormal];
    [_systemVolumeView setVolumeThumbImage:clearImage forState:UIControlStateNormal];
    _systemVolumeView.showsRouteButton = NO;
    _systemVolumeView.userInteractionEnabled = NO;
    _systemVolumeView.accessibilityElementsHidden = YES;
    _systemVolumeView.isAccessibilityElement = NO;
  }
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    // Reuse the same public view in the actual foreground player host. Hardware
    // HUD suppression is system behavior, not guaranteed by this placement.
    BOOL active = [self phoneVolumeObservationAllowed];
    _systemVolumeView.alpha = active ? 0.00001 : 1.0;
  }
  if (_systemVolumeView.superview != volumeHost) {
    [_systemVolumeView removeFromSuperview];
    [volumeHost insertSubview:_systemVolumeView atIndex:0];
  }
  _systemVolumeView.frame = CGRectMake(0, 0, 160, 44);
  [_systemVolumeView layoutIfNeeded];
}

- (float)currentOutputVolumePercent
{
  if ([self systemVolumeAvailable]) return _audioSession.outputVolume * 100.0f;
  return _player != nil ? (float)_player.audio.volume : 100.0f;
}

- (BOOL)setSystemVolumePercent:(double)percent
{
  if (![self systemVolumeAvailable] || !isfinite(percent)) return NO;
  [self ensureSystemVolumeViewAttached];
  UISlider *slider = nil;
  for (UIView *subview in _systemVolumeView.subviews) {
    if ([subview isKindOfClass:UISlider.class]) { slider = (UISlider *)subview; break; }
  }
  if (slider == nil || !slider.isEnabled) return NO;
  slider.value = (float)(MAX(0.0, MIN(100.0, percent)) / 100.0);
  _ignoreVolumeFeedbackUntil = NSProcessInfo.processInfo.systemUptime + 0.4;
  [slider sendActionsForControlEvents:UIControlEventValueChanged];
  [slider sendActionsForControlEvents:UIControlEventTouchUpInside];
  return YES;
}

- (BOOL)setDisplayBrightnessPercent:(double)percent
{
  UIScreen *screen = [self currentDisplayScreen];
  if (screen == nil || !isfinite(percent)) return NO;
  if (!_hasOriginalBrightness || _brightnessScreen != screen) {
    [self restoreBrightness];
    _brightnessScreen = screen;
    _originalBrightness = screen.brightness;
    _hasOriginalBrightness = YES;
  }
  _brightnessAvailable = YES;
  screen.brightness = (CGFloat)(MAX(5.0, MIN(100.0, percent)) / 100.0);
  return YES;
}

- (void)restoreBrightness
{
  if (_hasOriginalBrightness && _brightnessScreen != nil) {
    _brightnessScreen.brightness = _originalBrightness;
  }
  _brightnessScreen = nil;
  _hasOriginalBrightness = NO;
  _brightnessAvailable = NO;
}

- (void)emitDisplayLevelChanged:(NSString *)controlType value:(NSString *)value
{
  if (_eventEmitter == nullptr || _sessionId.length == 0) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  emitter->onPlaybackEvent({
      "displayLevelChanged",
      _sessionId.UTF8String ?: "",
      _mediaId.UTF8String ?: "",
      _relativePath.UTF8String ?: "",
      _mediaName.UTF8String ?: "",
      (int)position,
      (int)duration,
      _player.isPlaying,
      "",
      "",
      controlType.UTF8String ?: "",
      value.UTF8String ?: "",
      "",
      "",
      std::to_string(_viewGeneration),
  });
}

- (void)emitDisplayLevels
{
  if (_sessionId.length == 0 || _player == nil || _player.media == nil) return;
  NSString *volumeType = [self systemVolumeAvailable] ? @"systemVolume" : @"playerVolume";
  [self emitDisplayLevelChanged:volumeType
                          value:[NSString stringWithFormat:@"%.0f", [self currentOutputVolumePercent]]];
  UIScreen *screen = [self currentDisplayScreen];
  if (screen == nil) {
    _brightnessAvailable = NO;
    [self emitDisplayLevelChanged:@"brightness" value:@"unavailable"];
  } else {
    _brightnessAvailable = YES;
    [self emitDisplayLevelChanged:@"brightness"
                            value:[NSString stringWithFormat:@"%.0f", screen.brightness * 100.0]];
  }
}

- (void)startSystemVolumeObservation
{
  if (_sessionId.length == 0 || _player == nil || _player.media == nil) return;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && ![self phoneVolumeObservationAllowed]) return;
  if ([self systemVolumeAvailable]) {
    [self ensureSystemVolumeViewAttached];
    if (!_observingSystemVolume) {
      _observingSystemVolume = YES;
      _volumeObservationEpoch += 1;
      [_audioSession addObserver:self forKeyPath:@"outputVolume"
                         options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld
                         context:OrvexOutputVolumeObservationContext];
      __weak RCTOrvexVLCPlayer *weakSelf = self;
      _volumeRouteObserver = [NSNotificationCenter.defaultCenter
          addObserverForName:AVAudioSessionRouteChangeNotification object:_audioSession
          queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *notification) {
        RCTOrvexVLCPlayer *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_playerVisible) {
          strongSelf->_ignoreVolumeFeedbackUntil = NSProcessInfo.processInfo.systemUptime + 0.4;
          strongSelf->_volumeRouteFeedbackUntil = strongSelf->_ignoreVolumeFeedbackUntil;
          [strongSelf emitDisplayLevelChanged:@"systemVolume"
                                       value:[NSString stringWithFormat:@"%.0f", [strongSelf currentOutputVolumePercent]]];
        }
      }];
    }
  }
  [self emitDisplayLevels];
}

- (void)stopSystemVolumeObservation
{
  _volumeObservationEpoch += 1;
  if (_observingSystemVolume) {
    @try {
      [_audioSession removeObserver:self forKeyPath:@"outputVolume" context:OrvexOutputVolumeObservationContext];
    } @catch (__unused NSException *exception) {}
    _observingSystemVolume = NO;
  }
  if (_volumeRouteObserver != nil) {
    [NSNotificationCenter.defaultCenter removeObserver:_volumeRouteObserver];
    _volumeRouteObserver = nil;
  }
  [_systemVolumeView removeFromSuperview];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context
{
  if (context == OrvexOutputVolumeObservationContext && [keyPath isEqualToString:@"outputVolume"]) {
    NSNumber *oldNumber = [change[NSKeyValueChangeOldKey] respondsToSelector:@selector(doubleValue)]
        ? change[NSKeyValueChangeOldKey] : nil;
    NSNumber *newNumber = [change[NSKeyValueChangeNewKey] respondsToSelector:@selector(doubleValue)]
        ? change[NSKeyValueChangeNewKey] : nil;
    __weak __typeof__(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
      __strong __typeof__(weakSelf) strongSelf = weakSelf;
      if (strongSelf == nil) return;
      double currentVolume = strongSelf->_audioSession.outputVolume;
      double oldValue = oldNumber != nil ? oldNumber.doubleValue : currentVolume;
      double newValue = newNumber != nil ? newNumber.doubleValue : currentVolume;
      NSUInteger observationEpoch = strongSelf->_volumeObservationEpoch;
      NSUInteger generation = strongSelf->_viewGeneration;
      NSString *session = [strongSelf->_sessionId copy];
      if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone &&
          !OrvexVolumeCallbackCurrent(strongSelf->_observingSystemVolume, strongSelf->_volumeObservationEpoch, observationEpoch,
              strongSelf->_viewGeneration, generation, [session isEqualToString:strongSelf->_sessionId],
              [strongSelf phoneVolumeObservationAllowed])) return;
      if (strongSelf->_playerVisible && strongSelf->_sessionId.length > 0) {
        [strongSelf emitDisplayLevelChanged:@"systemVolume"
                                     value:[NSString stringWithFormat:@"%.0f", [strongSelf currentOutputVolumePercent]]];
        if (fabs(oldValue - newValue) > 0.001 && strongSelf->_player.media != nil &&
            NSProcessInfo.processInfo.systemUptime >= (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone
                ? strongSelf->_volumeRouteFeedbackUntil : strongSelf->_ignoreVolumeFeedbackUntil)) {
          [strongSelf showVolumeFeedback:[NSString stringWithFormat:@"系统音量 %.0f%%", [strongSelf currentOutputVolumePercent]]];
        }
      }
    });
    return;
  }
  [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (void)updateEpisodeQueueFromJSON:(NSString *)json
{
  [self closeEpisodePickerOverlay];
  _episodeQueueSessionId = nil;
  _episodeQueueItems = @[];
  _episodeQueueCurrentIndex = -1;
  if (json.length == 0 || json.length > 2 * 1024 * 1024) {
    [self updateEpisodePickerButton];
    return;
  }
  NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
  id decoded = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
  if (![decoded isKindOfClass:NSDictionary.class]) {
    [self updateEpisodePickerButton];
    return;
  }
  NSDictionary *payload = (NSDictionary *)decoded;
  NSString *sessionId = [payload[@"sessionId"] isKindOfClass:NSString.class] ? payload[@"sessionId"] : @"";
  NSArray *items = [payload[@"items"] isKindOfClass:NSArray.class] ? payload[@"items"] : @[];
  NSNumber *currentIndex = [payload[@"currentIndex"] isKindOfClass:NSNumber.class] ? payload[@"currentIndex"] : nil;
  if (sessionId.length == 0 || items.count < 1 || items.count > 5000 || currentIndex == nil) {
    [self updateEpisodePickerButton];
    return;
  }
  NSMutableArray<NSDictionary<NSString *, id> *> *validatedItems = [NSMutableArray arrayWithCapacity:items.count];
  NSMutableSet<NSString *> *mediaIds = [NSMutableSet new];
  BOOL valid = YES;
  for (NSUInteger position = 0; position < items.count; position += 1) {
    id candidate = items[position];
    if (![candidate isKindOfClass:NSDictionary.class]) { valid = NO; break; }
    NSDictionary *item = (NSDictionary *)candidate;
    NSNumber *index = [item[@"index"] isKindOfClass:NSNumber.class] ? item[@"index"] : nil;
    NSString *mediaId = [item[@"mediaId"] isKindOfClass:NSString.class] ? item[@"mediaId"] : @"";
    NSString *relativePath = [item[@"relativePath"] isKindOfClass:NSString.class] ? item[@"relativePath"] : @"";
    NSString *title = [item[@"title"] isKindOfClass:NSString.class] ? item[@"title"] : @"";
    if (index == nil || index.unsignedIntegerValue != position ||
        mediaId.length == 0 || relativePath.length == 0 || title.length == 0 ||
        [mediaIds containsObject:mediaId]) { valid = NO; break; }
    [mediaIds addObject:mediaId];
    NSMutableDictionary *validated = [@{@"index": index, @"mediaId": mediaId,
                                       @"relativePath": relativePath, @"title": title} mutableCopy];
    if ([item[@"folderGrant"] isKindOfClass:NSString.class] &&
        [item[@"folderPath"] isKindOfClass:NSString.class]) {
      validated[@"folderGrant"] = item[@"folderGrant"];
      validated[@"folderPath"] = item[@"folderPath"];
    }
    if ([item[@"episodeLabel"] isKindOfClass:NSString.class]) validated[@"episodeLabel"] = item[@"episodeLabel"];
    if([item[@"fileGrant"] isKindOfClass:NSString.class]) validated[@"fileGrant"]=item[@"fileGrant"];
    if([item[@"fileIdentity"] isKindOfClass:NSString.class]) validated[@"fileIdentity"]=item[@"fileIdentity"];
    [validatedItems addObject:validated];
  }
  if (!valid || currentIndex.integerValue < 0 || currentIndex.unsignedIntegerValue >= validatedItems.count) {
    [self updateEpisodePickerButton];
    return;
  }
  _episodeQueueSessionId = [sessionId copy];
  _episodeQueueItems = [validatedItems copy];
  _episodeQueueCurrentIndex = currentIndex.integerValue;
  [self updateEpisodePickerButton];
}

- (void)updateEpisodePickerButton
{
  if (_episodesGlass == nil) return;
  BOOL available = _isFullscreen && !_controlsLocked && _player.media != nil && _episodeQueueItems.count >= 1 &&
      [_episodeQueueSessionId isEqualToString:_sessionId];
  if (!available && _episodePickerOverlay != nil) [self closeEpisodePickerOverlay];
  _episodesGlass.hidden = !available;
  _episodesButton.enabled = available;
}

- (void)showEpisodePicker
{
  [self resetTapTransportFeedback];
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    [self cancelActiveGestureRestoringRate:YES];
    [self hideVolumeFeedback];
  }
  [self closeControlPopover];
  if (!_isFullscreen || !_fullscreenPresented || _episodeQueueItems.count < 1 ||
      ![_episodeQueueSessionId isEqualToString:_sessionId] || _episodePickerOverlay != nil) return;
  UIView *host = _fullscreenController.view;
  if (host == nil) return;

  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  _episodePickerRevision += 1;
  [_episodeThumbnailRequests removeAllObjects];
  _episodePickerSessionId = [_sessionId copy];
  _episodePickerViewGeneration = _viewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  _fullscreenController.episodePickerEscapeHandler = ^{
    [weakSelf closeEpisodePickerOverlay];
    [weakSelf closeControlPopover];
  };

  UIView *overlay = [[UIView alloc] initWithFrame:host.bounds];
  overlay.translatesAutoresizingMaskIntoConstraints = NO;
  overlay.backgroundColor = UIColor.clearColor;
  overlay.accessibilityViewIsModal = YES;

  UIButton *backdrop = [UIButton buttonWithType:UIButtonTypeCustom];
  backdrop.translatesAutoresizingMaskIntoConstraints = NO;
  backdrop.isAccessibilityElement = NO;
  backdrop.accessibilityElementsHidden = YES;
  [backdrop addTarget:self action:@selector(closeEpisodePickerOverlay) forControlEvents:UIControlEventTouchUpInside];
  [overlay addSubview:backdrop];

  UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
  layout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
  layout.itemSize = CGSizeMake(168, 152);
  layout.minimumLineSpacing = 12;
  layout.sectionInset = UIEdgeInsetsMake(4, 12, 4, 12);
  UICollectionView *collection = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
  collection.translatesAutoresizingMaskIntoConstraints = NO;
  collection.backgroundColor = UIColor.clearColor;
  collection.showsHorizontalScrollIndicator = NO;
  collection.alwaysBounceHorizontal = YES;
  collection.decelerationRate = UIScrollViewDecelerationRateFast;
  collection.dataSource = self;
  collection.delegate = self;
  [collection registerClass:OrvexEpisodePickerCell.class forCellWithReuseIdentifier:@"episode-picker-cell"];
  UIView *bottomShade = [[OrvexEpisodeBackdrop alloc] initWithFrame:CGRectZero];
  bottomShade.translatesAutoresizingMaskIntoConstraints = NO;
  bottomShade.userInteractionEnabled = NO;
  [overlay addSubview:bottomShade];
  [NSLayoutConstraint activateConstraints:@[
    [bottomShade.leadingAnchor constraintEqualToAnchor:overlay.leadingAnchor],
    [bottomShade.trailingAnchor constraintEqualToAnchor:overlay.trailingAnchor],
    [bottomShade.bottomAnchor constraintEqualToAnchor:overlay.bottomAnchor],
    [bottomShade.heightAnchor constraintEqualToConstant:178],
  ]];
  [overlay addSubview:collection];

  UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
  closeButton.translatesAutoresizingMaskIntoConstraints = NO;
  [closeButton setTitle:@"×" forState:UIControlStateNormal];
  closeButton.titleLabel.font = [UIFont systemFontOfSize:30 weight:UIFontWeightRegular];
  closeButton.tintColor = UIColor.whiteColor;
  closeButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
  closeButton.layer.cornerRadius = 22;
  closeButton.clipsToBounds = YES;
  closeButton.accessibilityLabel = @"关闭选集";
  [closeButton addTarget:self action:@selector(closeEpisodePickerOverlay) forControlEvents:UIControlEventTouchUpInside];
  [overlay addSubview:closeButton];

  [host addSubview:overlay];
  _episodePickerOverlay = overlay;
  _episodePickerCollectionView = collection;
  _episodePickerCloseButton = closeButton;
  [self layoutOverlayControls];
  [NSLayoutConstraint activateConstraints:@[
    [overlay.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
    [overlay.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
    [overlay.topAnchor constraintEqualToAnchor:host.topAnchor],
    [overlay.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    [backdrop.leadingAnchor constraintEqualToAnchor:overlay.leadingAnchor],
    [backdrop.trailingAnchor constraintEqualToAnchor:overlay.trailingAnchor],
    [backdrop.topAnchor constraintEqualToAnchor:overlay.topAnchor],
    [backdrop.bottomAnchor constraintEqualToAnchor:overlay.bottomAnchor],
    [collection.leadingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.leadingAnchor],
    [collection.trailingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.trailingAnchor],
    [collection.bottomAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.bottomAnchor constant:-8],
    [collection.heightAnchor constraintEqualToConstant:160],
    [closeButton.topAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.topAnchor constant:12],
    [closeButton.trailingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.trailingAnchor constant:-16],
    [closeButton.widthAnchor constraintEqualToConstant:44],
    [closeButton.heightAnchor constraintEqualToConstant:44],
  ]];
  [_fullscreenController.view bringSubviewToFront:overlay];
  [_fullscreenController becomeFirstResponder];
  [collection reloadData];
  [host layoutIfNeeded];
  if (_episodeQueueCurrentIndex >= 0 && _episodeQueueCurrentIndex < (NSInteger)_episodeQueueItems.count) {
    [collection scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:_episodeQueueCurrentIndex inSection:0]
                        atScrollPosition:UICollectionViewScrollPositionLeft
                                animated:NO];
  }
  UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, closeButton);
}

- (void)closeEpisodePickerOverlay
{
  if (_episodePickerOverlay == nil) return;
  _episodePickerRevision += 1;
  [_episodeThumbnailRequests removeAllObjects];
  [_episodePickerCollectionView setDataSource:nil];
  [_episodePickerCollectionView setDelegate:nil];
  [_episodePickerOverlay removeFromSuperview];
  _episodePickerOverlay = nil;
  _episodePickerCollectionView = nil;
  _episodePickerCloseButton = nil;
  _episodePickerSessionId = nil;
  _episodePickerViewGeneration = 0;
  [self layoutOverlayControls];
  if (_isFullscreen && !_isExitingFullscreen) [self showFullscreenControlsAndScheduleHide];
  if (_fullscreenController != nil) [_fullscreenController becomeFirstResponder];
}

- (void)episodePickerItemSelectedAtIndex:(NSInteger)index
{
  if (!_isFullscreen || _episodePickerOverlay == nil ||
      _episodePickerViewGeneration != _viewGeneration ||
      ![_episodePickerSessionId isEqualToString:_sessionId] ||
      ![_episodeQueueSessionId isEqualToString:_sessionId] ||
      index < 0 || index >= (NSInteger)_episodeQueueItems.count) return;
  if (index == _episodeQueueCurrentIndex) {
    [self closeEpisodePickerOverlay];
    return;
  }
  NSString *capturedSessionId = [_sessionId copy];
  NSUInteger capturedGeneration = _viewGeneration;
  [self closeEpisodePickerOverlay];
  if (capturedGeneration != _viewGeneration || ![capturedSessionId isEqualToString:_sessionId]) return;
  _activeControlType = @"episodeSelection";
  [self emitControlEvent:@"episodeSelected"
               requestId:@""
                   value:[NSString stringWithFormat:@"%ld", (long)index]
                   error:nil];
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section
{
  return collectionView == _episodePickerCollectionView ? (NSInteger)_episodeQueueItems.count : 0;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                            cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
  OrvexEpisodePickerCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"episode-picker-cell"
                                                                            forIndexPath:indexPath];
  if (indexPath.item < 0 || indexPath.item >= (NSInteger)_episodeQueueItems.count) return cell;
  NSDictionary<NSString *, id> *item = _episodeQueueItems[(NSUInteger)indexPath.item];
  NSString *mediaId = [item[@"mediaId"] isKindOfClass:NSString.class] ? item[@"mediaId"] : @"";
  NSString *relativePath = [item[@"relativePath"] isKindOfClass:NSString.class] ? item[@"relativePath"] : @"";
  NSString *folderGrant = [item[@"folderGrant"] isKindOfClass:NSString.class] ? item[@"folderGrant"] : @"";
  NSString *folderPath = [item[@"folderPath"] isKindOfClass:NSString.class] ? item[@"folderPath"] : @"";
  NSString *title = [item[@"title"] isKindOfClass:NSString.class] ? item[@"title"] : @"";
  cell.representedMediaId = mediaId;
  [cell configureWithTitle:title episodeLabel:[item[@"episodeLabel"] isKindOfClass:NSString.class] ? item[@"episodeLabel"] : @"" selected:indexPath.item == _episodeQueueCurrentIndex accent:[UIColor colorWithRed:0.43 green:0.9 blue:0.35 alpha:1]];
  if (mediaId.length == 0 || relativePath.length == 0 || cell.thumbnailView.image != nil) return cell;
  NSUInteger capturedRevision = _episodePickerRevision;
  NSString *requestKey = [NSString stringWithFormat:@"%lu:%@:%ld:%@", (unsigned long)capturedRevision,
      _episodePickerSessionId, (long)_episodePickerViewGeneration, mediaId];
  if ([_episodeThumbnailRequests containsObject:requestKey]) return cell;
  [_episodeThumbnailRequests addObject:requestKey];
  NSString *capturedSessionId = [_episodePickerSessionId copy];
  NSUInteger capturedGeneration = _episodePickerViewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak OrvexEpisodePickerCell *weakCell = cell;
  [[OrvexThumbnailCache sharedCache] requestMediaId:mediaId relativePath:relativePath
                                        folderGrant:folderGrant folderPath:folderPath
                                          fileGrant:[item[@"fileGrant"] isKindOfClass:NSString.class] ? item[@"fileGrant"] : @""
                                       fileIdentity:[item[@"fileIdentity"] isKindOfClass:NSString.class] ? item[@"fileIdentity"] : @""
                                         completion:^(UIImage *image) {
    RCTOrvexVLCPlayer *strongSelf = weakSelf;
    OrvexEpisodePickerCell *strongCell = weakCell;
    if (strongSelf == nil) return;
    [strongSelf->_episodeThumbnailRequests removeObject:requestKey];
    if (strongCell == nil || image == nil || strongSelf->_episodePickerOverlay == nil ||
        strongSelf->_episodePickerRevision != capturedRevision ||
        strongSelf->_viewGeneration != capturedGeneration ||
        ![strongSelf->_sessionId isEqualToString:capturedSessionId] ||
        ![strongCell.representedMediaId isEqualToString:mediaId]) return;
    strongCell.thumbnailView.image = image;
  }];
  return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
  if (collectionView == _episodePickerCollectionView) {
    [self episodePickerItemSelectedAtIndex:indexPath.item];
  }
}

- (void)createPlayerForCurrentSession
{
  if (_player != nil) return;
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  VLCMediaPlayer *player = OrvexSubtitleStyleIsDefault(style)
      ? [[VLCMediaPlayer alloc] init]
      : [[VLCMediaPlayer alloc] initWithOptions:OrvexSubtitleStylePlayerOptions()];
  player.drawable = _videoView;
#if ORVEX_NATIVE_PIP_DRAWABLE
  if ([_videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
    [(OrvexNativePiPDrawable *)_videoView bindPlayer:player];
  }
#endif
  @synchronized(self) {
    _player = player;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  VLCMediaPlayer *source = _player;
  __weak VLCMediaPlayer *weakSource = source;
  __weak RCTOrvexVLCPlayer *weakHost = self;
  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  BOOL (^matchesOwner)(RCTOrvexVLCPlayer *, VLCMediaPlayer *) = ^BOOL(RCTOrvexVLCPlayer *host, VLCMediaPlayer *player) {
    return host && player && player == host->_player && session.length > 0 &&
        generation == host->_viewGeneration && [session isEqualToString:host->_sessionId];
  };
  OrvexModernProductionTransportRelay *relay = [OrvexModernProductionTransportRelay new];
  relay.onState = ^(VLCMediaPlayerState state) {
    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *host = weakHost;
      if (matchesOwner(host, weakSource)) [host processObservedPlaybackState:state];
    });
  };
  relay.onTime = ^(NSNotification *notification) {
    VLCMediaPlayer *callbackPlayer = notification.object;
    if (callbackPlayer != weakSource) return;
    BOOL playing = callbackPlayer.isPlaying;
    NSInteger position = MAX(0, callbackPlayer.time.intValue);
    NSTimeInterval observedAt = CACurrentMediaTime();
    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *host = weakHost;
      if (matchesOwner(host, callbackPlayer))
        [host processObservedTimeAt:observedAt position:position playing:playing];
    });
  };
  relay.onStopping = ^(VLCMediaPlayer *player, VLCMedia *media, VLCMediaPlayerStoppingReason reason) {
    if (player != weakSource || media == nil) return;
    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *host = weakHost;
      if (!matchesOwner(host, player) || player.media != media) return;
      if (reason == VLCMediaPlayerStoppingReasonError) host->_playbackErrorObserved = YES;
      if (reason == VLCMediaPlayerStoppingReasonEndOfStream && !host->_playbackErrorObserved &&
          player.state != VLCMediaPlayerStateError && !host->_naturalEndReached) {
        host->_subtitlePlaybackPaused = NO;
        if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
          [host stopSystemVolumeObservation];
          [host hideVolumeFeedback];
          [host cancelActiveGestureRestoringRate:YES];
        }
        [host completeNaturalPlaybackEnd];
      }
    });
  };
  _modernTransportRelay = relay;
  source.delegate = relay;
#else
  _player.delegate = self;
#endif
}

- (void)startProgressTimerIfNeeded
{
  if (_progressTimer != nil) return;
  __weak __typeof__(self) weakSelf = self;
  _progressTimer = [NSTimer scheduledTimerWithTimeInterval:0.4 repeats:YES block:^(NSTimer * _Nonnull timer) {
    __strong __typeof__(weakSelf) owner = weakSelf;
    if (!owner) { [timer invalidate]; return; }
    [owner refreshProgress];
  }];
}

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
    _backGlass, _forwardGlass, _speedGlass, _subtitleGlass, _audioGlass, _settingsGlass, _fitGlass,
    _portraitReturnGlass, _portraitMoreGlass];
  UIImageSymbolConfiguration *coreConfig = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold];
  UIImageSymbolConfiguration *playConfig = [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold];
  UIImageSymbolConfiguration *utilityConfig = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium];
  for (UIVisualEffectView *glass in @[_lockGlass, _pickGlass, _fullscreenGlass, _fitGlass, _portraitReturnGlass, _portraitMoreGlass]) {
    UIButton *btn = (UIButton *)glass.contentView.subviews.firstObject;
    if ([btn isKindOfClass:UIButton.class]) [btn setPreferredSymbolConfiguration:coreConfig forImageInState:UIControlStateNormal];
  }
  [_playButton setPreferredSymbolConfiguration:playConfig forImageInState:UIControlStateNormal];
  for (UIVisualEffectView *glass in @[_episodesGlass, _previousGlass, _nextGlass, _backGlass, _forwardGlass, _subtitleGlass, _audioGlass, _settingsGlass]) {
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
  _subtitleGlass.frame = CGRectMake(w - 160, bottom, 44, 44);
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
        _backGlass, _forwardGlass, _speedGlass, _subtitleGlass, _audioGlass, _settingsGlass, _fitGlass, _lockGlass]) view.hidden = YES;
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
      _pickGlass.hidden = NO;
      _pickGlass.frame = CGRectMake(MAX(8, w / 2 - 22), MAX(88, h / 2 + 4), 44, 44);
      for (UIView *view in @[_playGlass, _timeLabel, _timeline, _durationLabel, _fullscreenGlass, _portraitMoreGlass, _bottomScrimView]) view.hidden = YES;
    }
  }
  [self updatePlaybackIcon];
  if (_episodePickerOverlay != nil) {
    for (UIView *view in @[_timeline, _timeLabel, _durationLabel, _previousGlass, _nextGlass, _backGlass, _forwardGlass,
        _playGlass, _episodesGlass, _speedGlass, _subtitleGlass, _audioGlass, _settingsGlass, _fitGlass, _lockGlass,
        _topScrimView, _bottomScrimView]) view.hidden = YES;
  }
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
}

#if ORVEX_NATIVE_PIP_DRAWABLE
- (void)refreshNativePiPButton
{
  OrvexNativePiPDrawable *drawable = [_videoView isKindOfClass:OrvexNativePiPDrawable.class]
      ? (OrvexNativePiPDrawable *)_videoView : nil;
  BOOL allowed = _playerVisible && !_controlsLocked && _player.media != nil &&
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
  [_playButton setTitle:nil forState:UIControlStateNormal];
  [_playButton setImage:[UIImage systemImageNamed:_player.isPlaying ? @"pause.fill" : @"play.fill"] forState:UIControlStateNormal];
  _playButton.accessibilityLabel = _player.isPlaying ? @"暂停" : @"播放";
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

- (void)stageEndedReplayPosition:(NSInteger)milliseconds
{
  if (!_naturalEndReached || _player.media == nil) return;
  NSInteger duration = MAX(0, _player.media.length.intValue);
  if (duration <= 0) return;
  _endedReplayPositionMs = MAX(0, MIN(duration, milliseconds));
  _pausedSeekTargetMs = @(_endedReplayPositionMs);
  _timeline.value = (float)((double)_endedReplayPositionMs / duration);
  NSInteger seconds = _endedReplayPositionMs / 1000;
  _seekTargetLabel.text = [NSString stringWithFormat:@"定位目标 %02ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
  _seekTargetLabel.hidden = NO;
  // Keep completed history terminal. Play explicitly opens this position in a
  // new session; scrubbing at EOF never resumes or checkpoints the dead input.
  [self layoutOverlayControls];
}

- (void)skipBy:(NSInteger)milliseconds
{
  [self resetTapTransportFeedback];
  if (_naturalEndReached) {
    NSInteger base = _pausedSeekTargetMs ? _pausedSeekTargetMs.integerValue : _player.time.intValue;
    [self stageEndedReplayPosition:base + milliseconds];
    return;
  }
  if (_player.media == nil || !_player.isSeekable || _player.media.length.intValue <= 0) {
#if ORVEX_TEST_DIAGNOSTICS
    NSLog(@"[OrvexTestDiagnostic] skip unavailable seekable=%d duration=%d", _player.isSeekable, _player.media.length.intValue);
#endif
    return;
  }
  [self cancelPendingResumeForManualSeek];
  NSInteger base = (!_player.isPlaying && _pausedSeekTargetMs) ? _pausedSeekTargetMs.integerValue : _player.time.intValue;
  NSInteger target = MAX(0, MIN(_player.media.length.intValue, base + milliseconds));
  // Use the same normalized seek path as the timeline. Do not resume a paused
  // player and do not synthesize progress: the label remains VLC's readback.
  BOOL wasPaused = !_player.isPlaying;
#if ORVEX_CANONICAL_ASS_SEEK
  if ([_canonicalASSSeek seekToMilliseconds:target allowOrdinaryFallback:YES] == OrvexCanonicalASSSeekRejected) return;
#else
  _player.position = (float)((double)target / (double)_player.media.length.intValue);
#endif
  _resumeManualSubmittedAt=CACurrentMediaTime();
  // VLCKit 3 keeps public time/position cached while paused even though the
  // decoded video frame seeks. Keep requested intent explicit and separate from
  // confirmed progress; never write this value to events or playback history.
  if (wasPaused) {
    _pausedSeekTargetMs = @(target);
    NSInteger seconds = target / 1000;
    _seekTargetLabel.text = [NSString stringWithFormat:@"定位目标 %02ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
  } else {
    _pausedSeekTargetMs = nil; _seekTargetLabel.hidden = YES;
  }
#if ORVEX_TEST_DIAGNOSTICS
  NSLog(@"[OrvexTestDiagnostic] skip accepted target=%ld actual=%d seekable=%d playing=%d position=%.4f", (long)target, _player.time.intValue, _player.isSeekable, _player.isPlaying, _player.position);
  NSUInteger generation = _viewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *strongSelf = weakSelf;
    if (strongSelf == nil || strongSelf->_viewGeneration != generation) return;
    NSLog(@"[OrvexTestDiagnostic] skip readback actual=%d seekable=%d playing=%d position=%.4f", strongSelf->_player.time.intValue, strongSelf->_player.isSeekable, strongSelf->_player.isPlaying, strongSelf->_player.position);
  });
#endif
  [self refreshProgress];
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
}
- (void)skipBack { [self skipBy:-10000]; }
- (void)skipForward { [self skipBy:10000]; }
- (void)selectAdjacentEpisode:(NSInteger)offset
{
  NSInteger index = _episodeQueueCurrentIndex + offset;
  if (![_episodeQueueSessionId isEqualToString:_sessionId] || index < 0 || index >= (NSInteger)_episodeQueueItems.count) return;
  _activeControlType = @"episodeSelection";
  [self emitControlEvent:@"episodeSelected" requestId:@"" value:[NSString stringWithFormat:@"%ld", (long)index] error:nil];
}
- (void)previousEpisode { [self selectAdjacentEpisode:-1]; }
- (void)nextEpisode { [self selectAdjacentEpisode:1]; }
- (void)requestOverlayControl:(NSString *)type value:(NSString *)value
{
  if (_player.media == nil || _sessionId.length == 0) return;
  [self closeControlPopover];
  _activeControlType = type;
  [self emitControlEvent:@"controlRequested" requestId:@"" value:value error:nil];
}
- (void)toggleVideoFit
{
  NSString *nextFit = [_currentFit isEqualToString:@"full"] ? @"stretch"
      : ([_currentFit isEqualToString:@"stretch"] ? @"fill" : @"full");
  [self applyNativeFitMode:nextFit];
}
- (void)showSpeedPopover { [self showControlPopover:@"rate"]; }
- (void)showSubtitlePopover {
  if (_isFullscreen && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showSubtitlePanelPage:@"root"];
  else [self showControlPopover:@"subtitle"];
}
- (void)showAudioPopover { [self showControlPopover:@"audio"]; }
- (void)showSettingsPopover { [self showControlPopover:@"settings"]; }
// Directory scan authorization never survives a scope/intent exit.
- (void)invalidateSubtitleDirectoryContext:(BOOL)notifyJS
{
  BOOL hadContext = _subtitleDirectoryToken.length;
  if (!hadContext && !_pendingSubtitleCandidate.length) return;
  _subtitleDirectoryToken = nil;
  _subtitleIntentRevision += 1;
  if (_pendingSubtitleCandidate.length) [self cancelPendingExternalSubtitlePicker];
  if (notifyJS && hadContext) {
    NSString *previousType = _activeControlType;
    _activeControlType = @"subtitleDirectoryInvalidate";
    [self emitControlEvent:@"controlRequested" requestId:@"" value:@"" error:nil];
    _activeControlType = previousType;
  }
}
- (NSString *)subtitleDirectoryRequestJSON:(NSString *)token
{
  NSMutableDictionary *payload = [@{@"token":token, @"smartEnabled":@(_subtitleSmartMatching),
    @"explicitIntent":_subtitleManualIntent ? @"manual" : @"none"} mutableCopy];
  NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
}
- (void)closeControlPopover
{
  [self settleAppliedManualSubtitleBeforeDismiss];
  [self invalidateSubtitleDirectoryContext:YES];
  _subtitleDirectoryToken = nil;
  if (_pendingSubtitleCandidate.length) {
    _subtitleIntentRevision += 1;
    [self cancelPendingExternalSubtitlePicker];
  }
  if (_controlPopover == nil) return;
  _subtitleSlotIndex = 0;
  [_controlPopover removeFromSuperview]; _controlPopover = nil; _controlPopoverGlass = nil; _subtitleChildGlass = nil; _subtitlePanelPage = nil; _controlPopoverKind = nil;
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
}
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
    [self closeControlPopover]; [self closeEpisodePickerOverlay];
    [_fullscreenHideTimer invalidate]; _fullscreenHideTimer = nil;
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
    _controlPopoverKind = @"subtitlePanel"; _controlPopoverHostSize = host.bounds.size;
    UIButton *backdrop = [[UIButton alloc] initWithFrame:host.bounds];
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    backdrop.accessibilityLabel = @"关闭字幕菜单";
    [backdrop addTarget:self action:@selector(closeControlPopover) forControlEvents:UIControlEventTouchUpInside];
    [_controlPopover addSubview:backdrop];
    _controlPopoverGlass = [[UIVisualEffectView alloc] initWithEffect:OrvexSubtitleGlassEffect()];
    _controlPopoverGlass.layer.cornerRadius = 24; _controlPopoverGlass.clipsToBounds = YES;
    [_controlPopover addSubview:_controlPopoverGlass]; [self updateControlGlass:_controlPopoverGlass];
    [host addSubview:_controlPopover];
  }
  BOOL openingPopover = (_subtitlePanelPage == nil);
  if ([_subtitlePanelPage isEqualToString:@"local"] && ![page isEqualToString:@"local"]) {
    [self settleAppliedManualSubtitleBeforeDismiss];
    [self invalidateSubtitleDirectoryContext:YES];
    _subtitleDirectoryToken = nil;
    if (_pendingSubtitleCandidate.length) { _subtitleIntentRevision += 1; [self cancelPendingExternalSubtitlePicker]; }
  }
  if (!_subtitleParseRequested && !_subtitleInventoryResolved) {
    // A deliberate menu reopening may retry after the automatic bounded budget.
    if (_subtitleParseAttempts >= 3) { _subtitleParseAttempts = 0; _subtitleParseRetryAfter = 0; }
    [self requestSubtitleInventoryParseIfNeeded];
  }
  NSString *previousPage = _subtitlePanelPage;
  _subtitlePanelPage = page;
  if (!_subtitleInventoryResolved) {
    [self refreshEmbeddedSubtitleInventory];
  }
  [self renderSubtitlePanel];
  if ([page isEqualToString:@"online"] && !_onlineSubtitleSearched && !_onlineSubtitleSearching) {
    [self searchOnlineSubtitlesWithQuery:nil];
  }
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
    UIView *focus = [page isEqual:@"root"] ? [_controlPopoverGlass.contentView viewWithTag:100 + (index == NSNotFound ? 0 : index)] : [_subtitleChildGlass.contentView viewWithTag:200];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, focus);
  }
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
  NSArray<NSNumber *> *selectedSubtitles = [[self modernProductionTracks] observedSelectedSubtitleTokens];
  NSNumber *currentSlotToken = [self activeObservedSubtitleTokenForSlot:_subtitleSlotIndex];
  NSNumber *otherSlotToken = [self activeObservedSubtitleTokenForSlot:(_subtitleSlotIndex == 1 ? 0 : 1)];
#else
  int legacySelected = _player.currentVideoSubTitleIndex;
  NSArray<NSNumber *> *selectedSubtitles = legacySelected >= 0 ? @[@(legacySelected)] : @[];
  NSNumber *currentSlotToken = (_subtitleSlotIndex == 0 && legacySelected >= 0) ? @(legacySelected) : nil;
  NSNumber *otherSlotToken = (_subtitleSlotIndex == 1 && legacySelected >= 0) ? @(legacySelected) : nil;
#endif
  BOOL currentSlotOff = (currentSlotToken == nil);

  NSMutableArray<NSNumber *> *mountedAITokens = [NSMutableArray new];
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
      [mountedAITokens addObject:token];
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
    parentScroll = [UIScrollView new]; parentScroll.tag = 90;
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
      NSMutableDictionary *attrs = [incoming mutableCopy]; attrs[NSForegroundColorAttributeName] = OrvexSubtitleForeground(YES); return attrs;
    };
    config.contentInsets = NSDirectionalEdgeInsetsMake(6, 10, 6, row[@"page"] ? 30 : 12);
    config.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
    button.configuration = config;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.accessibilityTraits |= isSelected ? UIAccessibilityTraitSelected : 0;
    button.accessibilityLabel = config.subtitle.length ? [NSString stringWithFormat:@"%@，%@", row[@"title"], config.subtitle] : row[@"title"];
    if (row[@"page"]) {
      UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
      chevron.tag = 110; chevron.userInteractionEnabled = NO;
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

  if (root) { [_subtitleChildGlass removeFromSuperview]; _subtitleChildGlass = nil; return; }
  BOOL isStyleSubPage = ([_subtitlePanelPage isEqualToString:@"textColor"] ||
                         [_subtitlePanelPage isEqualToString:@"outlineColor"] ||
                         [_subtitlePanelPage isEqualToString:@"font"]);
  NSUInteger pageIndex = isStyleSubPage ? [pages indexOfObject:@"style"] : [pages indexOfObject:_subtitlePanelPage];
  if (pageIndex == NSNotFound) return;
  if (!_subtitleChildGlass) {
    _subtitleChildGlass = [[UIVisualEffectView alloc] initWithEffect:OrvexSubtitleChildGlassEffect()];
    _subtitleChildGlass.layer.cornerRadius = 24; _subtitleChildGlass.clipsToBounds = YES;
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

  NSMutableArray<NSDictionary *> *rows = [NSMutableArray new];
  if ([_subtitlePanelPage isEqualToString:@"embedded"]) {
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
  } else if ([_subtitlePanelPage isEqualToString:@"local"]) {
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
  } else if ([_subtitlePanelPage isEqualToString:@"online"]) {
    NSString *effectiveQuery = [self effectiveOnlineSubtitleQuery];
    NSString *tokenState = OrvexOnlineSubtitleReadAssrtToken().length > 0 ? @"已配置" : @"未配置（可选）";
    if (_onlineSubtitleStatus.length > 0) {
      [rows addObject:@{@"title":_onlineSubtitleStatus, @"info":@YES}];
    }
    [rows addObject:@{
      @"title":[NSString stringWithFormat:@"关键词：%@", effectiveQuery.length > 0 ? effectiveQuery : @"未识别（点击输入）"],
      @"action":@"onlineEditQuery",
    }];
    [rows addObject:@{
      @"title":_onlineSubtitleSearching ? @"正在搜索…" : @"重新搜索",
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
  } else if ([_subtitlePanelPage isEqualToString:@"ai"]) {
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
  } else if ([_subtitlePanelPage isEqualToString:@"style"] || isStyleSubPage) {
    // Style controls use dedicated dark-card sliders/grid below; leave generic rows empty.
  }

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

  UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem]; back.tag = 200;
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
  header.imagePadding = 10; header.baseForegroundColor = OrvexSubtitleForeground(NO);
  header.contentInsets = NSDirectionalEdgeInsetsMake(4, 10, 4, 34);
  back.configuration = header; back.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
  back.accessibilityLabel = isStyleSubPage ? @"返回字幕设置" : [NSString stringWithFormat:@"收起%@", titles[pageIndex]];
  UIImageView *collapse = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(isStyleSubPage ? @"chevron.left" : @"chevron.down")]];
  collapse.tintColor = UIColor.secondaryLabelColor;
  collapse.frame = isStyleSubPage ? CGRectMake(width - 36, 15, 9, 14) : CGRectMake(width - 42, 16, 14, 9);
  [back addSubview:collapse];
  [back addAction:[UIAction actionWithHandler:^(UIAction *action) {
    [weakSelf showSubtitlePanelPage:(isStyleSubPage ? @"style" : @"root")];
  }] forControlEvents:UIControlEventTouchUpInside];
  [content addSubview:back];
  UIView *separator = [[UIView alloc] initWithFrame:CGRectMake(16, 48, width - 32, .5)]; separator.backgroundColor = UIColor.separatorColor; [content addSubview:separator];
  if (statusHeight) {
    UILabel *status = [[UILabel alloc] initWithFrame:CGRectMake(16, 50, width - 32, statusHeight)];
    status.text = _subtitleDirectoryStatus; status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    status.textColor = OrvexSubtitleForeground(YES); status.numberOfLines = 2; [content addSubview:status];
  }
  UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(8, 50 + statusHeight, width - 16, height - 50 - statusHeight)];
  scroll.tag = 201;
  scroll.clipsToBounds = YES;
  [content addSubview:scroll];
  scroll.contentSize = CGSizeMake(width - 16, totalContentHeight);
  if ([_subtitlePanelPage isEqualToString:@"style"]) {
    CGFloat innerW = MAX(0, width - 24);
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

    // 5. 2x2 Grid: 粗体 / 斜体 / 文字颜色 / 描边颜色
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
  } else if ([_subtitlePanelPage isEqualToString:@"textColor"] || [_subtitlePanelPage isEqualToString:@"outlineColor"]) {
    BOOL pickingOutline = [_subtitlePanelPage isEqualToString:@"outlineColor"];
    CGFloat innerW = MAX(0, width - 24);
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
  } else if ([_subtitlePanelPage isEqualToString:@"font"]) {
    CGFloat innerW = MAX(0, width - 24);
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
  __block CGFloat rowY = 0;
  [rows enumerateObjectsUsingBlock:^(NSDictionary *row, NSUInteger index, BOOL *stop) {
    CGFloat itemHeight = row[@"candidate"] ? 78 : 50;
    if (row[@"onlineItem"]) itemHeight = 74;
    CGRect frame = CGRectMake(4, rowY, width - 24, itemHeight - 2); rowY += itemHeight;
    if ([row[@"action"] isEqualToString:@"smart"]) {
      UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(frame.origin.x + 12, frame.origin.y, frame.size.width - 76, 48)];
      label.text = @"智能匹配"; label.textColor = OrvexSubtitleForeground(NO); label.font = [UIFont systemFontOfSize:15]; [scroll addSubview:label];
      UISwitch *toggle = [UISwitch new]; toggle.frame = CGRectMake(width - 88, frame.origin.y + 8, 51, 31); toggle.on = self->_subtitleSmartMatching;
      toggle.accessibilityLabel = @"智能匹配"; toggle.accessibilityIdentifier = @"subtitle-child-smart";
      [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
        owner->_subtitleSmartMatching = [(UISwitch *)action.sender isOn];
        if (owner->_subtitleSmartMatching) [owner scanSubtitleDirectory];
        else {
          [owner invalidateSubtitleDirectoryContext:YES];
          owner->_subtitleDirectoryToken = nil; owner->_subtitleIntentRevision += 1;
          if (owner->_pendingSubtitleCandidate.length) [owner cancelPendingExternalSubtitlePicker];
          owner->_subtitleDirectoryStatus = @"智能匹配已关闭"; [owner renderSubtitlePanel];
        }
      }] forControlEvents:UIControlEventValueChanged]; [scroll addSubview:toggle]; return;
    }
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem]; button.frame = frame;
    NSString *label = row[@"title"]; NSString *prefix = [row[@"selected"] boolValue] ? @"✓  " : @"";
    [button setTitle:[NSString stringWithFormat:@"%@%@%@", prefix, label, row[@"page"] ? @"  ›" : @""] forState:UIControlStateNormal];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.titleLabel.font = [UIFont systemFontOfSize:15]; button.titleLabel.numberOfLines = 2;
    button.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [button setTitleColor:([row[@"destructive"] boolValue] ? UIColor.systemRedColor : OrvexSubtitleForeground(NO)) forState:UIControlStateNormal];
    if ([row[@"destructive"] boolValue]) [button setTitleColor:UIColor.tertiaryLabelColor forState:UIControlStateDisabled];
    button.accessibilityIdentifier = [@"subtitle-child-" stringByAppendingString:row[@"onlineItem"] ? ([@"online-" stringByAppendingString:row[@"onlineItem"][@"id"] ?: @"item"]) : (row[@"track"] ? [NSString stringWithFormat:@"track-%@", row[@"track"]] : (row[@"candidate"] ?: row[@"action"] ?: row[@"page"] ?: @"info"))];
    if (row[@"candidate"]) {
      UIButtonConfiguration *candidate = [UIButtonConfiguration plainButtonConfiguration];
      candidate.title = [NSString stringWithFormat:@"%@%@%@", prefix, [row[@"recommended"] boolValue] ? @"推荐 · " : @"", label];
      candidate.subtitle = row[@"reason"]; candidate.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
      candidate.baseForegroundColor = OrvexSubtitleForeground(NO);
      candidate.subtitleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *incoming) {
        NSMutableDictionary *attrs = [incoming mutableCopy]; attrs[NSForegroundColorAttributeName] = OrvexSubtitleForeground(YES); return attrs;
      }; candidate.contentInsets = NSDirectionalEdgeInsetsMake(6, 8, 6, 8);
      button.configuration = candidate; button.titleLabel.numberOfLines = 2;
    } else if (row[@"onlineItem"]) {
      UIButtonConfiguration *onlineCfg = [UIButtonConfiguration plainButtonConfiguration];
      onlineCfg.title = [NSString stringWithFormat:@"%@%@", prefix, label];
      onlineCfg.subtitle = row[@"subtitle"] ?: @"网络字幕";
      onlineCfg.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
      onlineCfg.baseForegroundColor = OrvexSubtitleForeground(NO);
      onlineCfg.subtitleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *incoming) {
        NSMutableDictionary *attrs = [incoming mutableCopy]; attrs[NSForegroundColorAttributeName] = OrvexSubtitleForeground(YES); return attrs;
      };
      onlineCfg.contentInsets = NSDirectionalEdgeInsetsMake(6, 8, 6, 8);
      button.configuration = onlineCfg;
      button.titleLabel.numberOfLines = 2;
    }
    button.accessibilityLabel = row[@"candidate"] ? [NSString stringWithFormat:@"%@%@，%@", [row[@"recommended"] boolValue] ? @"推荐，" : @"", label, row[@"reason"]] : label;
    button.accessibilityTraits |= [row[@"selected"] boolValue] ? UIAccessibilityTraitSelected : 0;
    button.enabled = ![row[@"info"] boolValue] && ![row[@"disabled"] boolValue];
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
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
      }
      else if ([row[@"action"] isEqualToString:@"import"]) [owner requestOverlayControl:@"externalSubtitlePick" value:@""];
      else if ([row[@"action"] isEqualToString:@"cycleFontScale"]) {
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
        [owner startAISubtitleGenerationForRequestId:nil];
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
      } else if (row[@"candidate"]) [owner loadDirectorySubtitle:row[@"candidate"] automatic:NO];
    }] forControlEvents:UIControlEventTouchUpInside]; [scroll addSubview:button];
  }];
  [self updateControlGlass:_subtitleChildGlass];
  scroll.contentOffset = CGPointMake(0, MIN(MAX(0, oldOffset.y), MAX(0, scroll.contentSize.height - CGRectGetHeight(scroll.bounds))));
  if (focusedID.length) {
    UIView *restored = [back.accessibilityIdentifier isEqual:focusedID] ? back : nil;
    for (UIView *view in scroll.subviews) if ([view.accessibilityIdentifier isEqual:focusedID]) restored = view;
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, restored ?: back);
  }
}

- (void)scanSubtitleDirectory
{
  if (![self subtitleExternalActionsAllowed]) return;
  [self invalidateSubtitleDirectoryContext:YES];
  _subtitleDirectoryToken = NSUUID.UUID.UUIDString; _subtitleDirectoryScanned = YES;
  _subtitleDirectoryItems = @[]; _subtitleDirectoryStatus = @"正在扫描…";
  [self renderSubtitlePanel];
  _activeControlType = @"subtitleDirectoryScan";
  [self emitControlEvent:@"controlRequested" requestId:@"" value:[self subtitleDirectoryRequestJSON:_subtitleDirectoryToken] error:nil];
}

- (void)acceptSubtitleDirectoryResult:(NSString *)json
{
  NSDictionary *result = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
  if (![result isKindOfClass:NSDictionary.class] || ![result[@"token"] isEqual:_subtitleDirectoryToken] ||
      ![_controlPopoverKind isEqualToString:@"subtitlePanel"] || ![_subtitlePanelPage isEqual:@"local"]) return;
  _subtitleDirectoryStatus = [result[@"error"] isKindOfClass:NSString.class] ? result[@"error"] : nil;
  NSMutableArray *items = [NSMutableArray new];
  for (id item in [result[@"items"] isKindOfClass:NSArray.class] ? result[@"items"] : @[]) {
    if (![item isKindOfClass:NSDictionary.class]) continue;
    NSString *name = item[@"name"];
    if (![name isKindOfClass:NSString.class] || ![item[@"id"] isEqual:name] || ![name isEqual:name.lastPathComponent] ||
        [name containsString:@"\\"] || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound ||
        ![@[@"srt", @"ass", @"ssa", @"vtt"] containsObject:name.pathExtension.lowercaseString]) continue;
    NSString *reason = [item[@"reason"] isKindOfClass:NSString.class] ? item[@"reason"] : @"请手动核对";
    NSInteger rank = [item[@"rank"] isKindOfClass:NSNumber.class] ? [item[@"rank"] integerValue] : 0;
    BOOL recommended = [item[@"recommended"] isKindOfClass:NSNumber.class] && [item[@"recommended"] boolValue] && rank > 0;
    [items addObject:@{@"id":name, @"name":name, @"rank":@(MAX(0, MIN(3, rank))), @"reason":reason, @"recommended":@(recommended)}];
    if (items.count >= 1000) break;
  }
  _subtitleDirectoryItems = items;
  if (!_subtitleDirectoryStatus.length) _subtitleDirectoryStatus = items.count ? @"选择字幕，或开启智能匹配" : @"当前目录没有支持的字幕";
  NSString *automatic = [result[@"automaticId"] isKindOfClass:NSString.class] ? result[@"automaticId"] : nil;
  [self renderSubtitlePanel];
  if ([result[@"error"] isKindOfClass:NSString.class] && [result[@"error"] length] > 0) return;
  if (_subtitleSmartMatching && !_subtitleManualIntent && automatic.length) [self loadDirectorySubtitle:automatic automatic:YES];
  else if (_subtitleSmartMatching && _subtitleManualIntent) { _subtitleDirectoryStatus = @"保留手动选择，不自动替换"; [self renderSubtitlePanel]; }
  else if (_subtitleSmartMatching && !automatic.length && items.count) {
    BOOL recommended = NO; for (NSDictionary *item in items) if ([item[@"recommended"] boolValue]) recommended = YES;
    _subtitleDirectoryStatus = recommended ? @"已推荐候选，请查看原因并手动选择" : @"未找到可自动应用的候选，请手动核对";
    [self renderSubtitlePanel];
  }
}

- (void)loadDirectorySubtitle:(NSString *)candidate automatic:(BOOL)automatic
{
  if (![self subtitleExternalActionsAllowed]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) return;
#endif
  NSDictionary *item = nil;
  for (NSDictionary *row in _subtitleDirectoryItems) if ([row[@"id"] isEqual:candidate]) { item = row; break; }
  if (!item || _pendingSubtitleRequestId.length || !_isFullscreen || (automatic && (!_subtitleSmartMatching || _subtitleManualIntent))) return;
  if (!automatic) { _subtitleRestorePending = NO; [self invalidateSubtitleDirectoryContext:YES]; _subtitleManualIntent = YES; _subtitleIntentRevision += 1; }
  _subtitleDirectoryToken = nil;
  NSNumber *loaded = _subtitleDirectoryTracks[candidate];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSURL *loadedCopy = _subtitleTrackFiles[loaded ?: @0][@"url"];
  if (loaded && loadedCopy && [loaded isEqual:[[self modernProductionTracks] verifiedSubtitleTokenForCopiedURL:loadedCopy]]) {
    if (automatic) {
      [self modernSelectBackgroundSubtitle:loaded unavailable:NO];
      return;
    }
    [self selectSubtitleTokenForCurrentSlot:loaded];
    return;
  }
#else
  if (loaded && [_player.videoSubTitlesIndexes containsObject:loaded]) {
    if (automatic) { _player.currentVideoSubTitleIndex = loaded.intValue; [self emitTrackSnapshot]; return; }
    _activeControlType = @"subtitleTrack";
    [self emitControlEvent:@"controlRequested" requestId:@"" value:loaded.stringValue error:nil]; return;
  }
#endif
  // No filename provenance API exists for generic VLC subtitle names. Only a clean,
  // serial addition after intrinsic tracks are enumerated may use the new-track ID.
  if (_subtitleDirectoryQuarantined) {
    _subtitleDirectoryStatus = @"先前字幕轨道尚未确认，请重新打开本视频后选择，或手动导入";
    [self renderSubtitlePanel]; return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  BOOL intrinsicTracksReady = [self subtitleInventoryParseCompleted] && _subtitleInventoryResolved;
#else
  BOOL intrinsicTracksReady = [self subtitleInventoryParseCompleted];
  for (NSDictionary *track in _player.media.tracksInformation) {
    if ([track[VLCMediaTracksInformationType] isEqual:VLCMediaTracksInformationTypeText] &&
        ![_player.videoSubTitlesIndexes containsObject:track[VLCMediaTracksInformationId]]) intrinsicTracksReady = NO;
  }
#endif
  if (!intrinsicTracksReady) {
    _subtitleDirectoryStatus = @"正在确认媒体轨道，请稍后重试；也可手动导入";
    [self renderSubtitlePanel]; return;
  }
  const auto &props = *std::static_pointer_cast<const OrvexVLCPlayerProps>(_props);
  NSString *grant = [NSString stringWithUTF8String:props.sourceFolderGrant.c_str()];
  NSString *videoPath = [NSString stringWithUTF8String:props.sourceFolderPath.c_str()];
  NSString *expectedIdentity = [NSString stringWithUTF8String:props.sourceFileIdentity.c_str()];
  if (!grant.length || !videoPath.length) { _subtitleDirectoryStatus = @"没有所在文件夹权限，请手动导入"; [self renderSubtitlePanel]; return; }
  NSString *parent = [videoPath stringByDeletingLastPathComponent];
  NSString *path = parent.length ? [parent stringByAppendingPathComponent:candidate] : candidate;
  NSString *session = [_sessionId copy]; NSUInteger generation = _viewGeneration, intent = _subtitleIntentRevision;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  __weak VLCMediaPlayer *requestPlayer = _player;
  __weak VLCMedia *requestMedia = _player.media;
  NSString *expectedVideoPath = _player.media.url.URLByStandardizingPath.path;
#endif
  NSString *requestId = [@"directory-" stringByAppendingString:NSUUID.UUID.UUIDString];
  _subtitleMemoryWarning = nil;
  _pendingSubtitleRequestId = requestId; _pendingSubtitleSessionId = session; _pendingSubtitleGeneration = generation;
  _pendingSubtitleCandidate = candidate; _pendingSubtitleIntent = intent;
  _pendingSubtitleSlotIndex = _subtitleSlotIndex;
  _pendingSubtitleRemember = !automatic; _pendingSubtitleRestore = NO; _pendingSubtitleRoute = @"directory";
  _subtitleDirectoryStatus = @"正在加载字幕…"; [self renderSubtitlePanel];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    OrvexFolderScope *scope = nil; NSError *error = nil;
    NSURL *videoURL = OrvexURLForFolderPath(grant, videoPath, &scope, &error);
    BOOL sameVideo = videoURL && (!expectedIdentity.length || [OrvexCanonicalFileIdentity(videoURL) isEqual:expectedIdentity]);
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    sameVideo = sameVideo && expectedVideoPath.length && [videoURL.URLByStandardizingPath.path isEqual:expectedVideoPath];
#endif
    NSURL *url = sameVideo ? OrvexURLForFolderPath(grant, path, &scope, &error) : nil;
    NSNumber *regular = nil; [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:&error];
    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
          owner->_subtitleIntentRevision != intent || ![owner->_pendingSubtitleRequestId isEqual:requestId]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      if (!requestPlayer || !requestMedia || owner->_player != requestPlayer || owner->_player.media != requestMedia) return;
#endif
      if (!url || !regular.boolValue || error) { [owner finishExternalSubtitleRequest:requestId error:@"字幕无法访问，请重新扫描或手动导入" value:nil]; return; }
      [owner importExternalSubtitleAtURL:url directoryScope:scope];
    });
  });
}

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (BOOL)modernSubtitleMutationInProgress
{
  return _pendingSubtitleRequestId.length > 0 || _modernRememberedSubtitleRequest.length > 0;
}

- (BOOL)modernSubtitleMutationFenced
{
  return _subtitleDirectoryQuarantined;
}

- (void)modernSelectBackgroundSubtitle:(NSNumber *)target unavailable:(BOOL)unavailable
{
  if (!target || [self modernSubtitleMutationInProgress] || _subtitleDirectoryQuarantined ||
      ![self modernTrackWritesAvailable]) return;
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  NSNumber *actual = [tracks observedSelectionForSubtitles:YES];
  if (!actual) return;
  if (unavailable) _subtitleDirectoryStatus = @"上次内置字幕已变化或不唯一，请重新选择";
  if ([actual isEqual:target]) return;
  NSString *request = NSUUID.UUID.UUIDString;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  NSUInteger intent = _subtitleIntentRevision;
  __weak VLCMediaPlayer *player = _player;
  __weak VLCMedia *media = _player.media;
  _modernRememberedSubtitleRequest = request;
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
  [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
  if (![tracks submitToken:target.integerValue subtitles:YES session:session generation:generation]) {
    _modernRememberedSubtitleRequest = nil;
    _subtitleDirectoryStatus = @"VLC 无法恢复字幕，请重新选择";
    return;
  }
  [self modernObserveBackgroundSubtitle:target request:request player:player media:media
                                session:session generation:generation intent:intent attempts:20];
}

- (void)modernObserveBackgroundSubtitle:(NSNumber *)target request:(NSString *)request
                                  player:(VLCMediaPlayer *)player media:(VLCMedia *)media
                                 session:(NSString *)session generation:(NSUInteger)generation
                                  intent:(NSUInteger)intent attempts:(NSUInteger)attempts
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak VLCMediaPlayer *weakPlayer = player;
  __weak VLCMedia *weakMedia = media;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *owner = weakSelf;
    VLCMediaPlayer *p = weakPlayer; VLCMedia *m = weakMedia;
    if (!owner || ![request isEqual:owner->_modernRememberedSubtitleRequest] ||
        !p || !m || p != owner->_player || m != p.media ||
        generation != owner->_viewGeneration || ![session isEqual:owner->_sessionId]) return;
    if (intent != owner->_subtitleIntentRevision || ![owner modernTrackWritesAvailable]) {
      owner->_modernRememberedSubtitleRequest = nil;
      owner->_subtitleDirectoryQuarantined = YES;
      return;
    }
    NSNumber *actual = [[owner modernProductionTracks] observedSelectionForSubtitles:YES];
    if ([actual isEqual:target]) {
      owner->_modernRememberedSubtitleRequest = nil;
      if (target.integerValue > 0) owner->_primarySubtitleToken = target;
      else owner->_primarySubtitleToken = nil;
      owner->_secondarySubtitleToken = nil;
      owner->_lastSyncedObservedSubtitles = target.integerValue > 0 ? @[target] : @[];
      owner->_lastTracksJSON = nil;
      [owner emitTrackSnapshot];
      [owner renderSubtitlePanel];
    } else if (attempts <= 1) {
      owner->_modernRememberedSubtitleRequest = nil;
      owner->_subtitleDirectoryQuarantined = YES;
      owner->_subtitleDirectoryStatus = @"VLC 未确认字幕恢复，请重新打开视频后再选择";
      [owner renderSubtitlePanel];
    } else {
      [owner modernObserveBackgroundSubtitle:target request:request player:p media:m
                                      session:session generation:generation intent:intent attempts:attempts - 1];
    }
  });
}
#endif

// A normal dismiss is itself a later UI event. Preserve an already-applied
// explicit directory choice before cancelling unselected background work.
- (void)settleAppliedManualSubtitleBeforeDismiss
{
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  // A programmatic dismiss can run in the same turn as submit. A real later
  // readback still comes through the 150 ms polling path.
  if (_pendingSubtitleApplied && CACurrentMediaTime() < _modernPendingSubtitleReadbackNotBefore) return;
#endif
  if (_pendingSubtitleCandidate.length && _pendingSubtitleRemember && _pendingSubtitleApplied && _pendingSubtitleBaseline)
    [self confirmDirectorySubtitle:_pendingSubtitleRequestId candidate:_pendingSubtitleCandidate
                          previous:_pendingSubtitlePreviousTrack baseline:_pendingSubtitleBaseline attempts:0];
}

- (void)confirmDirectorySubtitle:(NSString *)requestId candidate:(NSString *)candidate previous:(int)previous
                       baseline:(NSArray *)baseline attempts:(NSInteger)attempts
{
  if (![_pendingSubtitleRequestId isEqual:requestId] || _pendingSubtitleIntent != _subtitleIntentRevision ||
      _pendingSubtitleGeneration != _viewGeneration || ![_pendingSubtitleSessionId isEqual:_sessionId]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (!_modernPendingSubtitlePlayer || _modernPendingSubtitlePlayer != _player ||
      !_modernPendingSubtitleMedia || _modernPendingSubtitleMedia != _player.media ||
      ![self modernTrackWritesAvailable]) return;
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  NSNumber *identified = [tracks verifiedSubtitleTokenForCopiedURL:_pendingSubtitleFileURL];
  if (identified && [baseline containsObject:identified]) identified = nil;
  NSMutableArray<NSNumber *> *newTracks = [NSMutableArray new];
  if (identified) [newTracks addObject:identified];
#else
  NSMutableArray<NSNumber *> *newTracks = [NSMutableArray new];
  for (NSNumber *track in _player.videoSubTitlesIndexes) {
    if (track.intValue >= 0 && ![baseline containsObject:track]) [newTracks addObject:track];
  }
#endif
  // Register without forced activation. Only the still-current user intent may select it.
  if (newTracks.count == 1 && !_pendingSubtitleApplied) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
    [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
    _modernPendingSubtitleTarget = identified;
    _pendingSubtitleApplied = [self applySubtitleToken:identified toSecondarySlot:(_pendingSubtitleSlotIndex == 1)
                                         preauthorized:YES session:_pendingSubtitleSessionId generation:_pendingSubtitleGeneration];
    if (!_pendingSubtitleApplied) {
      [self finishExternalSubtitleRequest:requestId error:@"字幕身份变化，VLC 未提交选择" value:nil];
      return;
    }
    _modernPendingSubtitleReadbackNotBefore = CACurrentMediaTime() + 0.10;
#else
    _pendingSubtitleApplied = YES;
    _player.currentVideoSubTitleIndex = newTracks.firstObject.intValue;
#endif
    // VLCKit queues the SPU setter. Never accept the same-turn variable readback
    // as completion; independently observe it on a later guarded event-loop turn.
    __weak RCTOrvexVLCPlayer *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      [weakSelf confirmDirectorySubtitle:requestId candidate:candidate previous:previous baseline:baseline attempts:attempts - 1];
    });
    return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSArray<NSNumber *> *observedTokens = [tracks observedSelectedSubtitleTokens];
  int actual = identified ? identified.intValue : -1;
  if (_pendingSubtitleApplied && identified && [identified isEqual:_modernPendingSubtitleTarget] &&
      [observedTokens containsObject:identified]) {
#else
  int actual = _player.currentVideoSubTitleIndex;
  if (newTracks.count == 1 && actual == newTracks.firstObject.intValue) {
#endif
    if (!_subtitleDirectoryTracks) _subtitleDirectoryTracks = [NSMutableDictionary new];
    if (candidate.length) _subtitleDirectoryTracks[candidate] = @(actual);
    if (!_subtitleTrackFiles) _subtitleTrackFiles = [NSMutableDictionary new];
    if (_pendingSubtitleFileURL) _subtitleTrackFiles[@(actual)] = @{@"url":_pendingSubtitleFileURL,
      @"name":_pendingSubtitleFileName ?: @"字幕", @"route":_pendingSubtitleRoute ?: @"import"};
    if ([_pendingSubtitleRoute isEqualToString:@"online"] && _pendingOnlineSubtitleId.length) {
      if (!_onlineSubtitleTracks) _onlineSubtitleTracks = [NSMutableDictionary new];
      _onlineSubtitleTracks[_pendingOnlineSubtitleId] = @(actual);
    }
    if (_pendingSubtitleRemember && !_pendingSubtitleRestore && _pendingSubtitleSlotIndex == 0) [self rememberSubtitleTrack:actual];
    [self finishExternalSubtitleRequest:requestId error:nil value:candidate]; return;
  }
  if (attempts <= 0) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    if (_pendingSubtitleApplied)
      [self applySubtitleToken:(previous > 0 ? @(previous) : nil) toSecondarySlot:(_pendingSubtitleSlotIndex == 1)
                       session:_pendingSubtitleSessionId generation:_pendingSubtitleGeneration];
    [self finishExternalSubtitleRequest:requestId error:@"VLC 未确认字幕选中，请重新打开本视频后再选择" value:nil]; return;
#else
    _player.currentVideoSubTitleIndex = previous;
    [self finishExternalSubtitleRequest:requestId error:@"VLC 未确认字幕选中，保留原字幕；请重新打开本视频或手动导入" value:nil]; return;
#endif
  }
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    [weakSelf confirmDirectorySubtitle:requestId candidate:candidate previous:previous baseline:baseline attempts:attempts - 1];
  });
}

- (void)refreshActiveControlPopover
{
  if (_controlPopover == nil || _controlPopoverKind.length == 0 ||
      [_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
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

  BOOL isCardRich = ([kind isEqualToString:@"rate"] || [kind isEqualToString:@"audio"] || [kind isEqualToString:@"settings"]);
  CGRect safe = CGRectInset(UIEdgeInsetsInsetRect(host.bounds, host.safeAreaInsets), 10, 10);
  CGFloat width = MIN(isCardRich ? 316.0 : 286.0, CGRectGetWidth(safe));
  CGFloat contentHeight = 0.0;
  if ([kind isEqualToString:@"rate"]) {
    contentHeight = 206.0;
  } else if ([kind isEqualToString:@"audio"]) {
    contentHeight = 84.0 + (CGFloat)rows.count * 52.0;
  } else if ([kind isEqualToString:@"settings"]) {
    contentHeight = 534.0;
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

- (UIVisualEffectView *)glassButtonWithTitle:(NSString *)title button:(UIButton **)buttonOut
{
  UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
  button.translatesAutoresizingMaskIntoConstraints = NO;
  button.accessibilityLabel = title;
  [button setTitle:title forState:UIControlStateNormal];
  [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
  button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];

  OrvexMountedGlassView *glass = [OrvexMountedGlassView new];
  glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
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
    glass.overrideUserInterfaceStyle = clearMaterial ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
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
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone) return;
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
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && !_isFullscreen &&
      !CGSizeEqualToSize(_gestureLayoutSize, self.bounds.size)) {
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
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self cancelActiveGestureRestoringRate:YES];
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
  if (_portraitFullscreenTransition) [self attachFullscreenContent];
  [presenter presentViewController:fullscreenController animated:YES completion:^{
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
    if (!strongSelf->_portraitFullscreenTransition) [strongSelf attachFullscreenContent];
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && [strongSelf phoneVolumeObservationAllowed]) {
      [strongSelf ensureSystemVolumeViewAttached];
    }
    // Portrait-origin iPhone full screen stays landscape until its explicit exit.
    // Other entry modes keep their original unrestricted controller policy.
    [strongSelf updateEpisodePickerButton];
    [strongSelf emitFullscreenChanged:YES];
    strongSelf->_fullscreenAnnounced = YES;
    [strongSelf showFullscreenControlsAndScheduleHide];
    if (!strongSelf->_portraitFullscreenTransition ||
        !UIInterfaceOrientationIsLandscape(scene.effectiveGeometry.interfaceOrientation)) {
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
  [_controlsContainer removeFromSuperview];
  _videoView.translatesAutoresizingMaskIntoConstraints = NO;
  _controlsContainer.translatesAutoresizingMaskIntoConstraints = NO;
  [host addSubview:_videoView];
  [host addSubview:_controlsContainer];
  UILayoutGuide *safeArea = host.safeAreaLayoutGuide;
  _fullscreenConstraints = @[
    [_videoView.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
    [_videoView.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
    [_videoView.topAnchor constraintEqualToAnchor:host.topAnchor],
    [_videoView.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    [_controlsContainer.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor],
    [_controlsContainer.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor],
    [_controlsContainer.topAnchor constraintEqualToAnchor:safeArea.topAnchor],
    [_controlsContainer.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
  ];
  [NSLayoutConstraint activateConstraints:_fullscreenConstraints];
  [host bringSubviewToFront:_controlsContainer];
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
  [_controlsContainer removeFromSuperview];
  _videoView.translatesAutoresizingMaskIntoConstraints = YES;
  _controlsContainer.translatesAutoresizingMaskIntoConstraints = YES;
  _videoView.transform = CGAffineTransformIdentity;
  _videoView.frame = self.bounds;
  _controlsContainer.frame = self.bounds;
  [self addSubview:_videoView];
  [self addSubview:_controlsContainer];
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
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && _systemVolumeView != nil) {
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
    OrvexRequestSceneOrientation(scene, orientationBeforeFullscreen);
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

- (void)playerDidEnterBackground
{
#if ORVEX_NATIVE_PIP_DRAWABLE
  OrvexNativePiPDrawable *pipDrawable = [_videoView isKindOfClass:OrvexNativePiPDrawable.class]
      ? (OrvexNativePiPDrawable *)_videoView : nil;
  if (pipDrawable != nil && pipDrawable.pipActive) {
    return;
  }
  if (_player != nil && _player.media != nil && _player.isPlaying &&
      OrvexAutoMiniWindowEnabled() && pipDrawable != nil && pipDrawable.pipReady &&
      [pipDrawable beginNativePictureInPicture]) {
    [self updateNowPlayingInfo];
    return;
  }
#endif
  if (_player == nil || _player.media == nil || !_player.isPlaying) {
    return;
  }
  if (OrvexBackgroundAudioEnabled()) {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    [session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:nil];
    [session setActive:YES error:nil];
    _player.drawable = nil;
    _detachedDrawableForBackground = YES;
    _pausedForBackground = NO;
    [self updateNowPlayingInfo];
  } else {
    _pausedForBackground = YES;
    [_player pause];
    [self updateNowPlayingInfo];
  }
}

- (void)ensureForegroundDrawableIfNeeded
{
  if (_detachedDrawableForBackground && _player != nil) {
    _player.drawable = _videoView;
    _detachedDrawableForBackground = NO;
  }
  if (_pausedForBackground) {
    _pausedForBackground = NO;
  }
}

- (void)playerWillEnterForeground
{
  [self ensureForegroundDrawableIfNeeded];
  [self updateNowPlayingInfo];
}

- (void)bindNowPlayingCommandsForCurrentMedia
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  [OrvexNowPlayingCoordinator.shared bindOwner:self
    onPlay:^{
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        if (!owner->_player.isPlaying) [owner togglePlaybackWithRequestedAction];
        [owner updateNowPlayingInfo];
      });
    }
    onPause:^{
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        if (owner->_player.isPlaying) [owner togglePlaybackWithRequestedAction];
        [owner updateNowPlayingInfo];
      });
    }
    onToggle:^{
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        [owner togglePlaybackWithRequestedAction];
        [owner updateNowPlayingInfo];
      });
    }
    onSkip:^(NSInteger seconds) {
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        [owner skipBy:(int)seconds];
        [owner updateNowPlayingInfo];
      });
    }
    onSeekMs:^(NSInteger ms) {
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        [owner seekPlaybackToMilliseconds:ms];
        [owner updateNowPlayingInfo];
      });
    }];
}

- (void)updateNowPlayingInfo
{
  if (_player == nil || _player.media == nil) return;
  NSString *title = _displayTitle.length > 0 ? _displayTitle : (_mediaName ?: @"正在播放");
  double durationSec = MAX(0.0, (double)_player.media.length.intValue / 1000.0);
  double elapsedSec = MAX(0.0, (double)_player.time.intValue / 1000.0);
  double rate = _player.rate > 0.05f ? _player.rate : 1.0;
  _lastNowPlayingUpdateAt = CACurrentMediaTime();
  [OrvexNowPlayingCoordinator.shared updateForOwner:self
                                             title:title
                                   durationSeconds:durationSec
                                    elapsedSeconds:elapsedSec
                                              rate:rate
                                         isPlaying:_player.isPlaying];
}

- (void)seekPlaybackToMilliseconds:(NSInteger)targetMs
{
  if (_player == nil || _player.media == nil || !_player.isSeekable) return;
  NSInteger durationMs = _player.media.length.intValue;
  if (durationMs <= 0) return;
  NSInteger clampedMs = MAX(0, MIN(durationMs - 500, targetMs));
  [self cancelPendingResumeForManualSeek];
#if ORVEX_CANONICAL_ASS_SEEK
  if ([_canonicalASSSeek seekToMilliseconds:clampedMs allowOrdinaryFallback:YES] != OrvexCanonicalASSSeekRejected) {
    _resumeManualSubmittedAt = CACurrentMediaTime();
    [self emitEvent:@"progress" error:@""];
  }
#else
  _player.time = [VLCTime timeWithInt:(int)clampedMs];
  _resumeManualSubmittedAt = CACurrentMediaTime();
  [self emitEvent:@"progress" error:@""];
#endif
}

- (void)jumpToChapterIndex:(NSInteger)chapterIndex fallbackMs:(NSInteger)startMs label:(nullable NSString *)label
{
  if (_player == nil || _player.media == nil) return;
  [self seekPlaybackToMilliseconds:startMs];
  if (chapterIndex >= 0 && [_player respondsToSelector:@selector(setCurrentChapterIndex:)] && startMs <= 0) {
    _player.currentChapterIndex = (int)chapterIndex;
  }
  [self updateNowPlayingInfo];
  if (label.length > 0) {
    [self showGestureFeedback:label persistent:NO];
  }
}

- (void)applySleepTimerOption:(nullable NSString *)option
{
  if (![option isKindOfClass:NSString.class]) return;
  NSArray<NSString *> *parts = [option componentsSeparatedByString:@":"];
  NSString *mode = parts.firstObject ?: @"off";
  NSInteger minutes = parts.count > 1 ? parts[1].integerValue : 0;
  if ([mode isEqualToString:@"countdown"] && minutes > 0) {
    _sleepTimerMode = OrvexSleepTimerModeCountdown;
    _sleepTimerMinutes = minutes;
    _sleepTimerDeadline = CACurrentMediaTime() + (NSTimeInterval)minutes * 60.0;
    [self showGestureFeedback:[NSString stringWithFormat:@"%ld 分钟后暂停", (long)minutes] persistent:NO];
  } else {
    _sleepTimerMode = OrvexSleepTimerModeOff;
    _sleepTimerMinutes = 0;
    _sleepTimerDeadline = 0;
    [self showGestureFeedback:@"定时关闭已取消" persistent:NO];
  }
}

- (BOOL)consumeSleepTimerAtNaturalEnd
{
  if (_sleepTimerMode == OrvexSleepTimerModeEndOfEpisode) {
    _sleepTimerMode = OrvexSleepTimerModeOff;
    _sleepTimerMinutes = 0;
    _sleepTimerDeadline = 0;
    return YES;
  }
  return NO;
}

- (nullable NSString *)skipPromptMediaKey
{
  if (_mediaId.length > 0) return _mediaId;
  if (_subtitleMemoryKey.length > 0) return _subtitleMemoryKey;
  if (_relativePath.length > 0) return _relativePath;
  return nil;
}

- (void)layoutSkipIntroButton
{
  if (_skipIntroButton == nil) return;
  BOOL hasActiveSkipPrompt = (_skipIntroBaseTitle.length > 0 && _skipIntroAutoHideDeadline > 0 &&
                              CACurrentMediaTime() < _skipIntroAutoHideDeadline);
  if (!hasActiveSkipPrompt || !_playerVisible || _controlsLocked || _episodePickerOverlay != nil ||
      _player.media == nil || _naturalEndReached || _controlPopover != nil || _isSeeking) {
    _skipIntroButton.hidden = YES;
    return;
  }
  UIView *host = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  if (host.window == nil) {
    _skipIntroButton.hidden = YES;
    return;
  }
  if (_skipIntroButton.superview != host) {
    [_skipIntroButton removeFromSuperview];
    [host addSubview:_skipIntroButton];
  }
  UIEdgeInsets safe = host.safeAreaInsets;
  CGFloat hostW = CGRectGetWidth(host.bounds);
  CGFloat hostH = CGRectGetHeight(host.bounds);
  if (hostW <= 0 || hostH <= 0) return;
  CGSize fit = [_skipIntroButton sizeThatFits:CGSizeMake(240, 34)];
  CGFloat btnW = MAX(124.0, MIN(220.0, ceil(fit.width)));
  BOOL portrait = [self usesPortraitChrome];
  CGFloat x = portrait
      ? MAX(8.0, hostW - btnW - 10.0)
      : MAX(safe.left + 12.0, hostW - safe.right - 16.0 - btnW);
  CGFloat y;
  if (portrait) {
    y = MAX(safe.top + 52.0, hostH - 48.0 - 40.0);
  } else {
    CGFloat bottomRef = (_controlsContainer.superview == host && CGRectGetMinY(_timeline.frame) > 0)
        ? [_controlsContainer convertPoint:CGPointMake(0, CGRectGetMinY(_timeline.frame)) toView:host].y
        : (hostH - safe.bottom - 96.0);
    y = MAX(safe.top + 52.0, bottomRef - 42.0);
  }
  _skipIntroButton.frame = CGRectMake(x, y, btnW, 34.0);
  _skipIntroButton.hidden = NO;
  [host bringSubviewToFront:_skipIntroButton];
}

- (void)updateSkipIntroButtonState
{
  NSTimeInterval now = CACurrentMediaTime();
  if (_skipIntroBaseTitle.length > 0 && _skipIntroAutoHideDeadline > 0 && now >= _skipIntroAutoHideDeadline) {
    _skipIntroBaseTitle = nil;
    _skipIntroAutoHideDeadline = 0;
    _skipIntroActiveIsFallback = NO;
    _skipIntroButton.hidden = YES;
  }
  UIView *skipHost = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  if (_player == nil || _player.media == nil || _naturalEndReached || !_playerVisible ||
      skipHost.window == nil || (_startPositionMs > 0 && !_startPositionApplied) ||
      _controlsLocked || _isSeeking || _controlPopover != nil || _episodePickerOverlay != nil) {
    _skipIntroButton.hidden = YES;
    return;
  }
  NSInteger durationMs = _player.media.length.intValue;
  NSInteger curMs = MAX(0, _player.time.intValue);
  if (durationMs <= 0) {
    _skipIntroButton.hidden = YES;
    return;
  }

  if (_cachedChapterPlayer != _player || _cachedChapterMedia != _player.media ||
      (_cachedChapters.count == 0 && now - _lastChapterScanAt >= 2.0)) {
    _cachedChapterPlayer = _player;
    _cachedChapterMedia = _player.media;
    _cachedChapters = OrvexExtractPlayerChapters(_player);
    _lastChapterScanAt = now;
  }

  NSString *promptKey = [self skipPromptMediaKey];
  NSString *baseTitle = nil;
  NSInteger targetMs = -1;
  BOOL triggerNext = NO;
  BOOL isFallbackCandidate = NO;
  BOOL promptIsED = NO;
  NSInteger triggeredChapterIndex = NSNotFound;

  if (_cachedChapters.count > 0) {
    OrvexChapterInfo *current = OrvexChapterAtMilliseconds(_cachedChapters, curMs);
    NSUInteger currentIdx = current ? [_cachedChapters indexOfObject:current] : NSNotFound;
    if (current != nil && currentIdx != NSNotFound && current.kind == OrvexChapterKindOP) {
      NSInteger chapterEndMs = current.durationMs > 0 ? (current.startMs + current.durationMs) : -1;
      if (chapterEndMs > curMs + 2000 && chapterEndMs < durationMs - 1000) {
        BOOL alreadyCounting = (!_skipIntroActiveIsFallback && _skipIntroBaseTitle.length > 0 &&
                                _skipIntroShownChapterIndex == (NSInteger)currentIdx &&
                                now < _skipIntroAutoHideDeadline);
        BOOL opAlreadyPrompted = OrvexHasPromptedSkipForMedia(promptKey, @"op");
        BOOL freshEligible = !opAlreadyPrompted &&
            (_skipIntroShownChapterIndex != (NSInteger)currentIdx) &&
            ((current.startMs <= 15000 && _skipIntroStartedNearBeginning && curMs <= 20000) ||
             (current.startMs > 15000 && _startPositionMs < current.startMs && curMs - current.startMs <= 15000));
        if (alreadyCounting || freshEligible) {
          baseTitle = @"跳过片头";
          targetMs = chapterEndMs;
          triggeredChapterIndex = (NSInteger)currentIdx;
        }
      }
    } else if (current != nil && currentIdx != NSNotFound && current.kind == OrvexChapterKindED) {
      NSInteger chapterEndMs = current.durationMs > 0 ? (current.startMs + current.durationMs) : durationMs;
      BOOL canSkipED = NO;
      NSString *edTitle = nil;
      if (chapterEndMs < durationMs - 3000 && chapterEndMs > curMs + 2000) {
        edTitle = @"跳过片尾";
        targetMs = chapterEndMs;
        canSkipED = YES;
      } else if (_episodeQueueItems.count > 1 && [_episodeQueueSessionId isEqualToString:_sessionId] &&
                 _episodeQueueCurrentIndex < (NSInteger)_episodeQueueItems.count - 1) {
        edTitle = @"跳过片尾 · 下一集";
        triggerNext = YES;
        canSkipED = YES;
      }
      if (canSkipED) {
        BOOL alreadyCounting = (!_skipIntroActiveIsFallback && _skipIntroBaseTitle.length > 0 &&
                                _skipIntroShownChapterIndex == (NSInteger)currentIdx &&
                                now < _skipIntroAutoHideDeadline);
        BOOL edAlreadyPrompted = OrvexHasPromptedSkipForMedia(promptKey, @"ed");
        BOOL freshEligible = !edAlreadyPrompted &&
            (_skipIntroShownChapterIndex != (NSInteger)currentIdx) &&
            (_startPositionMs < current.startMs) &&
            (curMs - current.startMs <= 15000);
        if (alreadyCounting || freshEligible) {
          baseTitle = edTitle;
          triggeredChapterIndex = (NSInteger)currentIdx;
          promptIsED = YES;
        }
      }
    }
  }

  if (baseTitle == nil && !_skipIntroDismissedForSession) {
    BOOL hasOPChapter = NO;
    for (OrvexChapterInfo *ch in _cachedChapters) {
      if (ch.kind == OrvexChapterKindOP) {
        hasOPChapter = YES;
        break;
      }
    }
    NSInteger skipSec = OrvexSkipIntroSeconds();
    if (!hasOPChapter && skipSec > 0 && durationMs >= MAX(180000, skipSec * 1000 + 30000)) {
      NSInteger jumpTarget = MIN(curMs + skipSec * 1000, durationMs - 2000);
      if (jumpTarget > curMs + 5000) {
        BOOL alreadyCounting = (_skipIntroActiveIsFallback && _skipIntroBaseTitle.length > 0 &&
                                now < _skipIntroAutoHideDeadline && curMs <= 35000);
        BOOL opAlreadyPrompted = OrvexHasPromptedSkipForMedia(promptKey, @"op");
        BOOL freshEligible = !opAlreadyPrompted &&
                              !_skipIntroFallbackShown && _skipIntroStartedNearBeginning &&
                              curMs >= 500 && curMs <= 20000;
        if (alreadyCounting || freshEligible) {
          baseTitle = [NSString stringWithFormat:@"跳过片头 +%lds", (long)skipSec];
          targetMs = _skipIntroTargetMs > curMs + 5000 && alreadyCounting ? _skipIntroTargetMs : jumpTarget;
          isFallbackCandidate = YES;
        }
      }
    }
  }

  if (baseTitle.length == 0) {
    _skipIntroBaseTitle = nil;
    _skipIntroAutoHideDeadline = 0;
    _skipIntroActiveIsFallback = NO;
    _skipIntroButton.hidden = YES;
    return;
  }

  BOOL newlyShown = (_skipIntroAutoHideDeadline <= 0 || ![_skipIntroBaseTitle isEqualToString:baseTitle]);
  if (newlyShown) {
    _skipIntroBaseTitle = [baseTitle copy];
    _skipIntroAutoHideDeadline = now + 8.0;
    _skipIntroActiveIsFallback = isFallbackCandidate;
    if (isFallbackCandidate) _skipIntroFallbackShown = YES;
    if (triggeredChapterIndex != NSNotFound) _skipIntroShownChapterIndex = triggeredChapterIndex;
    OrvexMarkSkipPromptedForMedia(promptKey, promptIsED ? @"ed" : @"op");
  }

  NSInteger remainingSec = MAX(1, (NSInteger)ceil(_skipIntroAutoHideDeadline - now));
  NSString *displayTitle = [NSString stringWithFormat:@"%@ · %lds", baseTitle, (long)remainingSec];
  _skipIntroTargetMs = targetMs;
  _skipIntroTriggersNext = triggerNext;
  if (![_skipIntroButton.configuration.title isEqualToString:displayTitle]) {
    UIButtonConfiguration *cfg = _skipIntroButton.configuration;
    cfg.title = displayTitle;
    _skipIntroButton.configuration = cfg;
  }
  [self layoutSkipIntroButton];
}

- (void)skipIntroPressed
{
  if (_player == nil || _player.media == nil) return;
  _skipIntroDismissedForSession = YES;
  _skipIntroBaseTitle = nil;
  _skipIntroAutoHideDeadline = 0;
  _skipIntroActiveIsFallback = NO;
  _skipIntroButton.hidden = YES;
  if (_skipIntroTriggersNext) {
    [self showGestureFeedback:@"已跳过片尾" persistent:NO];
    [self nextEpisode];
    return;
  }
  if (_skipIntroTargetMs > 0) {
    NSString *msg = [_skipIntroButton.configuration.title containsString:@"片尾"] ? @"已跳过片尾" : @"已跳过片头";
    [self seekPlaybackToMilliseconds:_skipIntroTargetMs];
    [self updateNowPlayingInfo];
    [self showGestureFeedback:msg persistent:NO];
  }
}

- (void)tickPlaybackEnhancements
{
  if (_sleepTimerMode == OrvexSleepTimerModeCountdown && CACurrentMediaTime() >= _sleepTimerDeadline) {
    _sleepTimerMode = OrvexSleepTimerModeOff;
    _sleepTimerMinutes = 0;
    _sleepTimerDeadline = 0;
    if (_player != nil && _player.isPlaying) {
      [_player pause];
    }
    [self updateNowPlayingInfo];
    [self showGestureFeedback:@"定时关闭已暂停" persistent:NO];
  }
  [self updateSkipIntroButtonState];
  if (_player != nil && _player.media != nil && _player.isPlaying &&
      CACurrentMediaTime() - _lastNowPlayingUpdateAt >= 2.0) {
    [self updateNowPlayingInfo];
  }
}

- (void)hideScrubPreview
{
  _scrubPreviewView.hidden = YES;
  [_scrubPreviewEngine cancel];
}

- (void)updateScrubPreviewForSlider:(UISlider *)slider clearPrevious:(BOOL)clearPrevious
{
  if (_player == nil || _player.media == nil || _controlsLocked || _episodePickerOverlay != nil) {
    _scrubPreviewView.hidden = YES;
    return;
  }
  NSInteger durationMs = _player.media.length.intValue;
  if (durationMs <= 0) {
    _scrubPreviewView.hidden = YES;
    return;
  }
  float pos = MAX(0.0f, MIN(1.0f, slider.value));
  NSInteger targetMs = MAX(0, llround((double)pos * (double)durationMs));
  NSArray<OrvexChapterInfo *> *chapters = _cachedChapters.count > 0 ? _cachedChapters : OrvexExtractPlayerChapters(_player);
  OrvexChapterInfo *ch = OrvexChapterAtMilliseconds(chapters, targetMs);
  [_scrubPreviewView updateWithTimeSeconds:(targetMs / 1000)
                              chapterTitle:ch.title
                                     image:nil
                             clearPrevious:clearPrevious];

  CGRect trackRect = [slider trackRectForBounds:slider.bounds];
  CGRect thumbRect = [slider thumbRectForBounds:slider.bounds trackRect:trackRect value:pos];
  CGPoint thumbCenter = [slider convertPoint:CGPointMake(CGRectGetMidX(thumbRect), CGRectGetMinY(thumbRect))
                                      toView:_controlsContainer];
  CGFloat pw = CGRectGetWidth(_scrubPreviewView.bounds);
  CGFloat ph = CGRectGetHeight(_scrubPreviewView.bounds);
  CGFloat boundsW = CGRectGetWidth(_controlsContainer.bounds);
  CGFloat x = MAX(8.0, MIN(MAX(8.0, boundsW - pw - 8.0), thumbCenter.x - pw * 0.5));
  CGFloat y = MAX(8.0, CGRectGetMinY(_timeline.frame) - ph - 10.0);
  _scrubPreviewView.frame = CGRectMake(x, y, pw, ph);
  _scrubPreviewView.hidden = NO;
  [_controlsContainer bringSubviewToFront:_scrubPreviewView];

  __weak RCTOrvexVLCPlayer *weakSelf = self;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  [_scrubPreviewEngine requestFrameForURL:_player.media.url
                                 position:pos
                                   timeMs:targetMs
                               completion:^(UIImage * _Nullable image) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
        !owner->_isSeeking || image == nil) {
      return;
    }
    [owner->_scrubPreviewView updateWithTimeSeconds:(targetMs / 1000)
                                        chapterTitle:ch.title
                                               image:image
                                       clearPrevious:NO];
  }];
}

- (void)fullscreenLayoutDidChange
{
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && [self phoneVolumeObservationAllowed]) {
    [self ensureSystemVolumeViewAttached];
  }
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone &&
      !CGSizeEqualToSize(_gestureLayoutSize, _fullscreenController.view.bounds.size)) {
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
  while (controller.presentedViewController != nil) {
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
// commits; metadata writes are synchronous/atomic so immediate close cannot lose it.
- (BOOL)subtitleExternalActionsAllowed
{
  return _subtitleInventoryResolved;
}

- (BOOL)rememberSubtitleTrack:(int)track
{
  _subtitleMemoryWarning = nil;
  if (!_subtitleMemoryKey.length) {
    _subtitleMemoryWarning = @"当前来源缺少稳定身份，字幕选择仅本次有效";
    _subtitleDirectoryStatus = _subtitleMemoryWarning; return NO;
  }
  NSError *error = nil; BOOL saved = NO;
  if (track < 0) {
    saved = OrvexSubtitleMemoryWrite(_subtitleMemoryKey, @{@"kind":@"off"}, &error);
  } else if (_subtitleTrackFiles[@(track)]) {
    NSDictionary *file = _subtitleTrackFiles[@(track)];
    saved = OrvexSubtitleMemoryStoreFile(_subtitleMemoryKey, file[@"url"], file[@"name"], file[@"route"], &error) != nil;
  } else {
    NSDictionary *match = nil; NSUInteger count = 0;
    for (NSDictionary *row in _embeddedSubtitleTracks) if ([row[@"id"] intValue] == track) match = row;
    for (NSDictionary *row in _embeddedSubtitleTracks) if (match && [row[@"descriptor"] isEqual:match[@"descriptor"]]) count++;
    if (match && count == 1) {
      saved = OrvexSubtitleMemoryWrite(_subtitleMemoryKey, @{@"kind":@"embedded", @"descriptor":match[@"descriptor"]}, &error);
    } else {
      _subtitleMemoryWarning = @"字幕已选中，但轨道标识不唯一，无法记住此选择";
    }
  }
  if (!saved && !_subtitleMemoryWarning) _subtitleMemoryWarning = @"字幕已选中，但保存失败；下次打开需重新选择";
  if (_subtitleMemoryWarning) _subtitleDirectoryStatus = _subtitleMemoryWarning;
  return saved;
}

- (BOOL)subtitleInventoryParseCompleted
{
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  return [_modernSubtitleParse hasCompletedParseForMedia:_player.media];
#else
  return _player.media.parsedStatus == VLCMediaParsedStatusDone;
#endif
}

- (void)requestSubtitleInventoryParseIfNeeded
{
  if (!_player.media || _subtitleInventoryResolved || [self subtitleInventoryParseCompleted]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (!_sessionId.length || !_mediaId.length) return;
  NSTimeInterval now = CACurrentMediaTime();
  if (_subtitleParseRequested) {
    if (now - _subtitleParseStartedAt > 12) [_modernSubtitleParse cancelPendingParse];
    return;
  }
  if (_subtitleParseAttempts >= 3 || now < _subtitleParseRetryAfter) return;
  if (!_modernSubtitleParse) _modernSubtitleParse = [OrvexModernProductionMediaParse new];
  NSUInteger generation = _viewGeneration, attempt = ++_subtitleParseAttempts;
  VLCMediaPlayer *player = _player;
  NSString *session = [_sessionId copy];
  NSString *mediaId = [_mediaId copy];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak VLCMediaPlayer *weakPlayer = player;
  _subtitleParseRequested = YES;
  _subtitleParseStartedAt = now;
  _subtitleDirectoryStatus = attempt > 1 ? @"正在重新读取内置字幕信息…" : nil;
  BOOL accepted = [_modernSubtitleParse startLocalParse:player.media scope:_folderPlaybackScope
      result:^(VLCMedia *media, VLCMediaParsedStatus status) {
    RCTOrvexVLCPlayer *host = weakSelf;
    VLCMediaPlayer *currentPlayer = weakPlayer;
    if (!host || !currentPlayer || currentPlayer != host->_player || media != currentPlayer.media ||
        generation != host->_viewGeneration || attempt != host->_subtitleParseAttempts ||
        ![session isEqualToString:host->_sessionId] || ![mediaId isEqualToString:host->_mediaId]) return;
    host->_subtitleParseRequested = NO;
    BOOL done = status == VLCMediaParsedStatusDone;
    if (!done) {
      host->_subtitleParseRetryAfter = CACurrentMediaTime() + 1;
      host->_subtitleDirectoryStatus = attempt < 3 ? @"字幕信息读取未完成，将自动重试…" : @"字幕信息仍不可读，请重开字幕菜单重试";
    }
    [host refreshTrackReadinessWithParseComplete:done];
    [host emitTrackSnapshot];
    [host renderSubtitlePanel];
  }];
  if (!accepted) {
    _subtitleParseRequested = NO;
    _subtitleParseRetryAfter = now + 1;
    _subtitleDirectoryStatus = @"字幕信息暂不可读，将有限重试；也可重开字幕菜单";
  }
#else
  NSTimeInterval now = CACurrentMediaTime();
  if (_subtitleParseRequested) {
    // Failure is observable even if the delegate callback is delayed. A watchdog
    // stops a stuck request; it never classifies a parse error as an empty inventory.
    if (_player.media.parsedStatus == VLCMediaParsedStatusFailed ||
        _player.media.parsedStatus == VLCMediaParsedStatusTimeout ||
        _player.media.parsedStatus == VLCMediaParsedStatusSkipped) {
      _subtitleParseRequested = NO; _subtitleParseRetryAfter = now + 1;
    } else if (now - _subtitleParseStartedAt > 12) {
      [_player.media parseStop]; _subtitleParseRequested = NO; _subtitleParseRetryAfter = now + 1;
    }
    return;
  }
  if (_subtitleParseAttempts >= 3 || now < _subtitleParseRetryAfter) return;
  _subtitleParseAttempts += 1; _subtitleParseRequested = YES; _subtitleParseStartedAt = now;
  _subtitleDirectoryStatus = _subtitleParseAttempts > 1 ? @"正在重新读取内置字幕信息…" : nil;
  if ([_player.media parseWithOptions:VLCMediaParseLocal timeout:10000] != 0) {
    _subtitleParseRequested = NO; _subtitleParseRetryAfter = now + 1;
    _subtitleDirectoryStatus = @"字幕信息暂不可读，将有限重试；也可重开字幕菜单";
  }
#endif
}

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (OrvexModernProductionTracks *)modernProductionTracks
{
  if (!_modernProductionTracks)
    _modernProductionTracks = [[OrvexModernProductionTracks alloc] initWithPlayer:_player
        media:_player.media session:_sessionId generation:_viewGeneration];
  return _modernProductionTracks;
}

- (OrvexModernProductionTrackCommands *)modernProductionTrackCommands
{
  if (_modernProductionTrackCommands) return _modernProductionTrackCommands;
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  if (!tracks) return nil;
  NSString *session = [_sessionId copy], *mediaID = [_mediaId copy];
  NSUInteger generation = _viewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak VLCMediaPlayer *weakPlayer = _player;
  __weak VLCMedia *weakMedia = _player.media;
  _modernProductionTrackCommands = [[OrvexModernProductionTrackCommands alloc] initWithPlayer:_player
      media:_player.media session:session mediaID:mediaID generation:generation tracks:tracks isCurrent:^BOOL {
    RCTOrvexVLCPlayer *host = weakSelf;
    VLCMediaPlayer *player = weakPlayer;
    VLCMedia *media = weakMedia;
    return host && player && media && host->_player == player && player.media == media &&
        generation == host->_viewGeneration && [session isEqualToString:host->_sessionId] &&
        [mediaID isEqualToString:host->_mediaId];
  }];
  return _modernProductionTrackCommands;
}

- (BOOL)modernTrackWritesAvailable
{
  return [[self modernProductionTrackCommands] writesAvailable];
}

- (BOOL)modernSubtitleTokenAuthorized:(NSNumber *)token
{
  if (!token) return NO;
  if ([token isEqual:@(-1)]) return YES;
  if (!_subtitleInventoryResolved) return NO;
  NSDictionary *trackedFile = _subtitleTrackFiles[token];
  if (trackedFile) {
    NSURL *copied = trackedFile[@"url"];
    return copied && [token isEqual:[[self modernProductionTracks] verifiedSubtitleTokenForCopiedURL:copied]];
  }
  for (NSDictionary *row in _embeddedSubtitleTracks)
    if ([row[@"id"] isEqual:token]) return YES;
  return NO;
}

- (NSArray<NSNumber *> *)liveSubtitleTokenList
{
  NSMutableArray<NSNumber *> *tokens = [NSMutableArray new];
  for (NSDictionary *row in [[self modernProductionTracks] rowsForSubtitles:YES]) {
    if (row[@"id"]) [tokens addObject:row[@"id"]];
  }
  return tokens;
}

- (void)reconcileActiveSubtitleSlots
{
  if (!_player.media) return;
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  NSArray<NSNumber *> *liveTokens = [self liveSubtitleTokenList];
  NSArray<NSNumber *> *selected = [tracks observedSelectedSubtitleTokens];
  if (_primarySubtitleToken && ![liveTokens containsObject:_primarySubtitleToken]) _primarySubtitleToken = nil;
  if (_secondarySubtitleToken &&
      (![liveTokens containsObject:_secondarySubtitleToken] || [_secondarySubtitleToken isEqual:_primarySubtitleToken])) {
    _secondarySubtitleToken = nil;
  }
  NSArray<NSNumber *> *previous = _lastSyncedObservedSubtitles ?: @[];
  for (NSNumber *token in previous) {
    if (![selected containsObject:token]) {
      if ([_primarySubtitleToken isEqual:token]) _primarySubtitleToken = nil;
      if ([_secondarySubtitleToken isEqual:token]) _secondarySubtitleToken = nil;
    }
  }
  for (NSNumber *token in selected) {
    if ([token isEqual:_primarySubtitleToken] || [token isEqual:_secondarySubtitleToken]) continue;
    if (![previous containsObject:token]) {
      if (!_primarySubtitleToken) _primarySubtitleToken = token;
      else if (!_secondarySubtitleToken) _secondarySubtitleToken = token;
    }
  }
  _lastSyncedObservedSubtitles = selected;
}

- (nullable NSNumber *)activeObservedSubtitleTokenForSlot:(NSInteger)slot
{
  [self reconcileActiveSubtitleSlots];
  NSArray<NSNumber *> *selected = [[self modernProductionTracks] observedSelectedSubtitleTokens];
  NSNumber *candidate = (slot == 1) ? _secondarySubtitleToken : _primarySubtitleToken;
  if (candidate && [selected containsObject:candidate]) return candidate;
  if (slot == 0 && !_primarySubtitleToken && !_secondarySubtitleToken && selected.count > 0) {
    return selected.firstObject;
  }
  return nil;
}

- (BOOL)applySubtitleToken:(nullable NSNumber *)token toSecondarySlot:(BOOL)secondary
                   session:(NSString *)session generation:(NSUInteger)generation
{
  return [self applySubtitleToken:token toSecondarySlot:secondary preauthorized:NO
                          session:session generation:generation];
}

- (BOOL)applySubtitleToken:(nullable NSNumber *)token toSecondarySlot:(BOOL)secondary
             preauthorized:(BOOL)preauthorized session:(NSString *)session generation:(NSUInteger)generation
{
  if (!_player.media || ![self modernTrackWritesAvailable]) return NO;
  [self reconcileActiveSubtitleSlots];
  NSNumber *normalized = (token && token.integerValue > 0) ? token : nil;
  if (normalized && !preauthorized && ![self modernSubtitleTokenAuthorized:normalized]) return NO;
  NSNumber *nextPrimary = _primarySubtitleToken;
  NSNumber *nextSecondary = _secondarySubtitleToken;
  if (secondary) {
    nextSecondary = normalized;
    if (normalized && [nextPrimary isEqual:normalized]) nextPrimary = nil;
  } else {
    nextPrimary = normalized;
    if (normalized && [nextSecondary isEqual:normalized]) nextSecondary = nil;
  }
  NSMutableArray<NSNumber *> *desired = [NSMutableArray new];
  if (nextPrimary) [desired addObject:nextPrimary];
  if (nextSecondary && ![nextSecondary isEqual:nextPrimary]) {
    [desired addObject:nextSecondary];
  }
  BOOL submitted = [[self modernProductionTracks] submitSubtitleTokens:desired session:session generation:generation];
  if (submitted) {
    _primarySubtitleToken = nextPrimary;
    _secondarySubtitleToken = nextSecondary;
  }
  return submitted;
}

- (void)selectSubtitleTokenForCurrentSlot:(nullable NSNumber *)token
{
  if (!_player.media || ![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) return;
  BOOL secondary = (_subtitleSlotIndex == 1);
  _subtitleRestorePending = NO;
  [self invalidateSubtitleDirectoryContext:YES];
  _subtitleManualIntent = YES;
  _subtitleIntentRevision += 1;
  _subtitleDirectoryToken = nil;
  if (_pendingSubtitleRequestId.length) [self cancelPendingExternalSubtitlePicker];
  _subtitleDirectoryStatus = nil;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  if (![self applySubtitleToken:token toSecondarySlot:secondary session:session generation:generation]) return;
  if (token && token.integerValue > 0) {
    if (secondary) _lastEnabledSecondaryToken = token;
    else _lastEnabledPrimaryToken = token;
  }
  if (!secondary) {
    [self rememberSubtitleTrack:(token && token.integerValue > 0) ? token.intValue : -1];
  }
  _lastTracksJSON = nil;
  [self emitTrackSnapshot];
  [self renderSubtitlePanel];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  for (NSNumber *delay in @[@0.15, @0.35]) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
      owner->_lastTracksJSON = nil;
      [owner emitTrackSnapshot];
      if ([owner->_controlPopoverKind isEqualToString:@"subtitlePanel"]) [owner renderSubtitlePanel];
    });
  }
}

- (void)applySubtitleFontScale:(float)scale
{
  float clamped = MAX(0.5f, MIN(2.0f, scale));
  _subtitleFontScale = clamped;
  if (_player) _player.currentSubTitleFontScale = clamped;
}

- (void)toggleCurrentSlotSubtitleEnabled:(BOOL)enabled
{
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) return;
  [self reconcileActiveSubtitleSlots];
  BOOL secondary = (_subtitleSlotIndex == 1);
  if (!enabled) {
    NSNumber *active = [self activeObservedSubtitleTokenForSlot:_subtitleSlotIndex];
    if (active) {
      if (secondary) _lastEnabledSecondaryToken = active;
      else _lastEnabledPrimaryToken = active;
    }
    [self selectSubtitleTokenForCurrentSlot:nil];
    return;
  }
  NSNumber *candidate = secondary ? _lastEnabledSecondaryToken : _lastEnabledPrimaryToken;
  NSArray<NSNumber *> *live = [self liveSubtitleTokenList];
  if (candidate && [live containsObject:candidate] && [self modernSubtitleTokenAuthorized:candidate]) {
    [self selectSubtitleTokenForCurrentSlot:candidate];
    return;
  }
  NSNumber *other = [self activeObservedSubtitleTokenForSlot:(secondary ? 0 : 1)];
  for (NSDictionary *row in _embeddedSubtitleTracks ?: @[]) {
    NSNumber *t = row[@"id"];
    if (t && ![t isEqual:other] && [live containsObject:t]) {
      [self selectSubtitleTokenForCurrentSlot:t];
      return;
    }
  }
  NSArray<NSNumber *> *fileTokens = [_subtitleTrackFiles.allKeys sortedArrayUsingSelector:@selector(compare:)];
  for (NSNumber *t in fileTokens) {
    if (![t isEqual:other] && [live containsObject:t] && [self modernSubtitleTokenAuthorized:t]) {
      [self selectSubtitleTokenForCurrentSlot:t];
      return;
    }
  }
  [self showSubtitlePanelPage:[self subtitleExternalActionsAllowed] ? @"local" : @"online"];
#else
  if (!enabled) {
    if (_player.currentVideoSubTitleIndex >= 0) _lastEnabledPrimaryToken = @(_player.currentVideoSubTitleIndex);
    [self invalidateSubtitleDirectoryContext:YES];
    _subtitleManualIntent = YES; _subtitleIntentRevision += 1; _subtitleDirectoryToken = nil;
    _subtitleDirectoryStatus = nil; _activeControlType = @"subtitleTrack";
    [self emitControlEvent:@"controlRequested" requestId:@"" value:@"-1" error:nil];
  } else if (_lastEnabledPrimaryToken) {
    [self requestOverlayControl:@"subtitleTrack" value:_lastEnabledPrimaryToken.stringValue];
  }
#endif
}

- (void)scheduleReloadForSubtitleStyleChange
{
  if (_player.media == nil || _player.media.url == nil || _sessionId.length == 0) return;
  _subtitleStyleReloadGeneration += 1;
  NSUInteger reloadGen = _subtitleStyleReloadGeneration;
  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
        owner->_subtitleStyleReloadGeneration != reloadGen || owner->_player.media == nil ||
        owner->_player.media.url == nil) return;
    NSURL *url = owner->_player.media.url;
    OrvexFolderScope *scope = owner->_folderPlaybackScope;
    NSString *relPath = [owner->_relativePath copy];
    NSString *mid = [owner->_mediaId copy];
    NSString *sid = [owner->_sessionId copy];
    NSDictionary *memScope = [owner->_lastOpenMemoryScope copy];
    int curMs = MAX(0, owner->_player.time.intValue);
    [owner openResolvedURL:url scope:scope sourceError:nil relativePath:relPath mediaId:mid
                 sessionId:sid startPositionMs:curMs externalSource:(scope != nil) memoryScope:memScope];
  });
}

- (void)applyLiveStyleOptionsToCurrentMedia
{
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  OrvexPushLiveSubtitleStyle(style);
  [self applySubtitleFontScale:style.fontScale];
  if (_player.media) OrvexApplySubtitleStyleOptions(_player.media);
}

- (void)presentSubtitleColorPickerForOutline:(BOOL)outline
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  _pickingOutlineColor = outline;
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  UIColorPickerViewController *picker = [UIColorPickerViewController new];
  picker.delegate = self;
  picker.supportsAlpha = NO;
  picker.selectedColor = OrvexUIColorFromRGBHex(outline ? style.outlineColorHex : style.textColorHex);
  picker.title = outline ? @"描边颜色" : @"文字颜色";
  [presenter presentViewController:picker animated:YES completion:nil];
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController
{
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  uint32_t hex = OrvexRGBHexFromUIColor(viewController.selectedColor);
  if (_pickingOutlineColor) style.outlineColorHex = hex;
  else style.textColorHex = hex;
  OrvexSubtitleStyleSave(style);
  [self applySubtitleFontScale:style.fontScale];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) [self renderSubtitlePanel];
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController
{
  [self colorPickerViewControllerDidSelectColor:viewController];
  [self applyLiveStyleOptionsToCurrentMedia];
}

- (void)applyNativeSubtitleDelaySeconds:(double)seconds
{
  double clamped = MIN(10.0, MAX(-10.0, seconds));
  _player.currentVideoSubTitleDelay = (NSInteger)llround(clamped * 1000000.0);
  _activeControlType = @"subtitleDelay";
  [self emitControlEvent:@"controlRequested"
                 requestId:@""
                     value:[NSString stringWithFormat:@"%.1f", clamped]
                     error:nil];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self renderSubtitlePanel];
  }
}

- (void)resetAllSubtitleStyleSettings
{
  OrvexSubtitleStyle defaults = OrvexSubtitleStyleReset();
  OrvexPushLiveSubtitleStyle(defaults);
  [self applySubtitleFontScale:defaults.fontScale];
  if (_player.media) OrvexApplySubtitleStyleOptions(_player.media);
  [self applyNativeSubtitleDelaySeconds:0.0];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self renderSubtitlePanel];
  }
}

- (void)applyModernProductionTrackCommand:(NSDictionary *)command type:(NSString *)type requestId:(NSString *)requestId
{
  BOOL audio = [type isEqualToString:@"audioTrack"] || [type isEqualToString:@"audioAuto"];
  BOOL automatic = [type isEqualToString:@"audioAuto"] || [type isEqualToString:@"subtitleAuto"];
  BOOL captured = audio ? _audioDefaultCaptured : _subtitleDefaultCaptured;
  int defaultIndex = audio ? _defaultAudioTrackIndex : _defaultSubtitleTrackIndex;
  NSNumber *defaultToken = captured && defaultIndex >= 0 ? @(defaultIndex) : nil;
  id value = automatic ? defaultToken : command[@"value"];
  if (automatic && !defaultToken) {
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前媒体没有 VLC 可恢复的默认轨道"];
    return;
  }
  if (!audio && ![self modernSubtitleTokenAuthorized:[value isKindOfClass:NSNumber.class] ? value : nil]) {
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"请等待内置字幕检测并选择有效轨道"];
    return;
  }
  OrvexModernProductionTrackCommands *lane = [self modernProductionTrackCommands];
  NSUInteger subtitleIntent = _subtitleIntentRevision;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak OrvexModernProductionTrackCommands *weakLane = lane;
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
  if (!audio) [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
  BOOL accepted = [lane consumeCommand:command defaultToken:defaultToken completion:^(NSDictionary *receipt) {
    RCTOrvexVLCPlayer *host = weakSelf;
    OrvexModernProductionTrackCommands *sameLane = weakLane;
    if (!host || !sameLane || host->_modernProductionTrackCommands != sameLane) return;
    host->_activeControlType = type;
    BOOL applied = [receipt[@"type"] isEqualToString:@"controlApplied"];
    NSString *error = receipt[@"controlError"];
    NSString *actualValue = receipt[@"controlValue"];
    if (applied && !audio) {
      // Preference changes require the lane's subsequent real readback and the
      // original intent. A newer directory/picker action supersedes this one.
      if (subtitleIntent != host->_subtitleIntentRevision) {
        applied = NO;
        error = @"字幕操作已被更新";
      } else if (automatic) {
        NSInteger defTrack = host->_defaultSubtitleTrackIndex;
        host->_primarySubtitleToken = defTrack > 0 ? @(defTrack) : nil;
        host->_secondarySubtitleToken = nil;
        host->_lastSyncedObservedSubtitles = defTrack > 0 ? @[@(defTrack)] : @[];
        NSError *writeError = nil;
        if (host->_subtitleMemoryKey.length && !OrvexSubtitleMemoryWrite(host->_subtitleMemoryKey, @{@"kind":@"default"}, &writeError))
          host->_subtitleDirectoryStatus = @"默认字幕已应用，但无法清除上次记忆";
        else { host->_subtitleRestoreRecord = nil; host->_subtitleManualIntent = NO; }
      } else {
        int track = actualValue.intValue;
        host->_primarySubtitleToken = track > 0 ? @(track) : nil;
        host->_secondarySubtitleToken = nil;
        host->_lastSyncedObservedSubtitles = track > 0 ? @[@(track)] : @[];
        [host rememberSubtitleTrack:track];
        if (track == -1 && !host->_subtitleInventoryResolved) {
          host->_subtitleRestoreRecord = @{@"kind":@"off"}; host->_subtitleRestorePending = YES;
        }
      }
    }
    [host emitControlEvent:applied ? @"controlApplied" : @"controlFailed" requestId:requestId
                     value:applied ? actualValue : nil error:applied ? nil : error];
    host->_lastTracksJSON = nil;
    [host emitTrackSnapshot];
  }];
  if (!accepted) [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"轨道请求不属于当前播放会话"];
}
#endif

- (nullable NSArray<NSDictionary *> *)liveEmbeddedSubtitleRowsFromPlayer
{
  if (_player == nil || _player.media == nil) return nil;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (_player.audioTracks.count == 0 && _player.videoTracks.count == 0 && _player.textTracks.count == 0) {
    return nil;
  }
  NSArray<NSDictionary *> *liveRows = [[self modernProductionTracks] rowsForSubtitles:YES];
  NSMutableArray<NSDictionary *> *rows = [NSMutableArray new];
  for (NSDictionary *liveRow in liveRows) {
    NSNumber *token = liveRow[@"id"];
    if (![token isKindOfClass:NSNumber.class] || token.intValue < 0) continue;
    if (_subtitleTrackFiles[token] != nil) continue;
    NSString *rawName = [liveRow[@"name"] isKindOfClass:NSString.class] ? liveRow[@"name"] : nil;
    NSString *name = rawName.length > 0 ? rawName : [NSString stringWithFormat:@"内嵌字幕 %lu", (unsigned long)(rows.count + 1)];
    NSDictionary *descriptor = @{
      @"codec": @0,
      @"language": @"",
      @"description": name,
      @"encoding": @"",
    };
    [rows addObject:@{ @"id": token, @"name": name, @"descriptor": descriptor }];
  }
  return rows;
#else
  NSArray *indexes = _player.videoSubTitlesIndexes;
  NSArray *names = _player.videoSubTitlesNames;
  if (indexes.count == 0 || names.count != indexes.count) return nil;
  NSMutableDictionary<NSNumber *, NSDictionary *> *tracksById = [NSMutableDictionary new];
  for (NSDictionary *track in _player.media.tracksInformation ?: @[]) {
    if (![track[VLCMediaTracksInformationType] isEqual:VLCMediaTracksInformationTypeText]) continue;
    NSNumber *tid = track[VLCMediaTracksInformationId];
    if ([tid isKindOfClass:NSNumber.class]) tracksById[tid] = track;
  }
  NSMutableArray<NSDictionary *> *rows = [NSMutableArray new];
  for (NSUInteger i = 0; i < indexes.count; i++) {
    id rawToken = indexes[i];
    if (![rawToken isKindOfClass:NSNumber.class]) continue;
    NSNumber *token = (NSNumber *)rawToken;
    if (token.intValue < 0) continue;
    if (_subtitleTrackFiles[token] != nil) continue;
    NSString *rawName = [names[i] isKindOfClass:NSString.class] ? names[i] : nil;
    NSString *name = rawName.length > 0 ? rawName : [NSString stringWithFormat:@"内嵌字幕 %lu", (unsigned long)(rows.count + 1)];
    NSDictionary *track = tracksById[token];
    NSDictionary *descriptor = @{
      @"codec": track[VLCMediaTracksInformationCodec] ?: @0,
      @"language": track[VLCMediaTracksInformationLanguage] ?: @"",
      @"description": track[VLCMediaTracksInformationDescription] ?: name,
      @"encoding": track[VLCMediaTracksInformationTextEncoding] ?: @"",
    };
    [rows addObject:@{ @"id": token, @"name": name, @"descriptor": descriptor }];
  }
  return rows;
#endif
}

- (void)refreshEmbeddedSubtitleInventory
{
  [self requestSubtitleInventoryParseIfNeeded];
  if (_subtitleInventoryResolved) { [self restoreRememberedSubtitleIfReady]; return; }
  if (!_player.media) return;
  // Freeze genuine demux metadata before any external slave can be registered.
  // Active SPU lists alone include injected sidecars and are never source evidence.
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSArray *rows = [self subtitleInventoryParseCompleted]
      ? [[self modernProductionTracks] intrinsicSubtitleRowsAfterLocalParse]
      : nil;
  if (!rows) {
    rows = [self liveEmbeddedSubtitleRowsFromPlayer];
  }
  if (!rows) return; // Pending or ambiguous: never advertise an empty inventory.
#else
  if (![self subtitleInventoryParseCompleted]) return;
  NSMutableArray *rows = [NSMutableArray new];
  NSArray *indexes = _player.videoSubTitlesIndexes ?: @[], *names = _player.videoSubTitlesNames ?: @[];
  for (NSDictionary *track in _player.media.tracksInformation) {
    if (![track[VLCMediaTracksInformationType] isEqual:VLCMediaTracksInformationTypeText]) continue;
    NSNumber *trackID = track[VLCMediaTracksInformationId];
    if (![trackID isKindOfClass:NSNumber.class] || trackID.intValue < 0) continue;
    NSUInteger index = [indexes indexOfObject:trackID];
    if (index == NSNotFound) return; // Parsed metadata is known, live track not selectable yet.
    NSDictionary *descriptor = @{@"codec":track[VLCMediaTracksInformationCodec] ?: @0,
      @"language":track[VLCMediaTracksInformationLanguage] ?: @"",
      @"description":track[VLCMediaTracksInformationDescription] ?: @"",
      @"encoding":track[VLCMediaTracksInformationTextEncoding] ?: @""};
    NSString *name = index < names.count ? [names[index] description] : @"内置字幕";
    [rows addObject:@{@"id":trackID, @"name":name, @"descriptor":descriptor}];
  }
#endif
  _embeddedSubtitleTracks = rows; _subtitleInventoryResolved = YES;
  [self restoreRememberedSubtitleIfReady];
  [self renderSubtitlePanel];
}

- (void)restoreRememberedSubtitleIfReady
{
  if (!_subtitleInventoryResolved || !_subtitleRestorePending || !_player.media ||
      (!_player.isPlaying && !_subtitlePlaybackPaused)) return;
  NSDictionary *record = _subtitleRestoreRecord;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (_subtitleDirectoryQuarantined || ![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) return;
  NSNumber *selected = [[self modernProductionTracks] observedSelectionForSubtitles:YES];
  if (!selected) return;
  NSDictionary *choice = OrvexSubtitleRestoreChoice(record, _embeddedSubtitleTracks, selected.intValue);
#else
  NSDictionary *choice = OrvexSubtitleRestoreChoice(record, _embeddedSubtitleTracks, _player.currentVideoSubTitleIndex);
#endif
  _subtitleRestorePending = NO;
  NSString *kind = choice[@"kind"];
  if ([kind isEqual:@"none"] || (record == nil && ![kind isEqual:@"off"])) {
    NSDictionary *cachedAI = _player.media.url ? [OrvexAISubtitleBridge cachedSubtitleForMediaURL:_player.media.url] : nil;
    NSURL *cachedURL = [cachedAI[@"url"] isKindOfClass:NSURL.class] ? cachedAI[@"url"] : nil;
    if (cachedURL) {
      [self attachGeneratedAISubtitleAtURL:cachedURL
                               displayName:cachedAI[@"displayName"] ?: @"AI 字幕"
                                  remember:YES
                           toSecondarySlot:NO];
      return;
    }
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if ([kind isEqual:@"off"] || [kind isEqual:@"unavailable"]) {
    [self modernSelectBackgroundSubtitle:@(-1) unavailable:[kind isEqual:@"unavailable"]];
    return;
  }
  if ([kind isEqual:@"embedded"]) {
    [self modernSelectBackgroundSubtitle:choice[@"id"] unavailable:NO];
    return;
  }
#else
  if ([kind isEqual:@"off"] || [kind isEqual:@"unavailable"]) {
    _player.currentVideoSubTitleIndex = -1;
    if ([kind isEqual:@"unavailable"]) _subtitleDirectoryStatus = @"上次内置字幕已变化或不唯一，请重新选择";
    else if (_player.currentVideoSubTitleIndex != -1) _subtitleDirectoryStatus = @"未能恢复关闭字幕，请重新选择";
    return;
  }
  if ([kind isEqual:@"embedded"]) {
    _player.currentVideoSubTitleIndex = [choice[@"id"] intValue];
    if (_player.currentVideoSubTitleIndex != [choice[@"id"] intValue]) _subtitleDirectoryStatus = @"内置字幕尚未启用，请重新选择";
    return; // Never persist incidental/default selection.
  }
#endif
  if (![kind isEqual:@"file"]) return;
  NSURL *url = OrvexSubtitleMemoryFileURL(record);
  BOOL fellBackToAICache = NO;
  NSString *fallbackDisplayName = nil;
  if (!url && [record[@"route"] isEqual:@"ai"] && _player.media.url) {
    NSDictionary *cachedAI = [OrvexAISubtitleBridge cachedSubtitleForMediaURL:_player.media.url];
    if ([cachedAI[@"url"] isKindOfClass:NSURL.class]) {
      url = cachedAI[@"url"];
      fallbackDisplayName = cachedAI[@"displayName"];
      fellBackToAICache = YES;
    }
  }
  if (!url) { _subtitleDirectoryStatus = @"上次字幕副本不可用，请重新选择"; return; }
  if ([record[@"route"] isEqual:@"ai"]) {
    NSDictionary *cachedAI = _player.media.url.isFileURL
        ? [OrvexAISubtitleBridge cachedSubtitleForMediaURL:_player.media.url]
        : nil;
    NSURL *cachedURL = [cachedAI[@"url"] isKindOfClass:NSURL.class] ? cachedAI[@"url"] : nil;
    if (_player.media.url.isFileURL && !cachedURL) return;
    [self attachGeneratedAISubtitleAtURL:(cachedURL ?: url)
                             displayName:cachedAI[@"displayName"] ?: record[@"name"] ?: fallbackDisplayName ?: @"AI 字幕"
                                remember:fellBackToAICache
                         toSecondarySlot:NO];
    return;
  }
  _pendingSubtitleRequestId = [@"restore-" stringByAppendingString:NSUUID.UUID.UUIDString];
  _pendingSubtitleSessionId = [_sessionId copy]; _pendingSubtitleGeneration = _viewGeneration;
  _pendingSubtitleIntent = _subtitleIntentRevision; _pendingSubtitleSlotIndex = 0; _pendingSubtitleRestore = YES;
  _pendingSubtitleRemember = NO; _pendingSubtitleRoute = record[@"route"] ?: @"import";
  _pendingSubtitleFileName = record[@"name"] ?: @"上次字幕";
  [self importExternalSubtitleAtURL:url directoryScope:nil];
}

- (void)aiSubtitleStateDidChange:(NSNotification *)notification
{
  dispatch_async(dispatch_get_main_queue(), ^{
    if ([self->_controlPopoverKind isEqualToString:@"subtitlePanel"] &&
        (self->_subtitlePanelPage == nil ||
         [self->_subtitlePanelPage isEqualToString:@"root"] ||
         [self->_subtitlePanelPage isEqualToString:@"ai"])) {
      [self renderSubtitlePanel];
    }
  });
}

- (void)startAISubtitleGenerationForRequestId:(nullable NSString *)requestId
{
  NSURL *mediaURL = _player.media.url;
  if (_player == nil || _player.media == nil || mediaURL == nil) {
    _aiSubtitleStatusNotice = @"当前播放会话不可用";
    if (requestId.length) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:_aiSubtitleStatusNotice];
    }
    [self renderSubtitlePanel];
    return;
  }
  if (!mediaURL.isFileURL) {
    _aiSubtitleStatusNotice = @"仅支持本地视频文件生成 AI 字幕";
    if (requestId.length) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:_aiSubtitleStatusNotice];
    }
    [self renderSubtitlePanel];
    return;
  }
  if ([OrvexAISubtitleBridge isGenerating]) {
    _aiSubtitleStatusNotice = @"已有 AI 字幕生成任务正在运行";
    if (requestId.length) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:_aiSubtitleStatusNotice];
    }
    [self renderSubtitlePanel];
    return;
  }

  __block NSString *audioTrackId = nil;
  NSArray<VLCMediaPlayerTrack *> *audioTracks = _player.audioTracks;
  if (audioTracks.count > 1) {
    [audioTracks enumerateObjectsUsingBlock:^(VLCMediaPlayerTrack *track, NSUInteger idx, BOOL *stop) {
      if (track.isSelected) {
        audioTrackId = [NSString stringWithFormat:@"idx:%lu", (unsigned long)idx];
        *stop = YES;
      }
    }];
  }

  BOOL generateSecondary = (_subtitleSlotIndex == 1);
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  VLCMediaPlayer *player = _player;
  VLCMedia *media = _player.media;
  _aiSubtitleStatusNotice = nil;
  [self renderSubtitlePanel];

  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak VLCMediaPlayer *weakPlayer = player;
  __weak VLCMedia *weakMedia = media;
  NSString *jobId = [OrvexAISubtitleBridge startGenerationForMediaURL:mediaURL
                                                         audioTrackId:audioTrackId
                                                       sourceLanguage:nil
                                                           outputMode:nil
                                                           completion:^(NSURL * _Nullable srtURL,
                                                                               NSString * _Nullable displayName,
                                                                               NSString * _Nullable warning,
                                                                               NSString * _Nullable errorMessage) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner) return;
    if (errorMessage.length > 0 || srtURL == nil) {
      owner->_aiSubtitleStatusNotice = errorMessage ?: @"AI 字幕生成失败";
      [owner renderSubtitlePanel];
      return;
    }
    VLCMediaPlayer *currentPlayer = weakPlayer;
    VLCMedia *currentMedia = weakMedia;
    if (!currentPlayer || !currentMedia || owner->_player != currentPlayer ||
        currentPlayer.media != currentMedia || owner->_viewGeneration != generation ||
        ![session isEqualToString:owner->_sessionId]) {
      return;
    }
    owner->_aiSubtitleStatusNotice = warning.length > 0 ? warning : @"AI 字幕已生成并启用";
    [owner attachGeneratedAISubtitleAtURL:srtURL
                               displayName:displayName.length > 0 ? displayName : @"AI 字幕"
                                  remember:!generateSecondary
                           toSecondarySlot:generateSecondary];
  }];

  if (jobId.length > 0) {
    if (requestId.length) {
      [self emitControlEvent:@"controlApplied" requestId:requestId value:@"started" error:nil];
    }
  } else {
    if (requestId.length) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"无法启动 AI 字幕任务"];
    }
  }
}

- (void)attachGeneratedAISubtitleAtURL:(NSURL *)srtURL
                             displayName:(NSString *)displayName
                                remember:(BOOL)remember
                         toSecondarySlot:(BOOL)secondary
{
  if (!_player || !_player.media || !srtURL) return;
  VLCMediaPlayer *player = _player;
  VLCMedia *media = _player.media;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSNumber *existingToken = [[self modernProductionTracks] verifiedSubtitleTokenForCopiedURL:srtURL];
  if (existingToken == nil) {
    int result = [_player addPlaybackSlave:srtURL type:VLCMediaPlaybackSlaveTypeSubtitle enforce:NO];
    if (result != 0) {
      _aiSubtitleStatusNotice = @"VLC 未能挂载生成的 AI 字幕";
      [self renderSubtitlePanel];
      return;
    }
  }
#else
  NSArray *baselineTracks = [_player.videoSubTitlesIndexes copy] ?: @[];
  int result = [_player addPlaybackSlave:srtURL type:VLCMediaPlaybackSlaveTypeSubtitle enforce:NO];
  if (result != 0) {
    _aiSubtitleStatusNotice = @"VLC 未能挂载生成的 AI 字幕";
    [self renderSubtitlePanel];
    return;
  }
#endif
  [self observeAISubtitleAttachmentForURL:srtURL
                              displayName:displayName ?: @"AI 字幕"
                                 remember:remember
                          toSecondarySlot:secondary
                                   player:player
                                    media:media
                                  session:session
                               generation:generation
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
                                 baseline:baselineTracks
#endif
                                  applied:NO
                                   target:nil
                                 attempts:40];
}

- (void)observeAISubtitleAttachmentForURL:(NSURL *)srtURL
                              displayName:(NSString *)displayName
                                 remember:(BOOL)remember
                          toSecondarySlot:(BOOL)secondary
                                   player:(VLCMediaPlayer *)player
                                    media:(VLCMedia *)media
                                  session:(NSString *)session
                               generation:(NSUInteger)generation
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
                                 baseline:(NSArray *)baseline
#endif
                                  applied:(BOOL)applied
                                   target:(nullable NSNumber *)target
                                 attempts:(NSInteger)attempts
{
  if (!player || !media || _player != player || player.media != media ||
      _viewGeneration != generation || ![_sessionId isEqualToString:session]) {
    return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable]) {
    if (attempts > 0) {
      __weak RCTOrvexVLCPlayer *weakSelf = self;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf observeAISubtitleAttachmentForURL:srtURL displayName:displayName remember:remember
                                  toSecondarySlot:secondary player:player media:media session:session
                                      generation:generation applied:applied target:target attempts:attempts - 1];
      });
    }
    return;
  }
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  NSNumber *identified = [tracks verifiedSubtitleTokenForCopiedURL:srtURL];
  if (identified && !applied) {
    if (!_subtitleTrackFiles) _subtitleTrackFiles = [NSMutableDictionary new];
    _subtitleTrackFiles[identified] = @{@"url":srtURL, @"name":displayName ?: @"AI 字幕", @"route":@"ai"};
    BOOL submitted = [self applySubtitleToken:identified toSecondarySlot:secondary
                                      session:session generation:generation];
    if (!submitted) {
      _aiSubtitleStatusNotice = @"VLC 未能切换到生成的 AI 字幕";
      [self renderSubtitlePanel];
      return;
    }
    __weak RCTOrvexVLCPlayer *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      [weakSelf observeAISubtitleAttachmentForURL:srtURL displayName:displayName remember:remember
                                toSecondarySlot:secondary player:player media:media session:session
                                    generation:generation applied:YES target:identified attempts:attempts - 1];
    });
    return;
  }
  NSArray<NSNumber *> *observedTokens = [tracks observedSelectedSubtitleTokens];
  if (applied && target && identified && [identified isEqual:target] && [observedTokens containsObject:target]) {
    if (remember && !secondary) {
      [self rememberSubtitleTrack:target.intValue];
      int curMs = _player.time.intValue;
      if (_player.isSeekable && curMs > 0) {
        _player.time = [VLCTime timeWithInt:curMs];
      }
    }
    if ([_aiSubtitleStatusNotice isEqualToString:@"正在启用本地已保存的 AI 字幕…"]) {
      _aiSubtitleStatusNotice = nil;
    }
    _lastTracksJSON = nil;
    [self emitTrackSnapshot];
    [self renderSubtitlePanel];
    return;
  }
#else
  if (!applied) {
    NSMutableArray<NSNumber *> *added = [NSMutableArray new];
    for (NSNumber *track in _player.videoSubTitlesIndexes) {
      if (track.intValue >= 0 && ![baseline containsObject:track]) [added addObject:track];
    }
    if (added.count == 1) {
      NSNumber *picked = added.firstObject;
      if (!_subtitleTrackFiles) _subtitleTrackFiles = [NSMutableDictionary new];
      _subtitleTrackFiles[picked] = @{@"url":srtURL, @"name":displayName ?: @"AI 字幕", @"route":@"ai"};
      _player.currentVideoSubTitleIndex = picked.intValue;
      __weak RCTOrvexVLCPlayer *weakSelf = self;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf observeAISubtitleAttachmentForURL:srtURL displayName:displayName remember:remember
                                  toSecondarySlot:secondary player:player media:media session:session
                                      generation:generation baseline:baseline applied:YES target:picked attempts:attempts - 1];
      });
      return;
    }
  } else if (target && _player.currentVideoSubTitleIndex == target.intValue) {
    if (remember && !secondary) {
      [self rememberSubtitleTrack:target.intValue];
      int curMs = _player.time.intValue;
      if (_player.isSeekable && curMs > 0) {
        _player.time = [VLCTime timeWithInt:curMs];
      }
    }
    if ([_aiSubtitleStatusNotice isEqualToString:@"正在启用本地已保存的 AI 字幕…"]) {
      _aiSubtitleStatusNotice = nil;
    }
    _lastTracksJSON = nil;
    [self emitTrackSnapshot];
    [self renderSubtitlePanel];
    return;
  }
#endif
  if (attempts <= 0) {
    _aiSubtitleStatusNotice = @"VLC 未确认 AI 字幕轨道，请在字幕设置中手动选择";
    _lastTracksJSON = nil;
    [self emitTrackSnapshot];
    [self renderSubtitlePanel];
    return;
  }
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    [weakSelf observeAISubtitleAttachmentForURL:srtURL displayName:displayName remember:remember
                              toSecondarySlot:secondary player:player media:media session:session
                                  generation:generation
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
                                    baseline:baseline
#endif
                                     applied:applied target:target attempts:attempts - 1];
  });
}

- (void)pickExternalSubtitleForRequestId:(NSString *)requestId
{
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (_subtitleDirectoryQuarantined || ![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) {
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"已有字幕操作尚未确认，请稍后重试或重新打开视频"];
    return;
  }
#endif
  if (![self subtitleExternalActionsAllowed]) {
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:_subtitleInventoryResolved ? @"本视频使用内置字幕" : @"正在确认内置字幕，请稍后重试"]; return;
  }
  if (_pendingSubtitleRequestId.length > 0) {
    _activeControlType = @"externalSubtitlePick";
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"已有外置字幕导入正在处理"];
    return;
  }
  UIViewController *presenter = [self topViewController];
  if (presenter == nil || presenter.presentedViewController != nil || _player == nil || _player.media == nil) {
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前播放会话无法选择外置字幕"];
    return;
  }
  NSMutableArray<UTType *> *contentTypes = [NSMutableArray new];
  for (NSString *extension in @[@"srt", @"ass", @"ssa", @"vtt"]) {
    UTType *type = [UTType typeWithFilenameExtension:extension];
    if (type != nil) [contentTypes addObject:type];
  }
  if (contentTypes.count == 0) {
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"系统不支持选择字幕文件"];
    return;
  }
  UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
      initForOpeningContentTypes:contentTypes asCopy:NO];
  picker.delegate = self;
  picker.allowsMultipleSelection = NO;
  _documentPickerPurpose = OrvexDocumentPickerPurposeExternalSubtitle;
  _subtitleDocumentPicker = picker;
  _subtitleMemoryWarning = nil;
  _pendingSubtitleRequestId = [requestId copy];
  _pendingSubtitleSessionId = [_sessionId copy];
  _pendingSubtitleGeneration = _viewGeneration;
  _pendingSubtitleIntent = _subtitleIntentRevision;
  _pendingSubtitleSlotIndex = _subtitleSlotIndex;
  _pendingSubtitleRemember = YES; _pendingSubtitleRestore = NO; _pendingSubtitleRoute = @"import";
  [presenter presentViewController:picker animated:YES completion:nil];
}

- (void)cancelPendingExternalSubtitlePicker
{
  if (_pendingSubtitleRegistered) _subtitleDirectoryQuarantined = YES;
  _pendingSubtitleRegistered = NO;
  if (_pendingSubtitleApplied && _player.media != nil) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    if (_player == _modernPendingSubtitlePlayer && _player.media == _modernPendingSubtitleMedia &&
        [self modernTrackWritesAvailable])
      [self applySubtitleToken:(_pendingSubtitlePreviousTrack > 0 ? @(_pendingSubtitlePreviousTrack) : nil)
               toSecondarySlot:(_pendingSubtitleSlotIndex == 1)
                       session:_pendingSubtitleSessionId generation:_pendingSubtitleGeneration];
#else
    _player.currentVideoSubTitleIndex = _pendingSubtitlePreviousTrack;
#endif
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  _modernPendingSubtitleTarget = nil;
  _modernPendingSubtitlePlayer = nil;
  _modernPendingSubtitleMedia = nil;
#endif
  _pendingSubtitleApplied = NO;
  _pendingSubtitleBaseline = nil;
  _pendingSubtitleFileURL = nil; _pendingSubtitleFileName = nil; _pendingSubtitleRoute = nil; _pendingOnlineSubtitleId = nil;
  _pendingSubtitleRemember = NO; _pendingSubtitleRestore = NO;
  _pendingSubtitleSlotIndex = 0;
  UIDocumentPickerViewController *picker = _subtitleDocumentPicker;
  _subtitleDocumentPicker = nil;
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeExternalSubtitle) {
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
  }
  _pendingSubtitleCandidate = nil;
  _pendingSubtitleRequestId = nil;
  _pendingSubtitleSessionId = nil;
  _pendingSubtitleGeneration = 0;
  _pendingSubtitleSlotIndex = 0;
  if (picker != nil) {
    [_cancelledSubtitlePickers addObject:picker];
    picker.delegate = nil;
  }
  if (picker.presentingViewController != nil) {
    [picker dismissViewControllerAnimated:NO completion:nil];
  }
}

- (BOOL)isCancelledSubtitlePicker:(UIDocumentPickerViewController *)picker
{
  return picker != nil && [_cancelledSubtitlePickers containsObject:picker];
}

- (void)finishExternalSubtitleRequest:(NSString *)requestId
                               error:(NSString *)error
                               value:(NSString *)value
{
  if (requestId.length == 0 || ![requestId isEqualToString:_pendingSubtitleRequestId] ||
      _pendingSubtitleGeneration != _viewGeneration ||
      ![_pendingSubtitleSessionId isEqualToString:_sessionId]) return;
  if (_pendingSubtitleRegistered && error.length) _subtitleDirectoryQuarantined = YES;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  _modernPendingSubtitleTarget = nil;
  _modernPendingSubtitlePlayer = nil;
  _modernPendingSubtitleMedia = nil;
#endif
  _pendingSubtitleRegistered = NO;
  _pendingSubtitleApplied = NO;
  _pendingSubtitleRemember = NO; _pendingSubtitleRestore = NO;
  NSString *finishedRoute = _pendingSubtitleRoute;
  _pendingSubtitleBaseline = nil;
  _pendingSubtitleFileURL = nil; _pendingSubtitleFileName = nil; _pendingSubtitleRoute = nil;
  _pendingOnlineSubtitleId = nil;
  _pendingSubtitleCandidate = nil;
  _pendingSubtitleRequestId = nil;
  _pendingSubtitleSessionId = nil;
  _pendingSubtitleGeneration = 0;
  _pendingSubtitleSlotIndex = 0;
  if ([finishedRoute isEqualToString:@"online"]) {
    _onlineSubtitleStatus = error.length ? error : (_subtitleMemoryWarning ?: @"已加载并启用网络字幕");
  } else {
    _subtitleDirectoryStatus = error.length ? error : (_subtitleMemoryWarning ?: @"已应用所选字幕");
  }
  [self renderSubtitlePanel];
  _activeControlType = @"externalSubtitlePick";
  [self emitControlEvent:error.length ? @"controlFailed" : @"controlApplied"
               requestId:requestId value:value error:error];
  if (error.length == 0) {
    _lastTracksJSON = nil;
    [self emitTrackSnapshot];
    NSUInteger generation = _viewGeneration;
    NSString *sessionId = [_sessionId copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      if (generation != self->_viewGeneration || ![sessionId isEqualToString:self->_sessionId] ||
          self->_player == nil || self->_player.media == nil) return;
      self->_lastTracksJSON = nil;
      [self emitTrackSnapshot];
    });
  }
}

- (NSString *)effectiveOnlineSubtitleQuery
{
  if (_onlineSubtitleQuery.length > 0) return _onlineSubtitleQuery;
  return OrvexOnlineSubtitleDefaultQuery(_displayTitle, _mediaName);
}

- (void)searchOnlineSubtitlesWithQuery:(nullable NSString *)customQuery
{
  if (_player == nil || _player.media == nil) return;
  if (customQuery != nil) {
    _onlineSubtitleQuery = [customQuery stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  }
  NSString *query = [self effectiveOnlineSubtitleQuery];
  _onlineSubtitleSearched = YES;
  if (!query.length) {
    _onlineSubtitleSearching = NO;
    _onlineSubtitleItems = @[];
    _onlineSubtitleStatus = @"无法识别剧集名，请点击关键词手动输入";
    [self renderSubtitlePanel];
    return;
  }
  _onlineSubtitleQuery = query;
  _onlineSubtitleSearching = YES;
  _onlineSubtitleSearchGeneration += 1;
  _onlineSubtitleStatus = [NSString stringWithFormat:@"正在搜索「%@」…", query];
  [self renderSubtitlePanel];

  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  NSUInteger searchGen = _onlineSubtitleSearchGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  OrvexOnlineSubtitleSearch(query, ^(NSArray<NSDictionary *> *items, NSString * _Nullable error) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
        owner->_onlineSubtitleSearchGeneration != searchGen || !owner->_player.media) return;
    owner->_onlineSubtitleSearching = NO;
    owner->_onlineSubtitleItems = items ?: @[];
    if (owner->_onlineSubtitleItems.count > 0) {
      owner->_onlineSubtitleStatus = nil;
    } else {
      owner->_onlineSubtitleStatus = error.length
          ? error
          : [NSString stringWithFormat:@"未找到「%@」相关字幕，可点击关键词修改重试", query];
    }
    if ([owner->_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
      [owner renderSubtitlePanel];
    }
  });
}

- (void)selectOnlineSubtitleItem:(NSDictionary *)item
{
  if (![item isKindOfClass:NSDictionary.class] || _player == nil || _player.media == nil) return;
  NSString *itemId = [item[@"id"] isKindOfClass:NSString.class] ? item[@"id"] : @"";
  NSNumber *loaded = itemId.length ? _onlineSubtitleTracks[itemId] : nil;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSURL *loadedCopy = _subtitleTrackFiles[loaded ?: @0][@"url"];
  if (loaded && loadedCopy && [loaded isEqual:[[self modernProductionTracks] verifiedSubtitleTokenForCopiedURL:loadedCopy]]) {
    [self selectSubtitleTokenForCurrentSlot:loaded];
    _onlineSubtitleStatus = @"已应用所选网络字幕";
    [self renderSubtitlePanel];
    return;
  }
#endif
  if (_onlineSubtitleDownloading) return;
  if (_subtitleDirectoryQuarantined) {
    _onlineSubtitleStatus = @"先前字幕轨道尚未确认，请重新打开本视频后再试";
    [self renderSubtitlePanel];
    return;
  }
  if (![self subtitleExternalActionsAllowed]) {
    _onlineSubtitleStatus = _subtitleInventoryResolved ? @"当前无法加载外挂字幕" : @"正在确认内置字幕，请稍后重试";
    [self renderSubtitlePanel];
    return;
  }
  if (_pendingSubtitleRequestId.length > 0) {
    _onlineSubtitleStatus = @"已有字幕正在加载，请稍候";
    [self renderSubtitlePanel];
    return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) {
    _onlineSubtitleStatus = @"请等待上一项轨道操作完成";
    [self renderSubtitlePanel];
    return;
  }
#endif
  _onlineSubtitleDownloading = YES;
  _onlineSubtitleDownloadGeneration += 1;
  _onlineSubtitleStatus = [NSString stringWithFormat:@"正在下载「%@」…", item[@"name"] ?: @"字幕"];
  [self renderSubtitlePanel];

  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  NSUInteger downloadGen = _onlineSubtitleDownloadGeneration;
  NSInteger targetSlot = _subtitleSlotIndex;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  OrvexOnlineSubtitleDownload(item, ^(NSURL * _Nullable fileURL, NSString * _Nullable error) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
        owner->_onlineSubtitleDownloadGeneration != downloadGen || !owner->_player.media) {
      if (fileURL) [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
      return;
    }
    owner->_onlineSubtitleDownloading = NO;
    if (error.length || !fileURL) {
      owner->_onlineSubtitleStatus = error.length ? error : @"字幕下载失败";
      [owner renderSubtitlePanel];
      return;
    }
    if (owner->_pendingSubtitleRequestId.length > 0 || owner->_subtitleDirectoryQuarantined ||
        ![owner subtitleExternalActionsAllowed]) {
      [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
      owner->_onlineSubtitleStatus = @"字幕加载状态已变化，请重试";
      [owner renderSubtitlePanel];
      return;
    }
    owner->_subtitleRestorePending = NO;
    [owner invalidateSubtitleDirectoryContext:YES];
    owner->_subtitleManualIntent = YES;
    owner->_subtitleIntentRevision += 1;
    owner->_subtitleDirectoryToken = nil;
    owner->_pendingSubtitleRequestId = [@"online-" stringByAppendingString:NSUUID.UUID.UUIDString];
    owner->_pendingSubtitleSessionId = [session copy];
    owner->_pendingSubtitleGeneration = generation;
    owner->_pendingSubtitleIntent = owner->_subtitleIntentRevision;
    owner->_pendingSubtitleSlotIndex = targetSlot;
    owner->_pendingSubtitleRemember = (targetSlot == 0);
    owner->_pendingSubtitleRestore = NO;
    owner->_pendingSubtitleRoute = @"online";
    owner->_pendingSubtitleFileName = [item[@"name"] isKindOfClass:NSString.class] && [item[@"name"] length]
        ? item[@"name"] : @"网络字幕";
    owner->_pendingOnlineSubtitleId = itemId;
    owner->_onlineSubtitleStatus = @"正在挂载字幕…";
    [owner renderSubtitlePanel];
    [owner importExternalSubtitleAtURL:fileURL directoryScope:nil];
  });
}

- (void)promptOnlineSubtitleQuery
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"搜索网络字幕"
                                                                 message:@"输入剧集名、英文名或集数关键词"
                                                          preferredStyle:UIAlertControllerStyleAlert];
  NSString *currentQuery = [self effectiveOnlineSubtitleQuery];
  [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
    textField.text = currentQuery;
    textField.placeholder = @"例如：名侦探柯南 723";
    textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    textField.returnKeyType = UIReturnKeySearch;
  }];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak UIAlertController *weakAlert = alert;
  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:@"搜索" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    UIAlertController *a = weakAlert;
    if (!owner || !a || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    NSString *text = a.textFields.firstObject.text ?: @"";
    [owner searchOnlineSubtitlesWithQuery:text];
  }]];
  [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)promptOnlineSubtitleAssrtToken
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"配置 ASSRT Token（可选）"
                                                                 message:@"已内置免配置迅雷字幕源；填入 assrt.net Token 可额外扩充日漫/冷门番外挂字幕搜索结果"
                                                          preferredStyle:UIAlertControllerStyleAlert];
  NSString *existing = OrvexOnlineSubtitleReadAssrtToken();
  [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
    textField.text = existing;
    textField.placeholder = @"留空则仅使用迅雷公开字幕源";
    textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    textField.autocorrectionType = UITextAutocorrectionTypeNo;
    textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
  }];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak UIAlertController *weakAlert = alert;
  [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
  if (existing.length > 0) {
    [alert addAction:[UIAlertAction actionWithTitle:@"清除" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
      OrvexOnlineSubtitleWriteAssrtToken(nil);
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (owner) {
        owner->_onlineSubtitleStatus = @"已清除 ASSRT Token";
        [owner renderSubtitlePanel];
      }
    }]];
  }
  [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
    UIAlertController *a = weakAlert;
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || !a) return;
    NSString *token = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    OrvexOnlineSubtitleWriteAssrtToken(token);
    owner->_onlineSubtitleStatus = token.length ? @"ASSRT Token 已保存，点击重新搜索生效" : @"已清除 ASSRT Token";
    [owner renderSubtitlePanel];
  }]];
  [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)importExternalSubtitleAtURL:(NSURL *)url
{
  [self importExternalSubtitleAtURL:url directoryScope:nil];
}

- (void)importExternalSubtitleAtURL:(NSURL *)url directoryScope:(OrvexFolderScope *)directoryScope
{
  if (![self subtitleExternalActionsAllowed] || _subtitleDirectoryQuarantined) {
    [self finishExternalSubtitleRequest:_pendingSubtitleRequestId error:@"字幕轨道未就绪或先前请求未确认，请重新打开视频后选择" value:nil]; return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable]) {
    [self finishExternalSubtitleRequest:_pendingSubtitleRequestId error:@"播放器正在处理其他轨道请求" value:nil];
    return;
  }
  __weak VLCMediaPlayer *ownerPlayer = _player;
  __weak VLCMedia *ownerMedia = _player.media;
#endif
  NSString *candidate = [_pendingSubtitleCandidate copy];
  NSUInteger intent = _subtitleIntentRevision;
  NSString *requestId = [_pendingSubtitleRequestId copy];
  NSString *sessionId = [_pendingSubtitleSessionId copy];
  NSUInteger generation = _pendingSubtitleGeneration;
  NSString *extension = url.pathExtension.lowercaseString;
  NSSet<NSString *> *supportedExtensions = [NSSet setWithArray:@[@"srt", @"ass", @"ssa", @"vtt"]];
  if (url == nil || !url.isFileURL || ![supportedExtensions containsObject:extension]) {
    [self finishExternalSubtitleRequest:requestId error:@"请选择 SRT、ASS、SSA 或 WebVTT 字幕文件" value:nil];
    return;
  }

  BOOL accessGranted = [url startAccessingSecurityScopedResource];
  NSString *folderName = _externalSubtitleSessionFolderName ?: NSUUID.UUID.UUIDString.lowercaseString;
  NSString *fileName = [NSString stringWithFormat:@"%@.%@", NSUUID.UUID.UUIDString.lowercaseString, extension];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    __attribute__((objc_precise_lifetime)) OrvexFolderScope *retainedScope = directoryScope;
    (void)retainedScope;
    NSFileManager *fileManager = NSFileManager.defaultManager;
    NSError *error = nil;
    NSURL *support = [fileManager URLForDirectory:NSApplicationSupportDirectory
                                         inDomain:NSUserDomainMask
                                appropriateForURL:nil
                                           create:YES
                                            error:&error];
    if (support == nil && error == nil) {
      error = [NSError errorWithDomain:@"OrvexExternalSubtitle" code:1
                              userInfo:@{NSLocalizedDescriptionKey: @"Application Support directory unavailable"}];
    }
    NSURL *root = [support URLByAppendingPathComponent:@"Orvex/ExternalSubtitles" isDirectory:YES];
    NSURL *sessionDirectory = [root URLByAppendingPathComponent:folderName isDirectory:YES];
    if (error == nil && ![fileManager createDirectoryAtURL:sessionDirectory
                               withIntermediateDirectories:YES attributes:nil error:&error]) {
      // Report below; never replace existing subtitle files.
    }
    NSString *partialName = [NSString stringWithFormat:@".%@.partial", NSUUID.UUID.UUIDString.lowercaseString];
    NSURL *temporary = [sessionDirectory URLByAppendingPathComponent:partialName isDirectory:NO];
    NSURL *destination = [sessionDirectory URLByAppendingPathComponent:fileName isDirectory:NO];
    if (error == nil) {
      NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
      __block NSError *copyError = nil;
      [coordinator coordinateReadingItemAtURL:url options:0 error:&error byAccessor:^(NSURL *coordinatedURL) {
        [fileManager copyItemAtURL:coordinatedURL toURL:temporary error:&copyError];
      }];
      if (error == nil) error = copyError;
    }
    if (error == nil && ![fileManager moveItemAtURL:temporary toURL:destination error:&error]) {
      // Atomic same-volume rename publishes only a complete subtitle copy.
    }
    if (accessGranted) [url stopAccessingSecurityScopedResource];
    if ([url.path containsString:@"/Orvex/OnlineSubtitles/"]) {
      [fileManager removeItemAtURL:url error:nil];
    }

    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (strongSelf == nil) {
        [fileManager removeItemAtURL:temporary error:nil];
        [fileManager removeItemAtURL:destination error:nil];
        OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        return;
      }
      BOOL current = intent == strongSelf->_subtitleIntentRevision && generation == strongSelf->_viewGeneration &&
          [sessionId isEqualToString:strongSelf->_sessionId] &&
          [requestId isEqualToString:strongSelf->_pendingSubtitleRequestId] &&
          generation == strongSelf->_pendingSubtitleGeneration &&
          [sessionId isEqualToString:strongSelf->_pendingSubtitleSessionId] &&
          strongSelf->_player != nil && strongSelf->_player.media != nil;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      current = current && ownerPlayer != nil && ownerPlayer == strongSelf->_player &&
          ownerMedia != nil && ownerMedia == strongSelf->_player.media;
#endif
      if (!current) {
        [fileManager removeItemAtURL:temporary error:nil];
        [fileManager removeItemAtURL:destination error:nil];
        OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        return;
      }
      if (error != nil) {
        [fileManager removeItemAtURL:temporary error:nil];
        [fileManager removeItemAtURL:destination error:nil];
        if (![strongSelf->_externalSubtitleDirectoryURL isEqual:sessionDirectory]) {
          OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        }
        [strongSelf finishExternalSubtitleRequest:requestId
                                            error:@"字幕文件无法安全复制到应用目录"
                                            value:nil];
        return;
      }

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      OrvexModernProductionTracks *tracks = [strongSelf modernProductionTracks];
      [strongSelf reconcileActiveSubtitleSlots];
      NSNumber *selected = [strongSelf activeObservedSubtitleTokenForSlot:strongSelf->_pendingSubtitleSlotIndex];
      if (![strongSelf modernTrackWritesAvailable] ||
          [tracks verifiedSubtitleTokenForCopiedURL:destination] != nil) {
        [fileManager removeItemAtURL:destination error:nil];
        if (![strongSelf->_externalSubtitleDirectoryURL isEqual:sessionDirectory])
          OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        [strongSelf finishExternalSubtitleRequest:requestId error:@"无法确认当前字幕轨道，请稍后重试" value:nil];
        return;
      }
      NSArray *baselineTracks = [[tracks rowsForSubtitles:YES] valueForKey:@"id"];
      int previousSubtitleIndex = selected ? selected.intValue : -1;
      strongSelf->_modernPendingSubtitlePlayer = ownerPlayer;
      strongSelf->_modernPendingSubtitleMedia = ownerMedia;
#else
      NSArray *baselineTracks = [strongSelf->_player.videoSubTitlesIndexes copy] ?: @[];
      int previousSubtitleIndex = strongSelf->_player.currentVideoSubTitleIndex;
#endif
      strongSelf->_pendingSubtitlePreviousTrack = previousSubtitleIndex;
      strongSelf->_pendingSubtitleBaseline = baselineTracks;
      int result = [strongSelf->_player addPlaybackSlave:destination
                                                    type:VLCMediaPlaybackSlaveTypeSubtitle
                                                 enforce:NO];
      if (result != 0) {
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
        strongSelf->_player.currentVideoSubTitleIndex = previousSubtitleIndex;
#endif
        [fileManager removeItemAtURL:temporary error:nil];
        [fileManager removeItemAtURL:destination error:nil];
        if (![strongSelf->_externalSubtitleDirectoryURL isEqual:sessionDirectory]) {
          OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        }
        [strongSelf finishExternalSubtitleRequest:requestId
                                            error:@"VLC 未能加载外置字幕，当前字幕保持不变"
                                            value:nil];
        return;
      }
      strongSelf->_pendingSubtitleRegistered = YES;
      strongSelf->_pendingSubtitleFileURL = destination;
      if (!strongSelf->_pendingSubtitleRestore && ![strongSelf->_pendingSubtitleRoute isEqualToString:@"online"]) {
        strongSelf->_pendingSubtitleFileName = url.lastPathComponent;
      }
      strongSelf->_externalSubtitleDirectoryURL = sessionDirectory;
      if (strongSelf->_externalSubtitleURLs == nil) strongSelf->_externalSubtitleURLs = [NSMutableArray new];
      [strongSelf->_externalSubtitleURLs addObject:destination];
      [strongSelf confirmDirectorySubtitle:requestId candidate:candidate previous:previousSubtitleIndex baseline:baselineTracks attempts:20];
    });
  });
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls
{
  if ([self isCancelledSubtitlePicker:controller]) return;
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeExternalSubtitle) {
    if (controller != _subtitleDocumentPicker) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    if (!_pendingSubtitleRequestId.length || _pendingSubtitleGeneration != _viewGeneration ||
        ![_pendingSubtitleSessionId isEqualToString:_sessionId] ||
        _pendingSubtitleIntent != _subtitleIntentRevision) {
      _subtitleDocumentPicker = nil;
      [self cancelPendingExternalSubtitlePicker];
      return;
    }
#endif
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    [self importExternalSubtitleAtURL:urls.firstObject];
    return;
  }
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeSubtitleFont &&
      controller == _subtitleDocumentPicker) {
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    [self importCustomSubtitleFontAtURL:urls.firstObject];
    return;
  }
  // Video selection lives in OrvexFolderAccess.pickFileReference now.
  // This delegate remains solely for the existing external-subtitle flow.
  _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller
{
  if ([self isCancelledSubtitlePicker:controller]) return;
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeExternalSubtitle &&
      controller == _subtitleDocumentPicker) {
    NSString *requestId = _pendingSubtitleRequestId;
    BOOL currentRequest = _pendingSubtitleGeneration == _viewGeneration &&
        [_pendingSubtitleSessionId isEqualToString:_sessionId];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    currentRequest = currentRequest && requestId.length && _pendingSubtitleIntent == _subtitleIntentRevision;
    _subtitleDocumentPicker = nil;
    [self cancelPendingExternalSubtitlePicker];
#else
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    _pendingSubtitleRequestId = nil;
    _pendingSubtitleSessionId = nil;
    _pendingSubtitleGeneration = 0;
#endif
    if (currentRequest) {
      _activeControlType = @"externalSubtitlePick";
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"已取消选择字幕文件"];
    }
    return;
  }
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeSubtitleFont &&
      controller == _subtitleDocumentPicker) {
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    return;
  }
  _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
  _isImporting = NO;
  OrvexTestDiagnostic(@"video_picker_cancelled");
  // Cancelling the picker leaves the current playback session unchanged.
}

- (void)pickCustomSubtitleFont
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  NSMutableArray<UTType *> *types = [NSMutableArray new];
  for (NSString *ext in @[@"ttf", @"otf", @"ttc"]) {
    UTType *t = [UTType typeWithFilenameExtension:ext];
    if (t) [types addObject:t];
  }
  if (types.count == 0) [types addObject:UTTypeFont];
  UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
  picker.delegate = self;
  picker.allowsMultipleSelection = NO;
  _documentPickerPurpose = OrvexDocumentPickerPurposeSubtitleFont;
  _subtitleDocumentPicker = picker;
  [presenter presentViewController:picker animated:YES completion:nil];
}

- (void)importCustomSubtitleFontAtURL:(NSURL *)url
{
  if (!url || !url.isFileURL) return;
  NSURL *dir = OrvexSubtitleCustomFontsDirectory();
  if (!dir) return;
  NSString *safeName = [self safeFileNameFromURL:url];
  NSString *ext = url.pathExtension.lowercaseString;
  NSString *sanitized = OrvexSubtitleSanitizedFontFileName(safeName);
  if (sanitized.length == 0) {
    NSString *safeExt = [@[@"ttf", @"otf", @"ttc"] containsObject:ext] ? ext : @"ttf";
    sanitized = [NSString stringWithFormat:@"font.%@", safeExt];
  }
  NSURL *dest = [dir URLByAppendingPathComponent:sanitized isDirectory:NO];
  NSFileManager *fm = NSFileManager.defaultManager;
  BOOL access = [url startAccessingSecurityScopedResource];
  NSNumber *isRegular = nil;
  NSNumber *fileSize = nil;
  [url getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:nil];
  [url getResourceValue:&fileSize forKey:NSURLFileSizeKey error:nil];
  long long sizeBytes = fileSize ? fileSize.longLongValue : 0;
  if (!isRegular.boolValue || sizeBytes <= 0 || sizeBytes > 64LL * 1024LL * 1024LL) {
    if (access) [url stopAccessingSecurityScopedResource];
    return;
  }
  CTFontManagerUnregisterFontsForURL((__bridge CFURLRef)dest, kCTFontManagerScopeProcess, NULL);
  [fm removeItemAtURL:dest error:nil];
  NSError *copyErr = nil;
  [fm copyItemAtURL:url toURL:dest error:&copyErr];
  if (access) [url stopAccessingSecurityScopedResource];
  if (copyErr != nil) return;
  [dest setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
  CFErrorRef regError = NULL;
  BOOL registered = CTFontManagerRegisterFontsForURL((__bridge CFURLRef)dest, kCTFontManagerScopeProcess, &regError);
  if (regError != NULL) CFRelease(regError);
  if (!registered) {
    [fm removeItemAtURL:dest error:nil];
    return;
  }
  NSString *family = OrvexSubtitleFontFamilyForFileURL(dest);
  OrvexSubtitleStyleSaveFont(family, dest.path);
  [self applyLiveStyleOptionsToCurrentMedia];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self renderSubtitlePanel];
  }
}

- (void)deleteCustomSubtitleFontAtPath:(NSString *)path
{
  NSString *resolved = OrvexSubtitleResolveFontPath(path);
  if (resolved.length == 0) return;
  NSURL *targetURL = [NSURL fileURLWithPath:resolved];
  CTFontManagerUnregisterFontsForURL((__bridge CFURLRef)targetURL, kCTFontManagerScopeProcess, NULL);
  [NSFileManager.defaultManager removeItemAtPath:resolved error:nil];
  if ([OrvexSubtitleStyleLoadFontPath() isEqualToString:resolved]) {
    OrvexSubtitleStyleSaveFont(nil, nil);
    [self applyLiveStyleOptionsToCurrentMedia];
  }
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self renderSubtitlePanel];
  }
}

- (NSString *)safeFileNameFromURL:(NSURL *)url
{
  NSString *name = url.lastPathComponent ?: @"video";
  NSCharacterSet *unsafe = [NSCharacterSet characterSetWithCharactersInString:@"/\\:\n\r\t"];
  NSArray<NSString *> *parts = [name componentsSeparatedByCharactersInSet:unsafe];
  name = [parts componentsJoinedByString:@"_"];
  NSMutableString *safe = [NSMutableString string];
  NSCharacterSet *controls = NSCharacterSet.controlCharacterSet;
  for (NSUInteger index = 0; index < name.length; index++) {
    unichar character = [name characterAtIndex:index];
    if ([controls characterIsMember:character]) {
      [safe appendString:@"_"];
    } else {
      [safe appendFormat:@"%C", character];
    }
  }
  if (safe.length == 0 || [safe isEqualToString:@"."] || [safe isEqualToString:@".."] ) {
    return @"video";
  }
  return safe;
}

- (NSURL *)URLForRelativePath:(NSString *)relativePath
{
  return OrvexURLForRelativePath(relativePath);
}

- (void)openRelativePath:(NSString *)relativePath
                 mediaId:(NSString *)mediaId
               sessionId:(NSString *)sessionId
          startPositionMs:(int)startPositionMs
             folderGrant:(NSString *)folderGrant
              folderPath:(NSString *)folderPath
               fileGrant:(NSString *)fileGrant
            fileIdentity:(NSString *)fileIdentity
            folderRootId:(NSString *)folderRootId
           folderEntryId:(NSString *)folderEntryId
{
  NSDictionary *memoryScope = !fileGrant.length && folderGrant.length
    ? @{@"root":folderRootId ?: @"", @"entry":folderEntryId ?: @"", @"path":folderPath ?: @"", @"grant":folderGrant} : nil;
  NSUInteger request=++_sourceOpenRequest;
  NSUInteger generation=_viewGeneration;
  NSString *previousSession=[_sessionId copy];
  if(fileGrant.length || folderGrant.length) {
    BOOL useAuthorizedReference = fileGrant.length || (folderGrant.length && fileIdentity.length);
    __weak RCTOrvexVLCPlayer *weakSelf=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
      OrvexFolderScope *scope=nil; NSError *error=nil;
      NSURL *url = useAuthorizedReference
          ? OrvexURLForAuthorizedReference(fileGrant,fileIdentity,folderGrant,folderPath,&scope,&error)
          : OrvexURLForFolderPath(folderGrant,folderPath,&scope,&error);
      if(useAuthorizedReference && !url) error=OrvexFileReferenceError(5); // Never forward provider URLs in localized errors.
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner=weakSelf;
        if(!owner || owner->_sourceOpenRequest!=request || owner->_viewGeneration!=generation ||
           ![(owner->_sessionId ?: @"") isEqualToString:previousSession ?: @""]) return;
        // Completion owns the scope until transferred; stale callbacks only release it.
        [owner openResolvedURL:url scope:scope sourceError:error relativePath:relativePath
                        mediaId:mediaId sessionId:sessionId startPositionMs:startPositionMs
                   externalSource:YES memoryScope:memoryScope];
      });
    });
    return;
  }
  OrvexFolderScope *scope=nil; NSError *error=nil;
  NSURL *url=[self URLForRelativePath:relativePath];
  [self openResolvedURL:url scope:scope sourceError:error relativePath:relativePath
               mediaId:mediaId sessionId:sessionId startPositionMs:startPositionMs
          externalSource:NO memoryScope:memoryScope];
}

- (void)openResolvedURL:(NSURL *)url scope:(OrvexFolderScope *)nextFolderScope
           sourceError:(NSError *)folderSourceError relativePath:(NSString *)relativePath
               mediaId:(NSString *)mediaId sessionId:(NSString *)sessionId
       startPositionMs:(int)startPositionMs externalSource:(BOOL)externalSource memoryScope:(NSDictionary *)memoryScope
{
  [self resetTapTransportFeedback];
  OrvexTestDiagnostic(@"media_open_requested");
  _phonePauseRequested = NO;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    [self stopSystemVolumeObservation];
    [self hideVolumeFeedback];
    _skipIntroButton.hidden = YES;
  }
  [self cancelActiveGestureRestoringRate:YES];
  [self restoreBrightness];
  [self closeEpisodePickerOverlay];
  [self cancelPendingExternalSubtitlePicker];
  // Rescue the old live surface before changing the session/generation guard.
  [self discardPortraitReturnProjection];
  @synchronized(self) {
    _viewGeneration += 1;
  }
  _lastControlRequestId = 0;
  _lastTracksJSON = nil;
  _defaultAudioTrackIndex = -1;
  _defaultSubtitleTrackIndex = -1;
  _audioTracksReady = NO;
  _subtitleTracksReady = NO;
  _audioDefaultCaptured = NO;
  _subtitleDefaultCaptured = NO;
  _subtitleSlotIndex = 0;
  _primarySubtitleToken = nil;
  _secondarySubtitleToken = nil;
  _lastSyncedObservedSubtitles = @[];
  if (url == nil) {
    OrvexTestDiagnostic(@"media_open_unavailable");
    [self releaseCurrentMedia];
    _mediaId = mediaId;
    _relativePath = relativePath;
    @synchronized(self) {
      _sessionId = sessionId;
    }
    _titleLabel.text = externalSource ? @"文件授权不可用，请重新授权" : @"媒体文件已不可用，请重新导入";
    _playButton.enabled = NO;
    _timeline.value = 0;
    if ([self usesPortraitChrome]) [self showInlineControlsAndScheduleHide];
    [self emitEvent:@"error" error:externalSource
        ? (folderSourceError.localizedDescription ?: @"文件夹授权已失效或文件路径无效，请重新授权")
        : @"媒体文件不存在或路径无效，请重新导入"];
    [self updateTouchGestureAvailability];
    [self stopSystemVolumeObservation];
    [self updateEpisodePickerButton];
    return;
  }

  [self releaseCurrentMedia];
  _lastOpenMemoryScope = [memoryScope copy];
  _folderPlaybackScope = nextFolderScope;
  _externalSubtitleSessionFolderName = NSUUID.UUID.UUIDString.lowercaseString;
  _relativePath = relativePath;
  _mediaId = mediaId;
  @synchronized(self) {
    _sessionId = sessionId;
  }
  _mediaName = url.lastPathComponent;
  const auto &memoryProps = *std::static_pointer_cast<const OrvexVLCPlayerProps>(_props);
  NSString *identity = [NSString stringWithUTF8String:memoryProps.sourceFileIdentity.c_str()];
  NSDictionary *revision = [url resourceValuesForKeys:@[NSURLFileSizeKey, NSURLContentModificationDateKey] error:nil];
  NSNumber *size = revision[NSURLFileSizeKey]; NSDate *modified = revision[NSURLContentModificationDateKey];
  _subtitleMemoryKey = OrvexSubtitleMediaMemoryKey(mediaId, identity, relativePath, externalSource,
      nextFolderScope ? memoryScope : nil, size, modified);
  _subtitleRestoreRecord = _subtitleMemoryKey ? OrvexSubtitleMemoryRead(_subtitleMemoryKey) : nil;
  _subtitleRestorePending = YES;
  _subtitleManualIntent = [@[@"off", @"embedded", @"file"] containsObject:_subtitleRestoreRecord[@"kind"] ?: @""];

  _naturalEndReached = NO; _playbackErrorObserved = NO; _endedReplayPositionMs = 0;
  _startPositionMs = OrvexStartupResumePositionMs(startPositionMs);
  _startPositionApplied = (_startPositionMs == 0);
  _skipIntroStartedNearBeginning = (_startPositionMs <= 3000);
  _resumeRestoreFailed=NO; _resumeSeekAttempts=0; _resumeTargetMs=0;
  _resumeManualAwaitingTime=NO; _resumeManualSubmittedAt=0;
  _resumeRestoreStartedAt=CACurrentMediaTime(); _resumeLastAttemptAt=0; _resumePausedAt=0;
  _lastProgressEvent = 0;
  [self startProgressTimerIfNeeded];
  [self createPlayerForCurrentSession];
  _subtitleFontScale = _subtitleFontScale > 0 ? _subtitleFontScale : 1.0f;
  _player.currentSubTitleFontScale = _subtitleFontScale;
  VLCMedia *media = [VLCMedia mediaWithURL:url];
  OrvexConfigureASSFallback(media);
  OrvexApplySubtitleStyleOptions(media);
  // Pinned VLC input.c loads automatic sidecars before playback. Disable only
  // that implicit scan: app-authorized directory/manual/remembered routes own slaves.
  [media addOption:@":sub-autodetect-file=0"];
  if (url.isFileURL) {
    [media addOption:@":file-caching=300"];
    [media addOption:@":clock-jitter=0"];
  }
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  media.delegate = self;
#endif
  _player.media = media;
#if ORVEX_CANONICAL_ASS_SEEK
  __weak RCTOrvexVLCPlayer *weakSeekHost = self;
  __weak VLCMediaPlayer *weakSeekPlayer = _player;
  NSUInteger seekGeneration = _viewGeneration;
  NSString *seekSession = [_sessionId copy];
  _canonicalASSSeek = [[OrvexCanonicalASSSeek alloc] initWithPlayer:_player media:media
      session:seekSession generation:seekGeneration exactMain:^BOOL{
    RCTOrvexVLCPlayer *host = weakSeekHost;
    return host && weakSeekPlayer && weakSeekPlayer == host->_player &&
        seekGeneration == host->_viewGeneration && [seekSession isEqualToString:host->_sessionId];
  }];
#if ORVEX_CANONICAL_ASS_DRAWABLE
  [(OrvexCanonicalASSDrawable *)_videoView bindSeek:_canonicalASSSeek
      session:seekSession generation:seekGeneration];
#if ORVEX_CANONICAL_ASS_BINDER
  id audioModes = [NSBundle.mainBundle objectForInfoDictionaryKey:@"UIBackgroundModes"];
  if (_canonicalASSSeek && media.url.isFileURL && [audioModes isKindOfClass:NSArray.class] &&
      [audioModes containsObject:@"audio"]) {
    // VLC owns the shared audio-session lease, category and deactivation.
    [(OrvexCanonicalASSDrawable *)_videoView qualifyWarmAudioForSeek:_canonicalASSSeek player:_player appRoute:^BOOL{
      RCTOrvexVLCPlayer *host = weakSeekHost;
      return host && !host->_naturalEndReached && !host->_playbackErrorObserved &&
          host->_documentPickerPurpose == OrvexDocumentPickerPurposeNone;
    } playback:^(BOOL play){
      RCTOrvexVLCPlayer *host = weakSeekHost;
      VLCMediaPlayer *player = weakSeekPlayer;
      if (host && player && player == host->_player && !host->_naturalEndReached &&
          player.isPlaying != play) [host togglePlaybackWithRequestedAction];
    }];
  }
#endif
#endif
#endif
  _titleLabel.text = _mediaName;
  _landscapeStatus.displayTitle = _displayTitle.length > 0 ? _displayTitle : _mediaName;
  _playButton.enabled = YES;
  [self updatePlaybackIcon];
  _timeline.value = 0;
  _skipIntroDismissedForSession = NO;
  _skipIntroTargetMs = 0;
  _skipIntroTriggersNext = NO;
  _skipIntroButton.hidden = YES;
  _cachedChapters = nil;
  _cachedChapterMedia = nil;
  _cachedChapterPlayer = nil;
  _lastChapterScanAt = 0;
  _detachedDrawableForBackground = NO;
  _pausedForBackground = NO;
  [_player play];
  [self bindNowPlayingCommandsForCurrentMedia];
  [self updateNowPlayingInfo];
  [self requestSubtitleInventoryParseIfNeeded];
  [self emitEvent:@"opened" error:@""];
  [self updateTouchGestureAvailability];
  if (_playerVisible) [self startSystemVolumeObservation];
  if (_isFullscreen) [self emitFullscreenChanged:YES];
  [self updateEpisodePickerButton];
}

- (void)emitEvent:(NSString *)type error:(NSString *)error
{
  // A terminal session cannot overwrite its completed record with cached progress.
  if (_naturalEndReached && ![type isEqualToString:@"ended"]) return;
  if (_eventEmitter == nullptr) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  NSString *eventSessionId = _sessionId ?: @"";
  NSString *eventMediaId = _mediaId ?: @"";
  NSString *eventPath = _relativePath ?: @"";
  NSString *eventName = _mediaName ?: @"";
  emitter->onPlaybackEvent({
      type.UTF8String ?: "",
      eventSessionId.UTF8String ?: "",
      eventMediaId.UTF8String ?: "",
      eventPath.UTF8String ?: "",
      eventName.UTF8String ?: "",
      (int)position,
      (int)duration,
      _player.isPlaying,
      error.UTF8String ?: "",
      "",
      "",
      "",
      "",
      "",
      _sessionId.length ? std::to_string(_viewGeneration) : "",
  });
}

- (void)emitControlEvent:(NSString *)type
              requestId:(NSString *)requestId
             value:(NSString *)value
             error:(NSString *)error
{
  if (_eventEmitter == nullptr) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  NSString *eventSessionId = _sessionId ?: @"";
  NSString *eventMediaId = _mediaId ?: @"";
  NSString *eventPath = _relativePath ?: @"";
  NSString *eventName = _mediaName ?: @"";
  emitter->onPlaybackEvent({
      type.UTF8String ?: "",
      eventSessionId.UTF8String ?: "",
      eventMediaId.UTF8String ?: "",
      eventPath.UTF8String ?: "",
      eventName.UTF8String ?: "",
      (int)position,
      (int)duration,
      _player.isPlaying,
      "",
      requestId.UTF8String ?: "",
      _activeControlType.UTF8String ?: "",
      value.UTF8String ?: "",
      error.UTF8String ?: "",
      "",
      std::to_string(_viewGeneration),
  });
}

- (void)refreshTrackReadinessWithParseComplete:(BOOL)parseComplete
{
  if (_player == nil || _player.media == nil) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  OrvexModernProductionTracks *owner = [self modernProductionTracks];
  NSNumber *audio = [owner observedSelectionForSubtitles:NO];
  NSArray<NSNumber *> *selectedSubtitles = [owner observedSelectedSubtitleTokens];
  NSNumber *subtitle = [owner observedSelectionForSubtitles:YES] ?: selectedSubtitles.firstObject;
  BOOL hasAudio = [owner rowsForSubtitles:NO].count != 0;
  BOOL hasSubtitle = [owner rowsForSubtitles:YES].count != 0;
  // A parse result can establish an empty list only once a real A/V input
  // exists. Parsed text membership additionally needs the complete join.
  NSArray<VLCMediaTrack *> *parsed = parseComplete ? _player.media.tracksInformation : @[];
  BOOL noParsedAudio = parsed.count != 0 && _player.videoTracks.count != 0 && _player.audioTracks.count == 0;
  for (VLCMediaTrack *track in parsed)
    if (track.type == VLCMediaTrackTypeAudio) noParsedAudio = NO;
  if (audio && (hasAudio || noParsedAudio)) {
    _audioTracksReady = YES;
    if (!_audioDefaultCaptured) { _defaultAudioTrackIndex = audio.intValue; _audioDefaultCaptured = YES; }
  }
  if (subtitle && (hasSubtitle || _subtitleInventoryResolved)) {
    _subtitleTracksReady = YES;
    if (!_subtitleDefaultCaptured) { _defaultSubtitleTrackIndex = subtitle.intValue; _subtitleDefaultCaptured = YES; }
  }
#else
  NSArray *audioIndexes = _player.audioTrackIndexes ?: @[];
  NSArray *audioNames = _player.audioTrackNames ?: @[];
  NSArray *subtitleIndexes = _player.videoSubTitlesIndexes ?: @[];
  NSArray *subtitleNames = _player.videoSubTitlesNames ?: @[];
  BOOL hasAudioIndex = NO;
  for (NSUInteger index = 0; index < MIN(audioIndexes.count, audioNames.count); index += 1) {
    id trackId = audioIndexes[index];
    NSString *name = [audioNames[index] isKindOfClass:NSString.class] ? audioNames[index] : @"";
    if ([trackId respondsToSelector:@selector(intValue)] && [trackId intValue] >= 0 &&
        ![name localizedCaseInsensitiveContainsString:@"disabled"]) hasAudioIndex = YES;
  }
  BOOL hasSubtitleIndex = NO;
  for (NSUInteger index = 0; index < MIN(subtitleIndexes.count, subtitleNames.count); index += 1) {
    id trackId = subtitleIndexes[index];
    NSString *name = [subtitleNames[index] isKindOfClass:NSString.class] ? subtitleNames[index] : @"";
    if ([trackId respondsToSelector:@selector(intValue)] && [trackId intValue] >= 0 &&
        ![name localizedCaseInsensitiveContainsString:@"disabled"]) hasSubtitleIndex = YES;
  }
  if (!_audioTracksReady && (hasAudioIndex || parseComplete)) {
    _audioTracksReady = YES;
    if (!_audioDefaultCaptured) {
      int current = _player.currentAudioTrackIndex;
      _defaultAudioTrackIndex = current >= 0 ? current : -1;
      _audioDefaultCaptured = YES;
    }
  }
  if (!_subtitleTracksReady && (hasSubtitleIndex || parseComplete)) {
    _subtitleTracksReady = YES;
    if (!_subtitleDefaultCaptured) {
      int current = _player.currentVideoSubTitleIndex;
      _defaultSubtitleTrackIndex = current >= 0 ? current : -1;
      _subtitleDefaultCaptured = YES;
    }
  }
#endif
}

#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (void)mediaDidFinishParsing:(VLCMedia *)media
{
  NSUInteger generation = _viewGeneration, parseAttempt = _subtitleParseAttempts;
  NSString *sessionId = [_sessionId copy];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (generation != self->_viewGeneration || ![sessionId isEqualToString:self->_sessionId] ||
        media != self->_player.media || parseAttempt != self->_subtitleParseAttempts) return;
    VLCMediaParsedStatus status = media.parsedStatus;
    if (status == VLCMediaParsedStatusInit) return;
    self->_subtitleParseRequested = NO;
    if (status != VLCMediaParsedStatusDone) {
      self->_subtitleParseRetryAfter = CACurrentMediaTime() + 1;
      self->_subtitleDirectoryStatus = self->_subtitleParseAttempts < 3
        ? @"字幕信息读取未完成，将自动重试…" : @"字幕信息仍不可读，请重开字幕菜单重试";
    }
    [self refreshTrackReadinessWithParseComplete:status == VLCMediaParsedStatusDone];
    [self emitTrackSnapshot];
    [self renderSubtitlePanel];
  });
}

#endif

- (void)emitTrackSnapshot
{
  if (_sessionId.length == 0 || _player.media == nil) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  [self refreshEmbeddedSubtitleInventory];
  [self refreshTrackReadinessWithParseComplete:[self subtitleInventoryParseCompleted]];
  [self reconcileActiveSubtitleSlots];
  OrvexModernProductionTracks *owner = [self modernProductionTracks];
  NSNumber *selectedAudio = [owner observedSelectionForSubtitles:NO];
  NSArray<NSNumber *> *selectedSubtitles = [owner observedSelectedSubtitleTokens];
  NSNumber *selectedSubtitle = [owner observedSelectionForSubtitles:YES]
      ?: (_primarySubtitleToken && [selectedSubtitles containsObject:_primarySubtitleToken]
          ? _primarySubtitleToken
          : (selectedSubtitles.firstObject ?: @(-1)));
  if (!selectedAudio || (!_audioTracksReady && !_subtitleTracksReady)) return;
  NSMutableArray *audioTracks = [NSMutableArray array], *subtitleTracks = [NSMutableArray array];
  for (NSDictionary *row in [owner rowsForSubtitles:NO])
    [audioTracks addObject:@{@"id": row[@"id"], @"name": [row[@"name"] length] ? row[@"name"] : @"音轨"}];
  for (NSDictionary *row in [owner rowsForSubtitles:YES]) {
    NSDictionary *trackedFile = _subtitleTrackFiles[row[@"id"]];
    NSString *customTitle = ([trackedFile[@"route"] isEqual:@"ai"] || [trackedFile[@"route"] isEqual:@"online"])
        ? trackedFile[@"name"] : nil;
    [subtitleTracks addObject:@{@"id": row[@"id"], @"name": customTitle.length ? customTitle : ([row[@"name"] length] ? row[@"name"] : @"字幕")}];
  }
  // A track can disappear during the separate backend inventory reads.
  if ((selectedAudio.intValue >= 0 && ![[audioTracks valueForKey:@"id"] containsObject:selectedAudio]) ||
      (selectedSubtitle.intValue >= 0 && ![[subtitleTracks valueForKey:@"id"] containsObject:selectedSubtitle])) return;
#else
  [self refreshTrackReadinessWithParseComplete:NO];
  [self refreshEmbeddedSubtitleInventory];
  if (!_audioTracksReady && !_subtitleTracksReady) return;
  NSMutableArray<NSDictionary<NSString *, id> *> *audioTracks = [NSMutableArray new];
  NSArray *audioNames = _player.audioTrackNames ?: @[];
  NSArray *audioIndexes = _player.audioTrackIndexes ?: @[];
  for (NSUInteger index = 0; index < MIN(audioNames.count, audioIndexes.count); index += 1) {
    NSNumber *trackId = [audioIndexes[index] respondsToSelector:@selector(intValue)]
        ? audioIndexes[index]
        : @(-1);
    NSString *name = [audioNames[index] isKindOfClass:NSString.class]
        ? audioNames[index]
        : [audioNames[index] description];
    if (trackId.intValue < 0 || [name localizedCaseInsensitiveContainsString:@"disabled"]) continue;
    [audioTracks addObject:@{@"id": trackId, @"name": name ?: @"音轨"}];
  }
  NSMutableArray<NSDictionary<NSString *, id> *> *subtitleTracks = [NSMutableArray new];
  NSArray *subtitleNames = _player.videoSubTitlesNames ?: @[];
  NSArray *subtitleIndexes = _player.videoSubTitlesIndexes ?: @[];
  for (NSUInteger index = 0; index < MIN(subtitleNames.count, subtitleIndexes.count); index += 1) {
    NSNumber *trackId = [subtitleIndexes[index] respondsToSelector:@selector(intValue)]
        ? subtitleIndexes[index]
        : @(-1);
    NSString *name = [subtitleNames[index] isKindOfClass:NSString.class]
        ? subtitleNames[index]
        : [subtitleNames[index] description];
    if (trackId.intValue < 0 || [name localizedCaseInsensitiveContainsString:@"disabled"]) continue;
    [subtitleTracks addObject:@{@"id": trackId, @"name": name ?: @"字幕"}];
  }
  NSNumber *selectedAudio = @(_player.currentAudioTrackIndex);
  NSNumber *selectedSubtitle = @(_player.currentVideoSubTitleIndex);
#endif
  NSDictionary *tracks = @{
    // Uses this event's existing sessionId/generation; never persist globally.
    @"pictureInPicture": OrvexSystemPiPCapabilities(),
    @"audio": audioTracks,
    @"subtitles": subtitleTracks,
    @"selectedAudio": selectedAudio,
    @"selectedSubtitle": selectedSubtitle,
    @"defaultAudio": @(_defaultAudioTrackIndex),
    @"defaultSubtitle": @(_defaultSubtitleTrackIndex),
    @"audioReady": @(_audioTracksReady),
    @"subtitleReady": @(_subtitleTracksReady),
    @"audioDefaultReady": @(_audioDefaultCaptured),
    @"subtitleDefaultReady": @(_subtitleDefaultCaptured),
  };
  NSError *jsonError = nil;
  NSData *data = [NSJSONSerialization dataWithJSONObject:tracks options:0 error:&jsonError];
  if (data == nil) return;
  NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  if (json == nil || [json isEqualToString:_lastTracksJSON]) return;
  _lastTracksJSON = [json copy];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) [self renderSubtitlePanel];
  if (_eventEmitter == nullptr) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  emitter->onPlaybackEvent({
      "tracks",
      _sessionId.UTF8String ?: "",
      _mediaId.UTF8String ?: "",
      _relativePath.UTF8String ?: "",
      _mediaName.UTF8String ?: "",
      (int)position,
      (int)duration,
      _player.isPlaying,
      "",
      "",
      "",
      "",
      json.UTF8String ?: "{}",
      std::to_string(_viewGeneration),
  });
}

- (void)emitFullscreenChanged:(BOOL)isFullscreen
{
  if (_eventEmitter == nullptr) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  emitter->onPlaybackEvent({
      "fullscreenChanged",
      _sessionId.UTF8String ?: "",
      _mediaId.UTF8String ?: "",
      _relativePath.UTF8String ?: "",
      _mediaName.UTF8String ?: "",
      (int)position,
      (int)duration,
      _player.isPlaying,
      "",
      "",
      "fullscreen",
      isFullscreen ? "true" : "false",
      "",
      "",
      std::to_string(_viewGeneration),
  });
}

- (void)applyControlCommand:(NSString *)json
{
  if (json.length == 0) return;
  NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
  NSDictionary *command = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  if (![command isKindOfClass:NSDictionary.class]) return;
  NSString *sessionId = [command[@"sessionId"] isKindOfClass:NSString.class] ? command[@"sessionId"] : @"";
  NSString *requestId = [command[@"requestId"] isKindOfClass:NSString.class] ? command[@"requestId"] : @"";
  NSString *requestGeneration = [command[@"generation"] isKindOfClass:NSString.class] ? command[@"generation"] : @"";
  NSString *type = [command[@"type"] isKindOfClass:NSString.class] ? command[@"type"] : @"";
  id value = command[@"value"];
  NSInteger requestNumber = requestId.integerValue;
  if (sessionId.length == 0 || ![sessionId isEqualToString:_sessionId] ||
      requestGeneration.integerValue != _viewGeneration || requestNumber <= _lastControlRequestId) return;
  _lastControlRequestId = requestNumber;
  NSUInteger generation = _viewGeneration;
  NSString *capturedSession = [_sessionId copy];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (generation != self->_viewGeneration || ![capturedSession isEqualToString:self->_sessionId]) return;
    if ([type isEqualToString:@"pictureInPicture"]) {
      self->_activeControlType = type;
      // A stale request has already failed the session/generation checks above.
      // Do not pause, seek, duplicate the decoder, or claim a successful start.
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil
                       error:@"当前播放后端尚未接入系统画中画"];
      return;
    }
    if (self->_player == nil || self->_player.media == nil) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前播放会话不可用"];
      return;
    }
    self->_activeControlType = type;
    if ([type isEqualToString:@"subtitleDirectoryInvalidate"]) {
      [self invalidateSubtitleDirectoryContext:NO];
      self->_subtitleDirectoryStatus = @"目录或作品信息已变化，请重新扫描";
      [self renderSubtitlePanel];
      [self emitControlEvent:@"controlApplied" requestId:requestId value:@"invalidated" error:nil]; return;
    }
    if ([type isEqualToString:@"subtitleDirectoryResult"]) {
      [self acceptSubtitleDirectoryResult:[value isKindOfClass:NSString.class] ? value : @"{}"];
      self->_activeControlType = type;
      [self emitControlEvent:@"controlApplied" requestId:requestId value:@"received" error:nil]; return;
    }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    BOOL subtitleWrite = [type isEqualToString:@"subtitleTrack"] || [type isEqualToString:@"subtitleAuto"] ||
        [type isEqualToString:@"externalSubtitlePick"];
    BOOL trackWrite = [type isEqualToString:@"audioTrack"] || [type isEqualToString:@"audioAuto"] || subtitleWrite;
    if (trackWrite && (![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress] ||
                       (subtitleWrite && [self modernSubtitleMutationFenced]))) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"请等待轨道操作完成，或重新打开视频后重试"];
      return;
    }
#endif
    if ([type isEqualToString:@"subtitleTrack"] || [type isEqualToString:@"subtitleAuto"] || [type isEqualToString:@"externalSubtitlePick"]) {
      self->_subtitleRestorePending = NO;
      [self invalidateSubtitleDirectoryContext:YES];
      self->_subtitleManualIntent = YES; self->_subtitleIntentRevision += 1; self->_subtitleDirectoryToken = nil;
      if (self->_pendingSubtitleRequestId.length) [self cancelPendingExternalSubtitlePicker];
      self->_subtitleDirectoryStatus = nil;
    }
    if ([type isEqualToString:@"playPause"]) {
      [self resetTapTransportFeedback];
      NSNumber *playing = [value isKindOfClass:NSNumber.class] ? value : nil;
      if (playing == nil) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"无效的播放状态"];
        return;
      }
      if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
        self->_phonePauseRequested = !playing.boolValue;
        if (!playing.boolValue) {
          [self cancelActiveGestureRestoringRate:YES];
          [self hideVolumeFeedback];
        }
      }
      if (playing.boolValue && self->_naturalEndReached) {
        // The completed input is terminal. Reuse the same new-session replay
        // request as native Play, preserving any explicitly staged position.
        [self togglePlaybackWithRequestedAction];
        return;
      }
      if (playing.boolValue) {
        if (!self->_player.isPlaying) [self->_player play];
      } else if (self->_player.isPlaying) {
        [self->_player pause];
      }
      [self updatePlaybackIcon];
      [self emitControlEvent:@"controlApplied" requestId:requestId
                       value:playing.boolValue ? @"playing" : @"paused" error:nil];
      return;
    }
    if ([type isEqualToString:@"systemVolume"] || [type isEqualToString:@"playerVolume"]) {
      NSNumber *requestedPercent = [value isKindOfClass:NSNumber.class] ? value : nil;
      double percent = requestedPercent.doubleValue;
      if (requestedPercent == nil || !isfinite(percent) || percent < 0 || percent > 100) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"音量必须为 0 至 100%"];
        return;
      }
      BOOL system = [type isEqualToString:@"systemVolume"];
      BOOL applied = NO;
      if (system) {
        applied = [self setSystemVolumePercent:percent];
      } else {
        self->_player.audio.volume = (int)llround(percent);
        applied = abs(self->_player.audio.volume - (int)llround(percent)) <= 1;
      }
      if (!applied) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil
                         error:system ? @"系统音量调节不可用，请使用系统控制" : @"VLC 未应用所选音量"];
        return;
      }
      NSString *actualValue = [NSString stringWithFormat:@"%.0f", [self currentOutputVolumePercent]];
      [self emitControlEvent:@"controlApplied" requestId:requestId value:actualValue error:nil];
      [self emitDisplayLevelChanged:system ? @"systemVolume" : @"playerVolume" value:actualValue];
      [self showVolumeFeedback:[NSString stringWithFormat:@"%@ %@%%",
          system ? @"系统音量" : @"音量", actualValue]];
      return;
    }
    if ([type isEqualToString:@"brightness"]) {
      NSNumber *requestedPercent = [value isKindOfClass:NSNumber.class] ? value : nil;
      double percent = requestedPercent.doubleValue;
      if (requestedPercent == nil || !isfinite(percent) || percent < 5 || percent > 100) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"亮度必须为 5 至 100%"];
        return;
      }
      BOOL applied = [self setDisplayBrightnessPercent:percent];
      if (!applied) {
        self->_brightnessAvailable = NO;
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前设备不提供应用内屏幕亮度调节"];
        [self emitDisplayLevelChanged:@"brightness" value:@"unavailable"];
        return;
      }
      NSString *actualValue = [NSString stringWithFormat:@"%.0f", [self currentDisplayScreen].brightness * 100.0];
      [self emitControlEvent:@"controlApplied" requestId:requestId value:actualValue error:nil];
      [self emitDisplayLevelChanged:@"brightness" value:actualValue];
      return;
    }
    if ([type isEqualToString:@"rate"]) {
      NSNumber *rate = [value isKindOfClass:NSNumber.class] ? value : nil;
      double rateValue = rate ? rate.doubleValue : NAN;
      BOOL valid = (rate != nil && isfinite(rateValue) && rateValue >= 0.249 && rateValue <= 4.001);
      if (!valid) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"不支持此播放速度"];
        return;
      }
      float clampedRate = (float)MAX(0.25, MIN(4.0, rateValue));
      BOOL rateChanged = fabs(self->_player.rate - clampedRate) > 0.01f;
      if (rateChanged) {
        self->_player.rate = clampedRate;
      }
      float actualRate = self->_player.rate;
      if (fabs(actualRate - clampedRate) > 0.01) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:OrvexFormatRateValue(actualRate) error:@"VLC 未应用所选速度"];
      } else {
        [self emitControlEvent:@"controlApplied" requestId:requestId value:OrvexFormatRateValue(actualRate) error:nil];
        if (rateChanged && self->_player.isPlaying) {
          [self scheduleAudioVideoResyncIfNeeded];
        }
      }
      return;
    }
    if ([type isEqualToString:@"fit"]) {
      NSString *fit = [value isKindOfClass:NSString.class] ? value : @"";
      if (![fit isEqualToString:@"full"] && ![fit isEqualToString:@"stretch"] && ![fit isEqualToString:@"fill"]) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"不支持此画面适配"];
        return;
      }
      BOOL applied = [self applyFit:fit requestId:requestId];
      [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                   requestId:requestId value:fit error:applied ? nil : @"VLC 未应用画面适配"];
      return;
    }
    if ([type isEqualToString:@"subtitleDelay"]) {
      NSNumber *delaySeconds = [value isKindOfClass:NSNumber.class] ? value : nil;
      double requestedSeconds = delaySeconds.doubleValue;
      if (delaySeconds == nil || !isfinite(requestedSeconds) ||
          requestedSeconds < -10.0 || requestedSeconds > 10.0) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"字幕同步范围必须为 -10 至 10 秒"];
        return;
      }
      if (self->_player.media == nil) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前播放会话不可用"];
        return;
      }
      NSInteger requestedMicroseconds = (NSInteger)llround(requestedSeconds * 1000000.0);
      self->_player.currentVideoSubTitleDelay = requestedMicroseconds;
      NSInteger actualMicroseconds = self->_player.currentVideoSubTitleDelay;
      double actualSeconds = (double)actualMicroseconds / 1000000.0;
      BOOL applied = llabs(actualMicroseconds - requestedMicroseconds) <= 10000;
      NSString *actualValue = [NSString stringWithFormat:@"%.1f", actualSeconds];
      [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                   requestId:requestId value:actualValue
                       error:applied ? nil : @"VLC 未应用所选字幕同步延迟"];
      return;
    }
    if ([type isEqualToString:@"externalSubtitlePick"]) {
      [self pickExternalSubtitleForRequestId:requestId];
      return;
    }
    if ([type isEqualToString:@"aiGenerate"]) {
      [self startAISubtitleGenerationForRequestId:requestId];
      return;
    }
    if ([type isEqualToString:@"aiCancel"]) {
      [OrvexAISubtitleBridge cancelCurrentGeneration];
      [self emitControlEvent:@"controlApplied" requestId:requestId value:@"cancelled" error:nil];
      return;
    }
    if ([type isEqualToString:@"audioTrack"] || [type isEqualToString:@"subtitleTrack"] ||
        [type isEqualToString:@"audioAuto"] || [type isEqualToString:@"subtitleAuto"]) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      [self applyModernProductionTrackCommand:command type:type requestId:requestId];
#else
      BOOL audio = [type isEqualToString:@"audioTrack"] || [type isEqualToString:@"audioAuto"];
      BOOL automatic = [type isEqualToString:@"audioAuto"] || [type isEqualToString:@"subtitleAuto"];
      int defaultIndex = audio ? self->_defaultAudioTrackIndex : self->_defaultSubtitleTrackIndex;
      NSNumber *trackId = automatic
          ? ((audio ? self->_audioDefaultCaptured : self->_subtitleDefaultCaptured) && defaultIndex >= 0 ? @(defaultIndex) : nil)
          : ([value isKindOfClass:NSNumber.class] ? value : nil);
      if (trackId == nil || trackId.intValue < -1) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:automatic ? @"当前媒体没有 VLC 可恢复的默认轨道" : @"无效的轨道"];
        return;
      }
      int requested = trackId.intValue;
      if (audio) {
        BOOL knownTrack = requested == -1;
        for (id index in self->_player.audioTrackIndexes) {
          if ([index respondsToSelector:@selector(intValue)] && [index intValue] == requested) knownTrack = YES;
        }
        if (!knownTrack) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"音轨不属于当前媒体"];
          return;
        }
        self->_player.currentAudioTrackIndex = requested;
        if (self->_player.currentAudioTrackIndex != requested) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"VLC 未切换音轨"];
          return;
        }
      } else {
        BOOL embeddedTarget = NO;
        for (NSDictionary *row in self->_embeddedSubtitleTracks) if ([row[@"id"] intValue] == requested) embeddedTarget = YES;
        if (requested >= 0 && (!self->_subtitleInventoryResolved || (self->_embeddedSubtitleTracks.count && !embeddedTarget))) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"请等待内置字幕检测并选择有效轨道"]; return;
        }
        BOOL knownTrack = requested == -1;
        for (id index in self->_player.videoSubTitlesIndexes) {
          if ([index respondsToSelector:@selector(intValue)] && [index intValue] == requested) knownTrack = YES;
        }
        if (!knownTrack) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"字幕不属于当前媒体"];
          return;
        }
        self->_player.currentVideoSubTitleIndex = requested;
        if (self->_player.currentVideoSubTitleIndex != requested) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"VLC 未切换字幕"];
          return;
        }
      }
      if (!audio && automatic) {
        NSError *resetError = nil;
        if (self->_subtitleMemoryKey.length && !OrvexSubtitleMemoryWrite(self->_subtitleMemoryKey, @{@"kind":@"default"}, &resetError))
          self->_subtitleDirectoryStatus = @"默认字幕已应用，但无法清除上次记忆";
        else { self->_subtitleRestoreRecord = nil; self->_subtitleManualIntent = NO; }
      }
      if (!audio && !automatic) {
        [self rememberSubtitleTrack:requested];
        if (requested == -1 && !self->_subtitleInventoryResolved) {
          self->_subtitleRestoreRecord = @{@"kind":@"off"}; self->_subtitleRestorePending = YES;
        }
      }
      [self emitControlEvent:@"controlApplied" requestId:requestId value:[trackId stringValue] error:nil];
      self->_lastTracksJSON = nil;
      [self emitTrackSnapshot];
#endif
      return;
    }
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"未知的播放器控制"];
  });
}

- (BOOL)applyFit:(NSString *)fit requestId:(NSString *)requestId
{
  if (_player == nil || _player.media == nil) return NO;
  if ([fit isEqualToString:@"full"]) {
    _currentFit = @"full";
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    // Modern libVLC uses denominator zero to clear the configured crop.
    [_player setCropRatioWithNumerator:0 denominator:0];
    _player.videoAspectRatio = nil;
#else
    _player.videoCropGeometry = NULL;
    _player.videoAspectRatio = NULL;
#endif
    _player.scaleFactor = 0;
    return YES;
  }
  CGFloat width = CGRectGetWidth(_videoView.bounds);
  CGFloat height = CGRectGetHeight(_videoView.bounds);
  if (width <= 0 || height <= 0) return NO;
  if ([fit isEqualToString:@"stretch"]) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    [_player setCropRatioWithNumerator:0 denominator:0];
    unsigned numerator = 0, denominator = 0;
    if (!OrvexModernFillRatio(width, height, numerator, denominator)) return NO;
    _player.videoAspectRatio = [NSString stringWithFormat:@"%u:%u", numerator, denominator];
    _player.scaleFactor = 0;
    _currentFit = @"stretch";
    return YES;
#else
    _player.videoCropGeometry = NULL;
    NSInteger widthUnits = MAX(1, lround(width * 100));
    NSInteger heightUnits = MAX(1, lround(height * 100));
    NSInteger divisor = std::gcd(widthUnits, heightUnits);
    NSString *aspect = [NSString stringWithFormat:@"%ld:%ld", (long)(widthUnits / divisor), (long)(heightUnits / divisor)];
    char *aspectRatio = strdup(aspect.UTF8String);
    _player.videoAspectRatio = aspectRatio;
    free(aspectRatio);
    _player.scaleFactor = 0;
    _currentFit = @"stretch";
    return YES;
#endif
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  // The modern setter accepts an unsigned ratio and synchronously stores it
  // for current/future vouts. There is no display or getter acknowledgement.
  unsigned numerator = 0, denominator = 0;
  if (!OrvexModernFillRatio(width, height, numerator, denominator)) return NO;
  [_player setCropRatioWithNumerator:numerator denominator:denominator];
  _player.videoAspectRatio = nil;
  _player.scaleFactor = 0;
  _currentFit = @"fill";
  return YES;
#else
  NSInteger widthUnits = MAX(1, lround(width * 100));
  NSInteger heightUnits = MAX(1, lround(height * 100));
  NSInteger divisor = std::gcd(widthUnits, heightUnits);
  NSString *geometry = [NSString stringWithFormat:@"%ld:%ld", (long)(widthUnits / divisor), (long)(heightUnits / divisor)];
  char *cropGeometry = strdup(geometry.UTF8String);
  _player.videoCropGeometry = cropGeometry;
  free(cropGeometry);
  _player.videoAspectRatio = NULL;
  _player.scaleFactor = 0;
  char *actual = _player.videoCropGeometry;
  BOOL applied = actual != NULL && [geometry isEqualToString:[NSString stringWithUTF8String:actual]];
  if (actual) free(actual);
  if (applied) _currentFit = @"fill";
  return applied;
#endif
}

- (void)togglePlayback
{
  [self resetTapTransportFeedback];
  [self togglePlaybackWithRequestedAction];
}

- (NSString *)togglePlaybackWithRequestedAction
{
  if (_naturalEndReached && _player.media != nil && _sessionId.length) {
    _activeControlType = @"replay";
    [self emitControlEvent:@"controlRequested" requestId:@""
                    value:_endedReplayPositionMs > 0 ? [NSString stringWithFormat:@"%ld", (long)_endedReplayPositionMs] : @""
                    error:nil];
    return @"播放"; // JS opens a new session; never revive the terminal input here.
  }
  // VLC updates isPlaying asynchronously. Use the same pre-command state for
  // both the command and its gesture feedback, never a post-command readback.
  BOOL requestedPause = _player.isPlaying;
  NSString *requestedAction = nil;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) _phonePauseRequested = requestedPause;
  if (requestedPause) {
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
      [self cancelActiveGestureRestoringRate:YES];
      [self hideVolumeFeedback];
    }
    [_player pause];
    requestedAction = @"暂停";
    [self updatePlaybackIcon];
  } else if (_player.media != nil) {
    [_player play];
    requestedAction = @"播放";
    [self updatePlaybackIcon];
  }
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone || _tapFeedbackPolicy.stateCallbackMayRevealControls()) {
    if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
    else [self showInlineControlsAndScheduleHide];
  }
  return requestedAction;
}

// Resume intent is not confirmed playback. Until a post-seek VLC time event
// acknowledges it, publish real position with duration=0 (not checkpointable).
- (NSInteger)checkpointDuration
{
  if(_resumeManualAwaitingTime || (_startPositionMs>0 && !_startPositionApplied)) return 0;
  return MAX(0,_player.media.length.intValue);
}
- (void)cancelPendingResumeForManualSeek
{
  _resumeManualAwaitingTime=_resumeManualAwaitingTime || (_startPositionMs>0 && !_startPositionApplied);
  _resumeManualSubmittedAt=0;
  _startPositionApplied=YES;
  _resumeRestoreFailed=NO;
  _resumePausedAt=0;
}
- (void)advanceResumeRestoreObservedAt:(NSTimeInterval)observedAt position:(NSInteger)observedPosition
{
  if (_naturalEndReached) return;
  // A manual override ends automatic retries, but its immediate cached setter
  // readback is not a checkpoint. Accept a later real playing time event, even 0.
  if(_resumeManualAwaitingTime && _resumeManualSubmittedAt>0 &&
      observedAt>=_resumeManualSubmittedAt && observedAt>0 && _player.isPlaying) _resumeManualAwaitingTime=NO;
  if(_startPositionApplied||_resumeRestoreFailed||_startPositionMs<=0||_player.media==nil||_sessionId.length==0) return;
  NSTimeInterval now=CACurrentMediaTime();
  NSInteger duration=MAX(0,_player.media.length.intValue);
  NSInteger actual=MAX(0,_player.time.intValue);
  OrvexResumeObservation observation = OrvexResumeObservation::Pending;
  if (duration > 0 && _startPositionMs >= duration) {
    // A terminal bookmark is not a resumable location. New input is already at
    // its beginning; do not seek to duration-1 and immediately finish again.
    _startPositionMs=0; _resumeTargetMs=0; _startPositionApplied=YES;
    _resumeRestoreFailed=NO; _resumeManualAwaitingTime=NO; _resumePausedAt=0;
    return;
  }
  if (duration > 0) {
    _resumeTargetMs=MIN(_startPositionMs,MAX(0,(int)duration-1));
    NSInteger tolerance=MIN(1500,MAX(150,_resumeTargetMs/20));
    observation = OrvexResumeObservationDecision(_resumeTargetMs, (int)tolerance,
        _resumeSeekAttempts, observedAt, _resumeLastAttemptAt,
        (int)observedPosition, (int)actual);
    if (observation == OrvexResumeObservation::Confirmed) {
      _startPositionApplied=YES; _resumePausedAt=0;
      OrvexTestDiagnostic(@"resume_restore_readback_confirmed");
      return;
    }
  }
  // A user's pause suspends restoration; never force playback or seek while paused.
  if(_player.state==VLCMediaPlayerStatePaused) {
    if(_resumePausedAt==0) _resumePausedAt=now;
    return;
  }
  if(_resumePausedAt>0) { _resumeRestoreStartedAt+=now-_resumePausedAt; _resumePausedAt=0; }
  if(now-_resumeRestoreStartedAt>=8.0) {
    _resumeRestoreFailed=YES;
    OrvexTestDiagnostic(@"resume_restore_unconfirmed_checkpoint_preserved");
    return;
  }
  if (observation == OrvexResumeObservation::AwaitTime) return;
  if(_isSeeking||_gestureAxis==OrvexGestureAxisSeek||!_player.isPlaying||!_player.isSeekable||duration<=0) return;
  if(_resumeSeekAttempts>=3 || (_resumeSeekAttempts>0 && now-_resumeLastAttemptAt<1.0)) return;
  if(_resumeTargetMs<=0) { _resumeRestoreFailed=YES; return; }
  _resumeSeekAttempts++;
  _resumeLastAttemptAt=now;
  // The normalized path is already used by native manual seeking. Public VLC
  // docs say time/position silently fail before the input becomes seekable.
#if ORVEX_CANONICAL_ASS_SEEK
  if ([_canonicalASSSeek seekToMilliseconds:_resumeTargetMs allowOrdinaryFallback:YES] == OrvexCanonicalASSSeekRejected) return;
#else
  _player.position=(float)((double)_resumeTargetMs/(double)duration);
#endif
  OrvexTestDiagnostic(@"resume_restore_seek_requested");
}

- (void)beginSeeking
{
  [self resetTapTransportFeedback];
  // A new timeline gesture replaces the prior skip intent.
  _pausedSeekTargetMs = nil; _seekTargetLabel.hidden = YES;
  _isSeeking = YES;
  _skipIntroButton.hidden = YES;
  [self updateScrubPreviewForSlider:_timeline clearPrevious:YES];
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
}

- (void)seekToValue:(UISlider *)slider
{
  if (_naturalEndReached && _player.media.length.intValue > 0) {
    [self stageEndedReplayPosition:(NSInteger)(slider.value * _player.media.length.intValue)];
    return;
  }
  if (_isSeeking) {
    if (_player.media != nil && _player.media.length.intValue > 0) {
      NSInteger previewSec = MAX(0, llround(slider.value * (double)_player.media.length.intValue)) / 1000;
      _timeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(previewSec / 60), (long)(previewSec % 60)];
    }
    [self updateScrubPreviewForSlider:slider clearPrevious:NO];
    return;
  }
  if (_player.media != nil && _player.isSeekable && _player.media.length.intValue>0) {
    [self cancelPendingResumeForManualSeek];
#if ORVEX_CANONICAL_ASS_SEEK
    const double target = slider.value * (double)_player.media.length.intValue;
    if (!isfinite(target) || target < 0 || target > INT_MAX ||
        [_canonicalASSSeek seekToMilliseconds:llround(target) allowOrdinaryFallback:YES] == OrvexCanonicalASSSeekRejected) return;
#else
    _player.position = slider.value;
#endif
    _resumeManualSubmittedAt=CACurrentMediaTime();
    [self emitEvent:@"progress" error:@""];
  }
}

- (void)endSeeking
{
  BOOL wasSeeking = _isSeeking;
  _isSeeking = NO;
  [self hideScrubPreview];
  if (wasSeeking) {
    [self seekToValue:_timeline];
  }
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
}

- (void)refreshProgress
{
#if ORVEX_CANONICAL_ASS_MANUAL
  [self refreshCanonicalPictureInPictureButton];
#endif
  if (_naturalEndReached) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  [self tickPlaybackEnhancements];
#endif
  [self refreshEmbeddedSubtitleInventory];
  [self advanceResumeRestoreObservedAt:0 position:0];
  if (_player.media == nil || _isSeeking) {
    return;
  }
  _timeline.value = _pausedSeekTargetMs && _player.media.length.intValue > 0
      ? (float)(_pausedSeekTargetMs.doubleValue / _player.media.length.intValue) : _player.position;
  NSInteger current = MAX(0, _player.time.intValue) / 1000;
  NSInteger duration = MAX(0, _player.media.length.intValue) / 1000;
  _timeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(current / 60), (long)(current % 60)];
  _durationLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(duration / 60), (long)(duration % 60)];
  _timeLabel.accessibilityLabel = [NSString stringWithFormat:@"%@ / %@", _timeLabel.text, _durationLabel.text];
  [self layoutOverlayControls];
  NSTimeInterval now = NSDate.date.timeIntervalSince1970;
  if (now - _lastProgressEvent >= 1.0) {
    _lastProgressEvent = now;
    [self emitEvent:@"progress" error:@""];
  }
}

- (void)observeSubtitleTransportState:(VLCMediaPlayerState)observedState
{
  if (observedState == VLCMediaPlayerStatePaused) _subtitlePlaybackPaused = YES;
  else if (observedState == VLCMediaPlayerStatePlaying || observedState == VLCMediaPlayerStateStopped ||
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
           observedState == VLCMediaPlayerStateEnded ||
#endif
           observedState == VLCMediaPlayerStateError) _subtitlePlaybackPaused = NO;
}

- (void)completeNaturalPlaybackEnd
{
  self->_naturalEndReached=YES; self->_endedReplayPositionMs=0;
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
  [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
  // Definitive EOF completes even a still-unconfirmed startup seek or a
  // stream whose duration is unknown. No pending resume checkpoint gate.
  self->_startPositionApplied=YES; self->_startPositionMs=0;
  self->_resumeRestoreFailed=NO; self->_resumeManualAwaitingTime=NO;
  self->_resumeManualSubmittedAt=0; self->_resumePausedAt=0;
  self->_pausedSeekTargetMs = nil; self->_seekTargetLabel.hidden = YES;
  if (self->_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
  self->_timeline.value = 0;
  self->_timeLabel.text = @"00:00";
  self->_durationLabel.text = [NSString stringWithFormat:@"%02ld:%02ld",
    (long)(MAX(0, self->_player.media.length.intValue) / 60000),
    (long)((MAX(0, self->_player.media.length.intValue) / 1000) % 60)];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  OrvexClearSkipPromptForMedia([self skipPromptMediaKey]);
  BOOL sleepTimerEnded = [self consumeSleepTimerAtNaturalEnd];
  [self emitEvent:@"ended" error:(sleepTimerEnded ? @"sleepTimerEnded" : @"")];
#else
  [self emitEvent:@"ended" error:@""];
#endif
}

- (void)processObservedPlaybackState:(VLCMediaPlayerState)observedState
{
  if (self->_naturalEndReached) return;
#if ORVEX_CANONICAL_ASS_BINDER
  [(OrvexCanonicalASSDrawable *)_videoView observedPlaybackStateDidChangeForSeek:_canonicalASSSeek];
#endif
  // VLC sends EndReached then Stopped. Its cached state may already reflect
  // Stopped here; the state captured at callback delivery is the event.
  if (observedState == VLCMediaPlayerStateError) {
    self->_playbackErrorObserved = YES;
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
    [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
  }
  else if (observedState == VLCMediaPlayerStatePlaying) self->_playbackErrorObserved = NO;
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (observedState == VLCMediaPlayerStateEnded && self->_playbackErrorObserved) return;
#endif
  [self observeSubtitleTransportState:observedState];
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    if ([self phoneVolumeObservationAllowed]) [self startSystemVolumeObservation];
    else {
      [self stopSystemVolumeObservation];
      [self hideVolumeFeedback];
      [self cancelActiveGestureRestoringRate:YES];
    }
  }
  switch (observedState) {
    case VLCMediaPlayerStatePlaying:
      [self advanceResumeRestoreObservedAt:0 position:0];
      if (!(UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && self->_gestureTemporaryRateActive) &&
          fabs(self->_preferredRate - 1.0f) > 0.001f &&
          fabs(self->_player.rate - self->_preferredRate) > 0.01f) {
        self->_activeControlType = @"rate";
        self->_player.rate = self->_preferredRate;
        float actualRate = self->_player.rate;
        NSString *rateValue = [NSString stringWithFormat:@"%.3g", round((double)(actualRate > 0 ? actualRate : 1.0f) * 100.0) / 100.0];
        BOOL applied = fabs(actualRate - self->_preferredRate) <= 0.01;
        [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                     requestId:@"" value:rateValue
                         error:applied ? nil : @"VLC 未应用保存的播放速度"];
      }
      self->_currentFit = self->_preferredFit;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      [self updateNowPlayingInfo];
#endif
      [self applyFit:self->_preferredFit requestId:nil];
      [self updatePlaybackIcon];
      if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone || self->_tapFeedbackPolicy.stateCallbackMayRevealControls()) {
        if (self->_isFullscreen) [self showFullscreenControlsAndScheduleHide];
        else [self showInlineControlsAndScheduleHide];
      }
      [self emitEvent:@"playing" error:@""];
      [self emitTrackSnapshot];
      break;
    case VLCMediaPlayerStatePaused:
      [self advanceResumeRestoreObservedAt:0 position:0];
      [self updatePlaybackIcon];
      if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone || self->_tapFeedbackPolicy.stateCallbackMayRevealControls()) {
        if (self->_isFullscreen) [self showFullscreenControlsAndScheduleHide];
        else [self showInlineControlsAndScheduleHide];
      }
      [self emitEvent:@"paused" error:@""];
      [self emitTrackSnapshot];
      break;
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    case VLCMediaPlayerStateEnded:
      [self completeNaturalPlaybackEnd];
      break;
#endif
    case VLCMediaPlayerStateStopped:
      break;
    case VLCMediaPlayerStateError:
      self->_resumeRestoreFailed=!self->_startPositionApplied;
      self->_pausedSeekTargetMs = nil; self->_seekTargetLabel.hidden = YES;
      OrvexTestDiagnostic(@"player_state_error");
      self->_titleLabel.text = @"无法播放此视频";
      if ([self usesPortraitChrome]) [self showInlineControlsAndScheduleHide];
      [self emitEvent:@"error" error:@"VLC 无法打开此视频"];
      break;
    default:
      break;
  }
}

#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (void)mediaPlayerStateChanged:(NSNotification *)notification
{
  VLCMediaPlayer *source = notification.object;
  if (source == nil) return;
  VLCMediaPlayer *activePlayer = nil;
  NSUInteger generation = 0;
  NSString *sessionId = nil;
  @synchronized(self) {
    activePlayer = _player;
    generation = _viewGeneration;
    sessionId = [_sessionId copy];
  }
  // Every open creates a new VLCMediaPlayer. Reject a retired subscription
  // before capturing the new session's token, as well as after dispatch below.
  if (source != activePlayer || sessionId.length == 0) return;
  VLCMediaPlayerState observedState = source.state;
  __weak __typeof__(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    __strong __typeof__(weakSelf) strongSelf = weakSelf;
    if (!strongSelf) return;
    if (source != strongSelf->_player || strongSelf->_sessionId.length == 0 ||
        generation != strongSelf->_viewGeneration || ![sessionId isEqualToString:strongSelf->_sessionId]) return;
    [strongSelf processObservedPlaybackState:observedState];
  });
}
#endif

- (void)processObservedTimeAt:(NSTimeInterval)observedAt position:(NSInteger)position playing:(BOOL)playing
{
  if (_naturalEndReached) return;
  [self advanceResumeRestoreObservedAt:observedAt position:position];
  // The first genuine resumed time is authoritative even when a keyframe
  // lands outside the requested tolerance window.
  if (_pausedSeekTargetMs && playing && _player.isPlaying) {
    _pausedSeekTargetMs = nil;
    _seekTargetLabel.hidden = YES;
  }
  [self refreshProgress];
}

#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (void)mediaPlayerTimeChanged:(NSNotification *)notification
{
  VLCMediaPlayer *source = notification.object;
  if (source == nil) return;
  VLCMediaPlayer *activePlayer = nil;
  NSUInteger generation = 0;
  NSString *sessionId = nil;
  @synchronized(self) {
    activePlayer = _player;
    generation = _viewGeneration;
    sessionId = [_sessionId copy];
  }
  if (source != activePlayer || sessionId.length == 0) return;
  BOOL playingAtCallback = source.isPlaying;
  NSTimeInterval observedAt = CACurrentMediaTime();
  NSInteger observedPosition=MAX(0,source.time.intValue);
  __weak __typeof__(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    __strong __typeof__(weakSelf) strongSelf = weakSelf;
    if (!strongSelf) return;
    if (source == strongSelf->_player && strongSelf->_sessionId.length > 0 &&
        generation==strongSelf->_viewGeneration && [sessionId isEqual:strongSelf->_sessionId] && !strongSelf->_naturalEndReached) {
      [strongSelf processObservedTimeAt:observedAt position:observedPosition playing:playingAtCallback];
    }
  });
}

#endif

- (void)releaseCurrentMedia
{
#if ORVEX_CANONICAL_ASS_SEEK
#if ORVEX_CANONICAL_ASS_DRAWABLE
  [(OrvexCanonicalASSDrawable *)_videoView retireSeek:_canonicalASSSeek];
#endif
  [_canonicalASSSeek retire]; _canonicalASSSeek = nil;
#if ORVEX_CANONICAL_ASS_MANUAL
  [self refreshCanonicalPictureInPictureButton];
#endif
#endif
  [self discardPortraitReturnProjection];
  [self invalidateSubtitleDirectoryContext:NO];
  _sourceOpenRequest += 1;
  _naturalEndReached = NO; _playbackErrorObserved = NO; _endedReplayPositionMs = 0;
  _startPositionApplied=YES; _startPositionMs=0; _resumeRestoreFailed=NO;
  _resumeManualAwaitingTime=NO; _resumeManualSubmittedAt=0;
  _resumeSeekAttempts=0; _resumeLastAttemptAt=0; _resumePausedAt=0;
  _pausedSeekTargetMs = nil; _seekTargetLabel.hidden = YES;
  // Teardown must not schedule a new hide timer (also called from dealloc).
  [_controlPopover removeFromSuperview];
  _controlPopover = nil; _controlPopoverGlass = nil; _subtitleChildGlass = nil; _subtitlePanelPage = nil; _controlPopoverKind = nil;
  _controlsLocked = NO;
  _subtitleDirectoryToken = nil; _subtitleDirectoryItems = nil; _subtitleDirectoryTracks = nil;
  _subtitleDirectoryStatus = nil; _subtitleDirectoryScanned = NO; _subtitleSmartMatching = NO;
  _subtitleManualIntent = NO; _subtitleIntentRevision += 1;
  [self cancelPendingExternalSubtitlePicker];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  [_modernSubtitleParse retire]; _modernSubtitleParse = nil;
  [_modernProductionTrackCommands invalidate]; _modernProductionTrackCommands = nil;
  [_modernProductionTracks invalidate]; _modernProductionTracks = nil;
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  _modernRememberedSubtitleRequest = nil;
#endif
  _subtitleDirectoryQuarantined = NO; _subtitleParseRequested = NO;
  _subtitleParseAttempts = 0; _subtitleParseRetryAfter = 0; _subtitleParseStartedAt = 0;
  _subtitlePlaybackPaused = NO;
  _subtitleMemoryWarning = nil;
  _aiSubtitleStatusNotice = nil;
  _subtitleMemoryKey = nil; _subtitleRestoreRecord = nil; _subtitleRestorePending = NO;
  _subtitleInventoryResolved = NO; _embeddedSubtitleTracks = nil; _subtitleTrackFiles = nil;
  _subtitleSlotIndex = 0; _pendingSubtitleSlotIndex = 0; _primarySubtitleToken = nil; _secondarySubtitleToken = nil; _lastSyncedObservedSubtitles = nil;
  _lastEnabledPrimaryToken = nil; _lastEnabledSecondaryToken = nil;
  _onlineSubtitleQuery = nil; _onlineSubtitleStatus = nil; _onlineSubtitleItems = nil;
  _onlineSubtitleTracks = nil; _pendingOnlineSubtitleId = nil;
  _onlineSubtitleSearched = NO; _onlineSubtitleSearching = NO; _onlineSubtitleDownloading = NO;
  _onlineSubtitleSearchGeneration += 1; _onlineSubtitleDownloadGeneration += 1;
  _subtitleStyleReloadGeneration += 1;
  VLCMediaPlayer *playerToStop = nil;
  _avResyncGeneration += 1;
  @synchronized(self) {
    playerToStop = _player;
    _player = nil;
    _sessionId = nil;
  }
  if (playerToStop != nil) {
    playerToStop.media.delegate = nil;
    playerToStop.delegate = nil;
#if ORVEX_NATIVE_PIP_DRAWABLE
    if ([_videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
      [(OrvexNativePiPDrawable *)_videoView retire];
    }
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    _modernTransportRelay = nil;
#endif
    [playerToStop stop];
    playerToStop.media = nil;
    playerToStop.drawable = nil;
  }
  _folderPlaybackScope = nil;
  if (_externalSubtitleDirectoryURL != nil) {
    [[NSFileManager defaultManager] removeItemAtURL:_externalSubtitleDirectoryURL error:nil];
  }
  _externalSubtitleDirectoryURL = nil;
  [_externalSubtitleURLs removeAllObjects];
  _externalSubtitleURLs = nil;
  _externalSubtitleSessionFolderName = nil;
  [OrvexNowPlayingCoordinator.shared clearForOwner:self];
  [_scrubPreviewEngine reset];
  _scrubPreviewView.hidden = YES;
  _skipIntroButton.hidden = YES;
  _skipIntroDismissedForSession = NO;
  _skipIntroStartedNearBeginning = NO;
  _skipIntroFallbackShown = NO;
  _skipIntroActiveIsFallback = NO;
  _skipIntroShownChapterIndex = NSNotFound;
  _skipIntroAutoHideDeadline = 0;
  _skipIntroBaseTitle = nil;
  _cachedChapters = nil; _cachedChapterMedia = nil; _cachedChapterPlayer = nil;
  _sleepTimerMode = OrvexSleepTimerModeOff; _sleepTimerMinutes = 0; _sleepTimerDeadline = 0;
  _detachedDrawableForBackground = NO; _pausedForBackground = NO;
  _mediaId = nil;
  _relativePath = nil;
  _mediaName = nil;
}

- (void)prepareForRecycle
{
  [self discardPortraitReturnProjection];
  _landscapeStatus.enabled = NO;
  _landscapeStatus.displayTitle = nil;
  _displayTitle = nil;
  [self resetTapTransportFeedback];
  [super prepareForRecycle];
  [self restoreBrightness];
  [self stopSystemVolumeObservation];
  [self hideVolumeFeedback];
  [self cancelActiveGestureRestoringRate:YES];
  [self exitFullscreenAnimated:NO notify:NO];
  // A deferred old modal must not own a drawable reused by the next generation.
  if(_portraitReturnAwaitingUIKit && _videoView.superview!=self) [self restoreContentToHost];
  @synchronized(self) {
    _viewGeneration += 1;
  }
  _isImporting = NO;
  [self releaseCurrentMedia];
  [_progressTimer invalidate];
  _progressTimer = nil;
  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  _fullscreenControlsAnimationGeneration += 1;
  [_gestureFeedbackTimer invalidate];
  _gestureFeedbackTimer = nil;
  _titleLabel.text = @"选择视频开始播放";
  _playButton.enabled = NO;
  _timeline.value = 0;
  _timeLabel.text = @"00:00"; _durationLabel.text = @"00:00";
}

- (void)dealloc
{
  [_volumeFeedbackTimer invalidate];
  [_gestureFeedbackTimer invalidate];
  [_fullscreenHideTimer invalidate];
  [_tapFeedbackTimer invalidate];
  [_progressTimer invalidate];
  _fullscreenControlsAnimationGeneration += 1;

  NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
  [center removeObserver:self name:UIApplicationWillResignActiveNotification object:nil];
  [center removeObserver:self name:UIApplicationDidBecomeActiveNotification object:nil];
  [center removeObserver:self name:UIApplicationDidEnterBackgroundNotification object:nil];
  [center removeObserver:self name:UIApplicationWillEnterForegroundNotification object:nil];
  [center removeObserver:self name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
  [center removeObserver:self name:AVAudioSessionInterruptionNotification object:_audioSession];
  [center removeObserver:self name:OrvexAISubtitleBridge.jobStateChangedNotification object:nil];
  [center removeObserver:self name:OrvexAISubtitleBridge.modelStateChangedNotification object:nil];

  _volumeObservationEpoch += 1;
  if (_observingSystemVolume) {
    @try {
      [_audioSession removeObserver:self forKeyPath:@"outputVolume" context:OrvexOutputVolumeObservationContext];
    } @catch (__unused NSException *exception) {}
    _observingSystemVolume = NO;
  }
  if (_volumeRouteObserver != nil) {
    [center removeObserver:_volumeRouteObserver];
    _volumeRouteObserver = nil;
  }

  [OrvexNowPlayingCoordinator.shared clearForOwner:self];
  [_scrubPreviewEngine reset];
  _scrubPreviewEngine = nil;

  if (NSThread.isMainThread) {
    _landscapeStatus.enabled = NO;
    [_portraitReturnCover removeFromSuperview];
    [_portraitReturnProjection.snapshot removeFromSuperview];
    [self restoreBrightness];
    [_systemVolumeView removeFromSuperview];
    [_fullscreenConstraints enumerateObjectsUsingBlock:^(NSLayoutConstraint *constraint, NSUInteger index, BOOL *stop) {
      constraint.active = NO;
    }];
    [_videoView removeGestureRecognizer:_fullscreenTapRecognizer];
    [_videoView removeFromSuperview];
    [_controlsContainer removeFromSuperview];

    OrvexFullscreenViewController *fullscreenController = _fullscreenController;
    if (fullscreenController != nil && !_isExitingFullscreen && _fullscreenPresented) {
      UIWindowScene *scene = fullscreenController.view.window.windowScene;
      UIInterfaceOrientation orientation = _orientationBeforeFullscreen;
      [fullscreenController dismissViewControllerAnimated:NO completion:^{
        OrvexRequestSceneOrientation(scene, orientation);
      }];
    }
    _fullscreenController = nil;
    [_tapFeedbackLabel removeFromSuperview];
    [self releaseCurrentMedia];
    return;
  }

  OrvexLandscapeStatus *landscapeStatus = _landscapeStatus;
  UIView *portraitCover = _portraitReturnCover;
  UIView *portraitSnap = _portraitReturnProjection.snapshot;
  BOOL restoreBright = (_hasOriginalBrightness && _brightnessScreen != nil);
  UIScreen *brightScreen = _brightnessScreen;
  CGFloat origBright = _originalBrightness;
  _brightnessScreen = nil; _hasOriginalBrightness = NO; _brightnessAvailable = NO;
  UIView *volumeView = _systemVolumeView;
  NSArray<NSLayoutConstraint *> *constraints = _fullscreenConstraints;
  UIView *videoView = _videoView;
  UIGestureRecognizer *tapRec = _fullscreenTapRecognizer;
  UIView *controls = _controlsContainer;
  OrvexFullscreenViewController *fullscreenController = _fullscreenController;
  BOOL shouldDismissFullscreen = (fullscreenController != nil && !_isExitingFullscreen && _fullscreenPresented);
  UIInterfaceOrientation orientation = _orientationBeforeFullscreen;
  _fullscreenController = nil;
  UIView *tapFeedback = _tapFeedbackLabel;
  UIView *controlPopover = _controlPopover;
  _controlPopover = nil; _controlPopoverGlass = nil; _subtitleChildGlass = nil;
  id<NSObject> folderScope = _folderPlaybackScope; _folderPlaybackScope = nil;
  NSURL *extSubDir = _externalSubtitleDirectoryURL; _externalSubtitleDirectoryURL = nil;
#if ORVEX_CANONICAL_ASS_SEEK
  id canonicalSeek = _canonicalASSSeek; _canonicalASSSeek = nil;
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  id modernParse = _modernSubtitleParse; _modernSubtitleParse = nil;
  OrvexModernProductionTrackCommands *modernCommands = _modernProductionTrackCommands; _modernProductionTrackCommands = nil;
  OrvexModernProductionTracks *modernTracks = _modernProductionTracks; _modernProductionTracks = nil;
  id transportRelay = _modernTransportRelay; _modernTransportRelay = nil;
#endif
  VLCMediaPlayer *playerToStop = nil;
  @synchronized(self) {
    playerToStop = _player;
    _player = nil;
    _sessionId = nil;
  }
  dispatch_async(dispatch_get_main_queue(), ^{
    landscapeStatus.enabled = NO;
    [portraitCover removeFromSuperview];
    [portraitSnap removeFromSuperview];
    if (restoreBright) brightScreen.brightness = origBright;
    [volumeView removeFromSuperview];
    [constraints enumerateObjectsUsingBlock:^(NSLayoutConstraint *constraint, NSUInteger index, BOOL *stop) {
      constraint.active = NO;
    }];
    if (tapRec) [videoView removeGestureRecognizer:tapRec];
    [controlPopover removeFromSuperview];
    [videoView removeFromSuperview];
    [controls removeFromSuperview];
    if (shouldDismissFullscreen) {
      UIWindowScene *scene = fullscreenController.view.window.windowScene;
      [fullscreenController dismissViewControllerAnimated:NO completion:^{
        OrvexRequestSceneOrientation(scene, orientation);
      }];
    }
    [tapFeedback removeFromSuperview];
#if ORVEX_CANONICAL_ASS_SEEK && ORVEX_CANONICAL_ASS_DRAWABLE
    if ([videoView isKindOfClass:OrvexCanonicalASSDrawable.class]) {
      [(OrvexCanonicalASSDrawable *)videoView retireSeek:canonicalSeek];
    }
#endif
#if ORVEX_CANONICAL_ASS_SEEK
    [canonicalSeek retire];
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    [modernParse retire];
    [modernCommands invalidate];
    [modernTracks invalidate];
    (void)transportRelay;
#endif
    if (playerToStop != nil) {
      playerToStop.media.delegate = nil;
      playerToStop.delegate = nil;
#if ORVEX_NATIVE_PIP_DRAWABLE
      if ([videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
        [(OrvexNativePiPDrawable *)videoView retire];
      }
#endif
      [playerToStop stop];
      playerToStop.media = nil;
      playerToStop.drawable = nil;
    }
    (void)folderScope;
    if (extSubDir != nil) {
      [NSFileManager.defaultManager removeItemAtURL:extSubDir error:nil];
    }
  });
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexVLCPlayerComponentDescriptor>();
}

@end

// Scoped native edge recognition for work detail and portrait playback. This is not
// UINavigationController interactive-pop. Scoped transforms retain both page hierarchies and live VLC.
static BOOL OrvexEdgeShouldFinish(CGFloat progress, CGFloat peak, CGFloat translationX, CGFloat translationY, CGFloat velocityX)
{
  BOOL reversed=velocityX < -100 || peak-progress>0.08;
  return !reversed && (progress>=0.4 || (translationX>=40 && velocityX>=650)) &&
      fabs(translationY)<=MAX(60,translationX);
}
@interface RCTOrvexEdgeBackView : RCTViewComponentView <RCTOrvexEdgeBackViewViewProtocol, UIGestureRecognizerDelegate, OrvexGlassPresentationOwner>
@end
@implementation RCTOrvexEdgeBackView {
  OrvexGlassVisibilityPolicy _glassVisibility;
  BOOL _glassPresentationOwner;
  UIScreenEdgePanGestureRecognizer *_edgeBackPan;
  BOOL _edgeBackEnabled;
  BOOL _edgeBackPlayerClose;
  __weak RCTOrvexVLCPlayer *_edgeBackBeganPlayer;
  NSString *_edgeBackPlayerIdentity;
  NSString *_edgeBackRoute;
  CGFloat _edgeBackExcludedBottom;
  NSUInteger _edgeBackRevision;
  NSUInteger _edgeBackBeganRevision;
  NSString *_edgeBackBeganRoute;
  __weak UIWindow *_edgeBackBeganWindow;
  CGSize _edgeBackBeganSize;
  CGRect _edgeBackdropBounds;
  int32_t _edgeBackGestureId;
  BOOL _edgeBackCommitted;
  NSString *_edgeBackdropNativeId;
  __weak UIView *_edgeBackdrop;
  __weak UIView *_edgeCoordinateView;
  CGAffineTransform _edgeOriginalTransform, _edgeBackdropTransform;
  CGFloat _edgeBackdropAlpha, _edgeProgress, _edgePeak;
  UIView *_edgeDim;
  UIViewPropertyAnimator *_edgeAnimator;
  CADisplayLink *_edgeWatch;
  NSUInteger _edgeAnimationEpoch;
  NSInteger _edgePhase; // 0 idle, 1 dragging, 2 settling, 3 awaiting close acknowledgment
  CFTimeInterval _edgeCloseDeadline;
}
- (instancetype)init
{
  if(self=[super init]) {
    static const auto defaultProps=std::make_shared<const OrvexEdgeBackViewProps>();
    _props=defaultProps;
    self.isAccessibilityElement=NO;
    _edgeBackPan=[[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(handleEdgeBack:)];
    _edgeBackPan.edges=UIRectEdgeLeft;
    _edgeBackPan.delegate=self;
    _edgeBackPan.cancelsTouchesInView=YES;
    _edgeBackPan.delaysTouchesBegan=NO;
    _edgeBackPan.enabled=NO;
    [self addGestureRecognizer:_edgeBackPan];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(edgeApplicationInactive:) name:UIApplicationWillResignActiveNotification object:nil];
  }
  return self;
}
#if ORVEX_TEST_DIAGNOSTICS
- (void)tracePlayerGlassEvent:(OrvexGlassTraceEvent)event
{
  if (!_glassPresentationOwner) return;
  OrvexGlassTraceOwnerState state;
  state.present = true;
  state.generation = _glassVisibility.generation;
  state.visible = _glassVisibility.visible;
  state.barrier = _glassVisibility.barrierCrossed;
  state.dirty = _glassVisibility.dirty;
  OrvexTraceManagedGlassDescendants(self, event, &state);
}
#endif

- (BOOL)orvexAllowsMountedGlass
{
  if (!_glassPresentationOwner) return YES;
  return _glassVisibility.visible && _glassVisibility.barrierCrossed && OrvexGlassViewOpacityReady(self, YES);
}

- (void)refreshVisiblePlayerGlassForGeneration:(unsigned long long)generation
{
  BOOL ready = [self orvexAllowsMountedGlass] && OrvexGlassPresentationReady(self);
  if (_glassVisibility.consume(generation, ready)) OrvexRefreshManagedGlassDescendants(self);
}

- (void)scheduleVisiblePlayerGlassRefresh
{
  if (self.window == nil || !_glassVisibility.schedule()) return;
  unsigned long long generation = _glassVisibility.generation;
  __weak RCTOrvexEdgeBackView *weakSelf = self;
  __weak UIWindow *window = self.window;
  // One coalesced attempt after Fabric's mounting turn, never a retry loop.
  dispatch_async(dispatch_get_main_queue(), ^{
    RCTOrvexEdgeBackView *owner = weakSelf;
#if ORVEX_TEST_DIAGNOSTICS
    [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierAttempt];
#endif
    if (owner == nil || window == nil || owner.window != window ||
        owner->_glassVisibility.generation != generation) {
#if ORVEX_TEST_DIAGNOSTICS
      [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierReject];
      OrvexGlassTraceFlush();
#endif
      return;
    }
    if (!owner->_glassVisibility.crossBarrier(generation)) {
#if ORVEX_TEST_DIAGNOSTICS
      [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierReject];
      OrvexGlassTraceFlush();
#endif
      return;
    }
#if ORVEX_TEST_DIAGNOSTICS
    [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierPass];
#endif
    [owner refreshVisiblePlayerGlassForGeneration:generation];
#if ORVEX_TEST_DIAGNOSTICS
    [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierResult];
    OrvexGlassTraceFlush();
#endif
  });
}

- (void)updateLayoutMetrics:(const LayoutMetrics &)layoutMetrics
          oldLayoutMetrics:(const LayoutMetrics &)oldLayoutMetrics
{
  [super updateLayoutMetrics:layoutMetrics oldLayoutMetrics:oldLayoutMetrics];
  // Fabric's initial layout writes UIView.hidden after props. Reassert only
  // this retained owner, while preserving explicit layout display:none.
  if (_glassPresentationOwner) {
    self.hidden = !_glassVisibility.visible || layoutMetrics.displayType == DisplayType::None;
  }
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  // Zero geometry at the post-Fabric attempt leaves one dirty generation for
  // the first real layout. A settled player never walks descendants here.
  if (_glassVisibility.dirty) [self refreshVisiblePlayerGlassForGeneration:_glassVisibility.generation];
}

- (void)collectEdgePlayers:(UIView *)view into:(NSMutableArray<RCTOrvexVLCPlayer *> *)players
{
  if([view isKindOfClass:RCTOrvexVLCPlayer.class]) { [players addObject:(RCTOrvexVLCPlayer *)view]; return; }
  for(UIView *child in view.subviews) [self collectEdgePlayers:child into:players];
}
- (RCTOrvexVLCPlayer *)uniqueEdgePlayer
{
  NSMutableArray<RCTOrvexVLCPlayer *> *players=[NSMutableArray new];
  [self collectEdgePlayers:self into:players];
  RCTOrvexVLCPlayer *player=players.count==1?players.firstObject:nil;
  return player.window==self.window && player.window!=nil?player:nil;
}
- (BOOL)edgeBackAvailable
{
  UIWindow *window=self.window;
  return (!_edgeBackPlayerClose || [[self uniqueEdgePlayer] portraitEdgeCloseIdentity]!=nil) &&
      _edgeBackEnabled && _edgeBackRoute.length>0 && UI_USER_INTERFACE_IDIOM()==UIUserInterfaceIdiomPhone &&
      window && !self.hidden && self.alpha>0.01 && self.userInteractionEnabled &&
      window.windowScene.activationState==UISceneActivationStateForegroundActive &&
      window.windowScene.effectiveGeometry.interfaceOrientation==UIInterfaceOrientationPortrait &&
      window.rootViewController.presentedViewController==nil && self.bounds.size.width>0 && self.bounds.size.height>_edgeBackExcludedBottom;
}
- (void)collectEdgeBackdrops:(UIView *)view into:(NSMutableArray<UIView *> *)matches
{
  if([OrvexProjectionNativeID(view) isEqual:_edgeBackdropNativeId]) [matches addObject:view];
  for(UIView *child in view.subviews) [self collectEdgeBackdrops:child into:matches];
}
- (BOOL)edgeTransactionValid
{
  UIWindow *window=self.window;
  RCTOrvexVLCPlayer *player=_edgeBackBeganPlayer;
  return _edgeBackEnabled && _edgeBackdropNativeId.length>0 && window && !self.hidden && self.alpha>0.01 &&
      self.userInteractionEnabled && window.windowScene.activationState==UISceneActivationStateForegroundActive &&
      window.windowScene.effectiveGeometry.interfaceOrientation==UIInterfaceOrientationPortrait &&
      window.rootViewController.presentedViewController==nil &&
      _edgeBackBeganRevision==_edgeBackRevision && [_edgeBackBeganRoute isEqual:_edgeBackRoute] &&
      _edgeBackBeganWindow==window && CGSizeEqualToSize(_edgeBackBeganSize,self.bounds.size) &&
      _edgeCoordinateView==self.superview && _edgeBackdrop.superview==_edgeCoordinateView &&
      _edgeBackdrop.window==window && CGRectEqualToRect(_edgeBackdropBounds,_edgeBackdrop.bounds) &&
      (_edgeBackPlayerClose
          ? (player.window==window && [player isDescendantOfView:self] &&
              [_edgeBackPlayerIdentity isEqual:[player portraitEdgeCloseIdentity]])
          : (_eventEmitter!=nullptr && _edgeBackBeganRoute.length>0));
}
- (void)restoreEdgePresentation
{
  _edgeAnimationEpoch++;
  [_edgeAnimator stopAnimation:YES]; _edgeAnimator=nil;
  [_edgeWatch invalidate]; _edgeWatch=nil;
  if(_edgePhase) {
    self.transform=_edgeOriginalTransform;
    _edgeBackdrop.transform=_edgeBackdropTransform;
    _edgeBackdrop.alpha=_edgeBackdropAlpha;
  }
  [_edgeDim removeFromSuperview]; _edgeDim=nil;
  _edgeBackBeganPlayer.portraitEdgeTransitionActive=NO;
  _edgePhase=0; _edgeBackdrop=nil; _edgeCoordinateView=nil;
  _edgeBackBeganPlayer=nil; _edgeBackPlayerIdentity=nil;
  _edgeBackBeganRoute=nil; _edgeBackCommitted=YES;
}
- (void)edgeApplicationInactive:(NSNotification *)notification { [self restoreEdgePresentation]; }
- (void)edgeWatchTick:(CADisplayLink *)link
{
  if(_edgePhase && (![self edgeTransactionValid] ||
      (_edgePhase==3 && CACurrentMediaTime()>_edgeCloseDeadline))) [self restoreEdgePresentation];
}
- (void)applyEdgeProgress:(CGFloat)progress
{
  _edgeProgress=MAX(0,MIN(1,progress));
  CGFloat width=_edgeBackBeganSize.width;
  self.transform=CGAffineTransformTranslate(_edgeOriginalTransform,width*_edgeProgress,0);
  CGFloat parallax=UIAccessibilityIsReduceMotionEnabled()?0:width*0.22;
  _edgeBackdrop.transform=CGAffineTransformTranslate(_edgeBackdropTransform,-parallax*(1-_edgeProgress),0);
  _edgeDim.alpha=UIAccessibilityIsReduceMotionEnabled()?0:0.12*(1-_edgeProgress);
}
- (BOOL)beginInteractiveEdge
{
  NSMutableArray<UIView *> *matches=[NSMutableArray new];
  if(_edgeBackdropNativeId.length==0) return NO;
  [self collectEdgeBackdrops:self.window into:matches];
  UIView *backdrop=matches.count==1?matches.firstObject:nil;
  if(!backdrop || backdrop==self || [backdrop isDescendantOfView:self] ||
      [self isDescendantOfView:backdrop] || backdrop.superview!=self.superview) return NO;
  _edgeBackdrop=backdrop; _edgeCoordinateView=self.superview;
  _edgeOriginalTransform=self.transform; _edgeBackdropTransform=backdrop.transform;
  _edgeBackdropAlpha=backdrop.alpha; _edgeBackdropBounds=backdrop.bounds; _edgePhase=1; _edgeProgress=0; _edgePeak=0;
  _edgeBackBeganPlayer.portraitEdgeTransitionActive=YES;
  backdrop.alpha=1;
  _edgeDim=[[UIView alloc] initWithFrame:self.frame];
  _edgeDim.backgroundColor=UIColor.blackColor; _edgeDim.userInteractionEnabled=NO;
  _edgeDim.accessibilityElementsHidden=YES;
  [self.superview insertSubview:_edgeDim belowSubview:self];
  [self applyEdgeProgress:0];
  _edgeWatch=[CADisplayLink displayLinkWithTarget:self selector:@selector(edgeWatchTick:)];
  [_edgeWatch addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
  return YES;
}
- (void)settleInteractiveEdge:(BOOL)finish
{
  if(_edgePhase!=1) return;
  if(![self edgeTransactionValid]) { [self restoreEdgePresentation]; return; }
  _edgePhase=2; _edgeBackCommitted=YES;
  NSUInteger epoch=++_edgeAnimationEpoch;
  NSTimeInterval duration=UIAccessibilityIsReduceMotionEnabled()?0.12:0.22;
  __weak RCTOrvexEdgeBackView *weakSelf=self;
  _edgeAnimator=[[UIViewPropertyAnimator alloc] initWithDuration:duration curve:UIViewAnimationCurveEaseOut animations:^{
    [weakSelf applyEdgeProgress:finish?1:0];
  }];
  [_edgeAnimator addCompletion:^(UIViewAnimatingPosition position) {
    RCTOrvexEdgeBackView *strongSelf=weakSelf;
    if(!strongSelf || strongSelf->_edgeAnimationEpoch!=epoch) return;
    strongSelf->_edgeAnimator=nil;
    if(!finish || position!=UIViewAnimatingPositionEnd || ![strongSelf edgeTransactionValid] ||
        (strongSelf->_edgeBackPlayerClose && [strongSelf uniqueEdgePlayer]!=strongSelf->_edgeBackBeganPlayer)) {
      [strongSelf restoreEdgePresentation]; return;
    }
    // Keep the page offscreen until the existing route/close acknowledges via props.
    // Bounded recovery never issues a second request or bypasses the player checkpoint.
    strongSelf->_edgePhase=3; strongSelf->_edgeCloseDeadline=CACurrentMediaTime()+2;
    if(strongSelf->_edgeBackPlayerClose) {
      [strongSelf->_edgeBackBeganPlayer requestPortraitEdgeCloseWithIdentity:strongSelf->_edgeBackPlayerIdentity];
    } else {
      // Work-detail navigation is emitted only after this successful, still-current settle.
      auto emitter=std::static_pointer_cast<const OrvexEdgeBackViewEventEmitter>(strongSelf->_eventEmitter);
      emitter->onBackRequest({.routeToken=strongSelf->_edgeBackBeganRoute.UTF8String ?: "",.gestureId=strongSelf->_edgeBackGestureId});
    }
  }];
  [_edgeAnimator startAnimation];
}
- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  const auto &p=static_cast<const OrvexEdgeBackViewProps &>(*props);
  // Only the retained player host owns this visibility mechanism. Publish its
  // semantic gate before Fabric can synchronously lay out descendants.
  BOOL wasGlassPresentationOwner = _glassPresentationOwner;
  _glassPresentationOwner = p.playerClose;
  BOOL glassPresentationChanged = _glassVisibility.setVisible(p.playerClose && p.glassVisible);
  [super updateProps:props oldProps:oldProps];
  if (_glassPresentationOwner) {
    if (!p.glassVisible && !self.hidden) {
      // A route close must unwind an interactive edge transaction before its
      // still-mounted host disappears. This never emits another close request.
      [self restoreEdgePresentation];
      _edgeBackPan.enabled = NO;
    }
    // Keep the same mounted media/layout tree. Hidden, unlike ancestor opacity,
    // does not place a translucent compositor above native regular glass.
    [UIView performWithoutAnimation:^{ self.hidden = !p.glassVisible; }];
  } else if (wasGlassPresentationOwner) {
    self.hidden = NO;
  }
  if (glassPresentationChanged) {
#if ORVEX_TEST_DIAGNOSTICS
    [self tracePlayerGlassEvent:_glassVisibility.visible ? OrvexGlassTraceShow : OrvexGlassTraceHide];
#endif
    OrvexInvalidateManagedGlassDescendants(self);
    [self scheduleVisiblePlayerGlassRefresh];
#if ORVEX_TEST_DIAGNOSTICS
    OrvexGlassTraceFlush();
#endif
  }
  NSString *route=[NSString stringWithUTF8String:p.routeToken.c_str()] ?: @"";
  NSString *backdropId=[NSString stringWithUTF8String:p.edgeBackdropNativeId.c_str()] ?: @"";
  CGFloat excluded=std::isfinite(p.excludedBottomInset)?MAX(0,p.excludedBottomInset):0;
  if(_edgeBackEnabled!=p.enabled || _edgeBackPlayerClose!=p.playerClose || ![_edgeBackRoute isEqual:route] || _edgeBackExcludedBottom!=excluded || ![_edgeBackdropNativeId isEqual:backdropId]) {
    [self restoreEdgePresentation];
    _edgeBackRevision++;
    // Changing route, presentation or geometry invalidates an in-flight gesture.
    _edgeBackPan.enabled=NO;
    _edgeBackBeganRoute=nil; _edgeBackCommitted=YES;
    _edgeBackEnabled=p.enabled; _edgeBackPlayerClose=p.playerClose; _edgeBackRoute=route; _edgeBackExcludedBottom=excluded; _edgeBackdropNativeId=backdropId;
  }
  _edgeBackPan.enabled=_edgeBackEnabled && _edgeBackRoute.length>0 && !(_glassPresentationOwner && self.hidden);
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
  if(gestureRecognizer!=_edgeBackPan || _edgePhase || ![self edgeBackAvailable]) return NO;
  CGPoint velocity=[_edgeBackPan velocityInView:self];
  CGPoint location=[_edgeBackPan locationInView:self];
  return velocity.x>0 && fabs(velocity.x)>fabs(velocity.y) &&
      location.y>=0 && location.y<self.bounds.size.height-_edgeBackExcludedBottom;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch
{
  if(gestureRecognizer!=_edgeBackPan || ![self edgeBackAvailable]) return NO;
  CGPoint point=[touch locationInView:self];
  return point.y>=0 && point.y<self.bounds.size.height-_edgeBackExcludedBottom;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other
{
  // Descendant scrolling waits for this narrow edge recognizer, not a global
  // application gesture. Vertical intent fails shouldBegin and scrolls normally.
  if(gestureRecognizer!=_edgeBackPan || ![other.view isDescendantOfView:self]) return NO;
  if([other.view isKindOfClass:UIScrollView.class] && other==((UIScrollView *)other.view).panGestureRecognizer) return YES;
  // Only the scoped player's own seek/volume/brightness pan waits at the edge.
  // Away from the screen edge this recognizer fails, so ordinary gestures proceed.
  return _edgeBackPlayerClose && [[self uniqueEdgePlayer] portraitEdgeShouldPrecedeGesture:other];
}
- (void)handleEdgeBack:(UIScreenEdgePanGestureRecognizer *)gesture
{
  if(gesture.state==UIGestureRecognizerStateBegan) {
    _edgeBackBeganPlayer=_edgeBackPlayerClose?[self uniqueEdgePlayer]:nil;
    _edgeBackPlayerIdentity=[[_edgeBackBeganPlayer portraitEdgeCloseIdentity] copy];
    _edgeBackBeganRevision=_edgeBackRevision; _edgeBackBeganRoute=[_edgeBackRoute copy];
    _edgeBackBeganWindow=self.window; _edgeBackBeganSize=self.bounds.size; _edgeBackCommitted=NO;
    _edgeBackGestureId=_edgeBackGestureId==INT32_MAX?1:_edgeBackGestureId+1;
    if((_edgeBackPlayerClose || _edgeBackdropNativeId.length>0) && ![self beginInteractiveEdge]) {
      _edgeBackCommitted=YES; _edgeBackBeganRoute=nil;
    }
    return;
  }
  if(_edgeBackPlayerClose || _edgeBackdropNativeId.length>0) {
    if(_edgePhase!=1) return;
    if(![self edgeTransactionValid]) { [self restoreEdgePresentation]; return; }
    CGPoint translation=[gesture translationInView:_edgeCoordinateView];
    CGPoint velocity=[gesture velocityInView:_edgeCoordinateView];
    CGFloat progress=MAX(0,MIN(1,translation.x/_edgeBackBeganSize.width));
    if(gesture.state==UIGestureRecognizerStateChanged) {
      _edgePeak=MAX(_edgePeak,progress); [self applyEdgeProgress:progress]; return;
    }
    if(gesture.state==UIGestureRecognizerStateCancelled || gesture.state==UIGestureRecognizerStateFailed) {
      [self settleInteractiveEdge:NO]; return;
    }
    if(gesture.state==UIGestureRecognizerStateEnded) {
      // A deliberate reversal wins even after crossing the completion distance.
      BOOL finish=OrvexEdgeShouldFinish(progress,_edgePeak,translation.x,translation.y,velocity.x);
      [self settleInteractiveEdge:finish];
    }
    return;
  }
  if(gesture.state==UIGestureRecognizerStateCancelled || gesture.state==UIGestureRecognizerStateFailed) {
    _edgeBackBeganRoute=nil; _edgeBackCommitted=YES; return;
  }
  if(gesture.state!=UIGestureRecognizerStateEnded || _edgeBackCommitted) return;
  _edgeBackCommitted=YES;
  if(![self edgeBackAvailable] || _edgeBackBeganRevision!=_edgeBackRevision ||
      ![_edgeBackBeganRoute isEqual:_edgeBackRoute] || _edgeBackBeganWindow!=self.window ||
      !CGSizeEqualToSize(_edgeBackBeganSize,self.bounds.size)) return;
  CGPoint translation=[gesture translationInView:self], velocity=[gesture velocityInView:self];
  // Product thresholds, not a claim to reproduce Apple's navigation animation.
  CGFloat distance=MIN(80,self.bounds.size.width*0.25);
  BOOL intentional=translation.x>=distance || (translation.x>=20 && velocity.x>=650);
  if(!intentional || fabs(translation.y)>MAX(60,translation.x)) return;
  if(!_eventEmitter) return;
  auto emitter=std::static_pointer_cast<const OrvexEdgeBackViewEventEmitter>(_eventEmitter);
  emitter->onBackRequest({.routeToken=_edgeBackBeganRoute.UTF8String ?: "",.gestureId=_edgeBackGestureId});
  _edgeBackBeganRoute=nil;
}
- (void)didMoveToWindow
{
  [super didMoveToWindow];
  _glassVisibility.invalidate();
  [self scheduleVisiblePlayerGlassRefresh];
  if(!self.window) { [self restoreEdgePresentation]; _edgeBackRevision++; _edgeBackBeganRoute=nil; _edgeBackCommitted=YES; _edgeBackPan.enabled=NO; }
  else _edgeBackPan.enabled=_edgeBackEnabled && _edgeBackRoute.length>0 && !(_glassPresentationOwner && self.hidden);
}
- (void)prepareForRecycle
{
  _glassVisibility.reset();
  _glassPresentationOwner = NO;
  self.hidden = NO;
  [self restoreEdgePresentation];
  _edgeBackPan.enabled=NO; _edgeBackEnabled=NO; _edgeBackRoute=nil;
  _edgeBackBeganRoute=nil; _edgeBackCommitted=YES; _edgeBackRevision++;
  _edgeBackBeganPlayer=nil; _edgeBackPlayerIdentity=nil; _edgeBackPlayerClose=NO;
  [super prepareForRecycle];
}
- (void)dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [_edgeWatch invalidate];
  _edgeBackPan.delegate=nil; [_edgeBackPan removeTarget:self action:@selector(handleEdgeBack:)];
}
+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexEdgeBackViewComponentDescriptor>();
}
@end
