#import "OrvexOnlineSubtitleService.h"
#import <Security/Security.h>

NS_ASSUME_NONNULL_BEGIN

NSString *const OrvexOnlineSubtitleAssrtTokenKey = @"orvex.onlineSubtitle.assrtToken";
static NSString *const OrvexOnlineSubtitleKeychainService = @"dev.orvex.orvex.onlineSubtitle";
static NSString *const OrvexOnlineSubtitleKeychainAccount = @"assrtToken";
static const NSUInteger kOrvexOnlineSubtitleMaxBytes = 10u * 1024u * 1024u;

static NSMutableDictionary *OrvexOnlineSubtitleKeychainQuery(void)
{
  return [@{
    (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
    (__bridge id)kSecAttrService: OrvexOnlineSubtitleKeychainService,
    (__bridge id)kSecAttrAccount: OrvexOnlineSubtitleKeychainAccount,
  } mutableCopy];
}

static void OrvexOnlineSubtitleWriteKeychainToken(NSString *trimmed)
{
  NSMutableDictionary *query = OrvexOnlineSubtitleKeychainQuery();
  if (trimmed.length == 0) {
    SecItemDelete((__bridge CFDictionaryRef)query);
    return;
  }
  NSData *data = [trimmed dataUsingEncoding:NSUTF8StringEncoding];
  if (!data) return;
  NSDictionary *update = @{
    (__bridge id)kSecValueData: data,
    (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
  };
  OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)update);
  if (status == errSecItemNotFound) {
    NSMutableDictionary *addQuery = [query mutableCopy];
    [addQuery addEntriesFromDictionary:update];
    SecItemAdd((__bridge CFDictionaryRef)addQuery, NULL);
  }
}

