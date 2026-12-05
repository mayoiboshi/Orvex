#import "OrvexAudioExtractor.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <VLCKit/VLCKit.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static void OrvexWriteWAVHeader(uint8_t header[44], uint32_t pcmBytes)
{
  uint32_t chunkSize = 36u + pcmBytes;
  uint32_t sampleRate = 16000u;
  uint16_t numChannels = 1u;
  uint16_t bitsPerSample = 16u;
  uint32_t byteRate = sampleRate * numChannels * (bitsPerSample / 8u);
  uint16_t blockAlign = numChannels * (bitsPerSample / 8u);
  uint32_t fmtSize = 16u;
  uint16_t audioFormat = 1u;

  memcpy(header + 0, "RIFF", 4);
  memcpy(header + 4, &chunkSize, 4);
  memcpy(header + 8, "WAVE", 4);
  memcpy(header + 12, "fmt ", 4);
  memcpy(header + 16, &fmtSize, 4);
  memcpy(header + 20, &audioFormat, 2);
  memcpy(header + 22, &numChannels, 2);
  memcpy(header + 24, &sampleRate, 4);
  memcpy(header + 28, &byteRate, 4);
  memcpy(header + 32, &blockAlign, 2);
  memcpy(header + 34, &bitsPerSample, 2);
  memcpy(header + 36, "data", 4);
  memcpy(header + 40, &pcmBytes, 4);
}

