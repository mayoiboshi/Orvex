#import "OrvexDanmakuService.h"
#import <CommonCrypto/CommonDigest.h>
#include <algorithm>
#include <cmath>

static constexpr uint64_t OrvexDanmakuHashPrefixBytes = 16ULL * 1024ULL * 1024ULL;
static constexpr NSUInteger OrvexDanmakuHashChunkBytes = 256U * 1024U;
static constexpr NSTimeInterval OrvexDanmakuCacheTTLSeconds = 7.0 * 24.0 * 60.0 * 60.0;

@implementation OrvexDanmakuEpisodeCandidate
@end

@implementation OrvexDanmakuLoadResult
@end

static NSURL *OrvexDanmakuCacheDirectory(void)
{
  NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory
                                                       inDomains:NSUserDomainMask].firstObject;
  if (!caches) return nil;
  NSURL *dir = [caches URLByAppendingPathComponent:@"OrvexDanmaku" isDirectory:YES];
  [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
  return dir;
}

static NSString *SanitizeCacheKey(NSString *raw)
{
  if (raw.length == 0) return @"";
  NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"];
  NSMutableString *out = [NSMutableString stringWithCapacity:raw.length];
  for (NSUInteger i = 0; i < raw.length; i++) {
    unichar ch = [raw characterAtIndex:i];
    [out appendString:[allowed characterIsMember:ch] ? [NSString stringWithCharacters:&ch length:1] : @"_"];
  }
  if (out.length > 96) return [out substringToIndex:96];
  return out;
}