NSString *OrvexOnlineSubtitleReadAssrtToken(void)
{
  NSMutableDictionary *query = OrvexOnlineSubtitleKeychainQuery();
  query[(__bridge id)kSecReturnData] = @YES;
  query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
  CFTypeRef result = NULL;
  OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
  if (status == errSecSuccess && result != NULL) {
    NSData *data = CFBridgingRelease(result);
    NSString *stored = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSString *trimmed = [stored stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([NSUserDefaults.standardUserDefaults objectForKey:OrvexOnlineSubtitleAssrtTokenKey] != nil) {
      [NSUserDefaults.standardUserDefaults removeObjectForKey:OrvexOnlineSubtitleAssrtTokenKey];
    }
    return trimmed.length ? trimmed : @"";
  }
  if (result != NULL) CFRelease(result);
  NSString *legacy = [NSUserDefaults.standardUserDefaults stringForKey:OrvexOnlineSubtitleAssrtTokenKey];
  NSString *trimmedLegacy = [legacy stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (legacy != nil) {
    if (trimmedLegacy.length > 0) {
      OrvexOnlineSubtitleWriteKeychainToken(trimmedLegacy);
    }
    [NSUserDefaults.standardUserDefaults removeObjectForKey:OrvexOnlineSubtitleAssrtTokenKey];
  }
  return trimmedLegacy.length ? trimmedLegacy : @"";
}

void OrvexOnlineSubtitleWriteAssrtToken(NSString * _Nullable token)
{
  NSString *trimmed = [token stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
  OrvexOnlineSubtitleWriteKeychainToken(trimmed);
  [NSUserDefaults.standardUserDefaults removeObjectForKey:OrvexOnlineSubtitleAssrtTokenKey];
}

NSString *OrvexOnlineSubtitleDefaultQuery(NSString * _Nullable displayTitle,
                                          NSString * _Nullable mediaName)
{
  NSString *raw = displayTitle.length > 0 ? displayTitle : (mediaName ?: @"");
  if (raw.length == 0) return @"";
  NSString *text = [raw copy];
  NSString *ext = text.pathExtension.lowercaseString;
  if ([@[@"mkv", @"mp4", @"mov", @"avi", @"ts", @"m2ts", @"webm", @"flv", @"rmvb"] containsObject:ext]) {
    text = [text stringByDeletingPathExtension];
  }
  NSRegularExpression *brackets =
      [NSRegularExpression regularExpressionWithPattern:@"(\\[[^\\]]*\\]|【[^】]*】|\\([^\\)]*\\))"
                                                options:0 error:nil];
  NSString *unbracketed = [brackets stringByReplacingMatchesInString:text
                                                             options:0
                                                               range:NSMakeRange(0, text.length)
                                                          withTemplate:@" "];
  if ([unbracketed stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length >= 2) {
    text = unbracketed;
  }
  text = [text stringByReplacingOccurrencesOfString:@"·" withString:@" "];
  text = [text stringByReplacingOccurrencesOfString:@"_" withString:@" "];
  NSRegularExpression *episodeRx =
      [NSRegularExpression regularExpressionWithPattern:@"第\\s*0*(\\d{1,4})\\s*[集话話]"
                                                options:0 error:nil];
  text = [episodeRx stringByReplacingMatchesInString:text
                                             options:0
                                               range:NSMakeRange(0, text.length)
                                          withTemplate:@" $1 "];
  NSRegularExpression *spaces = [NSRegularExpression regularExpressionWithPattern:@"\\s+" options:0 error:nil];
  text = [spaces stringByReplacingMatchesInString:text
                                          options:0
                                            range:NSMakeRange(0, text.length)
                                       withTemplate:@" "];
  return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

BOOL OrvexOnlineSubtitleSupportedExtension(NSString * _Nullable ext)
{
  if (!ext.length) return NO;
  return [@[@"ass", @"ssa", @"srt", @"vtt"] containsObject:ext.lowercaseString];
}

NSURL * _Nullable OrvexOnlineSubtitleSecureURL(NSString * _Nullable raw)
{
  if (![raw isKindOfClass:NSString.class]) return nil;
  NSString *trimmed = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (trimmed.length == 0) return nil;
  NSURL *url = [NSURL URLWithString:trimmed];
  if (!url || ![url.scheme.lowercaseString isEqualToString:@"https"] || url.host.length == 0) {
    return nil;
  }
  return url;
}

BOOL OrvexOnlineSubtitleHTTPResponseValid(NSURLResponse * _Nullable response)
{
  if (![response isKindOfClass:NSHTTPURLResponse.class]) return NO;
  NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
  if (http.statusCode < 200 || http.statusCode >= 300) return NO;
  return OrvexOnlineSubtitleSecureURL(http.URL.absoluteString) != nil;
}

@interface OrvexOnlineSubtitleStreamState : NSObject
@property (nonatomic, strong) NSMutableData *buffer;
@property (nonatomic, strong, nullable) NSURLResponse *response;
@property (nonatomic, strong, nullable) NSError *limitError;
@property (nonatomic, copy) void (^completion)(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error);
@end

@implementation OrvexOnlineSubtitleStreamState
@end

@interface OrvexOnlineSubtitleSessionDelegate : NSObject <NSURLSessionTaskDelegate, NSURLSessionDataDelegate>
- (void)registerDataTask:(NSURLSessionDataTask *)task
              completion:(void (^)(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error))completion;
@end

@implementation OrvexOnlineSubtitleSessionDelegate {
  NSMutableDictionary<NSNumber *, OrvexOnlineSubtitleStreamState *> *_streams;
  NSLock *_lock;
}

- (instancetype)init
{
  if (self = [super init]) {
    _streams = [NSMutableDictionary new];
    _lock = [NSLock new];
  }
  return self;
}

- (void)registerDataTask:(NSURLSessionDataTask *)task
              completion:(void (^)(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error))completion
{
  OrvexOnlineSubtitleStreamState *state = [OrvexOnlineSubtitleStreamState new];
  state.buffer = [NSMutableData new];
  state.completion = completion;
  [_lock lock];
  _streams[@(task.taskIdentifier)] = state;
  [_lock unlock];
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request
 completionHandler:(void (^)(NSURLRequest * _Nullable))completionHandler
{
  (void)session;
  (void)task;
  (void)response;
  if (OrvexOnlineSubtitleSecureURL(request.URL.absoluteString) != nil) {
    completionHandler(request);
  } else {
    completionHandler(nil);
  }
}

- (void)URLSession:(NSURLSession *)session
          dataTask:(NSURLSessionDataTask *)dataTask
didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler
{
  (void)session;
  [_lock lock];
  OrvexOnlineSubtitleStreamState *state = _streams[@(dataTask.taskIdentifier)];
  if (!state) {
    [_lock unlock];
    completionHandler(NSURLSessionResponseAllow);
    return;
  }
  state.response = response;
  if (!OrvexOnlineSubtitleHTTPResponseValid(response)) {
    state.limitError = [NSError errorWithDomain:@"OrvexOnlineSubtitle"
                                           code:20
                                       userInfo:@{NSLocalizedDescriptionKey: @"字幕服务返回异常状态或非 HTTPS 响应"}];
    [_lock unlock];
    completionHandler(NSURLSessionResponseCancel);
    return;
  }
  if (response.expectedContentLength > (long long)kOrvexOnlineSubtitleMaxBytes) {
    state.limitError = [NSError errorWithDomain:@"OrvexOnlineSubtitle"
                                           code:21
                                       userInfo:@{NSLocalizedDescriptionKey: @"字幕文件体积超出 10MB 限制"}];
    [_lock unlock];
    completionHandler(NSURLSessionResponseCancel);
    return;
  }
  [_lock unlock];
  completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session
          dataTask:(NSURLSessionDataTask *)dataTask
    didReceiveData:(NSData *)data
{
  (void)session;
  BOOL abortTask = NO;
  [_lock lock];
  OrvexOnlineSubtitleStreamState *state = _streams[@(dataTask.taskIdentifier)];
  if (state) {
    if (state.buffer.length + data.length > kOrvexOnlineSubtitleMaxBytes) {
      state.limitError = [NSError errorWithDomain:@"OrvexOnlineSubtitle"
                                             code:21
                                         userInfo:@{NSLocalizedDescriptionKey: @"字幕文件体积超出 10MB 限制"}];
      abortTask = YES;
    } else {
      [state.buffer appendData:data];
    }
  }
  [_lock unlock];
  if (abortTask) {
    [dataTask cancel];
  }
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
didCompleteWithError:(nullable NSError *)error
{
  (void)session;
  [_lock lock];
  OrvexOnlineSubtitleStreamState *state = _streams[@(task.taskIdentifier)];
  if (state) {
    [_streams removeObjectForKey:@(task.taskIdentifier)];
  }
  [_lock unlock];
  if (!state || !state.completion) return;
  NSError *effectiveError = state.limitError ?: error;
  NSData *payload = effectiveError ? nil : [state.buffer copy];
  state.completion(payload, state.response ?: task.response, effectiveError);
}
@end

static OrvexOnlineSubtitleSessionDelegate *OrvexOnlineSubtitleSharedDelegate(void)
{
  static OrvexOnlineSubtitleSessionDelegate *delegate = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    delegate = [OrvexOnlineSubtitleSessionDelegate new];
  });
  return delegate;
}

static NSURLSession *OrvexOnlineSubtitleURLSession(void)
{
  static NSURLSession *session = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.timeoutIntervalForRequest = 12.0;
    config.timeoutIntervalForResource = 20.0;
    session = [NSURLSession sessionWithConfiguration:config
                                              delegate:OrvexOnlineSubtitleSharedDelegate()
                                         delegateQueue:nil];
  });
  return session;
}

void OrvexOnlineSubtitleSearch(
    NSString *query,
    void (^completion)(NSArray<NSDictionary *> *items, NSString * _Nullable error))
{
  NSString *trimmed = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (!trimmed.length) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(@[], @"请输入剧集名称或关键词");
    });
    return;
  }
  NSString *assrtToken = OrvexOnlineSubtitleReadAssrtToken();
  dispatch_group_t group = dispatch_group_create();

  __block NSMutableArray<NSDictionary *> *xunleiItems = [NSMutableArray new];
  __block NSMutableArray<NSDictionary *> *assrtItems = [NSMutableArray new];
  __block NSString *xunleiError = nil;
  __block NSString *assrtError = nil;

  // 1. Xunlei public direct-link source (zero-config, HTTPS only)
  NSURLComponents *xunleiComps = [NSURLComponents componentsWithString:@"https://api-shoulei-ssl.xunlei.com/oracle/subtitle"];
  xunleiComps.queryItems = @[[NSURLQueryItem queryItemWithName:@"name" value:trimmed]];
  NSURL *xunleiURL = OrvexOnlineSubtitleSecureURL(xunleiComps.URL.absoluteString);
  if (xunleiURL) {
    dispatch_group_enter(group);
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:xunleiURL];
    req.timeoutInterval = 12.0;
    [[OrvexOnlineSubtitleURLSession() dataTaskWithRequest:req
                                        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
      if (error || !data || !OrvexOnlineSubtitleHTTPResponseValid(response)) {
        xunleiError = error.localizedDescription ?: @"网络字幕搜索失败";
      } else {
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *list = [json isKindOfClass:NSDictionary.class] && [json[@"data"] isKindOfClass:NSArray.class]
            ? json[@"data"] : nil;
        for (id entry in list ?: @[]) {
          if (![entry isKindOfClass:NSDictionary.class]) continue;
          NSString *rawURL = [entry[@"url"] isKindOfClass:NSString.class] ? entry[@"url"] : @"";
          NSURL *parsedURL = OrvexOnlineSubtitleSecureURL(rawURL);
          if (!parsedURL) continue;
          NSString *ext = [entry[@"ext"] isKindOfClass:NSString.class] && [entry[@"ext"] length]
              ? [entry[@"ext"] lowercaseString]
              : parsedURL.pathExtension.lowercaseString;
          if (!OrvexOnlineSubtitleSupportedExtension(ext)) continue;
          NSString *name = [entry[@"name"] isKindOfClass:NSString.class] && [entry[@"name"] length]
              ? entry[@"name"]
              : ([entry[@"simple_name"] isKindOfClass:NSString.class] ? entry[@"simple_name"] : @"未命名字幕");
          NSString *cid = [entry[@"cid"] isKindOfClass:NSString.class] && [entry[@"cid"] length]
              ? entry[@"cid"] : parsedURL.absoluteString;
          NSArray *langs = [entry[@"languages"] isKindOfClass:NSArray.class] ? entry[@"languages"] : @[];
          NSMutableArray<NSString *> *langParts = [NSMutableArray new];
          for (id lang in langs) {
            if ([lang isKindOfClass:NSString.class] && [lang length]) [langParts addObject:lang];
          }
          NSString *langDesc = langParts.count ? [langParts componentsJoinedByString:@"/"] : @"";
          NSString *meta = langDesc.length
              ? [NSString stringWithFormat:@"%@ · %@ · 迅雷直链", ext.uppercaseString, langDesc]
              : [NSString stringWithFormat:@"%@ · 迅雷直链", ext.uppercaseString];
          [xunleiItems addObject:@{
            @"id": [NSString stringWithFormat:@"xl-%@", cid],
            @"name": name,
            @"meta": meta,
            @"ext": ext,
            @"url": parsedURL.absoluteString,
            @"source": @"xunlei",
          }];
        }
      }
      dispatch_group_leave(group);
    }] resume];
  }

  // 2. Optional ASSRT source when user configured token
  if (assrtToken.length > 0) {
    NSURLComponents *assrtComps = [NSURLComponents componentsWithString:@"https://api.assrt.net/v1/sub/search"];
    assrtComps.queryItems = @[
      [NSURLQueryItem queryItemWithName:@"token" value:assrtToken],
      [NSURLQueryItem queryItemWithName:@"q" value:trimmed],
      [NSURLQueryItem queryItemWithName:@"cnt" value:@"15"],
      [NSURLQueryItem queryItemWithName:@"no_muxer" value:@"1"],
    ];
    NSURL *assrtURL = OrvexOnlineSubtitleSecureURL(assrtComps.URL.absoluteString);
    if (assrtURL) {
      dispatch_group_enter(group);
      NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:assrtURL];
      req.timeoutInterval = 12.0;
      [[OrvexOnlineSubtitleURLSession() dataTaskWithRequest:req
                                          completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || !data || !OrvexOnlineSubtitleHTTPResponseValid(response)) {
          assrtError = error.localizedDescription ?: @"ASSRT 请求失败";
        } else {
          id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
          NSNumber *statusNum = [json isKindOfClass:NSDictionary.class] && [json[@"status"] isKindOfClass:NSNumber.class]
              ? json[@"status"] : nil;
          if (!statusNum || statusNum.integerValue != 0) {
            assrtError = [json isKindOfClass:NSDictionary.class] && [json[@"errmsg"] isKindOfClass:NSString.class]
                ? json[@"errmsg"] : @"ASSRT 返回错误";
            dispatch_group_leave(group);
            return;
          }
          NSDictionary *sub = [json[@"sub"] isKindOfClass:NSDictionary.class]
              ? json[@"sub"] : nil;
          NSArray *list = [sub[@"subs"] isKindOfClass:NSArray.class] ? sub[@"subs"] : @[];
          for (id entry in list) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            NSNumber *subId = [entry[@"id"] isKindOfClass:NSNumber.class] ? entry[@"id"] : nil;
            if (!subId) continue;
            NSString *name = [entry[@"native_name"] isKindOfClass:NSString.class] && [entry[@"native_name"] length]
                ? entry[@"native_name"]
                : ([entry[@"videoname"] isKindOfClass:NSString.class] ? entry[@"videoname"] : @"ASSRT 字幕");
            NSString *subtype = [entry[@"subtype"] isKindOfClass:NSString.class] ? entry[@"subtype"] : @"";
            NSString *extHint = OrvexOnlineSubtitleSupportedExtension(subtype) ? subtype.lowercaseString : @"ass";
            NSString *langDesc = @"";
            if ([entry[@"lang"] isKindOfClass:NSDictionary.class] &&
                [entry[@"lang"][@"desc"] isKindOfClass:NSString.class]) {
              langDesc = entry[@"lang"][@"desc"];
            }
            NSString *meta = langDesc.length
                ? [NSString stringWithFormat:@"%@ · %@ · ASSRT", subtype.length ? subtype.uppercaseString : @"SUB", langDesc]
                : [NSString stringWithFormat:@"%@ · ASSRT", subtype.length ? subtype.uppercaseString : @"SUB"];
            [assrtItems addObject:@{
              @"id": [NSString stringWithFormat:@"assrt-%@", subId],
              @"assrtId": subId,
              @"name": name,
              @"meta": meta,
              @"ext": extHint,
              @"source": @"assrt",
            }];
          }
        }
        dispatch_group_leave(group);
      }] resume];
    }
  }

  dispatch_group_notify(group, dispatch_get_main_queue(), ^{
    NSMutableArray<NSDictionary *> *merged = [NSMutableArray new];
    NSMutableSet<NSString *> *seen = [NSMutableSet new];
    for (NSDictionary *item in [xunleiItems arrayByAddingObjectsFromArray:assrtItems]) {
      NSString *dedupKey = [item[@"url"] isKindOfClass:NSString.class] ? item[@"url"] : item[@"id"];
      if (!dedupKey.length || [seen containsObject:dedupKey]) continue;
      [seen addObject:dedupKey];
      [merged addObject:item];
      if (merged.count >= 30) break;
    }
    NSString *err = nil;
    if (merged.count == 0) {
      if (xunleiError.length) err = xunleiError;
      else if (assrtError.length) err = assrtError;
    }
    completion(merged, err);
  });
}

