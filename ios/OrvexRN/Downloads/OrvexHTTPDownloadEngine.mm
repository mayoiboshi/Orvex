#import "OrvexHTTPDownloadEngine.h"
#import "OrvexDiskTruthStore.h"
#include <fcntl.h>
#include <unistd.h>

static const int64_t kOrvexMinMultiSegmentBytes = 4LL * 1024LL * 1024LL;
static const int64_t kOrvexMinSplitChunkBytes = 2LL * 1024LL * 1024LL;
static const NSTimeInterval kOrvexRateWindowSec = 0.25;

static BOOL OrvexHTTPSameOrigin(NSString * _Nullable a, NSString * _Nullable b)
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

static BOOL OrvexHTTPIsSensitiveHeader(NSString *lowerKey)
{
  return [lowerKey isEqualToString:@"authorization"] ||
      [lowerKey isEqualToString:@"proxy-authorization"] ||
      [lowerKey isEqualToString:@"cookie"] ||
      [lowerKey isEqualToString:@"x-api-key"] ||
      [lowerKey isEqualToString:@"x-auth-token"] ||
      [lowerKey isEqualToString:@"token"];
}

static NSDictionary<NSString *, NSString *> * _Nullable OrvexHTTPFilterHeadersForOrigin(
    NSDictionary<NSString *, NSString *> * _Nullable headers,
    BOOL sameOrigin)
{
  if (headers.count == 0) return nil;
  if (sameOrigin) return headers;
  NSMutableDictionary<NSString *, NSString *> *filtered = [NSMutableDictionary new];
  [headers enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *val, BOOL * __unused stop) {
    if (![key isKindOfClass:NSString.class] || ![val isKindOfClass:NSString.class]) return;
    if (!OrvexHTTPIsSensitiveHeader(key.lowercaseString)) {
      filtered[key] = val;
    }
  }];
  return filtered.count > 0 ? filtered : nil;
}

static BOOL OrvexHTTPParseContentRange(NSString * _Nullable cr,
                                       int64_t *outStart,
                                       int64_t *outEnd,
                                       int64_t *outTotal)
{
  if (outStart) *outStart = -1;
  if (outEnd) *outEnd = -1;
  if (outTotal) *outTotal = -1;
  if (cr.length == 0) return NO;
  NSString *trimmed = [cr stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (![trimmed.lowercaseString hasPrefix:@"bytes "]) return NO;
  NSString *rest = [trimmed substringFromIndex:6];
  NSRange slash = [rest rangeOfString:@"/"];
  if (slash.location == NSNotFound) return NO;
  NSString *rangePart = [rest substringToIndex:slash.location];
  NSString *totalPart = [rest substringFromIndex:slash.location + 1];
  if (![totalPart isEqualToString:@"*"]) {
    int64_t tot = [totalPart longLongValue];
    if (tot > 0 && outTotal) *outTotal = tot;
  }
  NSRange dash = [rangePart rangeOfString:@"-"];
  if (dash.location == NSNotFound) return NO;
  int64_t s = [[rangePart substringToIndex:dash.location] longLongValue];
  int64_t e = [[rangePart substringFromIndex:dash.location + 1] longLongValue];
  if (s < 0 || e < s) return NO;
  if (outStart) *outStart = s;
  if (outEnd) *outEnd = e;
  return YES;
}

static void OrvexHTTPApplyRequestHeaders(NSMutableURLRequest *req,
                                         NSDictionary<NSString *, NSString *> * _Nullable headers)
{
  if (headers.count > 0) {
    [headers enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *val, BOOL * __unused stop) {
      if (![key isKindOfClass:NSString.class] || ![val isKindOfClass:NSString.class]) return;
      NSString *lower = key.lowercaseString;
      if ([lower isEqualToString:@"accept-encoding"] ||
          [lower isEqualToString:@"range"] ||
          [lower isEqualToString:@"if-range"] ||
          [lower isEqualToString:@"host"] ||
          [lower isEqualToString:@"content-length"]) {
        return;
      }
      if (key.length > 0 && val.length > 0) {
        [req setValue:val forHTTPHeaderField:key];
      }
    }];
  }
  // Enforce identity encoding so Content-Length / Content-Range matches on-disk byte offsets.
  [req setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
}

@interface OrvexHTTPSegmentState : NSObject
@property (nonatomic, assign) int64_t start;
@property (nonatomic, assign) int64_t end;
@property (nonatomic, assign) int64_t cursor;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) BOOL completed;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *dataTask;
@end

@implementation OrvexHTTPSegmentState
- (NSDictionary<NSString *, NSNumber *> *)toDictionary
{
  return @{
    @"start": @(_start),
    @"end": @(_end),
    @"cursor": @(_cursor),
  };
}
@end

@interface OrvexHTTPTransferState : NSObject
@property (nonatomic, copy) NSString *taskId;
@property (nonatomic, copy) NSString *sourceURI;
@property (nonatomic, copy) NSString *finalPath;
@property (nonatomic, copy) NSString *partPath;
@property (nonatomic, copy, nullable) NSString *etag;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSString *> *headers;
@property (nonatomic, assign) int fd;
@property (nonatomic, assign) int64_t totalBytes;
@property (nonatomic, assign) BOOL supportsRange;
@property (nonatomic, strong) NSMutableArray<OrvexHTTPSegmentState *> *segments;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *probeTask;
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL finished;
@property (nonatomic, assign) CFAbsoluteTime lastRateSampleAt;
@property (nonatomic, assign) int64_t lastRateSampleBytes;
@property (nonatomic, assign) int64_t currentRateBps;
@end

@implementation OrvexHTTPTransferState
- (instancetype)init
{
  if (self = [super init]) {
    _fd = -1;
    _totalBytes = -1;
    _segments = [NSMutableArray new];
  }
  return self;
}

- (int64_t)totalDownloadedBytes
{
  int64_t sum = 0;
  for (OrvexHTTPSegmentState *seg in _segments) {
    sum += MAX(0, seg.cursor - seg.start);
  }
  return sum;
}

- (NSInteger)activeSegmentCount
{
  NSInteger count = 0;
  for (OrvexHTTPSegmentState *seg in _segments) {
    if (seg.active && !seg.completed) count++;
  }
  return count;
}

