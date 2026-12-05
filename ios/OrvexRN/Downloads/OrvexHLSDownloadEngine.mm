#import "OrvexHLSDownloadEngine.h"
#import "OrvexDiskTruthStore.h"
#import <CommonCrypto/CommonCryptor.h>
#include <fcntl.h>
#include <unistd.h>

static const NSInteger kOrvexHLSMaxConcurrency = 6;
static const NSInteger kOrvexHLSMaxRetries = 3;

static BOOL OrvexHLSSameOrigin(NSString * _Nullable a, NSString * _Nullable b)
{
  NSURL *ua = [NSURL URLWithString:a ?: @""];
  NSURL *ub = [NSURL URLWithString:b ?: @""];
  if (!ua.scheme || !ub.scheme || !ua.host || !ub.host) return NO;
  if (![ua.scheme.lowercaseString isEqualToString:ub.scheme.lowercaseString]) return NO;
  if (![ua.host.lowercaseString isEqualToString:ub.host.lowercaseString]) return NO;
  NSInteger pa = ua.port ? ua.port.integerValue : ([ua.scheme.lowercaseString isEqualToString:@"https"] ? 443 : 80);
  NSInteger pb = ub.port ? ub.port.integerValue : ([ub.scheme.lowercaseString isEqualToString:@"https"] ? 443 : 80);
  return pa == pb;
}

static BOOL OrvexHLSIsSensitiveHeader(NSString *lowerKey)
{
  return [lowerKey isEqualToString:@"authorization"] ||
      [lowerKey isEqualToString:@"proxy-authorization"] ||
      [lowerKey isEqualToString:@"cookie"] ||
      [lowerKey isEqualToString:@"x-api-key"] ||
      [lowerKey isEqualToString:@"x-auth-token"] ||
      [lowerKey isEqualToString:@"token"];
}

static void OrvexHLSApplyHeaders(NSMutableURLRequest *req,
                                 NSDictionary<NSString *, NSString *> * _Nullable headers,
                                 BOOL sameOrigin)
{
  if (headers.count > 0) {
    [headers enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *val, BOOL * __unused stop) {
      if (![key isKindOfClass:NSString.class] || ![val isKindOfClass:NSString.class]) return;
      NSString *lower = key.lowercaseString;
      if ([lower isEqualToString:@"accept-encoding"] || [lower isEqualToString:@"host"] || [lower isEqualToString:@"content-length"]) return;
      if (!sameOrigin && OrvexHLSIsSensitiveHeader(lower)) return;
      if (key.length > 0 && val.length > 0) [req setValue:val forHTTPHeaderField:key];
    }];
  }
  [req setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
}

static NSDictionary<NSString *, NSString *> *OrvexHLSParseAttributeList(NSString *raw)
{
  NSMutableDictionary<NSString *, NSString *> *dict = [NSMutableDictionary new];
  NSScanner *scanner = [NSScanner scannerWithString:raw ?: @""];
  scanner.charactersToBeSkipped = nil;
  NSCharacterSet *ws = NSCharacterSet.whitespaceAndNewlineCharacterSet;

  while (!scanner.isAtEnd) {
    [scanner scanCharactersFromSet:ws intoString:nil];
    NSString *key = nil;
    if (![scanner scanUpToString:@"=" intoString:&key]) break;
    key = [key stringByTrimmingCharactersInSet:ws].uppercaseString;
    if (![scanner scanString:@"=" intoString:nil]) break;

    NSString *val = @"";
    if ([scanner scanString:@"\"" intoString:nil]) {
      [scanner scanUpToString:@"\"" intoString:&val];
      [scanner scanString:@"\"" intoString:nil];
      [scanner scanUpToString:@"," intoString:nil];
      [scanner scanString:@"," intoString:nil];
    } else {
      [scanner scanUpToString:@"," intoString:&val];
      [scanner scanString:@"," intoString:nil];
      val = [val stringByTrimmingCharactersInSet:ws];
    }
    if (key.length > 0) dict[key] = val ?: @"";
  }
  return dict;
}

static BOOL OrvexHLSParseHexIV(NSString *hexRaw, uint8_t outIV[16])
{
  NSString *clean = hexRaw.lowercaseString;
  if ([clean hasPrefix:@"0x"]) clean = [clean substringFromIndex:2];
  if (clean.length == 0 || clean.length > 32) return NO;
  while (clean.length < 32) clean = [@"0" stringByAppendingString:clean];
  for (int i = 0; i < 16; i++) {
    unsigned int byteVal = 0;
    NSScanner *sc = [NSScanner scannerWithString:[clean substringWithRange:NSMakeRange(i * 2, 2)]];
    if (![sc scanHexInt:&byteVal]) return NO;
    outIV[i] = (uint8_t)byteVal;
  }
  return YES;
}

