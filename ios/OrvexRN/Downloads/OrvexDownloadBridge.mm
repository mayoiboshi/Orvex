#import "OrvexDownloadBridge.h"
#import "OrvexDiskTruthStore.h"
#import "OrvexDownloadManager.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@implementation OrvexDownloadBridge {
  BOOL _hasListeners;
  UIDocumentPickerViewController *_torrentPicker;
  RCTPromiseResolveBlock _pendingPickerResolve;
  RCTPromiseRejectBlock _pendingPickerReject;
}

RCT_EXPORT_MODULE(OrvexDownloadBridge)

+ (BOOL)requiresMainQueueSetup
{
  return NO;
}

- (NSArray<NSString *> *)supportedEvents
{
  return @[@"onDownloadStateChange", @"onDownloadCompleted"];
}

- (void)startObserving
{
  _hasListeners = YES;
  [NSNotificationCenter.defaultCenter addObserver:self
                                         selector:@selector(handleStateChange:)
                                             name:OrvexDownloadsDidChangeNotification
                                           object:nil];
  [NSNotificationCenter.defaultCenter addObserver:self
                                         selector:@selector(handleTaskCompleted:)
                                             name:OrvexDownloadTaskCompletedNotification
                                           object:nil];
}

- (void)stopObserving
{
  _hasListeners = NO;
  [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)handleStateChange:(NSNotification *)note
{
  if (!_hasListeners) return;
  NSDictionary *payload = note.userInfo ?: @{};
  [self sendEventWithName:@"onDownloadStateChange" body:payload];
}

- (void)handleTaskCompleted:(NSNotification *)note
{
  if (!_hasListeners) return;
  NSDictionary *payload = note.userInfo ?: @{};
  [self sendEventWithName:@"onDownloadCompleted" body:payload];
}

- (UIViewController *)topPresenter
{
  for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
    if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
    UIWindowScene *ws = (UIWindowScene *)scene;
    UIWindow *win = nil;
    for (UIWindow *cand in ws.windows) {
      if (cand.isKeyWindow) { win = cand; break; }
    }
    if (!win) win = ws.windows.firstObject;
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController != nil && !vc.presentedViewController.isBeingDismissed) {
      vc = vc.presentedViewController;
    }
    return vc;
  }
  return nil;
}

RCT_EXPORT_METHOD(getStateSnapshot:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock) __unused reject)
{
  [[OrvexDownloadManager sharedManager] fetchStateSnapshot:^(NSDictionary<NSString *, id> *snapshot) {
    resolve(snapshot);
  }];
}

RCT_EXPORT_METHOD(addMagnet:(NSString *)uri
                  title:(NSString * _Nullable)title
                  sequential:(BOOL)sequential
                  metadataOnly:(BOOL)metadataOnly
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  [[OrvexDownloadManager sharedManager] addMagnetURI:uri
                                               title:title
                                          sequential:sequential
                                        metadataOnly:metadataOnly
                                          completion:^(OrvexDownloadTaskRecord *task, NSString *errMsg) {
    if (task) resolve([task toDictionary]);
    else reject(@"add_magnet_failed", errMsg ?: @"添加磁力失败", nil);
  }];
}

RCT_EXPORT_METHOD(addTorrentFile:(NSString *)path
                  title:(NSString * _Nullable)title
                  sequential:(BOOL)sequential
                  priorities:(NSArray<NSNumber *> * _Nullable)priorities
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  [[OrvexDownloadManager sharedManager] addTorrentFileAtPath:path
                                                       title:title
                                                  sequential:sequential
                                              filePriorities:priorities
                                                  completion:^(OrvexDownloadTaskRecord *task, NSString *errMsg) {
    if (task) resolve([task toDictionary]);
    else reject(@"add_torrent_failed", errMsg ?: @"添加种子失败", nil);
  }];
}

RCT_EXPORT_METHOD(parseTorrentFile:(NSString *)path
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  [[OrvexDownloadManager sharedManager] parseTorrentFileAtPath:path
                                                    completion:^(NSDictionary *parsed, NSString *errMsg) {
    if (parsed) resolve(parsed);
    else reject(@"parse_torrent_failed", errMsg ?: @"解析种子失败", nil);
  }];
}