- (void)closeFD
{
  if (_fd >= 0) {
    close(_fd);
    _fd = -1;
  }
}

- (void)dealloc
{
  [self closeFD];
}
@end

@interface OrvexHTTPDownloadEngine () <NSURLSessionDataDelegate>
@end

@implementation OrvexHTTPDownloadEngine {
  dispatch_queue_t _ioQueue;
  NSOperationQueue *_delegateQueue;
  NSURLSession *_session;
  NSMutableDictionary<NSString *, OrvexHTTPTransferState *> *_transfersByTaskId;
  NSMutableDictionary<NSNumber *, NSString *> *_taskIdByDataTaskId;
  NSMutableDictionary<NSNumber *, OrvexHTTPSegmentState *> *_segmentByDataTaskId;
  NSMutableDictionary<NSNumber *, OrvexHTTPTransferState *> *_probeTransferByDataTaskId;
  NSMutableDictionary<NSString *, NSURLSessionDataTask *> *_relinkProbesByTaskId;
  NSMutableDictionary<NSNumber *, void (^)(NSHTTPURLResponse * _Nullable, NSError * _Nullable)> *_relinkCallbacksByDataTaskId;
  NSMutableDictionary<NSString *, NSNumber *> *_relinkGenerationByTaskId;
  NSMutableSet<NSString *> *_removedTaskIds;
  NSMutableArray<NSURLSessionDataTask *> *_throttledTasks;
  CFAbsoluteTime _rateWindowStartAt;
  int64_t _rateWindowBytes;
  BOOL _rateResumeScheduled;
  int64_t _downloadLimitBps;
  NSInteger _maxSegments;
}

- (NSString *)engineIdentifier
{
  return @"local-http";
}

- (OrvexDownloadEngineKind)engineKind
{
  return OrvexDownloadEngineKindLocalHTTP;
}

- (instancetype)init
{
  if (self = [super init]) {
    _ioQueue = dispatch_queue_create("dev.orvex.downloads.http", DISPATCH_QUEUE_SERIAL);
    _delegateQueue = [NSOperationQueue new];
    _delegateQueue.maxConcurrentOperationCount = 1;
    _delegateQueue.underlyingQueue = _ioQueue;
    _transfersByTaskId = [NSMutableDictionary new];
    _taskIdByDataTaskId = [NSMutableDictionary new];
    _segmentByDataTaskId = [NSMutableDictionary new];
    _probeTransferByDataTaskId = [NSMutableDictionary new];
    _relinkProbesByTaskId = [NSMutableDictionary new];
    _relinkCallbacksByDataTaskId = [NSMutableDictionary new];
    _relinkGenerationByTaskId = [NSMutableDictionary new];
    _removedTaskIds = [NSMutableSet new];
    _throttledTasks = [NSMutableArray new];
    _maxSegments = 8;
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
  cfg.HTTPMaximumConnectionsPerHost = 16;
  cfg.timeoutIntervalForRequest = 25.0;
  _session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:_delegateQueue];
}

- (void)start
{
  dispatch_async(_ioQueue, ^{
    [self ensureSessionLocked];
  });
}

- (void)stop
{
  dispatch_sync(_ioQueue, ^{
    for (OrvexHTTPTransferState *t in self->_transfersByTaskId.allValues) {
      t.cancelled = YES;
      [t.probeTask cancel];
      t.probeTask = nil;
      for (OrvexHTTPSegmentState *seg in t.segments) {
        seg.active = NO;
        [seg.dataTask cancel];
        seg.dataTask = nil;
      }
      [self persistPartMetadataForTransfer:t];
      [t closeFD];
    }
    [self->_transfersByTaskId removeAllObjects];
    [self->_taskIdByDataTaskId removeAllObjects];
    [self->_segmentByDataTaskId removeAllObjects];
    [self->_probeTransferByDataTaskId removeAllObjects];
    for (NSURLSessionDataTask *relinkTask in self->_relinkProbesByTaskId.allValues) {
      [relinkTask cancel];
    }
    [self->_relinkProbesByTaskId removeAllObjects];
    [self->_relinkCallbacksByDataTaskId removeAllObjects];
    [self->_throttledTasks removeAllObjects];
    [self->_session invalidateAndCancel];
    self->_session = nil;
  });
}

- (void)setMaxSegments:(NSInteger)maxSegments
{
  NSInteger clamped = MAX(1, MIN(16, maxSegments));
  dispatch_async(_ioQueue, ^{
    self->_maxSegments = clamped;
  });
}

- (void)setDownloadLimitBps:(int64_t)downloadBps uploadLimitBps:(int64_t) __unused uploadBps
{
  dispatch_async(_ioQueue, ^{
    self->_downloadLimitBps = MAX(0, downloadBps);
  });
}

- (void)reopenNetworkSockets {}

- (void)saveAllResumeData
{
  dispatch_async(_ioQueue, ^{
    for (OrvexHTTPTransferState *t in self->_transfersByTaskId.allValues) {
      [self persistPartMetadataForTransfer:t];
    }
  });
}

- (NSDictionary * _Nullable)loadPartMetadataAtPath:(NSString *)partPath
{
  NSData *data = [NSData dataWithContentsOfFile:partPath];
  if (data.length == 0) return nil;
  id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  return [obj isKindOfClass:NSDictionary.class] ? obj : nil;
}

- (void)persistPartMetadataForTransfer:(OrvexHTTPTransferState *)transfer
{
  if (transfer.partPath.length == 0) return;
  NSMutableArray<NSDictionary *> *segDicts = [NSMutableArray arrayWithCapacity:transfer.segments.count];
  for (OrvexHTTPSegmentState *seg in transfer.segments) {
    [segDicts addObject:[seg toDictionary]];
  }
  NSMutableDictionary *meta = [@{
    @"downloadedBytes": @([transfer totalDownloadedBytes]),
    @"totalBytes": @(MAX(0, transfer.totalBytes)),
    @"supportsRange": @(transfer.supportsRange),
    @"sourceURI": transfer.sourceURI ?: @"",
    @"segments": segDicts,
  } mutableCopy];
  if (transfer.etag.length > 0) meta[@"etag"] = transfer.etag;
  if (transfer.headers.count > 0) meta[@"headers"] = transfer.headers;
  NSData *json = [NSJSONSerialization dataWithJSONObject:meta options:0 error:nil];
  if (json.length > 0) {
    [json writeToFile:transfer.partPath atomically:YES];
  }
}