static void OrvexHLSSequenceIV(uint64_t seq, uint8_t outIV[16])
{
  memset(outIV, 0, 16);
  for (int i = 0; i < 8; i++) {
    outIV[15 - i] = (uint8_t)((seq >> (i * 8)) & 0xFF);
  }
}

@interface OrvexHLSSegmentItem : NSObject
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, copy) NSString *urlString;
@property (nonatomic, assign) uint64_t sequenceNumber;
@property (nonatomic, assign) BOOL hasByteRange;
@property (nonatomic, assign) int64_t rangeLength;
@property (nonatomic, assign) int64_t rangeOffset;
@property (nonatomic, copy, nullable) NSString *keyMethod;
@property (nonatomic, copy, nullable) NSString *keyURI;
@property (nonatomic, copy, nullable) NSString *keyIVHex;
@property (nonatomic, assign) NSInteger retries;
@property (nonatomic, assign) BOOL completed;
@property (nonatomic, assign) BOOL inFlight;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *activeTask;
@end

@implementation OrvexHLSSegmentItem
@end

@interface OrvexHLSTransferState : NSObject
@property (nonatomic, copy) NSString *taskId;
@property (nonatomic, copy) NSString *sourceURI;
@property (nonatomic, copy) NSString *finalPath;
@property (nonatomic, copy) NSString *partDirPath;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSString *> *headers;
@property (nonatomic, copy, nullable) NSString *mediaPlaylistURL;
@property (nonatomic, copy, nullable) NSString *fmp4InitURL;
@property (nonatomic, assign) BOOL hasInitMap;
@property (nonatomic, assign) BOOL initMapCompleted;
@property (nonatomic, strong) NSMutableArray<OrvexHLSSegmentItem *> *segments;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *completedIndices;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSData *> *keyCache;
@property (nonatomic, strong) NSMutableSet<NSURLSessionTask *> *miscTasks;
@property (nonatomic, assign) int64_t downloadedBytes;
@property (nonatomic, assign) int64_t totalEstimatedBytes;
@property (nonatomic, assign) NSInteger activeCount;
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL finished;
@property (nonatomic, assign) BOOL assembling;
@property (nonatomic, assign) CFAbsoluteTime lastRateAt;
@property (nonatomic, assign) int64_t lastRateBytes;
@property (nonatomic, assign) int64_t currentRateBps;
@end

@implementation OrvexHLSTransferState
- (instancetype)init
{
  if (self = [super init]) {
    _segments = [NSMutableArray new];
    _completedIndices = [NSMutableSet new];
    _keyCache = [NSMutableDictionary new];
    _miscTasks = [NSMutableSet new];
  }
  return self;
}
@end

@implementation OrvexHLSDownloadEngine {
  dispatch_queue_t _hlsQueue;
  NSURLSession *_session;
  NSMutableDictionary<NSString *, OrvexHLSTransferState *> *_transfersByTaskId;
  int64_t _downloadLimitBps;
}

- (NSString *)engineIdentifier { return @"local-hls"; }
- (OrvexDownloadEngineKind)engineKind { return OrvexDownloadEngineKindLocalHLS; }

- (instancetype)init
{
  if (self = [super init]) {
    _hlsQueue = dispatch_queue_create("dev.orvex.downloads.hls", DISPATCH_QUEUE_SERIAL);
    _transfersByTaskId = [NSMutableDictionary new];
  }
  return self;
}

- (void)dealloc
{
  [self stop];
}

- (void)ensureSessionLocked
{
  if (_session != nil) return;
  NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
  cfg.HTTPMaximumConnectionsPerHost = 12;
  cfg.timeoutIntervalForRequest = 25.0;
  _session = [NSURLSession sessionWithConfiguration:cfg];
}

- (void)start
{
  dispatch_async(_hlsQueue, ^{
    [self ensureSessionLocked];
  });
}

- (void)stop
{
  dispatch_sync(_hlsQueue, ^{
    for (OrvexHLSTransferState *t in self->_transfersByTaskId.allValues) {
      [self cancelTransferTasksLocked:t];
      [self persistManifestForTransfer:t];
    }
    [self->_transfersByTaskId removeAllObjects];
    [self->_session invalidateAndCancel];
    self->_session = nil;
  });
}

- (void)setDownloadLimitBps:(int64_t)downloadBps uploadLimitBps:(int64_t) __unused uploadBps
{
  dispatch_async(_hlsQueue, ^{
    self->_downloadLimitBps = MAX(0, downloadBps);
  });
}

- (void)reopenNetworkSockets {}