static NSInteger OrvexParseAudioTrackIndex(NSString * _Nullable audioTrackId)
{
  if (![audioTrackId hasPrefix:@"idx:"]) return -1;
  NSString *suffix = [audioTrackId substringFromIndex:4];
  if (suffix.length == 0 ||
      [suffix rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound) {
    return -1;
  }
  return suffix.integerValue;
}

static NSError *OrvexAudioExtractError(NSInteger code, NSString *message)
{
  return [NSError errorWithDomain:@"OrvexAudioExtractor"
                             code:code
                         userInfo:@{NSLocalizedDescriptionKey: message ?: @"音频提取失败"}];
}

@interface OrvexVLCAudioExtractDelegate : NSObject <VLCMediaPlayerDelegate>
@property (nonatomic, strong) NSCondition *condition;
@property (nonatomic) BOOL finished;
@property (nonatomic) BOOL failed;
@property (nonatomic) double durationMs;
@property (nonatomic) CFTimeInterval lastActivityAt;
@property (nonatomic, copy, nullable) void (^progressHandler)(double progress);
@end

@implementation OrvexVLCAudioExtractDelegate

- (instancetype)init
{
  if (self = [super init]) {
    _condition = [NSCondition new];
    _lastActivityAt = CACurrentMediaTime();
  }
  return self;
}

- (void)mediaPlayer:(VLCMediaPlayer *)player stoppingMedia:(VLCMedia *)media reason:(VLCMediaPlayerStoppingReason)reason
{
  (void)player;
  (void)media;
  [_condition lock];
  _finished = YES;
  if (reason == VLCMediaPlayerStoppingReasonError) {
    _failed = YES;
  }
  [_condition broadcast];
  [_condition unlock];
}

- (void)mediaPlayerStateChanged:(VLCMediaPlayerState)newState
{
  [_condition lock];
  _lastActivityAt = CACurrentMediaTime();
  if (newState == VLCMediaPlayerStateError) {
    _failed = YES;
    _finished = YES;
    [_condition broadcast];
  } else if (newState == VLCMediaPlayerStateStopped) {
    _finished = YES;
    [_condition broadcast];
  }
  [_condition unlock];
}

- (void)mediaPlayerLengthChanged:(int64_t)length
{
  [_condition lock];
  if (length > 0) {
    _durationMs = (double)length;
  }
  _lastActivityAt = CACurrentMediaTime();
  [_condition unlock];
}

- (void)mediaPlayerTimeChanged:(NSNotification *)aNotification
{
  VLCMediaPlayer *player = [aNotification.object isKindOfClass:VLCMediaPlayer.class]
      ? (VLCMediaPlayer *)aNotification.object : nil;
  double curMs = player ? (double)player.time.intValue : 0.0;
  double durMs = 0.0;
  void (^cb)(double) = nil;
  [_condition lock];
  _lastActivityAt = CACurrentMediaTime();
  if (_durationMs <= 0 && player.media.length.intValue > 0) {
    _durationMs = (double)player.media.length.intValue;
  }
  durMs = _durationMs;
  cb = _progressHandler;
  [_condition unlock];
  if (cb && durMs > 0) {
    double fraction = MAX(0.0, MIN(1.0, curMs / durMs));
    cb(fraction);
  }
}

@end

@implementation OrvexAudioExtractor

+ (nullable NSURL *)tryExtractWithAVFoundationFromURL:(NSURL *)videoURL
                                         destination:(NSURL *)wavURL
                                        audioTrackId:(nullable NSString *)audioTrackId
                                         isCancelled:(BOOL (^)(void))isCancelled
                                            progress:(void (^ _Nullable)(double progress))progress
{
  AVURLAsset *asset = [AVURLAsset URLAssetWithURL:videoURL options:nil];
  if (asset == nil) return nil;

  dispatch_semaphore_t tracksSem = dispatch_semaphore_create(0);
  __block NSArray<AVAssetTrack *> *audioTracks = nil;
  [asset loadTracksWithMediaType:AVMediaTypeAudio completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError * _Nullable err) {
    (void)err;
    audioTracks = tracks;
    dispatch_semaphore_signal(tracksSem);
  }];
  dispatch_semaphore_wait(tracksSem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)));
  if (audioTracks.count == 0) {
    return nil;
  }
  NSInteger requestedIndex = OrvexParseAudioTrackIndex(audioTrackId);
  NSArray<AVAssetTrack *> *selectedTracks = nil;
  if (requestedIndex >= 0 && (NSUInteger)requestedIndex < audioTracks.count) {
    selectedTracks = @[audioTracks[(NSUInteger)requestedIndex]];
  } else if (audioTrackId.length == 0 && audioTracks.count == 1) {
    selectedTracks = audioTracks;
  } else {
    return nil;
  }

  CMTime assetDuration = asset.duration;
  double totalSeconds = CMTIME_IS_NUMERIC(assetDuration) ? CMTimeGetSeconds(assetDuration) : 0.0;

  NSError *readerError = nil;
  AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&readerError];
  if (reader == nil || readerError != nil) return nil;

  NSDictionary *settings = @{
    AVFormatIDKey: @(kAudioFormatLinearPCM),
    AVSampleRateKey: @16000,
    AVNumberOfChannelsKey: @1,
    AVLinearPCMBitDepthKey: @16,
    AVLinearPCMIsFloatKey: @NO,
    AVLinearPCMIsBigEndianKey: @NO,
    AVLinearPCMIsNonInterleaved: @NO,
  };
  AVAssetReaderAudioMixOutput *output = [AVAssetReaderAudioMixOutput assetReaderAudioMixOutputWithAudioTracks:selectedTracks audioSettings:settings];
  output.alwaysCopiesSampleData = NO;
  if (![reader canAddOutput:output]) return nil;
  [reader addOutput:output];
  if (![reader startReading]) return nil;

  FILE *fp = fopen(wavURL.fileSystemRepresentation, "wb");
  if (!fp) {
    [reader cancelReading];
    return nil;
  }

  uint8_t header[44] = {0};
  fwrite(header, 1, sizeof(header), fp);

  uint64_t totalPcmBytes = 0;
  BOOL cancelled = NO;
  BOOL failed = NO;

  while (reader.status == AVAssetReaderStatusReading) {
    if (isCancelled && isCancelled()) {
      cancelled = YES;
      break;
    }
    CMSampleBufferRef sample = [output copyNextSampleBuffer];
    if (!sample) break;

    CMTime pts = CMSampleBufferGetPresentationTimeStamp(sample);
    CMBlockBufferRef blockBuffer = CMSampleBufferGetDataBuffer(sample);
    if (blockBuffer) {
      size_t len = CMBlockBufferGetDataLength(blockBuffer);
      if (len > 0) {
        size_t offset = 0;
        while (offset < len) {
          char *dataPtr = NULL;
          size_t chunkLen = 0;
          OSStatus st = CMBlockBufferGetDataPointer(blockBuffer, offset, &chunkLen, NULL, &dataPtr);
          if (st != noErr || dataPtr == NULL || chunkLen == 0) {
            failed = YES;
            break;
          }
          if (fwrite(dataPtr, 1, chunkLen, fp) != chunkLen) {
            failed = YES;
            break;
          }
          totalPcmBytes += chunkLen;
          offset += chunkLen;
        }
      }
    }
    if (progress && totalSeconds > 0 && CMTIME_IS_NUMERIC(pts)) {
      double sec = CMTimeGetSeconds(pts);
      progress(MAX(0.0, MIN(1.0, sec / totalSeconds)));
    }
    CFRelease(sample);
    if (failed) break;
  }

  if (cancelled || failed || reader.status != AVAssetReaderStatusCompleted || totalPcmBytes == 0 || totalPcmBytes > UINT32_MAX - 36u) {
    [reader cancelReading];
    fclose(fp);
    [NSFileManager.defaultManager removeItemAtURL:wavURL error:nil];
    return nil;
  }

  OrvexWriteWAVHeader(header, (uint32_t)totalPcmBytes);
  fseek(fp, 0, SEEK_SET);
  fwrite(header, 1, sizeof(header), fp);
  fclose(fp);
  if (progress) progress(1.0);
  return wavURL;
}