- (void)cancelTransferWorkersLocked:(OrvexHTTPTransferState *)transfer
{
  transfer.cancelled = YES;
  if (transfer.probeTask != nil) {
    [_probeTransferByDataTaskId removeObjectForKey:@(transfer.probeTask.taskIdentifier)];
    [transfer.probeTask cancel];
    transfer.probeTask = nil;
  }
  for (OrvexHTTPSegmentState *seg in transfer.segments) {
    if (seg.dataTask != nil) {
      NSNumber *key = @(seg.dataTask.taskIdentifier);
      [_taskIdByDataTaskId removeObjectForKey:key];
      [_segmentByDataTaskId removeObjectForKey:key];
      [seg.dataTask cancel];
      seg.dataTask = nil;
    }
    seg.active = NO;
  }
}

- (void)failTransferLocked:(OrvexHTTPTransferState *)transfer
                     state:(OrvexDownloadState)state
              errorMessage:(NSString *)errorMessage
{
  if (transfer.finished) return;
  [self cancelTransferWorkersLocked:transfer];
  [self persistPartMetadataForTransfer:transfer];
  [transfer closeFD];
  [_transfersByTaskId removeObjectForKey:transfer.taskId];
  [self.delegate httpEngineTask:transfer.taskId
                   updatedState:state
                downloadedBytes:[transfer totalDownloadedBytes]
                     totalBytes:MAX(0, transfer.totalBytes)
                downloadRateBps:0
                 activeSegments:0
                           etag:transfer.etag
                   errorMessage:errorMessage];
}

- (void)startSegmentLocked:(OrvexHTTPSegmentState *)seg forTransfer:(OrvexHTTPTransferState *)transfer
{
  if (transfer.cancelled || transfer.finished || seg.completed) return;
  if (seg.end >= 0 && seg.cursor > seg.end) {
    seg.completed = YES;
    seg.active = NO;
    return;
  }
  NSURL *url = [NSURL URLWithString:transfer.sourceURI ?: @""];
  if (!url) return;

  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                 timeoutInterval:25.0];
  OrvexHTTPApplyRequestHeaders(req, transfer.headers);
  if (seg.end >= 0) {
    [req setValue:[NSString stringWithFormat:@"bytes=%lld-%lld", seg.cursor, seg.end] forHTTPHeaderField:@"Range"];
    if (transfer.etag.length > 0) [req setValue:transfer.etag forHTTPHeaderField:@"If-Range"];
  } else if (seg.cursor > 0) {
    [req setValue:[NSString stringWithFormat:@"bytes=%lld-", seg.cursor] forHTTPHeaderField:@"Range"];
    if (transfer.etag.length > 0) [req setValue:transfer.etag forHTTPHeaderField:@"If-Range"];
  }

  NSURLSessionDataTask *dt = [_session dataTaskWithRequest:req];
  seg.dataTask = dt;
  seg.active = YES;
  _taskIdByDataTaskId[@(dt.taskIdentifier)] = transfer.taskId;
  _segmentByDataTaskId[@(dt.taskIdentifier)] = seg;
  [dt resume];
}

- (void)launchSegmentsForTransferLocked:(OrvexHTTPTransferState *)transfer
{
  if (transfer.cancelled || transfer.finished) return;
  if (transfer.segments.count == 0) {
    if (transfer.supportsRange && transfer.totalBytes >= kOrvexMinMultiSegmentBytes && _maxSegments > 1) {
      int64_t byMinSize = MAX(1, transfer.totalBytes / kOrvexMinSplitChunkBytes);
      NSInteger count = (NSInteger)MIN(_maxSegments, byMinSize);
      int64_t chunk = transfer.totalBytes / count;
      for (NSInteger i = 0; i < count; i++) {
        int64_t s = i * chunk;
        int64_t e = (i == count - 1) ? (transfer.totalBytes - 1) : ((i + 1) * chunk - 1);
        OrvexHTTPSegmentState *seg = [OrvexHTTPSegmentState new];
        seg.start = s;
        seg.end = e;
        seg.cursor = s;
        [transfer.segments addObject:seg];
      }
    } else {
      OrvexHTTPSegmentState *seg = [OrvexHTTPSegmentState new];
      seg.start = 0;
      seg.end = transfer.totalBytes > 0 ? (transfer.totalBytes - 1) : -1;
      seg.cursor = 0;
      [transfer.segments addObject:seg];
    }
  }

  BOOL startedAny = NO;
  for (OrvexHTTPSegmentState *seg in transfer.segments) {
    if (seg.end >= 0 && seg.cursor > seg.end) {
      seg.completed = YES;
      seg.active = NO;
      continue;
    }
    startedAny = YES;
    [self startSegmentLocked:seg forTransfer:transfer];
  }
  [self persistPartMetadataForTransfer:transfer];

  if (!startedAny) {
    [self completeTransferLocked:transfer];
    return;
  }

  [self.delegate httpEngineTask:transfer.taskId
                   updatedState:OrvexDownloadStateDownloading
                downloadedBytes:[transfer totalDownloadedBytes]
                     totalBytes:MAX(0, transfer.totalBytes)
                downloadRateBps:0
                 activeSegments:[transfer activeSegmentCount]
                           etag:transfer.etag
                   errorMessage:nil];
}

- (BOOL)allSegmentsCompleteLocked:(OrvexHTTPTransferState *)transfer
{
  if (transfer.segments.count == 0) return NO;
  for (OrvexHTTPSegmentState *s in transfer.segments) {
    if (s.end >= 0) {
      if (s.cursor <= s.end) return NO;
    } else if (!s.completed) {
      return NO;
    }
  }
  return YES;
}

