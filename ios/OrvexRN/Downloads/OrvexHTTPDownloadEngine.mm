#import "OrvexHTTPDownloadEngine.h"
#import "OrvexDiskTruthStore.h"
#include <fcntl.h>
#include <unistd.h>

@interface OrvexHTTPActiveStream : NSObject
@property (nonatomic, copy) NSString *taskId;
@property (nonatomic, copy) NSString *sourceURI;
@property (nonatomic, copy) NSString *finalPath;
@property (nonatomic, copy) NSString *partPath;
@property (nonatomic, assign) int fd;
@property (nonatomic, assign) int64_t downloadedBytes;
@property (nonatomic, assign) int64_t totalBytes;
@property (nonatomic, assign) int64_t expectedServerOffset;
@property (nonatomic, copy, nullable) NSString *etag;
@property (nonatomic, assign) CFAbsoluteTime lastRateSampleAt;
@property (nonatomic, assign) int64_t lastRateSampleBytes;
@property (nonatomic, assign) int64_t currentRateBps;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *dataTask;
@end

@implementation OrvexHTTPActiveStream
- (instancetype)init {
  if (self = [super init]) _fd = -1;
  return self;
}
- (void)closeFD {
  if (_fd >= 0) {
    close(_fd);
    _fd = -1;
  }
}
- (void)dealloc {
  [self closeFD];
}
@end

@interface OrvexHTTPDownloadEngine () <NSURLSessionDataDelegate>
@end

@implementation OrvexHTTPDownloadEngine {
  dispatch_queue_t _ioQueue;
  NSOperationQueue *_delegateQueue;
  NSURLSession *_session;
  NSMutableDictionary<NSString *, OrvexHTTPActiveStream *> *_streamsByTaskId;
  NSMutableDictionary<NSNumber *, NSString *> *_taskIdByDataTaskId;
  int64_t _downloadLimitBps;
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
    _streamsByTaskId = [NSMutableDictionary new];
    _taskIdByDataTaskId = [NSMutableDictionary new];
  }
  return self;
}

- (void)dealloc
{
  [self stop];
}

- (void)start
{
  dispatch_async(_ioQueue, ^{
    if (self->_session == nil) {
      NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
      cfg.HTTPMaximumConnectionsPerHost = 4;
      cfg.timeoutIntervalForRequest = 20.0;
      self->_session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:self->_delegateQueue];
    }
  });
}