static NSString *OrvexDanmakuCleanAnimeQuery(NSString *rawTitle, NSString *mediaName)
{
  NSString *candidate = rawTitle.length > 0 ? rawTitle : (mediaName ?: @"");
  candidate = [candidate stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (candidate.length == 0) return @"";
  // Strip trailing file extension if fallback came from filename.
  NSRegularExpression *extRx = [NSRegularExpression regularExpressionWithPattern:@"\\.(?:mkv|mp4|mov|m4v|avi|ts|flv|webm)$"
                                                                         options:NSRegularExpressionCaseInsensitive
                                                                           error:nil];
  candidate = [extRx stringByReplacingMatchesInString:candidate options:0 range:NSMakeRange(0, candidate.length) withTemplate:@""];
  // Strip bracketed release group tags [VCB-Studio], (1080p), 【...】.
  NSRegularExpression *tagRx = [NSRegularExpression regularExpressionWithPattern:@"(\\[[^\\]]*\\]|【[^】]*】|\\([^\\)]*(?:1080|720|2160|4K|HEVC|AVC|AAC|BDRip|WebRip|FLAC)[^\\)]*\\))"
                                                                         options:NSRegularExpressionCaseInsensitive
                                                                           error:nil];
  candidate = [tagRx stringByReplacingMatchesInString:candidate options:0 range:NSMakeRange(0, candidate.length) withTemplate:@" "];
  // Strip trailing episode numbers (e.g., S01E01 / EP01 / 第01话 / - 01).
  NSRegularExpression *epRx = [NSRegularExpression regularExpressionWithPattern:@"(?:\\s*-\\s*\\d{1,4}(?:v\\d)?|\\bS\\d{1,2}E\\d{1,4}\\b|\\bEP?\\d{1,4}\\b|第\\s*\\d{1,4}\\s*[集话話]).*$"
                                                                        options:NSRegularExpressionCaseInsensitive
                                                                          error:nil];
  candidate = [epRx stringByReplacingMatchesInString:candidate options:0 range:NSMakeRange(0, candidate.length) withTemplate:@""];
  candidate = [[candidate componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
               filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]].count > 0
      ? [[[candidate componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
          filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "]
      : @"";
  return candidate;
}

static NSInteger OrvexDanmakuExtractEpisodeNumber(NSString *rawTitle, NSString *mediaName)
{
  NSArray<NSString *> *sources = @[rawTitle ?: @"", mediaName ?: @""];
  NSArray<NSString *> *patterns = @[
    @"S\\d{1,2}E0*(\\d{1,4})\\b",
    @"\\bEP?0*(\\d{1,4})\\b",
    @"第\\s*0*(\\d{1,4})\\s*[集话話]",
    @"(?:^|[\\s\\-_\\[【])0*(\\d{1,3})(?:v\\d)?(?:$|[\\s\\]】\\.])",
  ];
  for (NSString *src in sources) {
    if (src.length == 0) continue;
    for (NSString *pat in patterns) {
      NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:pat
                                                                         options:NSRegularExpressionCaseInsensitive
                                                                           error:nil];
      NSTextCheckingResult *match = [rx firstMatchInString:src options:0 range:NSMakeRange(0, src.length)];
      if (match && match.numberOfRanges >= 2) {
        NSString *digits = [src substringWithRange:[match rangeAtIndex:1]];
        NSInteger ep = digits.integerValue;
        if (ep > 0) return ep;
      }
    }
  }
  return 0;
}

static NSString *HexDigest(const unsigned char *digest, CC_LONG len)
{
  NSMutableString *hex = [NSMutableString stringWithCapacity:(NSUInteger)len * 2];
  for (CC_LONG i = 0; i < len; i++) {
    [hex appendFormat:@"%02x", digest[i]];
  }
  return hex;
}

NSString *OrvexDanmakuComputeFile16MBMD5(NSURL *fileURL, uint64_t *outFileSize)
{
  if (fileURL == nil || !fileURL.isFileURL) return nil;
  BOOL scoped = [fileURL startAccessingSecurityScopedResource];
  @try {
    NSNumber *sizeNumber = nil;
    [fileURL getResourceValue:&sizeNumber forKey:NSURLFileSizeKey error:nil];
    if (sizeNumber == nil) {
      NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:fileURL.path error:nil];
      sizeNumber = attrs[NSFileSize];
    }
    if (outFileSize != NULL && sizeNumber != nil) {
      *outFileSize = sizeNumber.unsignedLongLongValue;
    }

    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:fileURL error:nil];
    if (handle == nil) return nil;
    @try {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
      CC_MD5_CTX ctx;
      CC_MD5_Init(&ctx);
      uint64_t remaining = OrvexDanmakuHashPrefixBytes;
      while (remaining > 0) {
        NSUInteger toRead = (NSUInteger)std::min<uint64_t>(remaining, OrvexDanmakuHashChunkBytes);
        NSData *chunk = [handle readDataOfLength:toRead];
        if (chunk.length == 0) break;
        CC_MD5_Update(&ctx, chunk.bytes, (CC_LONG)chunk.length);
        remaining -= chunk.length;
        if (chunk.length < toRead) break;
      }
      unsigned char digest[CC_MD5_DIGEST_LENGTH];
      CC_MD5_Final(digest, &ctx);
#pragma clang diagnostic pop
      return HexDigest(digest, CC_MD5_DIGEST_LENGTH);
    } @finally {
      [handle closeFile];
    }
  } @finally {
    if (scoped) [fileURL stopAccessingSecurityScopedResource];
  }
}

NSString *OrvexDanmakuBuildSignature(
    NSString *appId,
    int64_t timestamp,
    NSString *path,
    NSString *appSecret)
{
  NSString *cleanPath = path ?: @"/";
  NSRange qRange = [cleanPath rangeOfString:@"?"];
  if (qRange.location != NSNotFound) {
    cleanPath = [cleanPath substringToIndex:qRange.location];
  }
  if (![cleanPath hasPrefix:@"/"]) {
    cleanPath = [@"/" stringByAppendingString:cleanPath];
  }
  cleanPath = cleanPath.lowercaseString;
  NSString *raw = [NSString stringWithFormat:@"%@%lld%@%@",
                   appId ?: @"", timestamp, cleanPath, appSecret ?: @""];
  NSData *utf8 = [raw dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(utf8.bytes, (CC_LONG)utf8.length, digest);
  NSData *hashData = [NSData dataWithBytes:digest length:CC_SHA256_DIGEST_LENGTH];
  return [hashData base64EncodedStringWithOptions:0];
}

void OrvexDanmakuCacheStats(NSInteger *outCount, unsigned long long *outBytes)
{
  NSURL *dir = OrvexDanmakuCacheDirectory();
  if (!dir) {
    if (outCount) *outCount = 0;
    if (outBytes) *outBytes = 0;
    return;
  }
  NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:dir
                                                        includingPropertiesForKeys:@[NSURLFileSizeKey]
                                                                           options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                             error:nil];
  NSInteger count = 0;
  unsigned long long total = 0;
  for (NSURL *file in files ?: @[]) {
    if (![file.pathExtension.lowercaseString isEqualToString:@"json"]) continue;
    NSNumber *size = nil;
    [file getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
    count += 1;
    total += size.unsignedLongLongValue;
  }
  if (outCount) *outCount = count;
  if (outBytes) *outBytes = total;
}

void OrvexDanmakuClearCache(void)
{
  NSURL *dir = OrvexDanmakuCacheDirectory();
  if (!dir) return;
  NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:dir
                                                        includingPropertiesForKeys:nil
                                                                           options:0
                                                                             error:nil];
  for (NSURL *file in files ?: @[]) {
    [NSFileManager.defaultManager removeItemAtURL:file error:nil];
  }
}

@interface OrvexDanmakuService ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) dispatch_queue_t workQueue;
@property (nonatomic, strong) NSMutableSet<NSURLSessionDataTask *> *activeTasks;
@property (nonatomic, strong) NSLock *tasksLock;
@property (nonatomic, assign) NSUInteger requestEpoch;
@end

@implementation OrvexDanmakuService

+ (instancetype)sharedService
{
  static OrvexDanmakuService *instance = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    instance = [OrvexDanmakuService new];
  });
  return instance;
}

- (instancetype)init
{
  if (self = [super init]) {
    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
    cfg.timeoutIntervalForRequest = 14.0;
    cfg.timeoutIntervalForResource = 25.0;
    _session = [NSURLSession sessionWithConfiguration:cfg];
    _workQueue = dispatch_queue_create("dev.orvex.danmaku.service", DISPATCH_QUEUE_CONCURRENT);
    _activeTasks = [NSMutableSet new];
    _tasksLock = [NSLock new];
  }
  return self;
}