RCT_EXPORT_METHOD(downloadRemoteTorrentFile:(NSString *)urlString
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  NSURL *url = [NSURL URLWithString:urlString ?: @""];
  if (!url || (![url.scheme.lowercaseString isEqualToString:@"http"] &&
               ![url.scheme.lowercaseString isEqualToString:@"https"])) {
    reject(@"invalid_torrent_url", @"无效的远程种子地址", nil);
    return;
  }
  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                 timeoutInterval:15.0];
  NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:req
                                                             completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
    if (error || data.length == 0 || data.length > 10 * 1024 * 1024) {
      dispatch_async(dispatch_get_main_queue(), ^{
        reject(@"torrent_fetch_failed", error.localizedDescription ?: @"无法下载远程种子文件", error);
      });
      return;
    }
    NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
    if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
      dispatch_async(dispatch_get_main_queue(), ^{
        reject(@"torrent_fetch_http", [NSString stringWithFormat:@"获取种子失败（HTTP %ld）", (long)http.statusCode], nil);
      });
      return;
    }
    NSString *dir = [OrvexDiskTruthStore metadataRootDirectoryPath];
    [OrvexDiskTruthStore ensureDirectoriesExist:nil];
    NSString *filePath = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.torrent", NSUUID.UUID.UUIDString.lowercaseString]];
    if (![data writeToFile:filePath atomically:YES]) {
      dispatch_async(dispatch_get_main_queue(), ^{
        reject(@"torrent_save_failed", @"无法保存临时种子文件", nil);
      });
      return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
      resolve(filePath);
    });
  }];
  [task resume];
}

RCT_EXPORT_METHOD(pickTorrentFile:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_pendingPickerResolve != nil) {
      reject(@"busy", @"种子文件选择器已打开", nil);
      return;
    }
    UIViewController *presenter = [self topPresenter];
    if (!presenter || presenter.presentedViewController != nil) {
      reject(@"no_window", @"无法打开种子选择器", nil);
      return;
    }
    NSMutableArray<UTType *> *types = [NSMutableArray new];
    UTType *torrentUT = [UTType typeWithFilenameExtension:@"torrent"];
    if (torrentUT) [types addObject:torrentUT];
    if (UTTypeData) [types addObject:UTTypeData];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    self->_torrentPicker = picker;
    self->_pendingPickerResolve = [resolve copy];
    self->_pendingPickerReject = [reject copy];
    [presenter presentViewController:picker animated:YES completion:nil];
  });
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller
{
  if (controller != _torrentPicker) return;
  RCTPromiseResolveBlock resolve = _pendingPickerResolve;
  _pendingPickerResolve = nil;
  _pendingPickerReject = nil;
  _torrentPicker = nil;
  if (resolve) resolve(nil);
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls
{
  if (controller != _torrentPicker) return;
  RCTPromiseResolveBlock resolve = _pendingPickerResolve;
  RCTPromiseRejectBlock reject = _pendingPickerReject;
  _pendingPickerResolve = nil;
  _pendingPickerReject = nil;
  _torrentPicker = nil;
  NSURL *url = urls.firstObject;
  if (!url || !url.isFileURL) {
    if (resolve) resolve(nil);
    return;
  }
  NSString *ext = url.pathExtension.lowercaseString;
  if (![ext isEqualToString:@"torrent"]) {
    if (reject) reject(@"invalid_torrent", @"请选择 .torrent 种子文件", nil);
    return;
  }
  if (resolve) resolve(url.path);
}

RCT_EXPORT_METHOD(addHttpDownload:(NSString *)uri
                  title:(NSString * _Nullable)title
                  headers:(NSDictionary * _Nullable)headers
                  extractorHint:(NSDictionary * _Nullable)extractorHint
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  [[OrvexDownloadManager sharedManager] addHTTPURL:uri
                                             title:title
                                           headers:headers
                                     extractorHint:extractorHint
                                        completion:^(OrvexDownloadTaskRecord *task, NSString *errMsg) {
    if (task) resolve([task toDictionary]);
    else reject(@"add_http_failed", errMsg ?: @"添加下载失败", nil);
  }];
}

RCT_EXPORT_METHOD(addHlsDownload:(NSString *)uri
                  title:(NSString * _Nullable)title
                  headers:(NSDictionary * _Nullable)headers
                  extractorHint:(NSDictionary * _Nullable)extractorHint
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  [[OrvexDownloadManager sharedManager] addHLSURL:uri
                                            title:title
                                          headers:headers
                                    extractorHint:extractorHint
                                       completion:^(OrvexDownloadTaskRecord *task, NSString *errMsg) {
    if (task) resolve([task toDictionary]);
    else reject(@"add_hls_failed", errMsg ?: @"添加 HLS 下载失败", nil);
  }];
}

RCT_EXPORT_METHOD(relinkHttpDownload:(NSString *)taskId
                  newUrl:(NSString *)newUrl
                  headers:(NSDictionary * _Nullable)headers
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  [[OrvexDownloadManager sharedManager] relinkHTTPTask:taskId
                                                newURL:newUrl
                                               headers:headers
                                            completion:^(BOOL ok, NSString *errMsg) {
    if (ok) resolve(@YES);
    else reject(@"relink_failed", errMsg ?: @"更新链接失败", nil);
  }];
}

RCT_EXPORT_METHOD(pauseTask:(NSString *)taskId resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock) __unused reject)
{
  [[OrvexDownloadManager sharedManager] pauseTask:taskId completion:^(BOOL ok) {
    resolve(@(ok));
  }];
}