- (void)stop
{
  dispatch_sync(_ioQueue, ^{
    for (OrvexHTTPActiveStream *s in self->_streamsByTaskId.allValues) {
      [s.dataTask cancel];
      [self persistPartMetadataForStream:s];
      [s closeFD];
    }
    [self->_streamsByTaskId removeAllObjects];
    [self->_taskIdByDataTaskId removeAllObjects];
    [self->_session invalidateAndCancel];
    self->_session = nil;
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
    for (OrvexHTTPActiveStream *s in self->_streamsByTaskId.allValues) {
      [self persistPartMetadataForStream:s];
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

- (void)persistPartMetadataForStream:(OrvexHTTPActiveStream *)stream
{
  if (stream.partPath.length == 0) return;
  NSMutableDictionary *meta = [@{
    @"downloadedBytes": @(stream.downloadedBytes),
    @"totalBytes": @(stream.totalBytes),
    @"sourceURI": stream.sourceURI ?: @"",
  } mutableCopy];
  if (stream.etag.length > 0) meta[@"etag"] = stream.etag;
  NSData *json = [NSJSONSerialization dataWithJSONObject:meta options:0 error:nil];
  if (json.length > 0) {
    [json writeToFile:stream.partPath atomically:YES];
  }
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
    if (self->_session == nil) {
      NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
      cfg.HTTPMaximumConnectionsPerHost = 4;
      cfg.timeoutIntervalForRequest = 20.0;
      self->_session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:self->_delegateQueue];
    }

    OrvexHTTPActiveStream *existing = self->_streamsByTaskId[task.taskId];
    if (existing != nil) {
      [existing.dataTask cancel];
      [existing closeFD];
    }

    NSString *partPath = task.partPath.length > 0
        ? task.partPath
        : [OrvexDiskTruthStore partPathForFinalPath:task.savePath];
    NSDictionary *partMeta = [self loadPartMetadataAtPath:partPath];
    int64_t offset = [partMeta[@"downloadedBytes"] isKindOfClass:NSNumber.class]
        ? [partMeta[@"downloadedBytes"] longLongValue]
        : task.downloadedBytes;
    int64_t total = [partMeta[@"totalBytes"] isKindOfClass:NSNumber.class]
        ? [partMeta[@"totalBytes"] longLongValue]
        : task.totalBytes;
    NSString *etag = [partMeta[@"etag"] isKindOfClass:NSString.class] ? partMeta[@"etag"] : task.etag;

    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:task.savePath error:nil];
    int64_t diskSize = [attrs[NSFileSize] longLongValue];
    offset = MAX(0, MIN(offset, diskSize));

    int fd = open(task.savePath.fileSystemRepresentation, O_CREAT | O_RDWR, 0644);
    if (fd < 0) {
      [self.delegate httpEngineTask:task.taskId
                       updatedState:OrvexDownloadStateError
                    downloadedBytes:offset
                         totalBytes:total
                    downloadRateBps:0
                               etag:etag
                       errorMessage:@"无法打开本地下载目标文件"];
      return;
    }

    OrvexHTTPActiveStream *stream = [OrvexHTTPActiveStream new];
    stream.taskId = task.taskId;
    stream.sourceURI = task.sourceURI;
    stream.finalPath = task.savePath;
    stream.partPath = partPath;
    stream.fd = fd;
    stream.downloadedBytes = offset;
    stream.totalBytes = total;
    stream.expectedServerOffset = offset;
    stream.etag = etag;
    stream.lastRateSampleAt = CFAbsoluteTimeGetCurrent();
    stream.lastRateSampleBytes = offset;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:20.0];
    // Prevent gzip/br Content-Length mismatch trap on resume.
    [req setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
    if (offset > 0) {
      [req setValue:[NSString stringWithFormat:@"bytes=%lld-", offset] forHTTPHeaderField:@"Range"];
      if (etag.length > 0) [req setValue:etag forHTTPHeaderField:@"If-Range"];
    }

    NSURLSessionDataTask *dt = [self->_session dataTaskWithRequest:req];
    stream.dataTask = dt;
    self->_streamsByTaskId[task.taskId] = stream;
    self->_taskIdByDataTaskId[@(dt.taskIdentifier)] = task.taskId;
    [self persistPartMetadataForStream:stream];
    [dt resume];

    [self.delegate httpEngineTask:task.taskId
                     updatedState:OrvexDownloadStateDownloading
                  downloadedBytes:offset
                       totalBytes:total
                  downloadRateBps:0
                             etag:etag
                     errorMessage:nil];
  });
  return YES;
}

- (BOOL)pauseTask:(NSString *)taskId
{
  dispatch_async(_ioQueue, ^{
    OrvexHTTPActiveStream *stream = self->_streamsByTaskId[taskId];
    if (stream != nil) {
      [self->_taskIdByDataTaskId removeObjectForKey:@(stream.dataTask.taskIdentifier)];
      [stream.dataTask cancel];
      stream.dataTask = nil;
      [self persistPartMetadataForStream:stream];
      [stream closeFD];
      [self->_streamsByTaskId removeObjectForKey:taskId];
      [self.delegate httpEngineTask:taskId
                       updatedState:OrvexDownloadStatePaused
                    downloadedBytes:stream.downloadedBytes
                         totalBytes:stream.totalBytes
                    downloadRateBps:0
                               etag:stream.etag
                       errorMessage:nil];
    }
  });
  return YES;
}

- (BOOL)resumeTask:(NSString *)taskId
{
  // Handled cleanly via startOrResumeTask: from OrvexDownloadManager authority queue.
  return taskId.length > 0;
}

- (BOOL)removeTask:(NSString *)taskId deleteFiles:(BOOL) __unused deleteFiles
{
  dispatch_async(_ioQueue, ^{
    OrvexHTTPActiveStream *stream = self->_streamsByTaskId[taskId];
    if (stream != nil) {
      [self->_taskIdByDataTaskId removeObjectForKey:@(stream.dataTask.taskIdentifier)];
      [stream.dataTask cancel];
      [stream closeFD];
      [self->_streamsByTaskId removeObjectForKey:taskId];
    }
  });
  return YES;
}