- (void)cancelActiveRequests
{
  [_tasksLock lock];
  _requestEpoch += 1;
  NSArray<NSURLSessionDataTask *> *tasks = _activeTasks.allObjects;
  [_activeTasks removeAllObjects];
  [_tasksLock unlock];
  for (NSURLSessionDataTask *task in tasks) {
    [task cancel];
  }
}

- (BOOL)isTransientNetworkError:(NSError *)error
{
  if (error == nil) return NO;
  if (![error.domain isEqualToString:NSURLErrorDomain]) return NO;
  return error.code == NSURLErrorTimedOut ||
      error.code == NSURLErrorNetworkConnectionLost ||
      error.code == NSURLErrorCannotConnectToHost ||
      error.code == NSURLErrorCannotFindHost;
}

- (BOOL)isTransientHTTPStatus:(NSInteger)statusCode
{
  return statusCode == 502 || statusCode == 503 || statusCode == 504;
}

- (BOOL)requiresOfficialCredentialsForBaseUrl:(NSString *)baseUrl
                                        appId:(NSString *)appId
                                    appSecret:(NSString *)appSecret
{
  NSString *cleanBase = OrvexDanmakuValidateHttpsBaseUrl(baseUrl, OrvexDanmakuDefaultApiBaseURL);
  BOOL isDefaultHost = [cleanBase caseInsensitiveCompare:OrvexDanmakuDefaultApiBaseURL] == NSOrderedSame;
  return isDefaultHost && (appId.length == 0 || appSecret.length == 0);
}

- (NSURLRequest *)buildRequestForPath:(NSString *)path
                                query:(NSDictionary<NSString *, NSString *> *)query
                               method:(NSString *)method
                             jsonBody:(NSDictionary *)jsonBody
                                appId:(NSString *)appId
                            appSecret:(NSString *)appSecret
                              baseUrl:(NSString *)baseUrl
{
  NSString *cleanBase = OrvexDanmakuValidateHttpsBaseUrl(baseUrl, OrvexDanmakuDefaultApiBaseURL);
  NSString *cleanPath = [path hasPrefix:@"/"] ? path : [@"/" stringByAppendingString:path];
  NSURLComponents *comp = [NSURLComponents componentsWithString:[cleanBase stringByAppendingString:cleanPath]];
  if (query.count > 0) {
    NSMutableArray<NSURLQueryItem *> *qItems = [NSMutableArray arrayWithCapacity:query.count];
    for (NSString *k in query) {
      [qItems addObject:[NSURLQueryItem queryItemWithName:k value:query[k]]];
    }
    comp.queryItems = qItems;
  }
  NSURL *url = comp.URL;
  if (!url) return nil;

  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
  req.HTTPMethod = method ?: @"GET";
  [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
  [req setValue:@"Orvex/1.0.0 (iOS; dev.orvex.orvex.rn)" forHTTPHeaderField:@"User-Agent"];

  if (appId.length > 0 && appSecret.length > 0) {
    int64_t ts = (int64_t)llround(NSDate.date.timeIntervalSince1970);
    NSString *sig = OrvexDanmakuBuildSignature(appId, ts, cleanPath, appSecret);
    [req setValue:appId forHTTPHeaderField:@"X-AppId"];
    [req setValue:@(ts).stringValue forHTTPHeaderField:@"X-Timestamp"];
    [req setValue:sig forHTTPHeaderField:@"X-Signature"];
  }
  if (jsonBody != nil) {
    NSData *body = [NSJSONSerialization dataWithJSONObject:jsonBody options:0 error:nil];
    req.HTTPBody = body;
    [req setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
  }
  return req;
}

- (void)performJsonRequest:(NSURLRequest *)request
                completion:(void (^)(id _Nullable json, NSData * _Nullable rawData, NSString * _Nullable error))completion
{
  [self performJsonRequest:request
         canRetryTransient:YES
                completion:completion];
}

- (void)performJsonRequest:(NSURLRequest *)request
         canRetryTransient:(BOOL)canRetryTransient
                completion:(void (^)(id _Nullable json, NSData * _Nullable rawData, NSString * _Nullable error))completion
{
  if (!request) {
    completion(nil, nil, @"无效的弹幕接口地址");
    return;
  }
  [_tasksLock lock];
  NSUInteger capturedEpoch = _requestEpoch;
  [_tasksLock unlock];
  __weak OrvexDanmakuService *weakSelf = self;
  __block NSURLSessionDataTask *task = nil;
  task = [_session dataTaskWithRequest:request
                     completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
    OrvexDanmakuService *strongSelf = weakSelf;
    BOOL epochStale = NO;
    if (strongSelf != nil) {
      [strongSelf->_tasksLock lock];
      if (task != nil) [strongSelf->_activeTasks removeObject:task];
      epochStale = (strongSelf->_requestEpoch != capturedEpoch);
      [strongSelf->_tasksLock unlock];
    }
    if (error != nil) {
      if (([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled) || epochStale) {
        completion(nil, nil, @"请求已取消");
        return;
      }
      if (canRetryTransient && strongSelf != nil && [strongSelf isTransientNetworkError:error]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), strongSelf->_workQueue, ^{
          [strongSelf->_tasksLock lock];
          BOOL cancelledWhileWaiting = (strongSelf->_requestEpoch != capturedEpoch);
          [strongSelf->_tasksLock unlock];
          if (cancelledWhileWaiting) {
            completion(nil, nil, @"请求已取消");
            return;
          }
          [strongSelf performJsonRequest:request canRetryTransient:NO completion:completion];
        });
        return;
      }
      completion(nil, nil, @"无法连接弹幕服务器，请检查网络或反代地址");
      return;
    }
    if (epochStale) {
      completion(nil, nil, @"请求已取消");
      return;
    }
    NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
    if (http == nil) {
      completion(nil, nil, @"弹幕服务器响应异常");
      return;
    }
    if (http.statusCode == 401 || http.statusCode == 403) {
      completion(nil, nil, @"弹弹play 鉴权失败（请核对 AppId、AppSecret 与本机时间）");
      return;
    }
    if (http.statusCode == 404) {
      completion(nil, nil, @"未找到对应弹幕资源（404）");
      return;
    }
    if (canRetryTransient && strongSelf != nil && [strongSelf isTransientHTTPStatus:http.statusCode]) {
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), strongSelf->_workQueue, ^{
        [strongSelf->_tasksLock lock];
        BOOL cancelledWhileWaiting = (strongSelf->_requestEpoch != capturedEpoch);
        [strongSelf->_tasksLock unlock];
        if (cancelledWhileWaiting) {
          completion(nil, nil, @"请求已取消");
          return;
        }
        [strongSelf performJsonRequest:request canRetryTransient:NO completion:completion];
      });
      return;
    }
    if (http.statusCode < 200 || http.statusCode >= 300) {
      completion(nil, nil, [NSString stringWithFormat:@"弹幕服务返回错误（%ld）", (long)http.statusCode]);
      return;
    }
    id json = data.length > 0 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (json == nil) {
      completion(nil, nil, @"弹幕接口返回的 JSON 格式无效");
      return;
    }
    completion(json, data, nil);
  }];
  if (task != nil) {
    [_tasksLock lock];
    [_activeTasks addObject:task];
    [_tasksLock unlock];
    [task resume];
  }
}

