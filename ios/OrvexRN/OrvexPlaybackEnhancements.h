#pragma once
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#if __has_include(<VLCKit/VLCKit.h>)
#import <VLCKit/VLCKit.h>
#else
#import <MobileVLCKit/MobileVLCKit.h>
#endif

NS_ASSUME_NONNULL_BEGIN

static NSString *const OrvexBackgroundAudioEnabledKey = @"orvex.player.backgroundAudioEnabled";
static NSString *const OrvexSkipIntroSecondsKey = @"orvex.player.skipIntroSeconds";
static NSString *const OrvexSkipPromptMemoryDefaultsKey = @"orvex.player.skipPromptMemory.v2";
static NSString *const OrvexPlaybackEndModeKey = @"orvex.player.playbackEndMode.v1";
static NSString *const OrvexAutoMiniWindowEnabledKey = @"orvex.player.autoMiniWindowEnabled";
static NSString *const OrvexAutoMiniWindowChangedNotification = @"OrvexAutoMiniWindowChangedNotification";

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

static inline BOOL OrvexBackgroundAudioEnabled(void)
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  if ([defaults objectForKey:OrvexBackgroundAudioEnabledKey] == nil) return YES;
  return [defaults boolForKey:OrvexBackgroundAudioEnabledKey];
}

static inline void OrvexSetBackgroundAudioEnabled(BOOL enabled)
{
  [NSUserDefaults.standardUserDefaults setBool:enabled forKey:OrvexBackgroundAudioEnabledKey];
}

static inline NSString *OrvexPlaybackEndModeValue(void)
{
  NSString *raw = [NSUserDefaults.standardUserDefaults stringForKey:OrvexPlaybackEndModeKey];
  if ([raw isEqualToString:@"next"] || [raw isEqualToString:@"listLoop"] || [raw isEqualToString:@"singleLoop"]) {
    return raw;
  }
  return @"pause";
}

static inline void OrvexSetPlaybackEndModeValue(NSString * _Nullable mode)
{
  NSString *normalized = @"pause";
  if ([mode isEqualToString:@"next"] || [mode isEqualToString:@"listLoop"] || [mode isEqualToString:@"singleLoop"]) {
    normalized = mode;
  }
  [NSUserDefaults.standardUserDefaults setObject:normalized forKey:OrvexPlaybackEndModeKey];
}

static inline NSString *OrvexPlaybackEndModeLabel(NSString * _Nullable mode, BOOL shortLabel)
{
  if ([mode isEqualToString:@"next"]) {
    return shortLabel ? @"自动下一集" : @"播完自动下一集（列表不循环）";
  }
  if ([mode isEqualToString:@"listLoop"]) {
    return shortLabel ? @"列表循环" : @"播完自动下一集（列表循环）";
  }
  if ([mode isEqualToString:@"singleLoop"]) {
    return @"单集循环";
  }
  return shortLabel ? @"播完暂停" : @"播放完暂停";
}

static inline BOOL OrvexAutoMiniWindowEnabled(void)
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  if ([defaults objectForKey:OrvexAutoMiniWindowEnabledKey] == nil) return YES;
  return [defaults boolForKey:OrvexAutoMiniWindowEnabledKey];
}

static inline void OrvexSetAutoMiniWindowEnabled(BOOL enabled)
{
  [NSUserDefaults.standardUserDefaults setBool:enabled forKey:OrvexAutoMiniWindowEnabledKey];
  [NSNotificationCenter.defaultCenter postNotificationName:OrvexAutoMiniWindowChangedNotification
                                                    object:nil
                                                  userInfo:@{@"enabled": @(enabled)}];
}

static inline NSInteger OrvexSkipIntroSeconds(void)
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  if ([defaults objectForKey:OrvexSkipIntroSecondsKey] == nil) return 90;
  NSInteger val = [defaults integerForKey:OrvexSkipIntroSecondsKey];
  if (val <= 0) return 0;
  if (val <= 60) return 60;
  if (val <= 85) return 85;
  if (val <= 90) return 90;
  return 120;
}