- (void)completeTransferLocked:(OrvexHTTPTransferState *)transfer
{
  if (transfer.finished) return;
  transfer.finished = YES;
  [self cancelTransferWorkersLocked:transfer];
  [transfer closeFD];
  [_transfersByTaskId removeObjectForKey:transfer.taskId];
  if (transfer.partPath.length > 0) {
    [NSFileManager.defaultManager removeItemAtPath:transfer.partPath error:nil];
  }
  transfer.headers = nil;
  int64_t done = [transfer totalDownloadedBytes];
  int64_t finalTotal = transfer.totalBytes > 0 ? transfer.totalBytes : done;
  [self.delegate httpEngineTask:transfer.taskId
                   updatedState:OrvexDownloadStateCompleted
                downloadedBytes:done
                     totalBytes:finalTotal
                downloadRateBps:0
                 activeSegments:0
                           etag:transfer.etag
                   errorMessage:nil];
}

- (BOOL)maybeStealWorkForTransferLocked:(OrvexHTTPTransferState *)transfer
{
  if (transfer.cancelled || transfer.finished || !transfer.supportsRange || _maxSegments <= 1) return NO;
  if ([transfer activeSegmentCount] >= _maxSegments) return NO;

  OrvexHTTPSegmentState *bestVictim = nil;
  int64_t bestRemaining = 0;
  for (OrvexHTTPSegmentState *cand in transfer.segments) {
    if (!cand.active || cand.completed || cand.end < 0) continue;
    int64_t rem = cand.end - cand.cursor + 1;
    if (rem >= kOrvexMinSplitChunkBytes && rem > bestRemaining) {
      bestRemaining = rem;
      bestVictim = cand;
    }
  }
  if (!bestVictim) return NO;

  int64_t mid = bestVictim.cursor + (bestRemaining / 2) - 1;
  int64_t oldEnd = bestVictim.end;
  if (mid < bestVictim.cursor || mid + 1 > oldEnd) return NO;

  bestVictim.end = mid;
  OrvexHTTPSegmentState *stolen = [OrvexHTTPSegmentState new];
  stolen.start = mid + 1;
  stolen.end = oldEnd;
  stolen.cursor = mid + 1;
  [transfer.segments addObject:stolen];
  [self startSegmentLocked:stolen forTransfer:transfer];
  return YES;
}

- (void)probeTransferLocked:(OrvexHTTPTransferState *)transfer useRangeGetFallback:(BOOL)rangeFallback
{
  if (transfer.cancelled || transfer.finished) return;
  NSURL *url = [NSURL URLWithString:transfer.sourceURI ?: @""];
  if (!url) {
    [self failTransferLocked:transfer state:OrvexDownloadStateError errorMessage:@"无效的 HTTP(S) 链接"];
    return;
  }

  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                 timeoutInterval:20.0];
  OrvexHTTPApplyRequestHeaders(req, transfer.headers);
  if (rangeFallback) {
    req.HTTPMethod = @"GET";
    [req setValue:@"bytes=0-0" forHTTPHeaderField:@"Range"];
    // Delegate-driven task cancels immediately on didReceiveResponse so 200 full bodies never buffer in memory.
    NSURLSessionDataTask *probe = [_session dataTaskWithRequest:req];
    transfer.probeTask = probe;
    _probeTransferByDataTaskId[@(probe.taskIdentifier)] = transfer;
    [probe resume];
    return;
  }

  req.HTTPMethod = @"HEAD";
  __weak OrvexHTTPDownloadEngine *weakSelf = self;
  NSURLSessionDataTask *probe = [_session dataTaskWithRequest:req
                                            completionHandler:^(__unused NSData *data, NSURLResponse *response, NSError *error) {
    OrvexHTTPDownloadEngine *owner = weakSelf;
    if (!owner || transfer.cancelled || transfer.finished) return;
    transfer.probeTask = nil;

    if (error) {
      if ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled) return;
      [owner failTransferLocked:transfer state:OrvexDownloadStateError errorMessage:(error.localizedDescription ?: @"HTTP 探测失败")];
      return;
    }

    [owner handleProbeHTTPResponse:(NSHTTPURLResponse *)response forTransfer:transfer rangeFallback:NO];
  }];
  transfer.probeTask = probe;
  [probe resume];
}

- (void)handleProbeHTTPResponse:(NSHTTPURLResponse * _Nullable)http
                    forTransfer:(OrvexHTTPTransferState *)transfer
                  rangeFallback:(BOOL)rangeFallback
{
  if (transfer.cancelled || transfer.finished) return;
  NSInteger code = http ? http.statusCode : 0;
  if (code == 403 || code == 410) {
    [self failTransferLocked:transfer state:OrvexDownloadStateExpired errorMessage:@"下载链接已过期，请更新直链或等待自动 Relink"];
    return;
  }

  if (!rangeFallback && (code == 405 || code == 501 || code < 200 || code >= 400)) {
    [self probeTransferLocked:transfer useRangeGetFallback:YES];
    return;
  }

  if (code < 200 || code >= 400) {
    [self failTransferLocked:transfer
                       state:OrvexDownloadStateError
                errorMessage:[NSString stringWithFormat:@"HTTP 请求失败（状态码 %ld）", (long)code]];
    return;
  }

  NSString *encoding = http.allHeaderFields[@"Content-Encoding"];
  BOOL compressed = encoding.length > 0 && ![encoding.lowercaseString isEqualToString:@"identity"];
  int64_t detectedTotal = -1;
  BOOL supportsRange = NO;

  if (code == 206) {
    supportsRange = YES;
    int64_t crTotal = -1;
    OrvexHTTPParseContentRange(http.allHeaderFields[@"Content-Range"], NULL, NULL, &crTotal);
    if (crTotal > 0) detectedTotal = crTotal;
  } else if (!compressed) {
    if (http.expectedContentLength > 0) detectedTotal = http.expectedContentLength;
    NSString *acceptRanges = [http.allHeaderFields[@"Accept-Ranges"] lowercaseString] ?: @"";
    if ([acceptRanges containsString:@"bytes"]) supportsRange = YES;
    if (!rangeFallback && detectedTotal <= 0) {
      [self probeTransferLocked:transfer useRangeGetFallback:YES];
      return;
    }
  }

  if (!rangeFallback && !supportsRange && detectedTotal >= kOrvexMinMultiSegmentBytes) {
    // Double-check whether server honors Range even without Accept-Ranges header on HEAD.
    [self probeTransferLocked:transfer useRangeGetFallback:YES];
    return;
  }

  if (detectedTotal > 0) transfer.totalBytes = detectedTotal;
  transfer.supportsRange = supportsRange;
  NSString *etag = http.allHeaderFields[@"ETag"];
  if (etag.length > 0) transfer.etag = etag;

  [self launchSegmentsForTransferLocked:transfer];
}

