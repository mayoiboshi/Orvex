#pragma once
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#if __has_include(<VLCKit/VLCKit.h>)
#import <VLCKit/VLCKit.h>
#else
#import <MobileVLCKit/MobileVLCKit.h>
#endif

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

extern NSString *const OrvexBackgroundAudioEnabledKey;
extern NSString *const OrvexSkipIntroSecondsKey;
extern NSString *const OrvexSkipPromptMemoryDefaultsKey;
extern NSString *const OrvexPlaybackEndModeKey;
extern NSString *const OrvexAutoMiniWindowEnabledKey;
extern NSString *const OrvexAutoMiniWindowChangedNotification;

typedef NS_ENUM(NSInteger, OrvexSleepTimerMode) {
  OrvexSleepTimerModeOff = 0,
  OrvexSleepTimerModeCountdown = 1,
  OrvexSleepTimerModeEndOfEpisode = 2,
};

typedef NS_ENUM(NSInteger, OrvexChapterKind) {
  OrvexChapterKindNormal = 0,
  OrvexChapterKindOP = 1,
  OrvexChapterKindED = 2,
};

BOOL OrvexBackgroundAudioEnabled(void);
void OrvexSetBackgroundAudioEnabled(BOOL enabled);
NSString *OrvexPlaybackEndModeValue(void);
void OrvexSetPlaybackEndModeValue(NSString * _Nullable mode);
NSString *OrvexPlaybackEndModeLabel(NSString * _Nullable mode, BOOL shortLabel);
BOOL OrvexAutoMiniWindowEnabled(void);
void OrvexSetAutoMiniWindowEnabled(BOOL enabled);
NSInteger OrvexSkipIntroSeconds(void);
void OrvexSetSkipIntroSeconds(NSInteger seconds);
NSInteger OrvexNextCycledSkipIntroSeconds(NSInteger current);
NSString * _Nullable OrvexSkipPromptStorageKey(NSString * _Nullable mediaKey, NSString * _Nullable kind);
BOOL OrvexHasPromptedSkipForMedia(NSString * _Nullable mediaKey, NSString * _Nullable kind);
void OrvexMarkSkipPromptedForMedia(NSString * _Nullable mediaKey, NSString * _Nullable kind);
void OrvexClearSkipPromptForMedia(NSString * _Nullable mediaKey);
NSString *OrvexFormatPlaybackClock(NSInteger totalSeconds);

@interface OrvexChapterInfo : NSObject
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) NSInteger startMs;
@property (nonatomic, assign) NSInteger durationMs;
@property (nonatomic, assign) OrvexChapterKind kind;
@end

OrvexChapterKind OrvexClassifyChapterTitle(NSString * _Nullable title);
NSArray<OrvexChapterInfo *> *OrvexExtractPlayerChapters(VLCMediaPlayer * _Nullable player);
OrvexChapterInfo * _Nullable OrvexChapterAtMilliseconds(NSArray<OrvexChapterInfo *> *chapters, NSInteger ms);

#ifdef __cplusplus
}
#endif

@interface OrvexScrubPreviewView : UIView
- (void)updateWithTimeSeconds:(NSInteger)seconds
                 chapterTitle:(nullable NSString *)chapterTitle
                        image:(nullable UIImage *)image
                clearPrevious:(BOOL)clearPrevious;
@end

@interface OrvexScrubPreviewEngine : NSObject <VLCMediaThumbnailerDelegate>
- (void)requestFrameForURL:(nullable NSURL *)mediaURL
                  position:(float)position
                    timeMs:(NSInteger)timeMs
                completion:(void (^)(UIImage * _Nullable image))completion;
- (void)cancel;
- (void)reset;
@end

@interface OrvexNowPlayingCoordinator : NSObject
+ (instancetype)shared;
- (void)bindOwner:(id)owner
           onPlay:(void (^)(void))onPlay
          onPause:(void (^)(void))onPause
         onToggle:(void (^)(void))onToggle
           onSkip:(void (^)(NSInteger seconds))onSkip
         onSeekMs:(void (^)(NSInteger ms))onSeekMs;
- (void)updateForOwner:(id)owner
                 title:(NSString *)title
       durationSeconds:(double)duration
        elapsedSeconds:(double)elapsed
                  rate:(double)rate
             isPlaying:(BOOL)isPlaying;
- (void)clearForOwner:(id)owner;
@end

NS_ASSUME_NONNULL_END