static inline void OrvexSetSkipIntroSeconds(NSInteger seconds)
{
  NSInteger normalized = seconds <= 0 ? 0 : (seconds <= 60 ? 60 : (seconds <= 85 ? 85 : (seconds <= 90 ? 90 : 120)));
  [NSUserDefaults.standardUserDefaults setInteger:normalized forKey:OrvexSkipIntroSecondsKey];
}

static inline NSInteger OrvexNextCycledSkipIntroSeconds(NSInteger current)
{
  NSArray<NSNumber *> *presets = @[@90, @120, @60, @85, @0];
  NSUInteger idx = [presets indexOfObject:@(current)];
  if (idx == NSNotFound) return 90;
  return presets[(idx + 1) % presets.count].integerValue;
}

static inline NSString * _Nullable OrvexSkipPromptStorageKey(NSString * _Nullable mediaKey, NSString * _Nullable kind)
{
  if (mediaKey.length == 0 || kind.length == 0) return nil;
  return [NSString stringWithFormat:@"%@::%@", mediaKey, kind];
}

static inline BOOL OrvexHasPromptedSkipForMedia(NSString * _Nullable mediaKey, NSString * _Nullable kind)
{
  NSString *storageKey = OrvexSkipPromptStorageKey(mediaKey, kind);
  if (storageKey.length == 0) return NO;
  NSDictionary *stored = [NSUserDefaults.standardUserDefaults dictionaryForKey:OrvexSkipPromptMemoryDefaultsKey];
  if (![stored isKindOfClass:NSDictionary.class]) return NO;
  return stored[storageKey] != nil;
}

static inline void OrvexMarkSkipPromptedForMedia(NSString * _Nullable mediaKey, NSString * _Nullable kind)
{
  NSString *storageKey = OrvexSkipPromptStorageKey(mediaKey, kind);
  if (storageKey.length == 0) return;
  NSDictionary *existing = [NSUserDefaults.standardUserDefaults dictionaryForKey:OrvexSkipPromptMemoryDefaultsKey];
  NSMutableDictionary<NSString *, NSNumber *> *updated = [existing isKindOfClass:NSDictionary.class]
      ? [existing mutableCopy]
      : [NSMutableDictionary new];
  updated[storageKey] = @(NSDate.date.timeIntervalSince1970);
  if (updated.count > 200) {
    NSArray<NSString *> *sortedKeys = [updated keysSortedByValueUsingComparator:^NSComparisonResult(id a, id b) {
      double ta = [a respondsToSelector:@selector(doubleValue)] ? [a doubleValue] : 0;
      double tb = [b respondsToSelector:@selector(doubleValue)] ? [b doubleValue] : 0;
      if (ta > tb) return NSOrderedAscending;
      if (ta < tb) return NSOrderedDescending;
      return NSOrderedSame;
    }];
    if (sortedKeys.count > 200) {
      for (NSUInteger i = 200; i < sortedKeys.count; i++) {
        [updated removeObjectForKey:sortedKeys[i]];
      }
    }
  }
  [NSUserDefaults.standardUserDefaults setObject:updated forKey:OrvexSkipPromptMemoryDefaultsKey];
}

static inline void OrvexClearSkipPromptForMedia(NSString * _Nullable mediaKey)
{
  if (mediaKey.length == 0) return;
  NSDictionary *existing = [NSUserDefaults.standardUserDefaults dictionaryForKey:OrvexSkipPromptMemoryDefaultsKey];
  if (![existing isKindOfClass:NSDictionary.class] || existing.count == 0) return;
  NSString *opKey = OrvexSkipPromptStorageKey(mediaKey, @"op");
  NSString *edKey = OrvexSkipPromptStorageKey(mediaKey, @"ed");
  if ((opKey && existing[opKey] != nil) || (edKey && existing[edKey] != nil)) {
    NSMutableDictionary *updated = [existing mutableCopy];
    if (opKey) [updated removeObjectForKey:opKey];
    if (edKey) [updated removeObjectForKey:edKey];
    [NSUserDefaults.standardUserDefaults setObject:updated forKey:OrvexSkipPromptMemoryDefaultsKey];
  }
}