- (BOOL)startOrResumeTask:(OrvexDownloadTaskRecord *)task
                    error:(NSError * _Nullable * _Nullable)outError
{
  NSURL *url = [NSURL URLWithString:task.sourceURI ?: @""];
  if (!url || (![url.scheme.lowercaseString isEqualToString:@"http"] &&
               ![url.scheme.lowercaseString isEqualToString:@"https"])) {
    if (outError) {
      *outError = [NSError errorWithDomain:@"OrvexHTTPDownload" code:1
                                  userInfo:@{NSLocalizedDescriptionKey: @"无效的 HTTP(S) 下载链接"}];
    }
    return NO;
  }

  dispatch_async(_ioQueue, ^{
    [self ensureSessionLocked];
    [self->_removedTaskIds removeObject:task.taskId];

    OrvexHTTPTransferState *existing = self->_transfersByTaskId[task.taskId];
    if (existing != nil) {
      [self cancelTransferWorkersLocked:existing];
      [existing closeFD];
      [self->_transfersByTaskId removeObjectForKey:task.taskId];
    }

    NSString *partPath = task.partPath.length > 0
        ? task.partPath
        : [OrvexDiskTruthStore partPathForFinalPath:task.savePath];
    NSDictionary *partMeta = [self loadPartMetadataAtPath:partPath];
    int fd = open(task.savePath.fileSystemRepresentation, O_CREAT | O_RDWR, 0644);
    if (fd < 0) {
      [self.delegate httpEngineTask:task.taskId
                       updatedState:OrvexDownloadStateError
                    downloadedBytes:0
                         totalBytes:task.totalBytes
                    downloadRateBps:0
                     activeSegments:0
                               etag:task.etag
                       errorMessage:@"无法打开本地下载目标文件"];
      return;
    }

    OrvexHTTPTransferState *transfer = [OrvexHTTPTransferState new];
    transfer.taskId = task.taskId;
    transfer.sourceURI = task.sourceURI;
    transfer.finalPath = task.savePath;
    transfer.partPath = partPath;
    transfer.fd = fd;
    transfer.headers = task.headers ?: ([partMeta[@"headers"] isKindOfClass:NSDictionary.class] ? partMeta[@"headers"] : nil);
    transfer.etag = [partMeta[@"etag"] isKindOfClass:NSString.class] ? partMeta[@"etag"] : task.etag;
    transfer.totalBytes = [partMeta[@"totalBytes"] isKindOfClass:NSNumber.class]
        ? [partMeta[@"totalBytes"] longLongValue]
        : (task.totalBytes > 0 ? task.totalBytes : -1);
    transfer.supportsRange = [partMeta[@"supportsRange"] isKindOfClass:NSNumber.class]
        ? [partMeta[@"supportsRange"] boolValue]
        : NO;

    NSArray *savedSegs = [partMeta[@"segments"] isKindOfClass:NSArray.class] ? partMeta[@"segments"] : nil;
    if (savedSegs.count > 0 && transfer.totalBytes > 0) {
      for (NSDictionary *sDict in savedSegs) {
        if (![sDict isKindOfClass:NSDictionary.class]) continue;
        OrvexHTTPSegmentState *seg = [OrvexHTTPSegmentState new];
        seg.start = [sDict[@"start"] longLongValue];
        seg.end = [sDict[@"end"] longLongValue];
        int64_t rawCursor = [sDict[@"cursor"] longLongValue];
        seg.cursor = seg.end >= 0 ? MAX(seg.start, MIN(seg.end + 1, rawCursor)) : MAX(seg.start, rawCursor);
        seg.completed = (seg.end >= 0 && seg.cursor > seg.end);
        [transfer.segments addObject:seg];
      }
    }

    transfer.lastRateSampleAt = CFAbsoluteTimeGetCurrent();
    transfer.lastRateSampleBytes = [transfer totalDownloadedBytes];
    self->_transfersByTaskId[task.taskId] = transfer;

    [self.delegate httpEngineTask:task.taskId
                     updatedState:OrvexDownloadStateDownloading
                  downloadedBytes:transfer.lastRateSampleBytes
                       totalBytes:MAX(0, transfer.totalBytes)
                  downloadRateBps:0
                   activeSegments:0
                             etag:transfer.etag
                     errorMessage:nil];

    BOOL canResumeDirectly = transfer.segments.count > 0 &&
        transfer.totalBytes > 0 &&
        transfer.supportsRange;
    if (canResumeDirectly) {
      [self launchSegmentsForTransferLocked:transfer];
    } else {
      [transfer.segments removeAllObjects];
      [self probeTransferLocked:transfer useRangeGetFallback:NO];
    }
  });
  return YES;
}

- (BOOL)pauseTask:(NSString *)taskId
{
  dispatch_async(_ioQueue, ^{
    NSUInteger nextGen = [self->_relinkGenerationByTaskId[taskId] unsignedIntegerValue] + 1;
    self->_relinkGenerationByTaskId[taskId] = @(nextGen);
    NSURLSessionDataTask *relinkTask = self->_relinkProbesByTaskId[taskId];
    if (relinkTask) {
      [self->_relinkCallbacksByDataTaskId removeObjectForKey:@(relinkTask.taskIdentifier)];
      [relinkTask cancel];
      [self->_relinkProbesByTaskId removeObjectForKey:taskId];
    }
    OrvexHTTPTransferState *transfer = self->_transfersByTaskId[taskId];
    if (!transfer) return;
    [self cancelTransferWorkersLocked:transfer];
    [self persistPartMetadataForTransfer:transfer];
    [transfer closeFD];
    [self->_transfersByTaskId removeObjectForKey:taskId];
    [self.delegate httpEngineTask:taskId
                     updatedState:OrvexDownloadStatePaused
                  downloadedBytes:[transfer totalDownloadedBytes]
                       totalBytes:MAX(0, transfer.totalBytes)
                  downloadRateBps:0
                   activeSegments:0
                             etag:transfer.etag
                     errorMessage:nil];
  });
  return YES;
}