- (void)relinkTask:(OrvexDownloadTaskRecord *)task
            newURL:(NSString *)newURLString
        completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  NSURL *url = [NSURL URLWithString:newURLString ?: @""];
  if (!url || (![url.scheme.lowercaseString isEqualToString:@"http"] &&
               ![url.scheme.lowercaseString isEqualToString:@"https"])) {
    if (completion) completion(NO, @"新链接不是有效的 HTTP(S) 地址");
    return;
  }

  NSMutableURLRequest *probe = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:12.0];
  probe.HTTPMethod = @"HEAD";
  [probe setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];

  dispatch_async(_ioQueue, ^{
    if (self->_session == nil) [self start];
    NSURLSessionDataTask *probeTask = [self->_session dataTaskWithRequest:probe
                                                        completionHandler:^(__unused NSData *data, NSURLResponse *response, NSError *error) {
      if (error) {
        if (completion) completion(NO, error.localizedDescription ?: @"校验新链接失败");
        return;
      }
      NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
      if (!http || http.statusCode < 200 || http.statusCode >= 400) {
        if (completion) completion(NO, [NSString stringWithFormat:@"新链接不可用（HTTP %ld）", (long)(http ? http.statusCode : 0)]);
        return;
      }
      NSString *encoding = http.allHeaderFields[@"Content-Encoding"];
      int64_t serverLength = encoding.length == 0 ? http.expectedContentLength : -1;
      if (task.totalBytes > 0 && serverLength > 0 && serverLength != task.totalBytes) {
        if (completion) completion(NO, @"新链接对应的文件总大小与原断点不一致，无法安全续传");
        return;
      }
      OrvexDownloadTaskRecord *updated = [task copy];
      updated.sourceURI = newURLString;
      if (serverLength > 0 && updated.totalBytes <= 0) updated.totalBytes = serverLength;
      updated.etag = http.allHeaderFields[@"ETag"];
      NSError *startErr = nil;
      [self startOrResumeTask:updated error:&startErr];
      if (completion) completion(startErr == nil, startErr.localizedDescription);
    }];
    [probeTask resume];
  });
}

#pragma mark - NSURLSessionDataDelegate

- (void)URLSession:(NSURLSession *)__unused session
          dataTask:(NSURLSessionDataTask *)dataTask
didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler
{
  NSString *taskId = _taskIdByDataTaskId[@(dataTask.taskIdentifier)];
  OrvexHTTPActiveStream *stream = taskId ? _streamsByTaskId[taskId] : nil;
  NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
  if (!stream || !http) {
    completionHandler(NSURLSessionResponseCancel);
    return;
  }

  NSInteger code = http.statusCode;
  if (code == 403 || code == 410) {
    [self persistPartMetadataForStream:stream];
    [stream closeFD];
    [_taskIdByDataTaskId removeObjectForKey:@(dataTask.taskIdentifier)];
    [_streamsByTaskId removeObjectForKey:taskId];
    [self.delegate httpEngineTask:taskId
                     updatedState:OrvexDownloadStateExpired
                  downloadedBytes:stream.downloadedBytes
                       totalBytes:stream.totalBytes
                  downloadRateBps:0
                             etag:stream.etag
                     errorMessage:@"下载链接已过期，请更新直链以 Relink 续传"];
    completionHandler(NSURLSessionResponseCancel);
    return;
  }

  if (code < 200 || code >= 300) {
    [self persistPartMetadataForStream:stream];
    [stream closeFD];
    [_taskIdByDataTaskId removeObjectForKey:@(dataTask.taskIdentifier)];
    [_streamsByTaskId removeObjectForKey:taskId];
    [self.delegate httpEngineTask:taskId
                     updatedState:OrvexDownloadStateError
                  downloadedBytes:stream.downloadedBytes
                       totalBytes:stream.totalBytes
                  downloadRateBps:0
                             etag:stream.etag
                     errorMessage:[NSString stringWithFormat:@"HTTP 下载失败（状态码 %ld）", (long)code]];
    completionHandler(NSURLSessionResponseCancel);
    return;
  }

  NSString *contentEncoding = http.allHeaderFields[@"Content-Encoding"];
  BOOL compressed = contentEncoding.length > 0 && ![contentEncoding.lowercaseString isEqualToString:@"identity"];
  if (code == 206) {
    NSString *cr = http.allHeaderFields[@"Content-Range"] ?: @"";
    NSRange slash = [cr rangeOfString:@"/"];
    if (slash.location != NSNotFound) {
      int64_t totalFromRange = [[cr substringFromIndex:slash.location + 1] longLongValue];
      if (totalFromRange > 0) stream.totalBytes = totalFromRange;
    }
  } else {
    // 200 OK resets write cursor to byte 0 cleanly.
    stream.downloadedBytes = 0;
    ftruncate(stream.fd, 0);
    if (!compressed && http.expectedContentLength > 0) {
      stream.totalBytes = http.expectedContentLength;
    }
  }
  NSString *etag = http.allHeaderFields[@"ETag"];
  if (etag.length > 0) stream.etag = etag;
  [self persistPartMetadataForStream:stream];
  completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)__unused session
          dataTask:(NSURLSessionDataTask *)dataTask
    didReceiveData:(NSData *)data
{
  NSString *taskId = _taskIdByDataTaskId[@(dataTask.taskIdentifier)];
  OrvexHTTPActiveStream *stream = taskId ? _streamsByTaskId[taskId] : nil;
  if (!stream || stream.fd < 0 || data.length == 0) return;

  const uint8_t *bytes = (const uint8_t *)data.bytes;
  size_t remaining = data.length;
  size_t writtenTotal = 0;
  while (remaining > 0) {
    ssize_t n = pwrite(stream.fd, bytes + writtenTotal, remaining, (off_t)(stream.downloadedBytes + writtenTotal));
    if (n <= 0) break;
    writtenTotal += (size_t)n;
    remaining -= (size_t)n;
  }
  stream.downloadedBytes += (int64_t)writtenTotal;

  CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
  CFTimeInterval dt = now - stream.lastRateSampleAt;
  if (dt >= 0.8) {
    stream.currentRateBps = (int64_t)((double)(stream.downloadedBytes - stream.lastRateSampleBytes) / dt);
    stream.lastRateSampleAt = now;
    stream.lastRateSampleBytes = stream.downloadedBytes;
    [self persistPartMetadataForStream:stream];
    [self.delegate httpEngineTask:taskId
                     updatedState:OrvexDownloadStateDownloading
                  downloadedBytes:stream.downloadedBytes
                       totalBytes:stream.totalBytes
                  downloadRateBps:stream.currentRateBps
                             etag:stream.etag
                     errorMessage:nil];
  }
  if (_downloadLimitBps > 0 && stream.currentRateBps > _downloadLimitBps) {
    usleep(50000);
  }
}

- (void)URLSession:(NSURLSession *)__unused session
              task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error
{
  NSString *taskId = _taskIdByDataTaskId[@(task.taskIdentifier)];
  OrvexHTTPActiveStream *stream = taskId ? _streamsByTaskId[taskId] : nil;
  if (!stream) return;

  [_taskIdByDataTaskId removeObjectForKey:@(task.taskIdentifier)];
  [_streamsByTaskId removeObjectForKey:taskId];

  if (error) {
    if ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled) {
      [self persistPartMetadataForStream:stream];
      [stream closeFD];
      return;
    }
    [self persistPartMetadataForStream:stream];
    [stream closeFD];
    [self.delegate httpEngineTask:taskId
                     updatedState:OrvexDownloadStateError
                  downloadedBytes:stream.downloadedBytes
                       totalBytes:stream.totalBytes
                  downloadRateBps:0
                             etag:stream.etag
                     errorMessage:(error.localizedDescription ?: @"HTTP 下载中断")];
    return;
  }

  [stream closeFD];
  int64_t finalTotal = stream.totalBytes > 0 ? stream.totalBytes : stream.downloadedBytes;
  [self.delegate httpEngineTask:taskId
                   updatedState:OrvexDownloadStateCompleted
                downloadedBytes:stream.downloadedBytes
                     totalBytes:finalTotal
                downloadRateBps:0
                           etag:stream.etag
                   errorMessage:nil];
}

@end
