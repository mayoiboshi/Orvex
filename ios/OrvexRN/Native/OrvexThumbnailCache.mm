#import "OrvexThumbnailCache.h"
#import "OrvexFolderAccess.h"
#import "OrvexNativeCommon.h"
#import <AVFoundation/AVFoundation.h>
#import <CommonCrypto/CommonDigest.h>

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

@interface OrvexThumbnailCache ()
@property(nonatomic, strong) dispatch_queue_t queue;
@property(nonatomic, copy) NSString *directoryPath;
@property(nonatomic, copy) NSString *indexPath;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *> *index;
@property(nonatomic, assign) BOOL indexLoaded;
@property(nonatomic, assign) BOOL savePending;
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
  NSString *material = [NSString stringWithFormat:@"orvex-thumbnail-v2\n%@\n%@\n%llu\n%.6f",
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
    generator.maximumSize = CGSizeMake(1280, 720);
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
  rawThumbnailer.thumbnailWidth = 1280;
  rawThumbnailer.thumbnailHeight = 720;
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