- (BOOL)resumeTask:(NSString *)taskId
{
  return taskId.length > 0;
}

- (BOOL)removeTask:(NSString *)taskId deleteFiles:(BOOL) __unused deleteFiles
{
  dispatch_async(_ioQueue, ^{
    [self->_removedTaskIds addObject:taskId];
    NSUInteger nextGen = [self->_relinkGenerationByTaskId[taskId] unsignedIntegerValue] + 1;
    self->_relinkGenerationByTaskId[taskId] = @(nextGen);
    NSURLSessionDataTask *relinkTask = self->_relinkProbesByTaskId[taskId];
    if (relinkTask) {
      [self->_relinkCallbacksByDataTaskId removeObjectForKey:@(relinkTask.taskIdentifier)];
      [relinkTask cancel];
      [self->_relinkProbesByTaskId removeObjectForKey:taskId];
    }
    OrvexHTTPTransferState *transfer = self->_transfersByTaskId[taskId];
    if (!transfer) return;
    [self cancelTransferWorkersLocked:transfer];
    [transfer closeFD];
    [self->_transfersByTaskId removeObjectForKey:taskId];
  });
  return YES;
}

- (void)relinkTask:(OrvexDownloadTaskRecord *)task
            newURL:(NSString *)newURLString
           headers:(NSDictionary<NSString *, NSString *> * _Nullable)headers
        completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  NSURL *url = [NSURL URLWithString:newURLString ?: @""];
  if (!url || (![url.scheme.lowercaseString isEqualToString:@"http"] &&
               ![url.scheme.lowercaseString isEqualToString:@"https"])) {
    if (completion) completion(NO, @"新链接不是有效的 HTTP(S) 地址");
    return;
  }

  BOOL sameOrigin = OrvexHTTPSameOrigin(task.sourceURI, newURLString);
  NSDictionary<NSString *, NSString *> *mergedHeaders = headers
      ? headers
      : OrvexHTTPFilterHeadersForOrigin(task.headers, sameOrigin);
  NSMutableURLRequest *probe = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:15.0];
  OrvexHTTPApplyRequestHeaders(probe, mergedHeaders);
  probe.HTTPMethod = @"GET";
  [probe setValue:@"bytes=0-0" forHTTPHeaderField:@"Range"];

  dispatch_async(_ioQueue, ^{
    if ([self->_removedTaskIds containsObject:task.taskId]) {
      if (completion) completion(NO, @"下载任务已被移除");
      return;
    }
    [self ensureSessionLocked];
    NSURLSessionDataTask *prevProbe = self->_relinkProbesByTaskId[task.taskId];
    if (prevProbe) {
      [self->_relinkCallbacksByDataTaskId removeObjectForKey:@(prevProbe.taskIdentifier)];
      [prevProbe cancel];
    }
    NSUInteger gen = [self->_relinkGenerationByTaskId[task.taskId] unsignedIntegerValue] + 1;
    self->_relinkGenerationByTaskId[task.taskId] = @(gen);

    NSURLSessionDataTask *probeTask = [self->_session dataTaskWithRequest:probe];
    __weak OrvexHTTPDownloadEngine *weakSelf = self;
    self->_relinkCallbacksByDataTaskId[@(probeTask.taskIdentifier)] = ^(NSHTTPURLResponse * _Nullable http, NSError * _Nullable error) {
      OrvexHTTPDownloadEngine *owner = weakSelf;
      if (!owner) return;
      [owner->_relinkProbesByTaskId removeObjectForKey:task.taskId];
      if ([owner->_removedTaskIds containsObject:task.taskId] ||
          [owner->_relinkGenerationByTaskId[task.taskId] unsignedIntegerValue] != gen) {
        if (completion) completion(NO, @"下载任务已取消或移除");
        return;
      }
      if (error) {
        if (completion) completion(NO, error.localizedDescription ?: @"校验新链接失败");
        return;
      }
      if (!http || http.statusCode < 200 || http.statusCode >= 400) {
        if (completion) completion(NO, [NSString stringWithFormat:@"新链接不可用（HTTP %ld）", (long)(http ? http.statusCode : 0)]);
        return;
      }
      NSString *encoding = http.allHeaderFields[@"Content-Encoding"];
      BOOL compressed = encoding.length > 0 && ![encoding.lowercaseString isEqualToString:@"identity"];
      int64_t serverLength = -1;
      if (http.statusCode == 206) {
        int64_t crStart = -1;
        int64_t crTotal = -1;
        if (!OrvexHTTPParseContentRange(http.allHeaderFields[@"Content-Range"], &crStart, NULL, &crTotal) || crStart != 0) {
          if (completion) completion(NO, @"新链接返回的 Content-Range 异常，无法安全续传");
          return;
        }
        serverLength = crTotal;
      } else if (!compressed) {
        serverLength = http.expectedContentLength;
      }
      if (task.totalBytes > 0 && (serverLength <= 0 || serverLength != task.totalBytes)) {
        if (completion) completion(NO, @"新链接对应的文件总大小未知或与原断点不一致，无法安全续传");
        return;
      }
      OrvexDownloadTaskRecord *updated = [task copy];
      updated.sourceURI = newURLString;
      updated.headers = mergedHeaders;
      if (serverLength > 0 && updated.totalBytes <= 0) updated.totalBytes = serverLength;
      NSString *etag = http.allHeaderFields[@"ETag"];
      if (etag.length > 0) updated.etag = etag;
      NSError *startErr = nil;
      [owner startOrResumeTask:updated error:&startErr];
      if (completion) completion(startErr == nil, startErr.localizedDescription);
    };
    self->_relinkProbesByTaskId[task.taskId] = probeTask;
    [probeTask resume];
  });
}

#pragma mark - NSURLSessionDataDelegate