static void OrvexOnlineSubtitleSaveDataAndFinish(
    NSData * _Nullable data,
    NSURLResponse * _Nullable response,
    NSString *itemId,
    NSString *ext,
    NSError * _Nullable netError,
    void (^completion)(NSURL * _Nullable fileURL, NSString * _Nullable error))
{
  if (netError || !data || data.length <= 16) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, netError.localizedDescription ?: @"字幕下载失败或内容为空");
    });
    return;
  }
  if (!OrvexOnlineSubtitleHTTPResponseValid(response)) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"字幕服务返回异常状态或非 HTTPS 响应");
    });
    return;
  }
  if (response.expectedContentLength > (long long)(10 * 1024 * 1024) || data.length > 10 * 1024 * 1024) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"字幕文件体积超出 10MB 限制");
    });
    return;
  }
  NSData *prefixData = [data subdataWithRange:NSMakeRange(0, MIN((NSUInteger)256, data.length))];
  NSString *prefix = [[NSString alloc] initWithData:prefixData encoding:NSUTF8StringEncoding] ?: @"";
  NSString *trimmedPrefix = [[prefix stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
  if ([trimmedPrefix hasPrefix:@"<!doctype html"] || [trimmedPrefix hasPrefix:@"<html"] || [trimmedPrefix hasPrefix:@"{"]) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"下载返回了网页或错误响应而非有效字幕文件");
    });
    return;
  }
  NSFileManager *fm = NSFileManager.defaultManager;
  NSError *dirError = nil;
  NSURL *support = [fm URLForDirectory:NSApplicationSupportDirectory
                              inDomain:NSUserDomainMask
                     appropriateForURL:nil create:YES error:&dirError];
  if (!support) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, dirError.localizedDescription ?: @"无法访问应用缓存目录");
    });
    return;
  }
  NSURL *dir = [support URLByAppendingPathComponent:@"Orvex/OnlineSubtitles" isDirectory:YES];
  [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&dirError];
  [dir setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
  NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
      @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"];
  NSMutableString *safeId = [NSMutableString new];
  for (NSUInteger i = 0; i < MIN(itemId.length, (NSUInteger)64); i++) {
    unichar c = [itemId characterAtIndex:i];
    [safeId appendString:[allowed characterIsMember:c] ? [NSString stringWithCharacters:&c length:1] : @"_"];
  }
  if (!safeId.length) [safeId appendString:NSUUID.UUID.UUIDString.lowercaseString];
  NSString *safeExt = OrvexOnlineSubtitleSupportedExtension(ext) ? ext.lowercaseString : @"srt";
  NSURL *fileURL = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", safeId, safeExt]
                                        isDirectory:NO];
  NSError *writeError = nil;
  if (![data writeToURL:fileURL options:NSDataWritingAtomic error:&writeError]) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, writeError.localizedDescription ?: @"保存字幕缓存失败");
    });
    return;
  }
  dispatch_async(dispatch_get_main_queue(), ^{
    completion(fileURL, nil);
  });
}