- (void)saveAllResumeData
{
  dispatch_async(_hlsQueue, ^{
    for (OrvexHLSTransferState *t in self->_transfersByTaskId.allValues) {
      [self persistManifestForTransfer:t];
    }
  });
}

- (NSString *)manifestPathForTransfer:(OrvexHLSTransferState *)t
{
  return [t.partDirPath stringByAppendingPathComponent:@"manifest.json"];
}

- (NSString *)segmentFilePathForTransfer:(OrvexHLSTransferState *)t index:(NSInteger)idx
{
  return [t.partDirPath stringByAppendingPathComponent:[NSString stringWithFormat:@"seg_%06ld.bin", (long)idx]];
}

- (void)persistManifestForTransfer:(OrvexHLSTransferState *)t
{
  if (t.partDirPath.length == 0) return;
  [NSFileManager.defaultManager createDirectoryAtPath:t.partDirPath withIntermediateDirectories:YES attributes:nil error:nil];
  NSMutableArray<NSNumber *> *doneArr = [NSMutableArray arrayWithCapacity:t.completedIndices.count];
  for (NSNumber *n in t.completedIndices) [doneArr addObject:n];
  NSMutableDictionary *dict = [@{
    @"sourceURI": t.sourceURI ?: @"",
    @"mediaPlaylistURL": t.mediaPlaylistURL ?: @"",
    @"hasInitMap": @(t.hasInitMap),
    @"initMapCompleted": @(t.initMapCompleted),
    @"totalSegments": @(t.segments.count),
    @"downloadedBytes": @(t.downloadedBytes),
    @"completedIndices": doneArr,
  } mutableCopy];
  if (t.fmp4InitURL.length > 0) dict[@"initMapURL"] = t.fmp4InitURL;
  if (t.headers.count > 0) dict[@"headers"] = t.headers;
  NSData *json = [NSJSONSerialization dataWithJSONObject:dict options:0 error:nil];
  if (json.length > 0) [json writeToFile:[self manifestPathForTransfer:t] atomically:YES];
}

- (void)cancelTransferTasksLocked:(OrvexHLSTransferState *)t
{
  t.cancelled = YES;
  for (NSURLSessionTask *mt in [t.miscTasks copy]) [mt cancel];
  [t.miscTasks removeAllObjects];
  for (OrvexHLSSegmentItem *seg in t.segments) {
    seg.inFlight = NO;
    [seg.activeTask cancel];
    seg.activeTask = nil;
  }
  t.activeCount = 0;
}

- (void)failTransferLocked:(OrvexHLSTransferState *)t state:(OrvexDownloadState)state error:(NSString *)msg
{
  if (t.finished) return;
  [self cancelTransferTasksLocked:t];
  [self persistManifestForTransfer:t];
  [_transfersByTaskId removeObjectForKey:t.taskId];
  [self.delegate hlsEngineTask:t.taskId
                  updatedState:state
               downloadedBytes:t.downloadedBytes
                    totalBytes:t.totalEstimatedBytes
               downloadRateBps:0
             completedSegments:(NSInteger)t.completedIndices.count
                 totalSegments:(NSInteger)t.segments.count
                activeSegments:0
                  errorMessage:msg];
}

- (void)emitProgressLocked:(OrvexHLSTransferState *)t force:(BOOL)force
{
  CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
  CFTimeInterval dt = now - t.lastRateAt;
  if (!force && dt < 0.75) return;
  if (dt > 0.1) {
    t.currentRateBps = (int64_t)((double)MAX(0, t.downloadedBytes - t.lastRateBytes) / dt);
    t.lastRateAt = now;
    t.lastRateBytes = t.downloadedBytes;
  }
  NSInteger doneCount = (NSInteger)t.completedIndices.count;
  NSInteger totalCount = (NSInteger)t.segments.count;
  if (doneCount > 0 && totalCount > 0) {
    t.totalEstimatedBytes = (int64_t)(((double)t.downloadedBytes / (double)doneCount) * (double)totalCount);
  }
  [self persistManifestForTransfer:t];
  [self.delegate hlsEngineTask:t.taskId
                  updatedState:OrvexDownloadStateDownloading
               downloadedBytes:t.downloadedBytes
                    totalBytes:t.totalEstimatedBytes
               downloadRateBps:t.currentRateBps
             completedSegments:doneCount
                 totalSegments:totalCount
                activeSegments:t.activeCount
                  errorMessage:nil];
}

