#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OrvexDanmakuMode) {
  OrvexDanmakuModeScroll = 1,
  OrvexDanmakuModeBottom = 4,
  OrvexDanmakuModeTop = 5,
};

extern NSNotificationName const OrvexDanmakuPreferencesDidChangeNotification;
extern NSString *const OrvexDanmakuDefaultApiBaseURL;

@interface OrvexDanmakuComment : NSObject
@property (nonatomic, assign) double timeSec;
@property (nonatomic, assign) OrvexDanmakuMode mode;
@property (nonatomic, assign) uint32_t colorRGB;
@property (nonatomic, assign) int64_t cid;
@property (nonatomic, copy) NSString *text;
@end

@interface OrvexDanmakuPreferences : NSObject
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) BOOL autoLoad;
@property (nonatomic, assign) double areaRatio;
@property (nonatomic, assign) double opacity;
@property (nonatomic, assign) double fontScale;
@property (nonatomic, assign) double speedScale;
@property (nonatomic, assign) NSInteger maxOnScreen;
@property (nonatomic, assign) BOOL allowScroll;
@property (nonatomic, assign) BOOL allowTop;
@property (nonatomic, assign) BOOL allowBottom;
@property (nonatomic, assign) BOOL bottomToScroll;
@property (nonatomic, assign) BOOL allowColor;
@property (nonatomic, assign) NSInteger chConvert;
@property (nonatomic, copy) NSArray<NSString *> *blockRules;
@property (nonatomic, copy) NSString *appId;
@property (nonatomic, copy) NSString *appSecret;
@property (nonatomic, copy) NSString *apiBaseUrl;

+ (instancetype)loadFromDefaults;
+ (instancetype)defaultPreferences;
- (void)saveToDefaultsAndNotify:(BOOL)notify;
- (void)applyDictionaryPatch:(NSDictionary<NSString *, id> *)patch;
- (NSDictionary<NSString *, id> *)toDictionary;
@end

FOUNDATION_EXPORT NSString *OrvexDanmakuValidateHttpsBaseUrl(NSString * _Nullable raw,
                                                             NSString *fallback);

FOUNDATION_EXPORT NSArray<OrvexDanmakuComment *> *OrvexDanmakuParseBilibiliXML(
    NSData * _Nullable xmlData);

FOUNDATION_EXPORT NSArray<OrvexDanmakuComment *> *OrvexDanmakuParseDandanJSON(
    NSData * _Nullable jsonData);

FOUNDATION_EXPORT NSArray<OrvexDanmakuComment *> *OrvexDanmakuFilterComments(
    NSArray<OrvexDanmakuComment *> * _Nullable comments,
    OrvexDanmakuPreferences *prefs);

FOUNDATION_EXPORT NSArray<NSNumber *> *OrvexDanmakuComputeDensityBuckets(
    NSArray<OrvexDanmakuComment *> * _Nullable comments,
    double durationSec,
    NSInteger bucketCount);

NS_ASSUME_NONNULL_END