static inline NSString *OrvexFormatPlaybackClock(NSInteger totalSeconds)
{
  NSInteger clamped = MAX(0, totalSeconds);
  NSInteger hours = clamped / 3600;
  NSInteger minutes = (clamped % 3600) / 60;
  NSInteger secs = clamped % 60;
  if (hours > 0) {
    return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)hours, (long)minutes, (long)secs];
  }
  return [NSString stringWithFormat:@"%02ld:%02ld", (long)minutes, (long)secs];
}

@interface OrvexChapterInfo : NSObject
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) NSInteger startMs;
@property (nonatomic, assign) NSInteger durationMs;
@property (nonatomic, assign) OrvexChapterKind kind;
@end

@implementation OrvexChapterInfo
@end

static inline OrvexChapterKind OrvexClassifyChapterTitle(NSString * _Nullable title)
{
  if (title.length == 0) return OrvexChapterKindNormal;
  NSString *trimmed = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  NSString *lower = trimmed.lowercaseString;
  if ([lower containsString:@"片头"] || [lower containsString:@"主题曲"] || [lower containsString:@"オープニング"]) {
    return OrvexChapterKindOP;
  }
  if ([lower containsString:@"片尾"] || [lower containsString:@"下集预告"] ||
      [lower containsString:@"予告"] || [lower containsString:@"预告"] ||
      [lower containsString:@"エンディング"]) {
    return OrvexChapterKindED;
  }
  static NSRegularExpression *opRegex = nil;
  static NSRegularExpression *edRegex = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    opRegex = [NSRegularExpression regularExpressionWithPattern:@"(^|\\b)(op\\d*|opening|intro)(\\b|$)"
                                                        options:NSRegularExpressionCaseInsensitive error:nil];
    edRegex = [NSRegularExpression regularExpressionWithPattern:@"(^|\\b)(ed\\d*|ending|outro|credits|preview)(\\b|$)"
                                                        options:NSRegularExpressionCaseInsensitive error:nil];
  });
  NSRange full = NSMakeRange(0, lower.length);
  if (opRegex && [opRegex firstMatchInString:lower options:0 range:full] != nil) {
    return OrvexChapterKindOP;
  }
  if (edRegex && [edRegex firstMatchInString:lower options:0 range:full] != nil) {
    return OrvexChapterKindED;
  }
  return OrvexChapterKindNormal;
}