- (void)verifyConnectionWithAppId:(NSString *)appId
                        appSecret:(NSString *)appSecret
                          baseUrl:(NSString *)baseUrl
                       completion:(void (^)(BOOL ok, NSString * _Nullable message))completion
{
  NSString *cleanAppId = [appId stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
  NSString *cleanSecret = [appSecret stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
  NSString *cleanBase = OrvexDanmakuValidateHttpsBaseUrl(baseUrl, OrvexDanmakuDefaultApiBaseURL);

  if ([self requiresOfficialCredentialsForBaseUrl:cleanBase appId:cleanAppId appSecret:cleanSecret]) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(NO, @"官方域名 api.dandanplay.net 需同时填写 AppId 与 AppSecret；使用自定义免签反代请先修改 API 地址。");
    });
    return;
  }

  NSURLRequest *req = [self buildRequestForPath:@"/api/v2/search/episodes"
                                          query:@{@"anime": @"葬送的芙莉莲"}
                                         method:@"GET"
                                       jsonBody:nil
                                          appId:cleanAppId
                                      appSecret:cleanSecret
                                        baseUrl:cleanBase];
  [self performJsonRequest:req completion:^(id json, __unused NSData *rawData, NSString *error) {
    dispatch_async(dispatch_get_main_queue(), ^{
      if (error != nil) {
        completion(NO, error);
        return;
      }
      if ([json isKindOfClass:NSDictionary.class] && [json[@"success"] isKindOfClass:NSNumber.class] && ![json[@"success"] boolValue]) {
        NSString *msg = [json[@"errorMessage"] isKindOfClass:NSString.class] ? json[@"errorMessage"] : @"接口拒绝请求";
        completion(NO, msg);
        return;
      }
      completion(YES, @"弹幕源连接与签名验证成功");
    });
  }];
}

- (NSURL *)cacheURLForKey:(NSString *)cacheKey
{
  NSString *safe = SanitizeCacheKey(cacheKey);
  if (safe.length == 0) return nil;
  return [OrvexDanmakuCacheDirectory() URLByAppendingPathComponent:[safe stringByAppendingString:@".json"]];
}