- (void)fetchURLString:(NSString *)urlString
           forTransfer:(OrvexHLSTransferState *)t
            byteLength:(int64_t)byteLen
            byteOffset:(int64_t)byteOff
          hasByteRange:(BOOL)hasRange
            completion:(void (^)(NSData * _Nullable data, NSInteger statusCode, NSError * _Nullable err))completion
{
  NSURL *url = [NSURL URLWithString:urlString ?: @""];
  if (!url) {
    dispatch_async(_hlsQueue, ^{
      completion(nil, 0, [NSError errorWithDomain:@"OrvexHLS" code:1 userInfo:@{NSLocalizedDescriptionKey: @"无效分片地址"}]);
    });
    return;
  }
  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                 timeoutInterval:25.0];
  BOOL sameOrigin = OrvexHLSSameOrigin(t.sourceURI, urlString);
  OrvexHLSApplyHeaders(req, t.headers, sameOrigin);
  if (hasRange && byteLen > 0) {
    [req setValue:[NSString stringWithFormat:@"bytes=%lld-%lld", byteOff, byteOff + byteLen - 1] forHTTPHeaderField:@"Range"];
  }
  __block NSURLSessionDataTask *task = nil;
  task = [_session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
    dispatch_async(self->_hlsQueue, ^{
      [t.miscTasks removeObject:task];
      NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
      completion(data, http ? http.statusCode : 0, error);
    });
  }];
  [t.miscTasks addObject:task];
  [task resume];
}

