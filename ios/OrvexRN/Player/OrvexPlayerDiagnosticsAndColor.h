#pragma once
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#if __has_include(<VLCKit/VLCKit.h>)
#import <VLCKit/VLCKit.h>
#else
#import <MobileVLCKit/MobileVLCKit.h>
#endif

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OrvexPerfHealthStatus) {
  OrvexPerfHealthSmooth = 0,
  OrvexPerfHealthCaution = 1,
  OrvexPerfHealthDegraded = 2,
};

extern NSString *const OrvexVideoAdjustPresetStandard;
extern NSString *const OrvexVideoAdjustPresetAnime;
extern NSString *const OrvexVideoAdjustPresetCinema;
extern NSString *const OrvexVideoAdjustPresetSoft;
extern NSString *const OrvexVideoAdjustPresetCustom;

@interface OrvexVideoAdjustConfig : NSObject <NSCopying>
@property (nonatomic, copy) NSString *presetId;
@property (nonatomic, assign) float brightness;
@property (nonatomic, assign) float contrast;
@property (nonatomic, assign) float saturation;
@property (nonatomic, assign) float hue;
@property (nonatomic, assign) float gamma;

+ (instancetype)standardConfig;
+ (instancetype)configForPresetId:(nullable NSString *)presetId;
+ (instancetype)loadFromDefaults;
- (void)saveToDefaults;
- (BOOL)isNeutral;
- (NSString *)displayPresetName;
@end

@interface OrvexPlaybackPerfGuard : NSObject
@property (nonatomic, assign, readonly) NSInteger consecutiveDegradedWindows;
@property (nonatomic, assign, readonly) OrvexPerfHealthStatus status;

- (void)resetForDiscontinuity;
- (void)recordSampleAt:(NSTimeInterval)nowTime
     displayedPictures:(uint64_t)displayed
          latePictures:(uint64_t)late
          lostPictures:(uint64_t)lost
           expectedFps:(double)expectedFps;
- (NSString *)statusLabel;
@end

@interface OrvexPlaybackStatsSnapshot : NSObject
@property (nonatomic, copy) NSString *videoLine;
@property (nonatomic, copy) NSString *cadenceLine;
@property (nonatomic, copy) NSString *audioLine;
@property (nonatomic, copy) NSString *pipelineLine;
@property (nonatomic, assign) OrvexPerfHealthStatus healthStatus;
@property (nonatomic, assign) BOOL comparingOriginal;
@property (nonatomic, copy) NSString *adjustSummary;
@end

@interface OrvexPlaybackStatsHUDView : UIView
- (void)applyReduceTransparency:(BOOL)reduceTransparency opaqueColor:(nullable UIColor *)opaqueColor;
- (void)updateWithSnapshot:(OrvexPlaybackStatsSnapshot *)snapshot;
@end

@interface OrvexVideoColorOverlayView : UIView
- (void)applyConfig:(nullable OrvexVideoAdjustConfig *)config bypassForCompare:(BOOL)bypassForCompare;
@end

#ifdef __cplusplus
extern "C" {
#endif

BOOL OrvexPlaybackStatsHudEnabled(void);
void OrvexSetPlaybackStatsHudEnabled(BOOL enabled);

NSArray<NSDictionary<NSString *, NSString *> *> *OrvexAvailableVideoAdjustPresets(void);
void OrvexApplyVideoAdjustToPlayer(VLCMediaPlayer * _Nullable player,
                                   OrvexVideoAdjustConfig * _Nullable config,
                                   BOOL bypassForCompare);
void OrvexApplyVideoAdjustToVideoView(UIView * _Nullable videoView,
                                      OrvexVideoAdjustConfig * _Nullable config,
                                      BOOL bypassForCompare);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