- (OrvexDanmakuLoadResult *)readCachedResultForKey:(NSString *)cacheKey
{
  NSURL *url = [self cacheURLForKey:cacheKey];
  if (!url || ![NSFileManager.defaultManager fileExistsAtPath:url.path]) return nil;
  NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil];
  NSDate *mtime = attrs[NSFileModificationDate];
  if (mtime && [NSDate.date timeIntervalSinceDate:mtime] > OrvexDanmakuCacheTTLSeconds) {
    return nil;
  }
  NSData *data = [NSData dataWithContentsOfURL:url];
  if (data.length == 0) return nil;
  id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  if (![json isKindOfClass:NSDictionary.class]) return nil;
  NSArray<OrvexDanmakuComment *> *comments = OrvexDanmakuParseDandanJSON(data);
  if (comments.count == 0) return nil;
  OrvexDanmakuLoadResult *res = [OrvexDanmakuLoadResult new];
  res.comments = comments;
  res.candidates = @[];
  res.episodeId = [json[@"episodeId"] isKindOfClass:NSNumber.class] ? [(NSNumber *)json[@"episodeId"] integerValue] : 0;
  res.episodeTitle = [json[@"episodeTitle"] isKindOfClass:NSString.class] ? json[@"episodeTitle"] : @"已缓存弹幕";
  res.sourceSummary = [NSString stringWithFormat:@"本地缓存 · %lu 条", (unsigned long)comments.count];
  return res;
}

- (void)writeCacheForKey:(NSString *)cacheKey
               episodeId:(NSInteger)episodeId
            episodeTitle:(NSString *)episodeTitle
             rawJsonData:(NSData *)rawJsonData
{
  if (cacheKey.length == 0 || rawJsonData.length == 0) return;
  id parsed = [NSJSONSerialization JSONObjectWithData:rawJsonData options:0 error:nil];
  if (![parsed isKindOfClass:NSDictionary.class]) return;
  NSMutableDictionary *wrapped = [(NSDictionary *)parsed mutableCopy];
  wrapped[@"episodeId"] = @(episodeId);
  if (episodeTitle.length > 0) wrapped[@"episodeTitle"] = episodeTitle;
  NSData *encoded = [NSJSONSerialization dataWithJSONObject:wrapped options:0 error:nil];
  NSURL *url = [self cacheURLForKey:cacheKey];
  if (url && encoded.length > 0) {
    [encoded writeToURL:url atomically:YES];
  }
}

- (OrvexDanmakuLoadResult *)tryFindSidecarDanmakuForMediaURL:(NSURL *)mediaURL
{
  if (!mediaURL || !mediaURL.isFileURL) return nil;
  NSURL *dir = [mediaURL URLByDeletingLastPathComponent];
  NSString *base = [[mediaURL lastPathComponent] stringByDeletingPathExtension];
  if (!dir || base.length == 0) return nil;
  NSArray<NSString *> *candidates = @[
    [base stringByAppendingString:@".xml"],
    [base stringByAppendingString:@".danmaku.xml"],
    [base stringByAppendingString:@".danmaku.json"],
    [base stringByAppendingString:@".json"],
  ];
  BOOL scoped = [dir startAccessingSecurityScopedResource];
  @try {
    for (NSString *name in candidates) {
      NSURL *fileURL = [dir URLByAppendingPathComponent:name];
      if (![NSFileManager.defaultManager fileExistsAtPath:fileURL.path]) continue;
      NSData *data = [NSData dataWithContentsOfURL:fileURL];
      if (data.length == 0) continue;
      BOOL isXML = [name.pathExtension.lowercaseString isEqualToString:@"xml"];
      NSArray<OrvexDanmakuComment *> *comments = isXML
          ? OrvexDanmakuParseBilibiliXML(data)
          : OrvexDanmakuParseDandanJSON(data);
      if (comments.count == 0) continue;
      OrvexDanmakuLoadResult *res = [OrvexDanmakuLoadResult new];
      res.comments = comments;
      res.candidates = @[];
      res.episodeId = 0;
      res.episodeTitle = name;
      res.sourceSummary = [NSString stringWithFormat:@"同目录 %@ · %lu 条",
                           name.pathExtension.uppercaseString, (unsigned long)comments.count];
      res.fromLocalFile = YES;
      return res;
    }
    return nil;
  } @finally {
    if (scoped) [dir stopAccessingSecurityScopedResource];
  }
}

- (void)loadLocalFileAtURL:(NSURL *)fileURL
                completion:(void (^)(OrvexDanmakuLoadResult * _Nullable result, NSString * _Nullable errorMessage))completion
{
  if (!fileURL || !fileURL.isFileURL) {
    dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, @"无效的本地弹幕文件路径"); });
    return;
  }
  dispatch_async(_workQueue, ^{
    BOOL scoped = [fileURL startAccessingSecurityScopedResource];
    NSData *data = nil;
    @try {
      data = [NSData dataWithContentsOfURL:fileURL];
    } @finally {
      if (scoped) [fileURL stopAccessingSecurityScopedResource];
    }
    if (data.length == 0) {
      dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, @"读取本地弹幕文件失败或文件为空"); });
      return;
    }
    NSString *ext = fileURL.pathExtension.lowercaseString;
    NSArray<OrvexDanmakuComment *> *comments = nil;
    if ([ext isEqualToString:@"xml"]) {
      comments = OrvexDanmakuParseBilibiliXML(data);
    } else if ([ext isEqualToString:@"json"]) {
      comments = OrvexDanmakuParseDandanJSON(data);
    } else {
      comments = OrvexDanmakuParseBilibiliXML(data);
      if (comments.count == 0) comments = OrvexDanmakuParseDandanJSON(data);
    }
    if (comments.count == 0) {
      dispatch_async(dispatch_get_main_queue(), ^{
        completion(nil, @"未解析到有效弹幕（支持 B 站 XML 或弹弹play JSON）");
      });
      return;
    }
    OrvexDanmakuLoadResult *res = [OrvexDanmakuLoadResult new];
    res.comments = comments;
    res.candidates = @[];
    res.episodeId = 0;
    res.episodeTitle = fileURL.lastPathComponent ?: @"本地弹幕";
    res.sourceSummary = [NSString stringWithFormat:@"本地文件 · %lu 条", (unsigned long)comments.count];
    res.fromLocalFile = YES;
    dispatch_async(dispatch_get_main_queue(), ^{ completion(res, nil); });
  });
}