- (void)handlePlaylistText:(NSString *)text baseURL:(NSURL *)baseURL forTransfer:(OrvexHLSTransferState *)t
{
  NSArray<NSString *> *lines = [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
  NSString *bestVariantURL = nil;
  double bestBandwidth = -1;
  BOOL nextIsVariant = NO;
  double pendingBW = 0;

  for (NSString *rawLine in lines) {
    NSString *line = [rawLine stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (line.length == 0) continue;
    if ([line hasPrefix:@"#EXT-X-STREAM-INF:"]) {
      NSDictionary *attrs = OrvexHLSParseAttributeList([line substringFromIndex:18]);
      pendingBW = [attrs[@"BANDWIDTH"] doubleValue];
      nextIsVariant = YES;
    } else if (nextIsVariant && ![line hasPrefix:@"#"]) {
      nextIsVariant = NO;
      NSURL *resolved = [NSURL URLWithString:line relativeToURL:baseURL].absoluteURL;
      if (resolved && pendingBW >= bestBandwidth) {
        bestBandwidth = pendingBW;
        bestVariantURL = resolved.absoluteString;
      }
    }
  }

  if (bestVariantURL.length > 0) {
    t.mediaPlaylistURL = bestVariantURL;
    [self fetchURLString:bestVariantURL forTransfer:t byteLength:0 byteOffset:0 hasByteRange:NO
              completion:^(NSData *data, NSInteger status, NSError *err) {
      if (t.cancelled || t.finished) return;
      if (status == 403 || status == 410) {
        [self failTransferLocked:t state:OrvexDownloadStateExpired error:@"HLS 播放列表已过期（HTTP 403/410），等待 Relink"];
        return;
      }
      if (err || data.length == 0 || status < 200 || status >= 300) {
        [self failTransferLocked:t state:OrvexDownloadStateError error:(err.localizedDescription ?: @"无法获取媒体播放列表")];
        return;
      }
      NSString *subText = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
      [self parseMediaPlaylistText:subText baseURL:[NSURL URLWithString:bestVariantURL] forTransfer:t];
    }];
    return;
  }

  t.mediaPlaylistURL = baseURL.absoluteString;
  [self parseMediaPlaylistText:text baseURL:baseURL forTransfer:t];
}

- (void)parseMediaPlaylistText:(NSString *)text baseURL:(NSURL *)baseURL forTransfer:(OrvexHLSTransferState *)t
{
  NSArray<NSString *> *lines = [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
  uint64_t mediaSeq = 0;
  NSString *curMethod = nil;
  NSString *curKeyURI = nil;
  NSString *curKeyIV = nil;
  BOOL nextIsSegment = NO;
  BOOL hasByteRange = NO;
  int64_t brLen = 0;
  int64_t brOff = 0;
  int64_t rollingOff = 0;

  [t.segments removeAllObjects];

  for (NSString *rawLine in lines) {
    NSString *line = [rawLine stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (line.length == 0) continue;
    if ([line hasPrefix:@"#EXT-X-MEDIA-SEQUENCE:"]) {
      mediaSeq = (uint64_t)[[line substringFromIndex:22] longLongValue];
    } else if ([line hasPrefix:@"#EXT-X-KEY:"]) {
      NSDictionary<NSString *, NSString *> *attrs = OrvexHLSParseAttributeList([line substringFromIndex:11]);
      NSString *method = [attrs[@"METHOD"] uppercaseString] ?: @"NONE";
      if ([method isEqualToString:@"NONE"]) {
        curMethod = nil; curKeyURI = nil; curKeyIV = nil;
      } else if ([method isEqualToString:@"AES-128"]) {
        curMethod = method;
        NSString *rawURI = attrs[@"URI"];
        NSURL *kURL = rawURI.length > 0 ? [NSURL URLWithString:rawURI relativeToURL:baseURL].absoluteURL : nil;
        if (kURL.absoluteString.length == 0) {
          [self failTransferLocked:t state:OrvexDownloadStateError error:@"HLS AES-128 密钥地址无效或缺失"];
          return;
        }
        curKeyURI = kURL.absoluteString;
        curKeyIV = attrs[@"IV"];
      } else {
        [self failTransferLocked:t state:OrvexDownloadStateError error:[NSString stringWithFormat:@"不支持的 HLS 加密方式（%@ / DRM）", method]];
        return;
      }
    } else if ([line hasPrefix:@"#EXT-X-MAP:"]) {
      NSDictionary<NSString *, NSString *> *attrs = OrvexHLSParseAttributeList([line substringFromIndex:11]);
      NSString *rawMap = attrs[@"URI"];
      if (rawMap.length > 0) {
        NSURL *mURL = [NSURL URLWithString:rawMap relativeToURL:baseURL].absoluteURL;
        t.hasInitMap = YES;
        t.fmp4InitURL = mURL.absoluteString;
      }
    } else if ([line hasPrefix:@"#EXT-X-BYTERANGE:"]) {
      NSString *spec = [line substringFromIndex:17];
      NSArray<NSString *> *parts = [spec componentsSeparatedByString:@"@"];
      brLen = [parts.firstObject longLongValue];
      brOff = parts.count > 1 ? [parts[1] longLongValue] : rollingOff;
      rollingOff = brOff + brLen;
      hasByteRange = (brLen > 0);
    } else if ([line hasPrefix:@"#EXTINF:"]) {
      nextIsSegment = YES;
    } else if (![line hasPrefix:@"#"] && nextIsSegment) {
      nextIsSegment = NO;
      NSURL *segURL = [NSURL URLWithString:line relativeToURL:baseURL].absoluteURL;
      if (!segURL) continue;
      NSInteger idx = (NSInteger)t.segments.count;
      OrvexHLSSegmentItem *seg = [OrvexHLSSegmentItem new];
      seg.index = idx;
      seg.urlString = segURL.absoluteString;
      seg.sequenceNumber = mediaSeq + (uint64_t)idx;
      seg.hasByteRange = hasByteRange;
      seg.rangeLength = brLen;
      seg.rangeOffset = brOff;
      seg.keyMethod = curMethod;
      seg.keyURI = curKeyURI;
      seg.keyIVHex = curKeyIV;
      NSString *segPath = [self segmentFilePathForTransfer:t index:idx];
      if ([t.completedIndices containsObject:@(idx)] && [NSFileManager.defaultManager fileExistsAtPath:segPath]) {
        seg.completed = YES;
      } else {
        [t.completedIndices removeObject:@(idx)];
      }
      [t.segments addObject:seg];
      hasByteRange = NO;
    }
  }

  if (t.segments.count == 0) {
    [self failTransferLocked:t state:OrvexDownloadStateError error:@"HLS 清单中没有可下载分片"];
    return;
  }

  [self persistManifestForTransfer:t];
  [self emitProgressLocked:t force:YES];

  if (t.hasInitMap && !t.initMapCompleted && t.fmp4InitURL.length > 0) {
    [self fetchURLString:t.fmp4InitURL forTransfer:t byteLength:0 byteOffset:0 hasByteRange:NO
              completion:^(NSData *data, NSInteger status, NSError *err) {
      if (t.cancelled || t.finished) return;
      if (err || data.length == 0 || status < 200 || status >= 300) {
        [self failTransferLocked:t state:OrvexDownloadStateError error:@"无法下载 fMP4 初始化分片"];
        return;
      }
      NSString *initPath = [t.partDirPath stringByAppendingPathComponent:@"init.bin"];
      [data writeToFile:initPath atomically:YES];
      t.initMapCompleted = YES;
      t.downloadedBytes += (int64_t)data.length;
      [self scheduleNextSegmentsLocked:t];
    }];
    return;
  }

  [self scheduleNextSegmentsLocked:t];
}

- (void)scheduleNextSegmentsLocked:(OrvexHLSTransferState *)t
{
  if (t.cancelled || t.finished || t.assembling) return;

  BOOL anyPending = NO;
  for (OrvexHLSSegmentItem *seg in t.segments) {
    if (!seg.completed) { anyPending = YES; break; }
  }
  if (!anyPending) {
    [self assembleTransferLocked:t];
    return;
  }

  for (OrvexHLSSegmentItem *seg in t.segments) {
    if (t.activeCount >= kOrvexHLSMaxConcurrency) break;
    if (seg.completed || seg.inFlight) continue;
    seg.inFlight = YES;
    t.activeCount += 1;
    [self downloadSegmentLocked:seg forTransfer:t];
  }
}

- (void)decryptAndSaveSegment:(OrvexHLSSegmentItem *)seg rawData:(NSData *)raw keyData:(NSData * _Nullable)keyData transfer:(OrvexHLSTransferState *)t
{
  NSData *payload = raw;
  if ([seg.keyMethod isEqualToString:@"AES-128"]) {
    if (keyData.length != kCCKeySizeAES128) {
      t.activeCount = MAX(0, t.activeCount - 1);
      seg.inFlight = NO;
      [self failTransferLocked:t state:OrvexDownloadStateError error:@"HLS 分片缺少有效的 AES-128 解密密钥"];
      return;
    }
    uint8_t iv[16];
    if (!(seg.keyIVHex.length > 0 && OrvexHLSParseHexIV(seg.keyIVHex, iv))) {
      OrvexHLSSequenceIV(seg.sequenceNumber, iv);
    }
    size_t bufSize = raw.length + kCCBlockSizeAES128;
    NSMutableData *decrypted = [NSMutableData dataWithLength:bufSize];
    size_t outLen = 0;
    CCCryptorStatus st = CCCrypt(kCCDecrypt,
                                 kCCAlgorithmAES,
                                 kCCOptionPKCS7Padding,
                                 keyData.bytes,
                                 kCCKeySizeAES128,
                                 iv,
                                 raw.bytes,
                                 raw.length,
                                 decrypted.mutableBytes,
                                 bufSize,
                                 &outLen);
    if (st != kCCSuccess) {
      [self failTransferLocked:t state:OrvexDownloadStateError error:@"HLS 分片 AES-128 解密失败"];
      return;
    }
    decrypted.length = outLen;
    payload = decrypted;
  }

  NSString *segPath = [self segmentFilePathForTransfer:t index:seg.index];
  if (![payload writeToFile:segPath atomically:YES]) {
    [self failTransferLocked:t state:OrvexDownloadStateError error:@"无法写入 HLS 本地分片"];
    return;
  }
  seg.completed = YES;
  seg.inFlight = NO;
  [t.completedIndices addObject:@(seg.index)];
  t.downloadedBytes += (int64_t)payload.length;
  t.activeCount = MAX(0, t.activeCount - 1);
  [self emitProgressLocked:t force:NO];
  if (_downloadLimitBps > 0 && t.currentRateBps > _downloadLimitBps) {
    __weak OrvexHLSDownloadEngine *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(35 * NSEC_PER_MSEC)), _hlsQueue, ^{
      OrvexHLSDownloadEngine *owner = weakSelf;
      if (owner && !t.cancelled && !t.finished) {
        [owner scheduleNextSegmentsLocked:t];
      }
    });
    return;
  }
  [self scheduleNextSegmentsLocked:t];
}

- (void)downloadSegmentLocked:(OrvexHLSSegmentItem *)seg forTransfer:(OrvexHLSTransferState *)t
{
  [self fetchURLString:seg.urlString
           forTransfer:t
            byteLength:seg.rangeLength
            byteOffset:seg.rangeOffset
          hasByteRange:seg.hasByteRange
            completion:^(NSData *data, NSInteger status, NSError *err) {
    if (t.cancelled || t.finished) return;
    if (status == 403 || status == 410) {
      t.activeCount = MAX(0, t.activeCount - 1);
      seg.inFlight = NO;
      [self failTransferLocked:t state:OrvexDownloadStateExpired error:@"HLS 分片链接已过期（HTTP 403/410）"];
      return;
    }
    if (err || data.length == 0 || status < 200 || status >= 300) {
      if (seg.retries < kOrvexHLSMaxRetries) {
        seg.retries += 1;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), self->_hlsQueue, ^{
          if (!t.cancelled && !t.finished) [self downloadSegmentLocked:seg forTransfer:t];
        });
        return;
      }
      t.activeCount = MAX(0, t.activeCount - 1);
      seg.inFlight = NO;
      [self failTransferLocked:t state:OrvexDownloadStateError error:(err.localizedDescription ?: @"HLS 分片下载失败")];
      return;
    }

    if ([seg.keyMethod isEqualToString:@"AES-128"]) {
      if (seg.keyURI.length == 0) {
        t.activeCount = MAX(0, t.activeCount - 1);
        seg.inFlight = NO;
        [self failTransferLocked:t state:OrvexDownloadStateError error:@"HLS 分片缺少 AES-128 密钥地址"];
        return;
      }
      NSData *cachedKey = t.keyCache[seg.keyURI];
      if (cachedKey.length == kCCKeySizeAES128) {
        [self decryptAndSaveSegment:seg rawData:data keyData:cachedKey transfer:t];
        return;
      }
      [self fetchURLString:seg.keyURI forTransfer:t byteLength:0 byteOffset:0 hasByteRange:NO
                completion:^(NSData *kData, NSInteger kStatus, NSError *kErr) {
        if (t.cancelled || t.finished) return;
        if (kErr || kData.length != kCCKeySizeAES128 || kStatus < 200 || kStatus >= 300) {
          t.activeCount = MAX(0, t.activeCount - 1);
          seg.inFlight = NO;
          [self failTransferLocked:t state:OrvexDownloadStateError error:@"无法获取有效的 AES-128 解密密钥"];
          return;
        }
        t.keyCache[seg.keyURI] = kData;
        [self decryptAndSaveSegment:seg rawData:data keyData:kData transfer:t];
      }];
      return;
    }

    [self decryptAndSaveSegment:seg rawData:data keyData:nil transfer:t];
  }];
}

