#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

static NSString *const OrvexOnlineSubtitleAssrtTokenKey = @"orvex.onlineSubtitle.assrtToken";

static inline NSString *OrvexOnlineSubtitleReadAssrtToken(void)
{
  NSString *token = [NSUserDefaults.standardUserDefaults stringForKey:OrvexOnlineSubtitleAssrtTokenKey];
  NSString *trimmed = [token stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  return trimmed.length ? trimmed : @"";
}

static inline void OrvexOnlineSubtitleWriteAssrtToken(NSString * _Nullable token)
{
  NSString *trimmed = [token stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (trimmed.length) {
    [NSUserDefaults.standardUserDefaults setObject:trimmed forKey:OrvexOnlineSubtitleAssrtTokenKey];
  } else {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:OrvexOnlineSubtitleAssrtTokenKey];
  }
}

static inline NSString *OrvexOnlineSubtitleDefaultQuery(NSString * _Nullable displayTitle,
                                                        NSString * _Nullable mediaName)
{
  NSString *raw = displayTitle.length > 0 ? displayTitle : (mediaName ?: @"");
  if (raw.length == 0) return @"";
  NSString *text = [raw copy];
  // Remove common video extension if filename was used as fallback.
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
  // Turn "第 723 集" / "第05话" -> " 723 " for broader search hits.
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

static inline BOOL OrvexOnlineSubtitleSupportedExtension(NSString * _Nullable ext)
{
  if (!ext.length) return NO;
  return [@[@"ass", @"ssa", @"srt", @"vtt"] containsObject:ext.lowercaseString];
}

static inline NSURLSession *OrvexOnlineSubtitleURLSession(void)
{
  static NSURLSession *session = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.timeoutIntervalForRequest = 12.0;
    config.timeoutIntervalForResource = 20.0;
    session = [NSURLSession sessionWithConfiguration:config];
  });
  return session;
}

static inline void OrvexOnlineSubtitleSearch(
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
  NSString *encodedQuery =
      [trimmed stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]
      ?: @"";
  NSString *assrtToken = OrvexOnlineSubtitleReadAssrtToken();
  dispatch_group_t group = dispatch_group_create();

  __block NSMutableArray<NSDictionary *> *xunleiItems = [NSMutableArray new];
  __block NSMutableArray<NSDictionary *> *assrtItems = [NSMutableArray new];
  __block NSString *xunleiError = nil;
  __block NSString *assrtError = nil;

  // 1. Xunlei public direct-link source (zero-config)
  NSURL *xunleiURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://api-shoulei-ssl.xunlei.com/oracle/subtitle?name=%@", encodedQuery]];
  if (xunleiURL) {
    dispatch_group_enter(group);
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:xunleiURL];
    req.timeoutInterval = 12.0;
    [[OrvexOnlineSubtitleURLSession() dataTaskWithRequest:req
                                        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
      if (error || !data) {
        xunleiError = error.localizedDescription ?: @"网络字幕搜索失败";
      } else {
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *list = [json isKindOfClass:NSDictionary.class] && [json[@"data"] isKindOfClass:NSArray.class]
            ? json[@"data"] : nil;
        for (id entry in list ?: @[]) {
          if (![entry isKindOfClass:NSDictionary.class]) continue;
          NSString *rawURL = [entry[@"url"] isKindOfClass:NSString.class] ? entry[@"url"] : @"";
          NSURL *parsedURL = [NSURL URLWithString:rawURL];
          NSString *scheme = parsedURL.scheme.lowercaseString;
          if (!parsedURL || (![scheme isEqualToString:@"https"] && ![scheme isEqualToString:@"http"])) continue;
          NSString *ext = [entry[@"ext"] isKindOfClass:NSString.class] && [entry[@"ext"] length]
              ? [entry[@"ext"] lowercaseString]
              : parsedURL.pathExtension.lowercaseString;
          if (!OrvexOnlineSubtitleSupportedExtension(ext)) continue;
          NSString *name = [entry[@"name"] isKindOfClass:NSString.class] && [entry[@"name"] length]
              ? entry[@"name"]
              : ([entry[@"simple_name"] isKindOfClass:NSString.class] ? entry[@"simple_name"] : @"未命名字幕");
          NSString *cid = [entry[@"cid"] isKindOfClass:NSString.class] && [entry[@"cid"] length]
              ? entry[@"cid"] : rawURL;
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
            @"url": rawURL,
            @"source": @"xunlei",
          }];
        }
      }
      dispatch_group_leave(group);
    }] resume];
  }

  // 2. Optional ASSRT source when user configured token
  if (assrtToken.length > 0) {
    NSString *encodedToken =
        [assrtToken stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]
        ?: @"";
    NSString *assrtStr = [NSString stringWithFormat:@"https://api.assrt.net/v1/sub/search?token=%@&q=%@&cnt=15&no_muxer=1",
        encodedToken, encodedQuery];
    NSURL *assrtURL = [NSURL URLWithString:assrtStr];
    if (assrtURL) {
      dispatch_group_enter(group);
      NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:assrtURL];
      req.timeoutInterval = 12.0;
      [[OrvexOnlineSubtitleURLSession() dataTaskWithRequest:req
                                          completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || !data) {
          assrtError = error.localizedDescription ?: @"ASSRT 请求失败";
        } else {
          id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
          NSDictionary *sub = [json isKindOfClass:NSDictionary.class] && [json[@"sub"] isKindOfClass:NSDictionary.class]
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

static inline void OrvexOnlineSubtitleSaveDataAndFinish(
    NSData * _Nullable data,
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
  if (data.length > 10 * 1024 * 1024) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"字幕文件体积超出 10MB 限制");
    });
    return;
  }
  NSData *prefixData = [data subdataWithRange:NSMakeRange(0, MIN((NSUInteger)256, data.length))];
  NSString *prefix = [[NSString alloc] initWithData:prefixData encoding:NSUTF8StringEncoding] ?: @"";
  NSString *trimmedPrefix = [[prefix stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
  if ([trimmedPrefix hasPrefix:@"<!doctype html"] || [trimmedPrefix hasPrefix:@"<html"]) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"下载返回了网页而非有效字幕文件");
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

static inline void OrvexOnlineSubtitleDownloadDirect(
    NSURL *url,
    NSString *itemId,
    NSString *ext,
    void (^completion)(NSURL * _Nullable fileURL, NSString * _Nullable error))
{
  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
  req.timeoutInterval = 15.0;
  [[OrvexOnlineSubtitleURLSession() dataTaskWithRequest:req
                                      completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
    OrvexOnlineSubtitleSaveDataAndFinish(data, itemId, ext, error, completion);
  }] resume];
}