static inline NSArray<OrvexChapterInfo *> *OrvexExtractPlayerChapters(VLCMediaPlayer * _Nullable player)
{
  if (player == nil || player.media == nil) return @[];
  if (![player respondsToSelector:@selector(chapterDescriptionsOfTitle:)]) return @[];
  int titleIdx = player.currentTitleIndex >= 0 ? player.currentTitleIndex : 0;
  NSArray<VLCMediaPlayerChapterDescription *> *raw = [player chapterDescriptionsOfTitle:titleIdx];
  if (![raw isKindOfClass:NSArray.class] || raw.count == 0) return @[];
  NSMutableArray<OrvexChapterInfo *> *result = [NSMutableArray arrayWithCapacity:raw.count];
  [raw enumerateObjectsUsingBlock:^(VLCMediaPlayerChapterDescription *desc, NSUInteger idx, BOOL *stop) {
    OrvexChapterInfo *info = [OrvexChapterInfo new];
    info.index = desc.chapterIndex >= 0 ? desc.chapterIndex : (NSInteger)idx;
    NSString *name = [desc.name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    info.title = name.length > 0 ? name : [NSString stringWithFormat:@"章节 %lu", (unsigned long)(idx + 1)];
    info.startMs = MAX(0, desc.timeOffset.intValue);
    info.durationMs = MAX(0, desc.durationTime.intValue);
    info.kind = OrvexClassifyChapterTitle(info.title);
    [result addObject:info];
  }];
  return result;
}

static inline OrvexChapterInfo * _Nullable OrvexChapterAtMilliseconds(NSArray<OrvexChapterInfo *> *chapters, NSInteger ms)
{
  OrvexChapterInfo *candidate = nil;
  for (OrvexChapterInfo *chapter in chapters) {
    if (chapter.durationMs > 0 && ms >= chapter.startMs && ms < chapter.startMs + chapter.durationMs) {
      return chapter;
    }
    if (ms >= chapter.startMs) {
      candidate = chapter;
    }
  }
  return candidate;
}

@interface OrvexScrubPreviewView : UIView
- (void)updateWithTimeSeconds:(NSInteger)seconds
                 chapterTitle:(nullable NSString *)chapterTitle
                        image:(nullable UIImage *)image
                clearPrevious:(BOOL)clearPrevious;
@end

@implementation OrvexScrubPreviewView {
  UIImageView *_imageView;
  UILabel *_chapterLabel;
  UILabel *_timeLabel;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, 164, 118)]) {
    self.userInteractionEnabled = NO;
    self.backgroundColor = [UIColor colorWithRed:0.06 green:0.075 blue:0.105 alpha:0.94];
    self.layer.cornerRadius = 12.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 0.5;
    self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = 0.45;
    self.layer.shadowRadius = 12.0;
    self.layer.shadowOffset = CGSizeMake(0, 4);

    _imageView = [[UIImageView alloc] initWithFrame:CGRectMake(4, 4, 156, 88)];
    _imageView.contentMode = UIViewContentModeScaleAspectFill;
    _imageView.clipsToBounds = YES;
    _imageView.backgroundColor = [UIColor colorWithRed:0.09 green:0.11 blue:0.16 alpha:1.0];
    _imageView.layer.cornerRadius = 8.5;
    _imageView.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_imageView];

    _chapterLabel = [[UILabel alloc] initWithFrame:CGRectMake(4, 68, 148, 16)];
    _chapterLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
    _chapterLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.94];
    _chapterLabel.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.65];
    _chapterLabel.textAlignment = NSTextAlignmentCenter;
    _chapterLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _chapterLabel.layer.cornerRadius = 4.0;
    _chapterLabel.clipsToBounds = YES;
    _chapterLabel.hidden = YES;
    [_imageView addSubview:_chapterLabel];

    _timeLabel = [[UILabel alloc] initWithFrame:CGRectMake(6, 94, 152, 20)];
    _timeLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
    _timeLabel.textColor = UIColor.whiteColor;
    _timeLabel.textAlignment = NSTextAlignmentCenter;
    _timeLabel.text = @"00:00";
    [self addSubview:_timeLabel];
  }
  return self;
}

- (void)updateWithTimeSeconds:(NSInteger)seconds
                 chapterTitle:(nullable NSString *)chapterTitle
                        image:(nullable UIImage *)image
                clearPrevious:(BOOL)clearPrevious
{
  _timeLabel.text = OrvexFormatPlaybackClock(seconds);
  if (chapterTitle.length > 0) {
    _chapterLabel.text = [NSString stringWithFormat:@" %@ ", chapterTitle];
    _chapterLabel.hidden = NO;
  } else {
    _chapterLabel.hidden = YES;
  }
  if (image != nil) {
    _imageView.image = image;
  } else if (clearPrevious) {
    _imageView.image = nil;
  }
}

@end

@interface OrvexScrubPreviewEngine : NSObject <VLCMediaThumbnailerDelegate>
- (void)requestFrameForURL:(nullable NSURL *)mediaURL
                  position:(float)position
                    timeMs:(NSInteger)timeMs
                completion:(void (^)(UIImage * _Nullable image))completion;
- (void)cancel;
- (void)reset;
@end

@implementation OrvexScrubPreviewEngine {
  dispatch_queue_t _queue;
  NSUInteger _generation;
  NSURL *_mediaURL;
  AVURLAsset *_asset;
  AVAssetImageGenerator *_generator;
  BOOL _avUnsupported;
  NSInteger _lastRequestedMs;
  dispatch_block_t _vlcDebounceBlock;
  VLCMediaThumbnailer *_activeThumbnailer;
  void (^_activeCompletion)(UIImage * _Nullable image);
  NSUInteger _activeThumbnailGeneration;
}

- (instancetype)init
{
  if (self = [super init]) {
    _queue = dispatch_queue_create("dev.orvex.scrubPreview", DISPATCH_QUEUE_SERIAL);
    _lastRequestedMs = -100000;
  }
  return self;
}