RCT_EXPORT_METHOD(resumeTask:(NSString *)taskId resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  [[OrvexDownloadManager sharedManager] resumeTask:taskId completion:^(BOOL ok, NSString *errMsg) {
    if (ok) resolve(@YES);
    else reject(@"resume_failed", errMsg ?: @"恢复任务失败", nil);
  }];
}

RCT_EXPORT_METHOD(removeTask:(NSString *)taskId deleteFiles:(BOOL)deleteFiles resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock) __unused reject)
{
  [[OrvexDownloadManager sharedManager] removeTask:taskId deleteFiles:deleteFiles completion:^(BOOL ok) {
    resolve(@(ok));
  }];
}

RCT_EXPORT_METHOD(setFilePriorities:(NSString *)taskId priorities:(NSArray<NSNumber *> *)priorities resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock) __unused reject)
{
  [[OrvexDownloadManager sharedManager] setFilePriorities:priorities forTask:taskId completion:^(BOOL ok) {
    resolve(@(ok));
  }];
}

RCT_EXPORT_METHOD(setSequential:(NSString *)taskId enabled:(BOOL)enabled resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock) __unused reject)
{
  [[OrvexDownloadManager sharedManager] setSequential:enabled forTask:taskId completion:^(BOOL ok) {
    resolve(@(ok));
  }];
}

RCT_EXPORT_METHOD(setConfig:(NSDictionary *)cfg resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock) __unused reject)
{
  NSInteger dl = [cfg[@"downloadLimitKbps"] isKindOfClass:NSNumber.class] ? [cfg[@"downloadLimitKbps"] integerValue] : 0;
  NSInteger ul = [cfg[@"uploadLimitKbps"] isKindOfClass:NSNumber.class] ? [cfg[@"uploadLimitKbps"] integerValue] : 0;
  BOOL awake = [cfg[@"keepAwake"] isKindOfClass:NSNumber.class] ? [cfg[@"keepAwake"] boolValue] : NO;
  NSInteger maxSegs = [cfg[@"httpMaxSegments"] isKindOfClass:NSNumber.class] ? [cfg[@"httpMaxSegments"] integerValue] : 0;
  [[OrvexDownloadManager sharedManager] updateConfigDownloadLimitKbps:dl
                                                      uploadLimitKbps:ul
                                                            keepAwake:awake
                                                      httpMaxSegments:maxSegs
                                                           completion:^(NSDictionary *snap) {
    resolve(snap);
  }];
}

RCT_EXPORT_METHOD(getManagedDownloadsPath:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock) __unused reject)
{
  [OrvexDiskTruthStore ensureDirectoriesExist:nil];
  resolve([OrvexDiskTruthStore managedDownloadsDirectoryPath]);
}

RCT_EXPORT_METHOD(ensureManagedDownloadsBookmark:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  NSError *err = nil;
  if (![OrvexDiskTruthStore ensureDirectoriesExist:&err]) {
    reject(@"downloads_dir_error", err.localizedDescription ?: @"无法创建下载目录", err);
    return;
  }
  NSURL *dirURL = [NSURL fileURLWithPath:[OrvexDiskTruthStore managedDownloadsDirectoryPath] isDirectory:YES];
  NSData *bookmark = [dirURL bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark
                      includingResourceValuesForKeys:nil
                                       relativeToURL:nil
                                               error:&err];
  if (!bookmark) {
    reject(@"downloads_bookmark_error", err.localizedDescription ?: @"无法生成受管目录授权", err);
    return;
  }
  resolve(@{
    @"name": @"Orvex 下载",
    @"grant": [bookmark base64EncodedStringWithOptions:0],
    @"path": dirURL.path,
  });
}

@end