static inline void OrvexOnlineSubtitleDownload(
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
    NSString *encodedToken =
        [token stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]
        ?: @"";
    NSURL *detailURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://api.assrt.net/v1/sub/detail?token=%@&id=%@",
        encodedToken, assrtId]];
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
      if (error || !data) {
        dispatch_async(dispatch_get_main_queue(), ^{
          completion(nil, error.localizedDescription ?: @"获取 ASSRT 字幕详情失败");
        });
        return;
      }
      id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
      NSArray *subs = [json isKindOfClass:NSDictionary.class] && [json[@"sub"] isKindOfClass:NSDictionary.class] &&
          [json[@"sub"][@"subs"] isKindOfClass:NSArray.class] ? json[@"sub"][@"subs"] : @[];
      NSDictionary *detail = [subs.firstObject isKindOfClass:NSDictionary.class] ? subs.firstObject : nil;
      NSURL *directURL = nil;
      NSString *directExt = ext;
      NSArray *filelist = [detail[@"filelist"] isKindOfClass:NSArray.class] ? detail[@"filelist"] : @[];
      for (id fEntry in filelist) {
        if (![fEntry isKindOfClass:NSDictionary.class]) continue;
        NSString *uStr = [fEntry[@"url"] isKindOfClass:NSString.class] ? fEntry[@"url"] : @"";
        NSString *fName = [fEntry[@"f"] isKindOfClass:NSString.class] ? fEntry[@"f"] : uStr;
        NSString *fExt = fName.pathExtension.lowercaseString;
        if (!OrvexOnlineSubtitleSupportedExtension(fExt)) fExt = [NSURL URLWithString:uStr].pathExtension.lowercaseString;
        if (uStr.length && OrvexOnlineSubtitleSupportedExtension(fExt)) {
          directURL = [NSURL URLWithString:uStr];
          directExt = fExt;
          break;
        }
      }
      if (!directURL && [detail[@"url"] isKindOfClass:NSString.class]) {
        NSURL *candidate = [NSURL URLWithString:detail[@"url"]];
        if (candidate && OrvexOnlineSubtitleSupportedExtension(candidate.pathExtension)) {
          directURL = candidate;
          directExt = candidate.pathExtension.lowercaseString;
        }
      }
      if (!directURL) {
        dispatch_async(dispatch_get_main_queue(), ^{
          completion(nil, @"该 ASSRT 条目为压缩包格式，请选择直链字幕");
        });
        return;
      }
      OrvexOnlineSubtitleDownloadDirect(directURL, itemId, directExt, completion);
    }] resume];
    return;
  }

  NSString *rawURL = [item[@"url"] isKindOfClass:NSString.class] ? item[@"url"] : @"";
  NSURL *directURL = [NSURL URLWithString:rawURL];
  if (!directURL) {
    dispatch_async(dispatch_get_main_queue(), ^{
      completion(nil, @"字幕下载链接无效");
    });
    return;
  }
  OrvexOnlineSubtitleDownloadDirect(directURL, itemId, ext, completion);
}

NS_ASSUME_NONNULL_END