- (void)cancel
{
  _generation += 1;
  _lastRequestedMs = -100000;
  if (_vlcDebounceBlock != nil) {
    dispatch_block_cancel(_vlcDebounceBlock);
    _vlcDebounceBlock = nil;
  }
  if (_activeThumbnailer != nil) {
    _activeThumbnailer.delegate = nil;
    [_activeThumbnailer cancel];
    _activeThumbnailer = nil;
  }
  _activeCompletion = nil;
  AVAssetImageGenerator *gen = _generator;
  if (gen != nil) {
    dispatch_async(_queue, ^{
      [gen cancelAllCGImageGeneration];
    });
  }
}

- (void)reset
{
  [self cancel];
  _mediaURL = nil;
  _asset = nil;
  _generator = nil;
  _avUnsupported = NO;
}

- (void)prepareAssetForURL:(NSURL *)url
{
  if ([_mediaURL isEqual:url]) return;
  [self reset];
  _mediaURL = url;
  AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @NO}];
  AVAssetImageGenerator *gen = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
  gen.appliesPreferredTrackTransform = YES;
  gen.maximumSize = CGSizeMake(320, 180);
  gen.requestedTimeToleranceBefore = CMTimeMakeWithSeconds(1.5, 600);
  gen.requestedTimeToleranceAfter = CMTimeMakeWithSeconds(1.5, 600);
  _asset = asset;
  _generator = gen;
}

- (void)requestFrameForURL:(nullable NSURL *)mediaURL
                  position:(float)position
                    timeMs:(NSInteger)timeMs
                completion:(void (^)(UIImage * _Nullable image))completion
{
  if (mediaURL == nil || !mediaURL.isFileURL || completion == nil) return;
  if (labs(timeMs - _lastRequestedMs) < 1200) return;
  _lastRequestedMs = timeMs;
  [self prepareAssetForURL:mediaURL];

  _generation += 1;
  NSUInteger reqGen = _generation;

  if (!_avUnsupported && _generator != nil) {
    AVAssetImageGenerator *gen = _generator;
    __weak OrvexScrubPreviewEngine *weakSelf = self;
    dispatch_async(_queue, ^{
      OrvexScrubPreviewEngine *owner = weakSelf;
      if (!owner || owner->_generation != reqGen) return;
      [gen cancelAllCGImageGeneration];
      BOOL access = [mediaURL startAccessingSecurityScopedResource];
      CMTime cmTime = CMTimeMakeWithSeconds(MAX(0.0, (double)timeMs / 1000.0), 600);
      [gen generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:cmTime]]
                                completionHandler:^(CMTime requestedTime,
                                                    CGImageRef _Nullable cgImage,
                                                    CMTime actualTime,
                                                    AVAssetImageGeneratorResult result,
                                                    NSError * _Nullable error) {
        (void)requestedTime;
        (void)actualTime;
        UIImage *img = (result == AVAssetImageGeneratorSucceeded && cgImage != NULL)
            ? [UIImage imageWithCGImage:cgImage]
            : nil;
        if (access) [mediaURL stopAccessingSecurityScopedResource];
        dispatch_async(dispatch_get_main_queue(), ^{
          OrvexScrubPreviewEngine *strongSelf = weakSelf;
          if (!strongSelf) return;
          if (img != nil) {
            if (strongSelf->_generation == reqGen) {
              completion(img);
            }
            return;
          }
          if (result == AVAssetImageGeneratorFailed && error != nil &&
              error.code != AVErrorOperationCancelled && error.code != NSUserCancelledError) {
            strongSelf->_avUnsupported = YES;
            if (strongSelf->_generation == reqGen) {
              [strongSelf scheduleVLCFallbackForURL:mediaURL
                                           position:position
                                             timeMs:timeMs
                                         generation:reqGen
                                         completion:completion];
            }
          }
        });
      }];
    });
    return;
  }

  [self scheduleVLCFallbackForURL:mediaURL
                         position:position
                           timeMs:timeMs
                       generation:reqGen
                       completion:completion];
}