- (void)assembleTransferLocked:(OrvexHLSTransferState *)t
{
  if (t.assembling || t.cancelled || t.finished) return;
  t.assembling = YES;

  int outFD = open(t.finalPath.fileSystemRepresentation, O_CREAT | O_WRONLY | O_TRUNC, 0644);
  if (outFD < 0) {
    t.assembling = NO;
    [self failTransferLocked:t state:OrvexDownloadStateError error:@"无法写入最终组装视频文件"];
    return;
  }

  BOOL (^appendFile)(NSString *) = ^BOOL(NSString *path) {
    int inFD = open(path.fileSystemRepresentation, O_RDONLY);
    if (inFD < 0) return NO;
    uint8_t buf[128 * 1024];
    BOOL ok = YES;
    for (;;) {
      ssize_t r = read(inFD, buf, sizeof(buf));
      if (r == 0) break;
      if (r < 0) { ok = NO; break; }
      ssize_t off = 0;
      while (off < r) {
        ssize_t w = write(outFD, buf + off, (size_t)(r - off));
        if (w <= 0) { ok = NO; break; }
        off += w;
      }
      if (!ok) break;
    }
    close(inFD);
    return ok;
  };

  if (t.hasInitMap) {
    NSString *initPath = [t.partDirPath stringByAppendingPathComponent:@"init.bin"];
    if ([NSFileManager.defaultManager fileExistsAtPath:initPath] && !appendFile(initPath)) {
      close(outFD);
      t.assembling = NO;
      [self failTransferLocked:t state:OrvexDownloadStateError error:@"组装 fMP4 初始化分片失败"];
      return;
    }
  }

  int64_t writtenBytes = 0;
  for (OrvexHLSSegmentItem *seg in t.segments) {
    NSString *segPath = [self segmentFilePathForTransfer:t index:seg.index];
    if (!appendFile(segPath)) {
      close(outFD);
      t.assembling = NO;
      [self failTransferLocked:t state:OrvexDownloadStateError error:@"组装 HLS 分片失败"];
      return;
    }
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:segPath error:nil];
    writtenBytes += [attrs[NSFileSize] longLongValue];
  }
  close(outFD);

  t.finished = YES;
  t.assembling = NO;
  [_transfersByTaskId removeObjectForKey:t.taskId];
  int64_t finalSize = MAX(writtenBytes, t.downloadedBytes);
  [self.delegate hlsEngineTask:t.taskId
                  updatedState:OrvexDownloadStateCompleted
               downloadedBytes:finalSize
                    totalBytes:finalSize
               downloadRateBps:0
             completedSegments:(NSInteger)t.segments.count
                 totalSegments:(NSInteger)t.segments.count
                activeSegments:0
                  errorMessage:nil];
}

