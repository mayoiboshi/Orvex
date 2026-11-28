#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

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

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#import "../OrvexModernProductionMediaParse.h"
#else
#import <MobileVLCKit/MobileVLCKit.h>
#endif
#import <React/RCTBridgeModule.h>

static constexpr int OrvexMinimumStartupResumeMs = 1000;

#ifdef __cplusplus
enum class OrvexResumeObservation { Pending, AwaitTime, Confirmed };
OrvexResumeObservation OrvexResumeObservationDecision(
    int target, int tolerance, int attempts, double observedAt,
    double lastAttemptAt, int observedPosition, int currentPosition);
#endif

typedef NS_ENUM(NSInteger, OrvexDocumentPickerPurpose) {
  OrvexDocumentPickerPurposeNone = 0,
  OrvexDocumentPickerPurposeVideo,
  OrvexDocumentPickerPurposeExternalSubtitle,
  OrvexDocumentPickerPurposeSubtitleFont,
  OrvexDocumentPickerPurposeDanmakuFile,
};

typedef NS_ENUM(NSInteger, OrvexGestureAxis) {
  OrvexGestureAxisUndecided = 0,
  OrvexGestureAxisUnsupported,
  OrvexGestureAxisSeek,
  OrvexGestureAxisBrightness,
  OrvexGestureAxisVolume,
};

extern void *OrvexOutputVolumeObservationContext;

NSDictionary<NSString *, id> *OrvexSystemPiPCapabilities(void);
void OrvexConfigureASSFallback(VLCMedia *media);
int OrvexGestureSeekTargetMs(int startMs, int durationMs, double dx, double width, bool isPhone);
int OrvexStartupResumePositionMs(int requestedPositionMs);
NSSet<NSString *> *OrvexVideoFilenameExtensions(void);
NSArray<UTType *> *OrvexVideoPickerTypes(void);
BOOL OrvexIsVideoImportCandidate(NSURL *url);
void OrvexTestDiagnostic(NSString *event);

@interface OrvexTestDiagnosticsModule : NSObject <RCTBridgeModule>
@end

UIImage *OrvexClearVolumeImage(void);
UIColor *OrvexParseColor(NSString *raw, UIColor *fallback);
UIColor *OrvexColorFromHex(NSString *hex);
UIInterfaceOrientationMask OrvexMaskForOrientation(UIInterfaceOrientation orientation);
void OrvexRequestSceneOrientation(UIWindowScene *scene, UIInterfaceOrientation orientation);
void OrvexRequestSceneOrientation(UIWindowScene *scene, UIInterfaceOrientationMask mask);
void OrvexRemoveDirectoryIfEmpty(NSURL *directory);
UIVisualEffect *OrvexSubtitleGlassEffect(void);
UIVisualEffect *OrvexSubtitleChildGlassEffect(void);
void OrvexSubtitleGlyphContrast(UIView *view, BOOL clearMaterial);
UIColor *OrvexSubtitleForeground(BOOL secondary);
NSURL *OrvexURLForRelativePath(NSString *relativePath);
int64_t OrvexModernThumbnailTimeMs(int64_t durationMs);
BOOL OrvexModernFillRatio(double width, double height, unsigned &numerator, unsigned &denominator);