- (NSArray<OrvexDanmakuEpisodeCandidate *> *)parseMatchCandidates:(id)json
{
  if (![json isKindOfClass:NSDictionary.class] || ![json[@"matches"] isKindOfClass:NSArray.class]) {
    return @[];
  }
  NSMutableArray<OrvexDanmakuEpisodeCandidate *> *list = [NSMutableArray new];
  for (id itemObj in (NSArray *)json[@"matches"]) {
    if (![itemObj isKindOfClass:NSDictionary.class]) continue;
    NSDictionary *item = itemObj;
    NSNumber *epId = [item[@"episodeId"] isKindOfClass:NSNumber.class] ? item[@"episodeId"] : nil;
    if (!epId || epId.integerValue <= 0) continue;
    OrvexDanmakuEpisodeCandidate *cand = [OrvexDanmakuEpisodeCandidate new];
    cand.episodeId = epId.integerValue;
    cand.animeTitle = [item[@"animeTitle"] isKindOfClass:NSString.class] ? item[@"animeTitle"] : @"";
    cand.episodeTitle = [item[@"episodeTitle"] isKindOfClass:NSString.class] ? item[@"episodeTitle"] : @"";
    cand.typeDescription = [item[@"typeDescription"] isKindOfClass:NSString.class] ? item[@"typeDescription"] : @"";
    [list addObject:cand];
  }
  return list;
}

- (NSArray<OrvexDanmakuEpisodeCandidate *> *)parseSearchCandidates:(id)json
{
  if (![json isKindOfClass:NSDictionary.class] || ![json[@"animes"] isKindOfClass:NSArray.class]) {
    return @[];
  }
  NSMutableArray<OrvexDanmakuEpisodeCandidate *> *list = [NSMutableArray new];
  for (id animeObj in (NSArray *)json[@"animes"]) {
    if (![animeObj isKindOfClass:NSDictionary.class]) continue;
    NSDictionary *anime = animeObj;
    NSString *animeTitle = [anime[@"animeTitle"] isKindOfClass:NSString.class] ? anime[@"animeTitle"] : @"";
    NSString *typeDesc = [anime[@"typeDescription"] isKindOfClass:NSString.class] ? anime[@"typeDescription"] : @"";
    NSArray *episodes = [anime[@"episodes"] isKindOfClass:NSArray.class] ? anime[@"episodes"] : @[];
    for (id epObj in episodes) {
      if (![epObj isKindOfClass:NSDictionary.class]) continue;
      NSDictionary *ep = epObj;
      NSNumber *epId = [ep[@"episodeId"] isKindOfClass:NSNumber.class] ? ep[@"episodeId"] : nil;
      if (!epId || epId.integerValue <= 0) continue;
      OrvexDanmakuEpisodeCandidate *cand = [OrvexDanmakuEpisodeCandidate new];
      cand.episodeId = epId.integerValue;
      cand.animeTitle = animeTitle;
      cand.episodeTitle = [ep[@"episodeTitle"] isKindOfClass:NSString.class] ? ep[@"episodeTitle"] : @"";
      cand.typeDescription = typeDesc;
      [list addObject:cand];
      if (list.count >= 40) return list;
    }
  }
  return list;
}

- (void)searchEpisodesWithQuery:(NSString *)query
                     completion:(void (^)(NSArray<OrvexDanmakuEpisodeCandidate *> *candidates, NSString * _Nullable errorMessage))completion
{
  NSString *trimmed = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
  if (trimmed.length == 0) {
    dispatch_async(dispatch_get_main_queue(), ^{ completion(@[], @"请输入番剧名称"); });
    return;
  }
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  if ([self requiresOfficialCredentialsForBaseUrl:prefs.apiBaseUrl appId:prefs.appId appSecret:prefs.appSecret]) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(@[], @"未配置弹弹play AppId / AppSecret，请先前往「设置 → 播放 → 弹幕与屏蔽词设置」填写，或导入本地 XML 弹幕。");
    });
    return;
  }
  NSURLRequest *req = [self buildRequestForPath:@"/api/v2/search/episodes"
                                          query:@{@"anime": trimmed}
                                         method:@"GET"
                                       jsonBody:nil
                                          appId:prefs.appId
                                      appSecret:prefs.appSecret
                                        baseUrl:prefs.apiBaseUrl];
  [self performJsonRequest:req completion:^(id json, __unused NSData *rawData, NSString *error) {
    if (error != nil) {
      dispatch_async(dispatch_get_main_queue(), ^{ completion(@[], error); });
      return;
    }
    NSArray<OrvexDanmakuEpisodeCandidate *> *list = [self parseSearchCandidates:json];
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(list, list.count == 0 ? @"未搜到匹配的番剧分集" : nil);
    });
  }];
}