- (void)URLSession:(NSURLSession *)__unused session
          dataTask:(NSURLSessionDataTask *)dataTask
didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler
{
  NSNumber *dtKey = @(dataTask.taskIdentifier);
  NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;

  void (^relinkBlock)(NSHTTPURLResponse * _Nullable, NSError * _Nullable) = _relinkCallbacksByDataTaskId[dtKey];
  if (relinkBlock) {
    [_relinkCallbacksByDataTaskId removeObjectForKey:dtKey];
    completionHandler(NSURLSessionResponseCancel);
    relinkBlock(http, nil);
    return;
  }

  OrvexHTTPTransferState *probeTransfer = _probeTransferByDataTaskId[dtKey];
  if (probeTransfer) {
    [_probeTransferByDataTaskId removeObjectForKey:dtKey];
    if (probeTransfer.probeTask == dataTask) probeTransfer.probeTask = nil;
    completionHandler(NSURLSessionResponseCancel);
    [self handleProbeHTTPResponse:http forTransfer:probeTransfer rangeFallback:YES];
    return;
  }

  NSString *taskId = _taskIdByDataTaskId[dtKey];
  OrvexHTTPSegmentState *seg = _segmentByDataTaskId[dtKey];
  OrvexHTTPTransferState *transfer = taskId ? _transfersByTaskId[taskId] : nil;

  if (!transfer || !seg || !seg.active || transfer.cancelled || transfer.finished || !http) {
    completionHandler(NSURLSessionResponseCancel);
    return;
  }

  NSInteger code = http.statusCode;
  if (code == 403 || code == 410) {
    [self failTransferLocked:transfer
                       state:OrvexDownloadStateExpired
                errorMessage:@"下载链接已过期，请更新直链或等待自动 Relink"];
    completionHandler(NSURLSessionResponseCancel);
    return;
  }

  if (code < 200 || code >= 300) {
    [self failTransferLocked:transfer
                       state:OrvexDownloadStateError
                errorMessage:[NSString stringWithFormat:@"HTTP 下载失败（状态码 %ld）", (long)code]];
    completionHandler(NSURLSessionResponseCancel);
    return;
  }

  NSString *encoding = http.allHeaderFields[@"Content-Encoding"];
  BOOL compressed = encoding.length > 0 && ![encoding.lowercaseString isEqualToString:@"identity"];
  if (code == 206) {
    int64_t crStart = -1;
    int64_t crTotal = -1;
    if (!OrvexHTTPParseContentRange(http.allHeaderFields[@"Content-Range"], &crStart, NULL, &crTotal) ||
        crStart != seg.cursor ||
        (transfer.totalBytes > 0 && crTotal > 0 && crTotal != transfer.totalBytes)) {
      [self failTransferLocked:transfer
                         state:OrvexDownloadStateError
                  errorMessage:@"分片 Content-Range 与本地断点不一致，已终止写入"];
      completionHandler(NSURLSessionResponseCancel);
      return;
    }
  } else if (code == 200) {
    if (transfer.segments.count > 1 || seg.cursor > seg.start) {
      // Server ignored Range and restarted from 0: collapse cleanly to single stream from byte 0 without cancelling current dataTask.
      [transfer.probeTask cancel];
      transfer.probeTask = nil;
      for (OrvexHTTPSegmentState *other in transfer.segments) {
        if (other != seg && other.dataTask != nil && other.dataTask != dataTask) {
          NSNumber *otherKey = @(other.dataTask.taskIdentifier);
          [_taskIdByDataTaskId removeObjectForKey:otherKey];
          [_segmentByDataTaskId removeObjectForKey:otherKey];
          [other.dataTask cancel];
          other.dataTask = nil;
          other.active = NO;
        }
      }
      transfer.cancelled = NO;
      transfer.supportsRange = NO;
      seg.start = 0;
      seg.cursor = 0;
      seg.end = (!compressed && http.expectedContentLength > 0) ? (http.expectedContentLength - 1) : -1;
      seg.active = YES;
      seg.completed = NO;
      seg.dataTask = dataTask;
      [transfer.segments removeAllObjects];
      [transfer.segments addObject:seg];
      _taskIdByDataTaskId[dtKey] = transfer.taskId;
      _segmentByDataTaskId[dtKey] = seg;
      if (!compressed && http.expectedContentLength > 0) transfer.totalBytes = http.expectedContentLength;
      ftruncate(transfer.fd, 0);
    } else if (!compressed && http.expectedContentLength > 0 && transfer.totalBytes <= 0) {
      transfer.totalBytes = http.expectedContentLength;
      seg.end = transfer.totalBytes - 1;
    }
  }
  completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)__unused session
          dataTask:(NSURLSessionDataTask *)dataTask
    didReceiveData:(NSData *)data
{
  NSNumber *dtKey = @(dataTask.taskIdentifier);
  NSString *taskId = _taskIdByDataTaskId[dtKey];
  OrvexHTTPSegmentState *seg = _segmentByDataTaskId[dtKey];
  OrvexHTTPTransferState *transfer = taskId ? _transfersByTaskId[taskId] : nil;

  if (!transfer || !seg || !seg.active || transfer.cancelled || transfer.finished || transfer.fd < 0 || data.length == 0) {
    return;
  }

  size_t writable = data.length;
  if (seg.end >= 0) {
    int64_t remaining = seg.end - seg.cursor + 1;
    if (remaining <= 0) {
      seg.completed = YES;
      seg.active = NO;
      [_taskIdByDataTaskId removeObjectForKey:dtKey];
      [_segmentByDataTaskId removeObjectForKey:dtKey];
      [dataTask cancel];
      seg.dataTask = nil;
      [self maybeStealWorkForTransferLocked:transfer];
      if ([self allSegmentsCompleteLocked:transfer]) {
        [self completeTransferLocked:transfer];
      }
      return;
    }
    if ((int64_t)writable > remaining) writable = (size_t)remaining;
  }

  const uint8_t *bytes = (const uint8_t *)data.bytes;
  size_t writtenTotal = 0;
  while (writtenTotal < writable) {
    ssize_t n = pwrite(transfer.fd, bytes + writtenTotal, writable - writtenTotal, (off_t)(seg.cursor + (int64_t)writtenTotal));
    if (n < 0) {
      if (errno == EINTR) continue;
      int errCode = errno;
      [self failTransferLocked:transfer
                         state:OrvexDownloadStateError
                  errorMessage:[NSString stringWithFormat:@"写入磁盘失败 (%s)", strerror(errCode)]];
      return;
    }
    if (n == 0) {
      [self failTransferLocked:transfer state:OrvexDownloadStateError errorMessage:@"写入磁盘返回 0 字节"];
      return;
    }
    writtenTotal += (size_t)n;
  }
  seg.cursor += (int64_t)writtenTotal;

  if (seg.end >= 0 && seg.cursor > seg.end) {
    seg.completed = YES;
    seg.active = NO;
    [_taskIdByDataTaskId removeObjectForKey:dtKey];
    [_segmentByDataTaskId removeObjectForKey:dtKey];
    [dataTask cancel];
    seg.dataTask = nil;
    [self maybeStealWorkForTransferLocked:transfer];
    if ([self allSegmentsCompleteLocked:transfer]) {
      [self completeTransferLocked:transfer];
      return;
    }
  }

  if (_downloadLimitBps > 0 && !transfer.finished) {
    CFAbsoluteTime nowRate = CFAbsoluteTimeGetCurrent();
    if (_rateWindowStartAt <= 0 || (nowRate - _rateWindowStartAt) >= kOrvexRateWindowSec) {
      _rateWindowStartAt = nowRate;
      _rateWindowBytes = 0;
    }
    _rateWindowBytes += (int64_t)writtenTotal;
    int64_t windowBudget = MAX(1024LL, (int64_t)(_downloadLimitBps * kOrvexRateWindowSec));
    if (_rateWindowBytes >= windowBudget && dataTask.state == NSURLSessionTaskStateRunning) {
      [dataTask suspend];
      [_throttledTasks addObject:dataTask];
      if (!_rateResumeScheduled) {
        _rateResumeScheduled = YES;
        NSTimeInterval waitSec = MAX(0.02, kOrvexRateWindowSec - (nowRate - _rateWindowStartAt));
        __weak OrvexHTTPDownloadEngine *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(waitSec * NSEC_PER_SEC)), _ioQueue, ^{
          OrvexHTTPDownloadEngine *owner = weakSelf;
          if (!owner) return;
          owner->_rateResumeScheduled = NO;
          owner->_rateWindowStartAt = CFAbsoluteTimeGetCurrent();
          owner->_rateWindowBytes = 0;
          NSArray<NSURLSessionDataTask *> *pending = [owner->_throttledTasks copy];
          [owner->_throttledTasks removeAllObjects];
          for (NSURLSessionDataTask *t in pending) {
            if (t.state == NSURLSessionTaskStateSuspended) {
              [t resume];
            }
          }
        });
      }
    }
  }

  CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
  CFTimeInterval dt = now - transfer.lastRateSampleAt;
  if (dt >= 0.8) {
    int64_t totalDone = [transfer totalDownloadedBytes];
    transfer.currentRateBps = (int64_t)((double)MAX(0, totalDone - transfer.lastRateSampleBytes) / dt);
    transfer.lastRateSampleAt = now;
    transfer.lastRateSampleBytes = totalDone;
    [self persistPartMetadataForTransfer:transfer];
    [self.delegate httpEngineTask:taskId
                     updatedState:OrvexDownloadStateDownloading
                  downloadedBytes:totalDone
                       totalBytes:MAX(0, transfer.totalBytes)
                  downloadRateBps:transfer.currentRateBps
                   activeSegments:[transfer activeSegmentCount]
                             etag:transfer.etag
                     errorMessage:nil];
  }
}