void OrvexOnlineSubtitleDownloadDirect(
    NSURL *url,
    NSString *itemId,
    NSString *ext,
    void (^completion)(NSURL * _Nullable fileURL, NSString * _Nullable error))
{
  if (!OrvexOnlineSubtitleSecureURL(url.absoluteString)) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"仅支持安全的 HTTPS 字幕下载链接");
    });
    return;
  }
  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
  req.timeoutInterval = 15.0;
  NSURLSessionDataTask *task = [OrvexOnlineSubtitleURLSession() dataTaskWithRequest:req];
  [OrvexOnlineSubtitleSharedDelegate() registerDataTask:task
                                             completion:^(NSData * _Nullable data,
                                                          NSURLResponse * _Nullable response,
                                                          NSError * _Nullable error) {
    OrvexOnlineSubtitleSaveDataAndFinish(data, response, itemId, ext, error, completion);
  }];
  [task resume];
}

void OrvexOnlineSubtitleDownload(
    NSDictionary *item,
    void (^completion)(NSURL * _Nullable fileURL, NSString * _Nullable error))
{
  NSString *itemId = [item[@"id"] isKindOfClass:NSString.class] ? item[@"id"] : NSUUID.UUID.UUIDString;
  NSString *source = [item[@"source"] isKindOfClass:NSString.class] ? item[@"source"] : @"";
  NSString *ext = [item[@"ext"] isKindOfClass:NSString.class] ? item[@"ext"] : @"srt";
  if ([source isEqualToString:@"assrt"]) {
    NSNumber *assrtId = [item[@"assrtId"] isKindOfClass:NSNumber.class] ? item[@"assrtId"] : nil;
    NSString *token = OrvexOnlineSubtitleReadAssrtToken();
    if (!assrtId || !token.length) {
      dispatch_async(dispatch_get_main_queue(), ^{
        completion(nil, @"ASSRT Token 未配置或字幕 ID 无效");
      });
      return;
    }
    NSURLComponents *detailComps = [NSURLComponents componentsWithString:@"https://api.assrt.net/v1/sub/detail"];
    detailComps.queryItems = @[
      [NSURLQueryItem queryItemWithName:@"token" value:token],
      [NSURLQueryItem queryItemWithName:@"id" value:assrtId.stringValue],
    ];
    NSURL *detailURL = OrvexOnlineSubtitleSecureURL(detailComps.URL.absoluteString);
    if (!detailURL) {
      dispatch_async(dispatch_get_main_queue(), ^{
        completion(nil, @"ASSRT 详情链接无效");
      });
      return;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:detailURL];
    req.timeoutInterval = 12.0;
    [[OrvexOnlineSubtitleURLSession() dataTaskWithRequest:req
                                        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
      if (error || !data || !OrvexOnlineSubtitleHTTPResponseValid(response)) {
        dispatch_async(dispatch_get_main_queue(), ^{
          completion(nil, error.localizedDescription ?: @"获取 ASSRT 字幕详情失败");
        });
        return;
      }
      id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
      NSNumber *statusNum = [json isKindOfClass:NSDictionary.class] && [json[@"status"] isKindOfClass:NSNumber.class]
          ? json[@"status"] : nil;
      if (!statusNum || statusNum.integerValue != 0) {
        NSString *errMsg = [json isKindOfClass:NSDictionary.class] && [json[@"errmsg"] isKindOfClass:NSString.class]
            ? json[@"errmsg"] : @"ASSRT 字幕详情返回错误";
        dispatch_async(dispatch_get_main_queue(), ^{
          completion(nil, errMsg);
        });
        return;
      }
      NSArray *subs = [json[@"sub"] isKindOfClass:NSDictionary.class] &&
          [json[@"sub"][@"subs"] isKindOfClass:NSArray.class] ? json[@"sub"][@"subs"] : @[];
      NSDictionary *detail = [subs.firstObject isKindOfClass:NSDictionary.class] ? subs.firstObject : nil;
      NSURL *directURL = nil;
      NSString *directExt = ext;
      NSArray *filelist = [detail[@"filelist"] isKindOfClass:NSArray.class] ? detail[@"filelist"] : @[];
      for (id fEntry in filelist) {
        if (![fEntry isKindOfClass:NSDictionary.class]) continue;
        NSString *uStr = [fEntry[@"url"] isKindOfClass:NSString.class] ? fEntry[@"url"] : @"";
        NSURL *candidate = OrvexOnlineSubtitleSecureURL(uStr);
        if (!candidate) continue;
        NSString *fName = [fEntry[@"f"] isKindOfClass:NSString.class] ? fEntry[@"f"] : uStr;
        NSString *fExt = fName.pathExtension.lowercaseString;
        if (!OrvexOnlineSubtitleSupportedExtension(fExt)) fExt = candidate.pathExtension.lowercaseString;
        if (OrvexOnlineSubtitleSupportedExtension(fExt)) {
          directURL = candidate;
          directExt = fExt;
          break;
        }
      }
      if (!directURL && [detail[@"url"] isKindOfClass:NSString.class]) {
        NSURL *candidate = OrvexOnlineSubtitleSecureURL(detail[@"url"]);
        if (candidate && OrvexOnlineSubtitleSupportedExtension(candidate.pathExtension)) {
          directURL = candidate;
          directExt = candidate.pathExtension.lowercaseString;
        }
      }
      if (!directURL) {
        dispatch_async(dispatch_get_main_queue(), ^{
          completion(nil, @"未找到可用的安全 HTTPS 直链字幕");
        });
        return;
      }
      OrvexOnlineSubtitleDownloadDirect(directURL, itemId, directExt, completion);
    }] resume];
    return;
  }

  NSString *rawURL = [item[@"url"] isKindOfClass:NSString.class] ? item[@"url"] : @"";
  NSURL *directURL = OrvexOnlineSubtitleSecureURL(rawURL);
  if (!directURL) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"仅支持安全的 HTTPS 字幕下载链接");
    });
    return;
  }
  OrvexOnlineSubtitleDownloadDirect(directURL, itemId, ext, completion);
}

NS_ASSUME_NONNULL_END