- (void)fetchCommentsForEpisodeId:(NSInteger)episodeId
                     episodeTitle:(NSString *)episodeTitle
                         cacheKey:(NSString * _Nullable)cacheKey
                       completion:(void (^)(OrvexDanmakuLoadResult * _Nullable result, NSString * _Nullable errorMessage))completion
{
  if (episodeId <= 0) {
    dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, @"无效的弹幕剧集 ID"); });
    return;
  }
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  if ([self requiresOfficialCredentialsForBaseUrl:prefs.apiBaseUrl appId:prefs.appId appSecret:prefs.appSecret]) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"未配置弹弹play AppId / AppSecret");
    });
    return;
  }
  NSString *path = [NSString stringWithFormat:@"/api/v2/comment/%ld", (long)episodeId];
  NSURLRequest *req = [self buildRequestForPath:path
                                          query:@{
                                            @"withRelated": @"true",
                                            @"chConvert": @(prefs.chConvert).stringValue,
                                          }
                                         method:@"GET"
                                       jsonBody:nil
                                          appId:prefs.appId
                                      appSecret:prefs.appSecret
                                        baseUrl:prefs.apiBaseUrl];
  [self performJsonRequest:req completion:^(__unused id json, NSData *rawData, NSString *error) {
    if (error != nil) {
      dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, error); });
      return;
    }
    NSArray<OrvexDanmakuComment *> *comments = OrvexDanmakuParseDandanJSON(rawData);
    NSString *effectiveCacheKey = cacheKey.length > 0 ? cacheKey : [NSString stringWithFormat:@"ep_%ld", (long)episodeId];
    if (comments.count > 0) {
      [self writeCacheForKey:effectiveCacheKey episodeId:episodeId episodeTitle:episodeTitle rawJsonData:rawData];
    }
    OrvexDanmakuLoadResult *res = [OrvexDanmakuLoadResult new];
    res.comments = comments;
    res.candidates = @[];
    res.episodeId = episodeId;
    res.episodeTitle = episodeTitle.length > 0 ? episodeTitle : [NSString stringWithFormat:@"剧集 #%ld", (long)episodeId];
    res.sourceSummary = comments.count > 0
        ? [NSString stringWithFormat:@"在线聚合 · %lu 条", (unsigned long)comments.count]
        : @"在线匹配成功（该集暂无弹幕）";
    dispatch_async(dispatch_get_main_queue(), ^{ completion(res, nil); });
  }];
}