- (BOOL)startOrResumeTask:(OrvexDownloadTaskRecord *)task
                    error:(NSError * _Nullable * _Nullable)outError
{
  NSURL *url = [NSURL URLWithString:task.sourceURI ?: @""];
  if (!url || (![url.scheme.lowercaseString isEqualToString:@"http"] &&
               ![url.scheme.lowercaseString isEqualToString:@"https"])) {
    if (outError) {
      *outError = [NSError errorWithDomain:@"OrvexHLS" code:2 userInfo:@{NSLocalizedDescriptionKey: @"无效的 .m3u8 下载地址"}];
    }
    return NO;
  }

  dispatch_async(_hlsQueue, ^{
    [self ensureSessionLocked];

    OrvexHLSTransferState *existing = self->_transfersByTaskId[task.taskId];
    if (existing) {
      [self cancelTransferTasksLocked:existing];
      [self->_transfersByTaskId removeObjectForKey:task.taskId];
    }

    OrvexHLSTransferState *t = [OrvexHLSTransferState new];
    t.taskId = task.taskId;
    t.sourceURI = task.sourceURI;
    t.finalPath = task.savePath;
    t.partDirPath = task.partPath.length > 0 ? task.partPath : [OrvexDiskTruthStore partPathForFinalPath:task.savePath];
    t.headers = task.headers;
    t.lastRateAt = CFAbsoluteTimeGetCurrent();

    [NSFileManager.defaultManager createDirectoryAtPath:t.partDirPath withIntermediateDirectories:YES attributes:nil error:nil];
    NSData *mData = [NSData dataWithContentsOfFile:[self manifestPathForTransfer:t]];
    if (mData.length > 0) {
      NSDictionary *saved = [NSJSONSerialization JSONObjectWithData:mData options:0 error:nil];
      if ([saved isKindOfClass:NSDictionary.class]) {
        t.hasInitMap = [saved[@"hasInitMap"] boolValue];
        t.initMapCompleted = [saved[@"initMapCompleted"] boolValue];
        t.downloadedBytes = [saved[@"downloadedBytes"] longLongValue];
        t.lastRateBytes = t.downloadedBytes;
        for (id n in ([saved[@"completedIndices"] isKindOfClass:NSArray.class] ? saved[@"completedIndices"] : @[])) {
          if ([n isKindOfClass:NSNumber.class]) [t.completedIndices addObject:n];
        }
        if (!t.headers && [saved[@"headers"] isKindOfClass:NSDictionary.class]) t.headers = saved[@"headers"];
      }
    }

    self->_transfersByTaskId[task.taskId] = t;
    [self.delegate hlsEngineTask:t.taskId
                    updatedState:OrvexDownloadStateDownloading
                 downloadedBytes:t.downloadedBytes
                      totalBytes:0
                 downloadRateBps:0
               completedSegments:(NSInteger)t.completedIndices.count
                   totalSegments:(NSInteger)task.totalSegments
                  activeSegments:0
                    errorMessage:nil];

    [self fetchURLString:task.sourceURI forTransfer:t byteLength:0 byteOffset:0 hasByteRange:NO
              completion:^(NSData *data, NSInteger status, NSError *err) {
      if (t.cancelled || t.finished) return;
      if (status == 403 || status == 410) {
        [self failTransferLocked:t state:OrvexDownloadStateExpired error:@"M3U8 地址已过期（HTTP 403/410）"];
        return;
      }
      if (err || data.length == 0 || status < 200 || status >= 300) {
        [self failTransferLocked:t state:OrvexDownloadStateError error:(err.localizedDescription ?: @"无法获取 .m3u8 播放列表")];
        return;
      }
      NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
      if (![text containsString:@"#EXTM3U"]) {
        [self failTransferLocked:t state:OrvexDownloadStateError error:@"目标返回内容不是有效的 HLS (.m3u8) 列表"];
        return;
      }
      [self handlePlaylistText:text baseURL:url forTransfer:t];
    }];
  });
  return YES;
}