- (void)URLSession:(NSURLSession *)__unused session
               task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error
{
  NSNumber *dtKey = @(task.taskIdentifier);

  void (^relinkBlock)(NSHTTPURLResponse * _Nullable, NSError * _Nullable) = _relinkCallbacksByDataTaskId[dtKey];
  if (relinkBlock) {
    [_relinkCallbacksByDataTaskId removeObjectForKey:dtKey];
    NSHTTPURLResponse *http = [task.response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)task.response : nil;
    relinkBlock(http, error);
    return;
  }

  OrvexHTTPTransferState *probeTransfer = _probeTransferByDataTaskId[dtKey];
  if (probeTransfer) {
    [_probeTransferByDataTaskId removeObjectForKey:dtKey];
    if (probeTransfer.probeTask == task) probeTransfer.probeTask = nil;
    if (error && !([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled)) {
      [self failTransferLocked:probeTransfer
                         state:OrvexDownloadStateError
                  errorMessage:(error.localizedDescription ?: @"HTTP 探测失败")];
    }
    return;
  }

  NSString *taskId = _taskIdByDataTaskId[dtKey];
  OrvexHTTPSegmentState *seg = _segmentByDataTaskId[dtKey];
  OrvexHTTPTransferState *transfer = taskId ? _transfersByTaskId[taskId] : nil;

  [_taskIdByDataTaskId removeObjectForKey:dtKey];
  [_segmentByDataTaskId removeObjectForKey:dtKey];
  if (!transfer || !seg) return;

  seg.dataTask = nil;
  seg.active = NO;
  if (transfer.cancelled || transfer.finished) return;

  if (error) {
    BOOL cancelledErr = ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled);
    if (cancelledErr && seg.completed) {
      // Expected cancellation after clamping to stolen segment boundary.
    } else if (cancelledErr) {
      return;
    } else {
      [self failTransferLocked:transfer
                         state:OrvexDownloadStateError
                  errorMessage:(error.localizedDescription ?: @"HTTP 下载中断")];
      return;
    }
  } else {
    seg.completed = YES;
  }

  [self maybeStealWorkForTransferLocked:transfer];

  BOOL allDone = YES;
  for (OrvexHTTPSegmentState *s in transfer.segments) {
    if (s.end >= 0) {
      if (s.cursor <= s.end) { allDone = NO; break; }
    } else if (!s.completed) {
      allDone = NO; break;
    }
  }

  if (allDone) {
    [self completeTransferLocked:transfer];
  }
}

@end