+ (nullable NSURL *)extractWithVLCFromVideoURL:(NSURL *)videoURL
                                   destination:(NSURL *)wavURL
                                  audioTrackId:(nullable NSString *)audioTrackId
                                   isCancelled:(BOOL (^)(void))isCancelled
                                      progress:(void (^ _Nullable)(double progress))progress
                                         error:(NSError **)error
{
  VLCMedia *media = [VLCMedia mediaWithURL:videoURL];
  if (!media) {
    if (error) *error = OrvexAudioExtractError(1, @"无法打开视频文件");
    return nil;
  }
  NSString *sout = [NSString stringWithFormat:@"#transcode{acodec=s16l,channels=1,samplerate=16000}:std{access=file,mux=wav,dst=%@}", wavURL.path];
  [media addOption:@":no-video"];
  [media addOption:@":no-spu"];
  [media addOption:@":no-sout-video"];
  [media addOption:@":no-sout-spu"];
  NSInteger requestedIndex = OrvexParseAudioTrackIndex(audioTrackId);
  if (requestedIndex >= 0) {
    [media addOption:[NSString stringWithFormat:@":audio-track=%ld", (long)requestedIndex]];
  } else if (audioTrackId.length > 0 &&
             [audioTrackId rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) {
    [media addOption:[@":audio-track-id=" stringByAppendingString:audioTrackId]];
  }
  [media addOption:[@":sout=" stringByAppendingString:sout]];

  OrvexVLCAudioExtractDelegate *delegate = [OrvexVLCAudioExtractDelegate new];
  delegate.progressHandler = progress;

  __block VLCMediaPlayer *extractorPlayer = nil;
  dispatch_sync(dispatch_get_main_queue(), ^{
    extractorPlayer = [VLCMediaPlayer new];
    extractorPlayer.delegate = delegate;
    extractorPlayer.media = media;
    [extractorPlayer play];
  });

  CFTimeInterval startedAt = CACurrentMediaTime();
  BOOL cancelled = NO;
  BOOL timedOut = NO;
  BOOL failed = NO;

  [delegate.condition lock];
  while (!delegate.finished) {
    if (isCancelled && isCancelled()) {
      cancelled = YES;
      break;
    }
    CFTimeInterval now = CACurrentMediaTime();
    if (now - startedAt > 600.0 || now - delegate.lastActivityAt > 45.0) {
      timedOut = YES;
      break;
    }
    [delegate.condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
  }
  failed = delegate.failed;
  [delegate.condition unlock];

  dispatch_sync(dispatch_get_main_queue(), ^{
    [extractorPlayer stop];
    extractorPlayer.delegate = nil;
    extractorPlayer.media = nil;
    extractorPlayer = nil;
  });

  if (cancelled) {
    [NSFileManager.defaultManager removeItemAtURL:wavURL error:nil];
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
    return nil;
  }
  if (timedOut || failed) {
    [NSFileManager.defaultManager removeItemAtURL:wavURL error:nil];
    if (error) *error = OrvexAudioExtractError(2, timedOut ? @"提取音轨超时" : @"VLC 解码音轨失败");
    return nil;
  }

  NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:wavURL.path error:nil];
  unsigned long long fileSize = [attrs[NSFileSize] unsignedLongLongValue];
  if (fileSize <= 44ULL) {
    [NSFileManager.defaultManager removeItemAtURL:wavURL error:nil];
    if (error) *error = OrvexAudioExtractError(3, @"未检测到可用音频内容");
    return nil;
  }
  if (progress) progress(1.0);
  return wavURL;
}

+ (nullable NSURL *)extract16kMonoWAVFromVideoURL:(NSURL *)videoURL
                                     audioTrackId:(nullable NSString *)audioTrackId
                                      isCancelled:(BOOL (^)(void))isCancelled
                                         progress:(void (^ _Nullable)(double progress))progress
                                            error:(NSError **)error
{
  if (!videoURL.isFileURL) {
    if (error) *error = OrvexAudioExtractError(4, @"仅支持本地视频文件生成 AI 字幕");
    return nil;
  }

  BOOL accessGranted = [videoURL startAccessingSecurityScopedResource];
  @try {
    NSString *tempDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"OrvexAIAudio"];
    [NSFileManager.defaultManager createDirectoryAtPath:tempDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *tempName = [NSString stringWithFormat:@"orvex-ai-audio-%@.wav", NSUUID.UUID.UUIDString.lowercaseString];
    NSURL *wavURL = [NSURL fileURLWithPath:[tempDir stringByAppendingPathComponent:tempName]];
    [NSFileManager.defaultManager removeItemAtURL:wavURL error:nil];

    NSURL *fast = [self tryExtractWithAVFoundationFromURL:videoURL
                                              destination:wavURL
                                             audioTrackId:audioTrackId
                                              isCancelled:isCancelled
                                                 progress:progress];
    if (fast != nil) return fast;
    if (isCancelled && isCancelled()) {
      if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
      return nil;
    }

    return [self extractWithVLCFromVideoURL:videoURL
                                destination:wavURL
                               audioTrackId:audioTrackId
                                isCancelled:isCancelled
                                   progress:progress
                                      error:error];
  } @finally {
    if (accessGranted) {
      [videoURL stopAccessingSecurityScopedResource];
    }
  }
}

@end