- (BOOL)pauseTask:(NSString *)taskId
{
  dispatch_async(_hlsQueue, ^{
    OrvexHLSTransferState *t = self->_transfersByTaskId[taskId];
    if (!t) return;
    [self cancelTransferTasksLocked:t];
    [self persistManifestForTransfer:t];
    [self->_transfersByTaskId removeObjectForKey:taskId];
    [self.delegate hlsEngineTask:taskId
                    updatedState:OrvexDownloadStatePaused
                 downloadedBytes:t.downloadedBytes
                      totalBytes:t.totalEstimatedBytes
                 downloadRateBps:0
               completedSegments:(NSInteger)t.completedIndices.count
                   totalSegments:(NSInteger)t.segments.count
                  activeSegments:0
                    errorMessage:nil];
  });
  return YES;
}

- (BOOL)resumeTask:(NSString *)taskId { return taskId.length > 0; }

- (BOOL)removeTask:(NSString *)taskId deleteFiles:(BOOL) __unused deleteFiles
{
  dispatch_async(_hlsQueue, ^{
    OrvexHLSTransferState *t = self->_transfersByTaskId[taskId];
    if (!t) return;
    [self cancelTransferTasksLocked:t];
    [self->_transfersByTaskId removeObjectForKey:taskId];
  });
  return YES;
}

@end