- (void)scheduleVLCFallbackForURL:(NSURL *)mediaURL
                         position:(float)position
                           timeMs:(NSInteger)timeMs
                       generation:(NSUInteger)reqGen
                       completion:(void (^)(UIImage * _Nullable image))completion
{
  if (_vlcDebounceBlock != nil) {
    dispatch_block_cancel(_vlcDebounceBlock);
    _vlcDebounceBlock = nil;
  }
  if (_activeThumbnailer != nil) {
    _activeThumbnailer.delegate = nil;
    [_activeThumbnailer cancel];
    _activeThumbnailer = nil;
  }
  __weak OrvexScrubPreviewEngine *weakSelf = self;
  dispatch_block_t block = dispatch_block_create((dispatch_block_flags_t)0, ^{
    OrvexScrubPreviewEngine *owner = weakSelf;
    if (!owner || owner->_generation != reqGen) return;
    VLCMedia *media = [VLCMedia mediaWithURL:mediaURL];
    if (!media) return;
    VLCMediaThumbnailer *thumb = [VLCMediaThumbnailer thumbnailerWithMedia:media andDelegate:owner];
    thumb.thumbnailWidth = 320;
    thumb.thumbnailHeight = 180;
    thumb.preciseSeek = NO;
    if (timeMs > 0) {
      thumb.snapshotTime = [VLCTime timeWithInt:(int)MIN((long long)INT_MAX, (long long)timeMs)];
    } else {
      thumb.snapshotPosition = MAX(0.0f, MIN(1.0f, position));
    }
    owner->_activeThumbnailer = thumb;
    owner->_activeCompletion = [completion copy];
    owner->_activeThumbnailGeneration = reqGen;
    [thumb fetchThumbnail];
  });
  _vlcDebounceBlock = block;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), block);
}

- (void)mediaThumbnailer:(VLCMediaThumbnailer *)mediaThumbnailer didFinishThumbnail:(CGImageRef)thumbnail
{
  UIImage *img = thumbnail != NULL ? [UIImage imageWithCGImage:thumbnail] : nil;
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_activeThumbnailer != mediaThumbnailer) return;
    NSUInteger gen = self->_activeThumbnailGeneration;
    void (^cb)(UIImage * _Nullable) = self->_activeCompletion;
    self->_activeThumbnailer.delegate = nil;
    self->_activeThumbnailer = nil;
    self->_activeCompletion = nil;
    if (gen == self->_generation && cb != nil && img != nil) {
      cb(img);
    }
  });
}

- (void)mediaThumbnailerDidTimeOut:(VLCMediaThumbnailer *)mediaThumbnailer
{
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_activeThumbnailer != mediaThumbnailer) return;
    self->_activeThumbnailer.delegate = nil;
    self->_activeThumbnailer = nil;
    self->_activeCompletion = nil;
  });
}

- (void)dealloc
{
  [self reset];
}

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

@implementation OrvexNowPlayingCoordinator {
  __weak id _owner;
  void (^_onPlay)(void);
  void (^_onPause)(void);
  void (^_onToggle)(void);
  void (^_onSkip)(NSInteger seconds);
  void (^_onSeekMs)(NSInteger ms);
  BOOL _commandsInstalled;
}

+ (instancetype)shared
{
  static OrvexNowPlayingCoordinator *instance = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    instance = [OrvexNowPlayingCoordinator new];
  });
  return instance;
}