- (void)autoLoadForMediaURL:(NSURL *)mediaURL
                  mediaName:(NSString *)mediaName
               displayTitle:(NSString *)displayTitle
                durationSec:(double)durationSec
               forceRefresh:(BOOL)forceRefresh
                 tokenCheck:(BOOL (^)(void))tokenCheck
                 completion:(void (^)(OrvexDanmakuLoadResult * _Nullable result, NSString * _Nullable errorMessage))completion
{
  dispatch_async(_workQueue, ^{
    if (tokenCheck && !tokenCheck()) return;
    if (!forceRefresh) {
      OrvexDanmakuLoadResult *sidecar = [self tryFindSidecarDanmakuForMediaURL:mediaURL];
      if (sidecar != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
          if (!tokenCheck || tokenCheck()) completion(sidecar, nil);
        });
        return;
      }
    }

    uint64_t fileSize = 0;
    NSString *md5 = mediaURL.isFileURL ? OrvexDanmakuComputeFile16MBMD5(mediaURL, &fileSize) : nil;
    NSString *cacheKey = md5.length > 0 ? md5 : (mediaName ?: @"");

    if (!forceRefresh && cacheKey.length > 0) {
      OrvexDanmakuLoadResult *cached = [self readCachedResultForKey:cacheKey];
      if (cached != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
          if (!tokenCheck || tokenCheck()) completion(cached, nil);
        });
        return;
      }
    }

    OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
    if ([self requiresOfficialCredentialsForBaseUrl:prefs.apiBaseUrl appId:prefs.appId appSecret:prefs.appSecret]) {
      dispatch_async(dispatch_get_main_queue(), ^{
        if (!tokenCheck || tokenCheck()) {
          completion(nil, @"未配置弹弹play凭证，可点击导入本地 XML 弹幕或到设置填写");
        }
      });
      return;
    }

    NSString *fileName = mediaName.length > 0 ? mediaName : (mediaURL.lastPathComponent ?: @"video.mkv");
    NSMutableDictionary *matchBody = [@{@"fileName": fileName} mutableCopy];
    if (md5.length == 32 && fileSize > 0) {
      matchBody[@"fileHash"] = md5;
      matchBody[@"fileSize"] = @(fileSize);
      matchBody[@"matchMode"] = @"hashAndFileName";
    } else {
      matchBody[@"fileHash"] = @"00000000000000000000000000000000";
      matchBody[@"fileSize"] = @(fileSize);
      matchBody[@"matchMode"] = @"fileNameOnly";
    }
    if (std::isfinite(durationSec) && durationSec > 1.0) {
      matchBody[@"videoDuration"] = @((NSInteger)llround(durationSec));
    }

    NSURLRequest *matchReq = [self buildRequestForPath:@"/api/v2/match"
                                                 query:nil
                                                method:@"POST"
                                              jsonBody:matchBody
                                                 appId:prefs.appId
                                             appSecret:prefs.appSecret
                                               baseUrl:prefs.apiBaseUrl];
    [self performJsonRequest:matchReq completion:^(id json, __unused NSData *rawData, NSString *error) {
      if (tokenCheck && !tokenCheck()) return;
      NSArray<OrvexDanmakuEpisodeCandidate *> *candidates = error == nil ? [self parseMatchCandidates:json] : @[];
      BOOL isMatched = [json isKindOfClass:NSDictionary.class] &&
          [json[@"isMatched"] isKindOfClass:NSNumber.class] && [json[@"isMatched"] boolValue];

      if (candidates.count > 0 && (isMatched || candidates.count == 1)) {
        OrvexDanmakuEpisodeCandidate *top = candidates.firstObject;
        NSString *epLabel = top.animeTitle.length > 0 && top.episodeTitle.length > 0
            ? [NSString stringWithFormat:@"%@ · %@", top.animeTitle, top.episodeTitle]
            : (top.episodeTitle.length > 0 ? top.episodeTitle : top.animeTitle);
        [self fetchCommentsForEpisodeId:top.episodeId
                           episodeTitle:epLabel
                               cacheKey:cacheKey
                             completion:^(OrvexDanmakuLoadResult *res, NSString *commentErr) {
          if (tokenCheck && !tokenCheck()) return;
          if (res != nil) res.candidates = candidates;
          completion(res, commentErr);
        }];
        return;
      }

      NSString *cleanQuery = OrvexDanmakuCleanAnimeQuery(displayTitle, mediaName);
      if (cleanQuery.length < 2) {
        dispatch_async(dispatch_get_main_queue(), ^{
          if (!tokenCheck || tokenCheck()) {
            completion(nil, error ?: @"未自动匹配到对应番剧集，可手动搜番");
          }
        });
        return;
      }

      [self searchEpisodesWithQuery:cleanQuery completion:^(NSArray<OrvexDanmakuEpisodeCandidate *> *searchCands, NSString *searchErr) {
        if (tokenCheck && !tokenCheck()) return;
        NSArray<OrvexDanmakuEpisodeCandidate *> *merged = candidates.count > 0 ? candidates : searchCands;
        if (merged.count == 0) {
          completion(nil, searchErr ?: error ?: @"未自动匹配到对应番剧，请手动搜番选择");
          return;
        }
        NSInteger targetEp = OrvexDanmakuExtractEpisodeNumber(displayTitle, mediaName);
        NSMutableArray<OrvexDanmakuEpisodeCandidate *> *epMatched = [NSMutableArray new];
        if (targetEp > 0) {
          for (OrvexDanmakuEpisodeCandidate *cand in merged) {
            if (OrvexDanmakuExtractEpisodeNumber(cand.episodeTitle, @"") == targetEp) {
              [epMatched addObject:cand];
            }
          }
        }
        NSArray<OrvexDanmakuEpisodeCandidate *> *exactPool = epMatched.count > 0
            ? epMatched
            : (targetEp > 0 ? @[] : merged);
        if (exactPool.count != 1) {
          OrvexDanmakuLoadResult *ambiguous = [OrvexDanmakuLoadResult new];
          ambiguous.comments = @[];
          ambiguous.candidates = epMatched.count > 0 ? epMatched : merged;
          ambiguous.episodeId = 0;
          ambiguous.episodeTitle = @"";
          ambiguous.sourceSummary = targetEp > 0
              ? [NSString stringWithFormat:@"未唯一匹配第 %ld 集，请手动选择", (long)targetEp]
              : @"匹配到多个候选分集，请手动选择";
          completion(ambiguous, nil);
          return;
        }
        OrvexDanmakuEpisodeCandidate *first = exactPool.firstObject;
        NSString *epLabel = first.animeTitle.length > 0 && first.episodeTitle.length > 0
            ? [NSString stringWithFormat:@"%@ · %@", first.animeTitle, first.episodeTitle]
            : (first.episodeTitle.length > 0 ? first.episodeTitle : first.animeTitle);
        [self fetchCommentsForEpisodeId:first.episodeId
                           episodeTitle:epLabel
                               cacheKey:cacheKey
                             completion:^(OrvexDanmakuLoadResult *res, NSString *commentErr) {
          if (tokenCheck && !tokenCheck()) return;
          if (res != nil) res.candidates = merged;
          completion(res, commentErr);
        }];
      }];
    }];
  });
}

@end