- (void)installCommandsIfNeeded
{
  if (_commandsInstalled) return;
  _commandsInstalled = YES;
  MPRemoteCommandCenter *cc = MPRemoteCommandCenter.sharedCommandCenter;
  __weak OrvexNowPlayingCoordinator *weakSelf = self;

  cc.playCommand.enabled = YES;
  [cc.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
    (void)event;
    OrvexNowPlayingCoordinator *s = weakSelf;
    if (!s || !s->_owner || !s->_onPlay) return MPRemoteCommandHandlerStatusNoSuchContent;
    s->_onPlay();
    return MPRemoteCommandHandlerStatusSuccess;
  }];

  cc.pauseCommand.enabled = YES;
  [cc.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
    (void)event;
    OrvexNowPlayingCoordinator *s = weakSelf;
    if (!s || !s->_owner || !s->_onPause) return MPRemoteCommandHandlerStatusNoSuchContent;
    s->_onPause();
    return MPRemoteCommandHandlerStatusSuccess;
  }];

  cc.togglePlayPauseCommand.enabled = YES;
  [cc.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
    (void)event;
    OrvexNowPlayingCoordinator *s = weakSelf;
    if (!s || !s->_owner || !s->_onToggle) return MPRemoteCommandHandlerStatusNoSuchContent;
    s->_onToggle();
    return MPRemoteCommandHandlerStatusSuccess;
  }];

  cc.skipForwardCommand.enabled = YES;
  cc.skipForwardCommand.preferredIntervals = @[@15];
  [cc.skipForwardCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
    OrvexNowPlayingCoordinator *s = weakSelf;
    if (!s || !s->_owner || !s->_onSkip) return MPRemoteCommandHandlerStatusNoSuchContent;
    double interval = [event isKindOfClass:MPSkipIntervalCommandEvent.class]
        ? ((MPSkipIntervalCommandEvent *)event).interval : 15.0;
    s->_onSkip((NSInteger)llround(interval > 0 ? interval : 15.0));
    return MPRemoteCommandHandlerStatusSuccess;
  }];

  cc.skipBackwardCommand.enabled = YES;
  cc.skipBackwardCommand.preferredIntervals = @[@15];
  [cc.skipBackwardCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
    OrvexNowPlayingCoordinator *s = weakSelf;
    if (!s || !s->_owner || !s->_onSkip) return MPRemoteCommandHandlerStatusNoSuchContent;
    double interval = [event isKindOfClass:MPSkipIntervalCommandEvent.class]
        ? ((MPSkipIntervalCommandEvent *)event).interval : 15.0;
    s->_onSkip(-(NSInteger)llround(interval > 0 ? interval : 15.0));
    return MPRemoteCommandHandlerStatusSuccess;
  }];

  cc.changePlaybackPositionCommand.enabled = YES;
  [cc.changePlaybackPositionCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
    OrvexNowPlayingCoordinator *s = weakSelf;
    if (!s || !s->_owner || !s->_onSeekMs || ![event isKindOfClass:MPChangePlaybackPositionCommandEvent.class]) {
      return MPRemoteCommandHandlerStatusNoSuchContent;
    }
    NSTimeInterval pos = ((MPChangePlaybackPositionCommandEvent *)event).positionTime;
    s->_onSeekMs((NSInteger)llround(MAX(0.0, pos) * 1000.0));
    return MPRemoteCommandHandlerStatusSuccess;
  }];
}

- (void)bindOwner:(id)owner
           onPlay:(void (^)(void))onPlay
          onPause:(void (^)(void))onPause
         onToggle:(void (^)(void))onToggle
           onSkip:(void (^)(NSInteger seconds))onSkip
         onSeekMs:(void (^)(NSInteger ms))onSeekMs
{
  [self installCommandsIfNeeded];
  _owner = owner;
  _onPlay = [onPlay copy];
  _onPause = [onPause copy];
  _onToggle = [onToggle copy];
  _onSkip = [onSkip copy];
  _onSeekMs = [onSeekMs copy];
}

- (void)updateForOwner:(id)owner
                 title:(NSString *)title
       durationSeconds:(double)duration
        elapsedSeconds:(double)elapsed
                  rate:(double)rate
             isPlaying:(BOOL)isPlaying
{
  if (owner == nil || _owner != owner) return;
  NSMutableDictionary<NSString *, id> *info = [NSMutableDictionary new];
  info[MPMediaItemPropertyTitle] = title.length > 0 ? title : @"正在播放";
  if (isfinite(duration) && duration > 0) {
    info[MPMediaItemPropertyPlaybackDuration] = @(duration);
  }
  info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(MAX(0.0, elapsed));
  info[MPNowPlayingInfoPropertyPlaybackRate] = @(isPlaying ? MAX(0.1, rate) : 0.0);
  info[MPNowPlayingInfoPropertyDefaultPlaybackRate] = @1.0;
  MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = info;
}

- (void)clearForOwner:(id)owner
{
  if (_owner != nil && _owner != owner) return;
  _owner = nil;
  _onPlay = nil;
  _onPause = nil;
  _onToggle = nil;
  _onSkip = nil;
  _onSeekMs = nil;
  MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
}

@end

NS_ASSUME_NONNULL_END
