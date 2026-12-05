#import "OrvexDownloadManager.h"
#import "OrvexDiskTruthStore.h"
#import "OrvexHLSDownloadEngine.h"
#import "OrvexHTTPDownloadEngine.h"
#import "OrvexLibTorrentEngine.h"
#import <Network/Network.h>
#import <UIKit/UIKit.h>

static inline void OrvexDownloadRunOnMain(dispatch_block_t block)
{
  if (NSThread.isMainThread) {
    block();
  } else {
    dispatch_async(dispatch_get_main_queue(), block);
  }
}

@interface OrvexDownloadManager () <OrvexLibTorrentEngineDelegate, OrvexHTTPDownloadEngineDelegate, OrvexHLSDownloadEngineDelegate>
@end

@implementation OrvexDownloadManager {
  dispatch_queue_t _authorityQueue;
  OrvexLibTorrentEngine *_libTorrentEngine;
  OrvexHTTPDownloadEngine *_httpEngine;
  OrvexHLSDownloadEngine *_hlsEngine;
  NSMutableArray<OrvexDownloadTaskRecord *> *_tasks;
  NSMutableSet<NSString *> *_completedNotifiedIds;
  NSInteger _downloadLimitKbps;
  NSInteger _uploadLimitKbps;
  NSInteger _httpMaxSegments;
  BOOL _keepAwake;
  BOOL _hasInitialNetworkPath;
  nw_path_status_t _lastPathStatus;
  int _lastPathInterfaceMask;
  int64_t _lastManifestPersistMs;
  BOOL _lastIdleTimerDisabled;
  nw_path_monitor_t _pathMonitor;
}

+ (instancetype)sharedManager
{
  static OrvexDownloadManager *instance = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    instance = [[OrvexDownloadManager alloc] init];
  });
  return instance;
}

- (instancetype)init
{
  if (self = [super init]) {
    _authorityQueue = dispatch_queue_create("dev.orvex.downloads.authority", DISPATCH_QUEUE_SERIAL);
    _tasks = [NSMutableArray new];
    _completedNotifiedIds = [NSMutableSet new];
    _httpMaxSegments = 8;
    _libTorrentEngine = [OrvexLibTorrentEngine new];
    _libTorrentEngine.delegate = self;
    _httpEngine = [OrvexHTTPDownloadEngine new];
    _httpEngine.delegate = self;
    _hlsEngine = [OrvexHLSDownloadEngine new];
    _hlsEngine.delegate = self;

    [self loadPersistedStateOnInit];
    [self setupLifecycleAndNetworkObservers];
  }
  return self;
}

- (void)dealloc
{
  [NSNotificationCenter.defaultCenter removeObserver:self];
  if (_pathMonitor) {
    nw_path_monitor_cancel(_pathMonitor);
    _pathMonitor = nil;
  }
}

- (void)loadPersistedStateOnInit
{
  dispatch_async(_authorityQueue, ^{
    [OrvexDiskTruthStore ensureDirectoriesExist:nil];
    NSData *data = [NSData dataWithContentsOfFile:[OrvexDiskTruthStore tasksManifestPath]];
    if (data.length > 0) {
      NSDictionary *manifest = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
      if ([manifest isKindOfClass:NSDictionary.class]) {
        NSDictionary *cfg = [manifest[@"config"] isKindOfClass:NSDictionary.class] ? manifest[@"config"] : @{};
        self->_downloadLimitKbps = [cfg[@"downloadLimitKbps"] isKindOfClass:NSNumber.class] ? [cfg[@"downloadLimitKbps"] integerValue] : 0;
        self->_uploadLimitKbps = [cfg[@"uploadLimitKbps"] isKindOfClass:NSNumber.class] ? [cfg[@"uploadLimitKbps"] integerValue] : 0;
        self->_keepAwake = [cfg[@"keepAwake"] isKindOfClass:NSNumber.class] ? [cfg[@"keepAwake"] boolValue] : NO;
        NSInteger savedSegs = [cfg[@"httpMaxSegments"] isKindOfClass:NSNumber.class] ? [cfg[@"httpMaxSegments"] integerValue] : 8;
        self->_httpMaxSegments = MAX(1, MIN(16, savedSegs));

        NSArray *rawTasks = [manifest[@"tasks"] isKindOfClass:NSArray.class] ? manifest[@"tasks"] : @[];
        for (id row in rawTasks) {
          OrvexDownloadTaskRecord *task = [OrvexDownloadTaskRecord fromDictionary:row];
          if (!task) continue;
          if (task.state == OrvexDownloadStateDownloading || task.state == OrvexDownloadStateMetadata || task.state == OrvexDownloadStateQueued) {
            task.state = OrvexDownloadStatePaused;
            task.downloadRateBps = 0;
            task.uploadRateBps = 0;
          }
          if (task.state == OrvexDownloadStateCompleted) {
            [self->_completedNotifiedIds addObject:task.taskId];
          }
          [self->_tasks addObject:task];
        }
      }
    }
    [self->_libTorrentEngine setDownloadLimitBps:self->_downloadLimitKbps * 1024
                                 uploadLimitBps:self->_uploadLimitKbps * 1024];
    [self->_httpEngine setMaxSegments:self->_httpMaxSegments];
    [self->_httpEngine setDownloadLimitBps:self->_downloadLimitKbps * 1024
                            uploadLimitBps:self->_uploadLimitKbps * 1024];
    [self->_hlsEngine setDownloadLimitBps:self->_downloadLimitKbps * 1024
                           uploadLimitBps:self->_uploadLimitKbps * 1024];
    if ([self hasAnyTorrentTasksLocked]) {
      [self->_libTorrentEngine start];
    }
    [self->_httpEngine start];
    [self->_hlsEngine start];
    [self reattachPausedTorrentTasksLocked];
  });
}

- (BOOL)hasAnyTorrentTasksLocked
{
  for (OrvexDownloadTaskRecord *t in _tasks) {
    if (t.engineKind == OrvexDownloadEngineKindLocalLibTorrent) return YES;
  }
  return NO;
}

- (void)reattachPausedTorrentTasksLocked
{
  for (OrvexDownloadTaskRecord *task in _tasks) {
    if (task.engineKind != OrvexDownloadEngineKindLocalLibTorrent) continue;
    NSString *resumePath = [OrvexDiskTruthStore resumeFilePathForTaskId:task.taskId];
    NSData *resumeData = [NSData dataWithContentsOfFile:resumePath];
    if (task.kind == OrvexDownloadKindMagnet && resumeData.length > 0) {
      [self->_libTorrentEngine addMagnetTask:task resumeData:resumeData metadataOnly:NO error:nil];
      [self->_libTorrentEngine pauseTask:task.taskId];
    } else if (task.kind == OrvexDownloadKindTorrentFile &&
               [NSFileManager.defaultManager fileExistsAtPath:task.sourceURI]) {
      [self->_libTorrentEngine addTorrentFileTask:task
                                       torrentPath:task.sourceURI
                                        resumeData:resumeData
                                    filePriorities:nil
                                             error:nil];
      [self->_libTorrentEngine pauseTask:task.taskId];
    }
  }
}

- (void)setupLifecycleAndNetworkObservers
{
  [NSNotificationCenter.defaultCenter addObserver:self
                                         selector:@selector(handleWillResignActive)
                                             name:UIApplicationWillResignActiveNotification
                                           object:nil];
  [NSNotificationCenter.defaultCenter addObserver:self
                                         selector:@selector(handleWillTerminate)
                                             name:UIApplicationWillTerminateNotification
                                           object:nil];
  _pathMonitor = nw_path_monitor_create();
  nw_path_monitor_set_queue(_pathMonitor, _authorityQueue);
  __weak OrvexDownloadManager *weakSelf = self;
  nw_path_monitor_set_update_handler(_pathMonitor, ^(nw_path_t path) {
    OrvexDownloadManager *owner = weakSelf;
    if (!owner) return;
    nw_path_status_t status = nw_path_get_status(path);
    int mask = 0;
    if (nw_path_uses_interface_type(path, nw_interface_type_wifi)) mask |= 1;
    if (nw_path_uses_interface_type(path, nw_interface_type_cellular)) mask |= 2;
    if (nw_path_uses_interface_type(path, nw_interface_type_wired)) mask |= 4;
    if (!owner->_hasInitialNetworkPath) {
      owner->_hasInitialNetworkPath = YES;
      owner->_lastPathStatus = status;
      owner->_lastPathInterfaceMask = mask;
      return;
    }
    BOOL changed = (status != owner->_lastPathStatus || mask != owner->_lastPathInterfaceMask);
    owner->_lastPathStatus = status;
    owner->_lastPathInterfaceMask = mask;
    if (changed && status == nw_path_status_satisfied) {
      [owner->_libTorrentEngine reopenNetworkSockets];
    }
  });
  nw_path_monitor_start(_pathMonitor);
}

- (void)handleWillResignActive
{
  __block UIBackgroundTaskIdentifier bgId = UIBackgroundTaskInvalid;
  bgId = [UIApplication.sharedApplication beginBackgroundTaskWithName:@"OrvexSaveResume" expirationHandler:^{
    if (bgId != UIBackgroundTaskInvalid) {
      [UIApplication.sharedApplication endBackgroundTask:bgId];
      bgId = UIBackgroundTaskInvalid;
    }
  }];
  dispatch_async(_authorityQueue, ^{
    [self->_libTorrentEngine saveAllResumeData];
    [self->_httpEngine saveAllResumeData];
    [self->_hlsEngine saveAllResumeData];
    [self persistManifestLocked];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), self->_authorityQueue, ^{
      [self persistManifestLocked];
      OrvexDownloadRunOnMain(^{
        if (bgId != UIBackgroundTaskInvalid) {
          [UIApplication.sharedApplication endBackgroundTask:bgId];
          bgId = UIBackgroundTaskInvalid;
        }
      });
    });
  });
}

- (void)handleWillTerminate
{
  dispatch_sync(_authorityQueue, ^{
    [self->_libTorrentEngine saveAllResumeData];
    [self->_httpEngine saveAllResumeData];
    [self->_hlsEngine saveAllResumeData];
    [self persistManifestLocked];
  });
}

- (NSDictionary<NSString *, id> *)snapshotDictionaryLockedPublic:(BOOL)publicOnly
{
  NSMutableArray<NSDictionary *> *list = [NSMutableArray arrayWithCapacity:_tasks.count];
  for (OrvexDownloadTaskRecord *t in _tasks) {
    [list addObject:(publicOnly ? [t toPublicDictionary] : [t toDictionary])];
  }
  return @{
    @"supported": @YES,
    @"tasks": list,
    @"config": @{
      @"downloadLimitKbps": @(_downloadLimitKbps),
      @"uploadLimitKbps": @(_uploadLimitKbps),
      @"keepAwake": @(_keepAwake),
      @"httpMaxSegments": @(_httpMaxSegments),
    },
  };
}

- (NSDictionary<NSString *, id> *)snapshotDictionaryLocked
{
  return [self snapshotDictionaryLockedPublic:YES];
}

- (void)persistManifestLocked
{
  [OrvexDiskTruthStore ensureDirectoriesExist:nil];
  NSDictionary *manifest = [self snapshotDictionaryLockedPublic:NO];
  NSData *json = [NSJSONSerialization dataWithJSONObject:manifest options:0 error:nil];
  if (json.length > 0) {
    [json writeToFile:[OrvexDiskTruthStore tasksManifestPath] atomically:YES];
    _lastManifestPersistMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
  }
}

- (void)broadcastSnapshotLocked
{
  BOOL activeNow = NO;
  for (OrvexDownloadTaskRecord *t in _tasks) {
    if (t.state == OrvexDownloadStateDownloading || t.state == OrvexDownloadStateMetadata || t.state == OrvexDownloadStateQueued) {
      activeNow = YES;
      break;
    }
  }
  BOOL shouldKeepAwake = _keepAwake && activeNow;
  NSDictionary<NSString *, id> *snapshot = [self snapshotDictionaryLocked];
  OrvexDownloadRunOnMain(^{
    if (self->_lastIdleTimerDisabled != shouldKeepAwake) {
      self->_lastIdleTimerDisabled = shouldKeepAwake;
      UIApplication.sharedApplication.idleTimerDisabled = shouldKeepAwake;
    }
    [NSNotificationCenter.defaultCenter postNotificationName:OrvexDownloadsDidChangeNotification
                                                      object:self
                                                    userInfo:snapshot];
  });
}

- (nullable OrvexDownloadTaskRecord *)taskWithIdLocked:(NSString *)taskId
{
  for (OrvexDownloadTaskRecord *t in _tasks) {
    if ([t.taskId isEqualToString:taskId]) return t;
  }
  return nil;
}

- (void)fetchStateSnapshot:(void (^)(NSDictionary<NSString *, id> *snapshot))completion
{
  dispatch_async(_authorityQueue, ^{
    NSDictionary *snap = [self snapshotDictionaryLocked];
    if (completion) OrvexDownloadRunOnMain(^{ completion(snap); });
  });
}

- (void)addMagnetURI:(NSString *)magnetURI
               title:(NSString * _Nullable)title
          sequential:(BOOL)sequential
        metadataOnly:(BOOL)metadataOnly
          completion:(void (^)(OrvexDownloadTaskRecord * _Nullable task, NSString * _Nullable errorMessage))completion
{
  dispatch_async(_authorityQueue, ^{
    NSString *cleanName = OrvexSanitizeDownloadFilename(title.length > 0 ? title : @"磁力下载任务");
    NSError *dirErr = nil;
    NSString *saveDir = [OrvexDiskTruthStore reserveUniqueDirectoryPlaceholderInDirectory:[OrvexDiskTruthStore managedDownloadsDirectoryPath]
                                                                            preferredName:cleanName
                                                                                 outError:&dirErr];
    if (!saveDir) {
      NSString *msg = dirErr.localizedDescription ?: @"无法在下载目录创建占位文件夹";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }

    OrvexDownloadTaskRecord *task = [OrvexDownloadTaskRecord new];
    task.taskId = NSUUID.UUID.UUIDString.lowercaseString;
    task.engineKind = OrvexDownloadEngineKindLocalLibTorrent;
    task.kind = OrvexDownloadKindMagnet;
    task.title = saveDir.lastPathComponent;
    task.sourceURI = magnetURI;
    task.savePath = saveDir;
    task.state = OrvexDownloadStateMetadata;
    task.sequential = sequential;
    task.keepAwake = self->_keepAwake;

    [self->_libTorrentEngine start];
    NSError *ltErr = nil;
    if (![self->_libTorrentEngine addMagnetTask:task resumeData:nil metadataOnly:metadataOnly error:&ltErr]) {
      [OrvexDiskTruthStore cleanupForRemovalAtFinalPath:saveDir taskId:task.taskId deleteCompletedFiles:YES];
      NSString *msg = ltErr.localizedDescription ?: @"添加磁力任务失败";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }

    [self->_tasks insertObject:task atIndex:0];
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    OrvexDownloadTaskRecord *copy = [task copy];
    if (completion) OrvexDownloadRunOnMain(^{ completion(copy, nil); });
  });
}

- (void)addTorrentFileAtPath:(NSString *)torrentPath
                       title:(NSString * _Nullable)title
                  sequential:(BOOL)sequential
              filePriorities:(NSArray<NSNumber *> * _Nullable)priorities
                  completion:(void (^)(OrvexDownloadTaskRecord * _Nullable task, NSString * _Nullable errorMessage))completion
{
  dispatch_async(_authorityQueue, ^{
    NSError *parseErr = nil;
    NSDictionary *parsed = [OrvexLibTorrentEngine parseTorrentFileAtPath:torrentPath error:&parseErr];
    if (!parsed) {
      NSString *msg = parseErr.localizedDescription ?: @"无法解析种子文件";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }
    NSString *preferredTitle = title.length > 0 ? title : ([parsed[@"name"] isKindOfClass:NSString.class] ? parsed[@"name"] : @"种子任务");
    NSError *dirErr = nil;
    NSString *saveDir = [OrvexDiskTruthStore reserveUniqueDirectoryPlaceholderInDirectory:[OrvexDiskTruthStore managedDownloadsDirectoryPath]
                                                                            preferredName:preferredTitle
                                                                                 outError:&dirErr];
    if (!saveDir) {
      NSString *msg = dirErr.localizedDescription ?: @"无法创建下载目录占位";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }

    OrvexDownloadTaskRecord *task = [OrvexDownloadTaskRecord new];
    task.taskId = NSUUID.UUID.UUIDString.lowercaseString;
    task.engineKind = OrvexDownloadEngineKindLocalLibTorrent;
    task.kind = OrvexDownloadKindTorrentFile;
    task.title = saveDir.lastPathComponent;
    task.sourceURI = torrentPath;
    task.infoHash = [parsed[@"infoHash"] isKindOfClass:NSString.class] ? parsed[@"infoHash"] : nil;
    task.savePath = saveDir;
    task.state = OrvexDownloadStateQueued;
    task.hasMetadata = YES;
    task.sequential = sequential;
    task.keepAwake = self->_keepAwake;

    [self->_libTorrentEngine start];
    NSError *ltErr = nil;
    if (![self->_libTorrentEngine addTorrentFileTask:task torrentPath:torrentPath resumeData:nil filePriorities:priorities error:&ltErr]) {
      [OrvexDiskTruthStore cleanupForRemovalAtFinalPath:saveDir taskId:task.taskId deleteCompletedFiles:YES];
      NSString *msg = ltErr.localizedDescription ?: @"无法启动种子下载";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }

    [self->_tasks insertObject:task atIndex:0];
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    OrvexDownloadTaskRecord *copy = [task copy];
    if (completion) OrvexDownloadRunOnMain(^{ completion(copy, nil); });
  });
}

- (void)parseTorrentFileAtPath:(NSString *)torrentPath
                    completion:(void (^)(NSDictionary<NSString *, id> * _Nullable parsed, NSString * _Nullable errorMessage))completion
{
  dispatch_async(_authorityQueue, ^{
    NSError *err = nil;
    NSDictionary *raw = [OrvexLibTorrentEngine parseTorrentFileAtPath:torrentPath error:&err];
    if (!raw) {
      NSString *msg = err.localizedDescription ?: @"无法解析种子文件";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }
    NSMutableArray *filesOut = [NSMutableArray new];
    for (NSDictionary *f in [raw[@"files"] isKindOfClass:NSArray.class] ? raw[@"files"] : @[]) {
      NSString *path = [f[@"path"] isKindOfClass:NSString.class] ? f[@"path"] : @"";
      [filesOut addObject:@{
        @"index": f[@"index"] ?: @0,
        @"path": path,
        @"size": f[@"size"] ?: @0,
        @"progress": @(0.0),
        @"priority": @(OrvexIsDownloadVideoFilename(path) || OrvexIsDownloadSideFileFilename(path) ? 4 : 0),
        @"isVideo": @(OrvexIsDownloadVideoFilename(path)),
        @"isSideFile": @(OrvexIsDownloadSideFileFilename(path)),
      }];
    }
    NSDictionary *res = @{
      @"name": raw[@"name"] ?: @"种子文件",
      @"infoHash": raw[@"infoHash"] ?: @"",
      @"totalSize": raw[@"totalSize"] ?: @0,
      @"files": filesOut,
    };
    if (completion) OrvexDownloadRunOnMain(^{ completion(res, nil); });
  });
}

- (void)addHTTPURL:(NSString *)urlString
             title:(NSString * _Nullable)title
           headers:(NSDictionary<NSString *, NSString *> * _Nullable)headers
     extractorHint:(NSDictionary<NSString *, id> * _Nullable)extractorHint
        completion:(void (^)(OrvexDownloadTaskRecord * _Nullable task, NSString * _Nullable errorMessage))completion
{
  dispatch_async(_authorityQueue, ^{
    NSURL *url = [NSURL URLWithString:urlString ?: @""];
    NSString *preferred = title.length > 0 ? title : (url.lastPathComponent.length > 0 ? url.lastPathComponent : @"video.mp4");
    NSError *fileErr = nil;
    NSString *finalPath = [OrvexDiskTruthStore reserveUniqueFilePlaceholderInDirectory:[OrvexDiskTruthStore managedDownloadsDirectoryPath]
                                                                          preferredName:preferred
                                                                               outError:&fileErr];
    if (!finalPath) {
      NSString *msg = fileErr.localizedDescription ?: @"无法创建下载文件占位";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }

    OrvexDownloadTaskRecord *task = [OrvexDownloadTaskRecord new];
    task.taskId = NSUUID.UUID.UUIDString.lowercaseString;
    task.engineKind = OrvexDownloadEngineKindLocalHTTP;
    task.kind = OrvexDownloadKindHTTP;
    task.title = finalPath.lastPathComponent;
    task.sourceURI = urlString;
    task.savePath = finalPath;
    task.partPath = [OrvexDiskTruthStore partPathForFinalPath:finalPath];
    task.state = OrvexDownloadStateQueued;
    task.hasMetadata = YES;
    task.keepAwake = self->_keepAwake;
    task.headers = headers;
    task.extractorHint = extractorHint;

    [self->_httpEngine start];
    NSError *httpErr = nil;
    if (![self->_httpEngine startOrResumeTask:task error:&httpErr]) {
      [OrvexDiskTruthStore cleanupForRemovalAtFinalPath:finalPath taskId:task.taskId deleteCompletedFiles:YES];
      NSString *msg = httpErr.localizedDescription ?: @"HTTP 下载启动失败";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }

    [self->_tasks insertObject:task atIndex:0];
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    OrvexDownloadTaskRecord *copy = [task copy];
    if (completion) OrvexDownloadRunOnMain(^{ completion(copy, nil); });
  });
}

- (void)addHLSURL:(NSString *)urlString
            title:(NSString * _Nullable)title
          headers:(NSDictionary<NSString *, NSString *> * _Nullable)headers
    extractorHint:(NSDictionary<NSString *, id> * _Nullable)extractorHint
       completion:(void (^)(OrvexDownloadTaskRecord * _Nullable task, NSString * _Nullable errorMessage))completion
{
  dispatch_async(_authorityQueue, ^{
    NSURL *url = [NSURL URLWithString:urlString ?: @""];
    NSString *rawName = title.length > 0 ? title : (url.lastPathComponent.length > 0 ? url.lastPathComponent : @"stream.ts");
    if ([rawName.pathExtension.lowercaseString isEqualToString:@"m3u8"]) {
      rawName = [[rawName stringByDeletingPathExtension] stringByAppendingPathExtension:@"ts"];
    } else if (!OrvexIsDownloadVideoFilename(rawName)) {
      rawName = [rawName stringByAppendingPathExtension:@"ts"];
    }
    NSError *fileErr = nil;
    NSString *finalPath = [OrvexDiskTruthStore reserveUniqueFilePlaceholderInDirectory:[OrvexDiskTruthStore managedDownloadsDirectoryPath]
                                                                          preferredName:rawName
                                                                               outError:&fileErr];
    if (!finalPath) {
      NSString *msg = fileErr.localizedDescription ?: @"无法创建 HLS 下载文件占位";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }

    OrvexDownloadTaskRecord *task = [OrvexDownloadTaskRecord new];
    task.taskId = NSUUID.UUID.UUIDString.lowercaseString;
    task.engineKind = OrvexDownloadEngineKindLocalHLS;
    task.kind = OrvexDownloadKindHLS;
    task.title = finalPath.lastPathComponent;
    task.sourceURI = urlString;
    task.savePath = finalPath;
    task.partPath = [OrvexDiskTruthStore partPathForFinalPath:finalPath];
    task.state = OrvexDownloadStateQueued;
    task.hasMetadata = YES;
    task.keepAwake = self->_keepAwake;
    task.headers = headers;
    task.extractorHint = extractorHint;

    [self->_hlsEngine start];
    NSError *hlsErr = nil;
    if (![self->_hlsEngine startOrResumeTask:task error:&hlsErr]) {
      [OrvexDiskTruthStore cleanupForRemovalAtFinalPath:finalPath taskId:task.taskId deleteCompletedFiles:YES];
      NSString *msg = hlsErr.localizedDescription ?: @"HLS 下载启动失败";
      if (completion) OrvexDownloadRunOnMain(^{ completion(nil, msg); });
      return;
    }

    [self->_tasks insertObject:task atIndex:0];
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    OrvexDownloadTaskRecord *copy = [task copy];
    if (completion) OrvexDownloadRunOnMain(^{ completion(copy, nil); });
  });
}

- (void)relinkHTTPTask:(NSString *)taskId
                newURL:(NSString *)newURLString
               headers:(NSDictionary<NSString *, NSString *> * _Nullable)headers
            completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  dispatch_async(_authorityQueue, ^{
    OrvexDownloadTaskRecord *task = [self taskWithIdLocked:taskId];
    if (!task || (task.engineKind != OrvexDownloadEngineKindLocalHTTP && task.engineKind != OrvexDownloadEngineKindLocalHLS)) {
      if (completion) OrvexDownloadRunOnMain(^{ completion(NO, @"未找到对应的 HTTP/HLS 下载任务"); });
      return;
    }
    if (task.engineKind == OrvexDownloadEngineKindLocalHLS) {
      task.sourceURI = newURLString;
      if (headers.count > 0) task.headers = headers;
      task.errorMessage = nil;
      task.state = OrvexDownloadStateDownloading;
      task.updatedAtMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
      NSError *hlsErr = nil;
      BOOL ok = [self->_hlsEngine startOrResumeTask:task error:&hlsErr];
      [self persistManifestLocked];
      [self broadcastSnapshotLocked];
      if (completion) OrvexDownloadRunOnMain(^{ completion(ok, hlsErr.localizedDescription); });
      return;
    }
    OrvexDownloadTaskRecord *snapshot = [task copy];
    [self->_httpEngine relinkTask:snapshot newURL:newURLString headers:headers completion:^(BOOL ok, NSString *errMsg) {
      dispatch_async(self->_authorityQueue, ^{
        OrvexDownloadTaskRecord *liveTask = [self taskWithIdLocked:taskId];
        if (!liveTask) {
          if (completion) OrvexDownloadRunOnMain(^{ completion(NO, @"下载任务已被移除"); });
          return;
        }
        if (ok) {
          liveTask.sourceURI = newURLString;
          if (headers.count > 0) liveTask.headers = headers;
          liveTask.errorMessage = nil;
          liveTask.state = OrvexDownloadStateDownloading;
          liveTask.updatedAtMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
          [self persistManifestLocked];
          [self broadcastSnapshotLocked];
        }
        if (completion) OrvexDownloadRunOnMain(^{ completion(ok, errMsg); });
      });
    }];
  });
}

- (void)pauseTask:(NSString *)taskId completion:(void (^ _Nullable)(BOOL ok))completion
{
  dispatch_async(_authorityQueue, ^{
    OrvexDownloadTaskRecord *task = [self taskWithIdLocked:taskId];
    if (!task) {
      if (completion) OrvexDownloadRunOnMain(^{ completion(NO); });
      return;
    }
    if (task.engineKind == OrvexDownloadEngineKindLocalLibTorrent) {
      [self->_libTorrentEngine pauseTask:taskId];
    } else if (task.engineKind == OrvexDownloadEngineKindLocalHLS) {
      [self->_hlsEngine pauseTask:taskId];
    } else {
      [self->_httpEngine pauseTask:taskId];
    }
    if (task.state != OrvexDownloadStateCompleted) {
      task.state = OrvexDownloadStatePaused;
      task.downloadRateBps = 0;
      task.uploadRateBps = 0;
      task.activeSegments = 0;
      task.updatedAtMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
    }
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    if (completion) OrvexDownloadRunOnMain(^{ completion(YES); });
  });
}

- (void)resumeTask:(NSString *)taskId completion:(void (^ _Nullable)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  dispatch_async(_authorityQueue, ^{
    OrvexDownloadTaskRecord *task = [self taskWithIdLocked:taskId];
    if (!task) {
      if (completion) OrvexDownloadRunOnMain(^{ completion(NO, @"未找到下载任务"); });
      return;
    }
    if (task.engineKind == OrvexDownloadEngineKindLocalLibTorrent) {
      [self->_libTorrentEngine start];
      NSString *resumePath = [OrvexDiskTruthStore resumeFilePathForTaskId:task.taskId];
      NSData *resumeData = [NSData dataWithContentsOfFile:resumePath];
      // Ensure task is attached if resuming from cold app restart.
      if (task.kind == OrvexDownloadKindMagnet) {
        [self->_libTorrentEngine addMagnetTask:task resumeData:resumeData metadataOnly:NO error:nil];
      } else if (task.kind == OrvexDownloadKindTorrentFile && [NSFileManager.defaultManager fileExistsAtPath:task.sourceURI]) {
        [self->_libTorrentEngine addTorrentFileTask:task torrentPath:task.sourceURI resumeData:resumeData filePriorities:nil error:nil];
      }
      [self->_libTorrentEngine resumeTask:taskId];
      task.state = task.hasMetadata ? OrvexDownloadStateDownloading : OrvexDownloadStateMetadata;
      task.errorMessage = nil;
      [self persistManifestLocked];
      [self broadcastSnapshotLocked];
      if (completion) OrvexDownloadRunOnMain(^{ completion(YES, nil); });
    } else if (task.engineKind == OrvexDownloadEngineKindLocalHLS) {
      [self->_hlsEngine start];
      NSError *err = nil;
      BOOL ok = [self->_hlsEngine startOrResumeTask:task error:&err];
      if (ok) {
        task.state = OrvexDownloadStateDownloading;
        task.errorMessage = nil;
        [self persistManifestLocked];
        [self broadcastSnapshotLocked];
      }
      if (completion) OrvexDownloadRunOnMain(^{ completion(ok, err.localizedDescription); });
    } else {
      NSError *err = nil;
      BOOL ok = [self->_httpEngine startOrResumeTask:task error:&err];
      if (ok) {
        task.state = OrvexDownloadStateDownloading;
        task.errorMessage = nil;
        [self persistManifestLocked];
        [self broadcastSnapshotLocked];
      }
      if (completion) OrvexDownloadRunOnMain(^{ completion(ok, err.localizedDescription); });
    }
  });
}

- (void)removeTask:(NSString *)taskId deleteFiles:(BOOL)deleteFiles completion:(void (^ _Nullable)(BOOL ok))completion
{
  dispatch_async(_authorityQueue, ^{
    OrvexDownloadTaskRecord *task = [self taskWithIdLocked:taskId];
    if (!task) {
      if (completion) OrvexDownloadRunOnMain(^{ completion(NO); });
      return;
    }
    BOOL wasCompleted = (task.state == OrvexDownloadStateCompleted);
    if (task.engineKind == OrvexDownloadEngineKindLocalLibTorrent) {
      [self->_libTorrentEngine removeTask:taskId deleteFiles:deleteFiles];
    } else if (task.engineKind == OrvexDownloadEngineKindLocalHLS) {
      [self->_hlsEngine removeTask:taskId deleteFiles:deleteFiles];
    } else {
      [self->_httpEngine removeTask:taskId deleteFiles:deleteFiles];
    }
    [OrvexDiskTruthStore cleanupForRemovalAtFinalPath:task.savePath
                                              taskId:task.taskId
                                deleteCompletedFiles:deleteFiles
                                       taskCompleted:wasCompleted];
    [self->_tasks removeObject:task];
    [self->_completedNotifiedIds removeObject:taskId];
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    if (completion) OrvexDownloadRunOnMain(^{ completion(YES); });
  });
}

- (void)setFilePriorities:(NSArray<NSNumber *> *)priorities forTask:(NSString *)taskId completion:(void (^ _Nullable)(BOOL ok))completion
{
  dispatch_async(_authorityQueue, ^{
    OrvexDownloadTaskRecord *task = [self taskWithIdLocked:taskId];
    if (!task || task.engineKind != OrvexDownloadEngineKindLocalLibTorrent) {
      if (completion) OrvexDownloadRunOnMain(^{ completion(NO); });
      return;
    }
    [self->_libTorrentEngine start];
    BOOL applied = [self->_libTorrentEngine setFilePriorities:priorities forTask:taskId];
    if (!applied) {
      NSString *resumePath = [OrvexDiskTruthStore resumeFilePathForTaskId:task.taskId];
      NSData *resumeData = [NSData dataWithContentsOfFile:resumePath];
      BOOL attached = NO;
      if (task.kind == OrvexDownloadKindMagnet) {
        attached = [self->_libTorrentEngine addMagnetTask:task resumeData:resumeData metadataOnly:NO error:nil];
      } else if (task.kind == OrvexDownloadKindTorrentFile &&
                 [NSFileManager.defaultManager fileExistsAtPath:task.sourceURI]) {
        attached = [self->_libTorrentEngine addTorrentFileTask:task
                                                   torrentPath:task.sourceURI
                                                    resumeData:resumeData
                                                filePriorities:priorities
                                                         error:nil];
      }
      if (attached) {
        applied = [self->_libTorrentEngine setFilePriorities:priorities forTask:taskId];
      }
    }
    if (!applied) {
      if (completion) OrvexDownloadRunOnMain(^{ completion(NO); });
      return;
    }
    // Revive completed task back to active state if new files were prioritized.
    if (task.state == OrvexDownloadStateCompleted) {
      [self->_completedNotifiedIds removeObject:taskId];
      task.state = OrvexDownloadStateDownloading;
    }
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    if (completion) OrvexDownloadRunOnMain(^{ completion(YES); });
  });
}

- (void)setSequential:(BOOL)enabled forTask:(NSString *)taskId completion:(void (^ _Nullable)(BOOL ok))completion
{
  dispatch_async(_authorityQueue, ^{
    OrvexDownloadTaskRecord *task = [self taskWithIdLocked:taskId];
    if (!task || task.engineKind != OrvexDownloadEngineKindLocalLibTorrent) {
      if (completion) OrvexDownloadRunOnMain(^{ completion(NO); });
      return;
    }
    task.sequential = enabled;
    [self->_libTorrentEngine setSequential:enabled forTask:taskId];
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    if (completion) OrvexDownloadRunOnMain(^{ completion(YES); });
  });
}

- (void)updateConfigDownloadLimitKbps:(NSInteger)downloadLimitKbps
                      uploadLimitKbps:(NSInteger)uploadLimitKbps
                            keepAwake:(BOOL)keepAwake
                      httpMaxSegments:(NSInteger)httpMaxSegments
                           completion:(void (^ _Nullable)(NSDictionary<NSString *, id> *snapshot))completion
{
  dispatch_async(_authorityQueue, ^{
    self->_downloadLimitKbps = MAX(0, downloadLimitKbps);
    self->_uploadLimitKbps = MAX(0, uploadLimitKbps);
    self->_keepAwake = keepAwake;
    if (httpMaxSegments > 0) {
      self->_httpMaxSegments = MAX(1, MIN(16, httpMaxSegments));
    }
    [self->_libTorrentEngine setDownloadLimitBps:self->_downloadLimitKbps * 1024
                                 uploadLimitBps:self->_uploadLimitKbps * 1024];
    [self->_httpEngine setMaxSegments:self->_httpMaxSegments];
    [self->_httpEngine setDownloadLimitBps:self->_downloadLimitKbps * 1024
                            uploadLimitBps:self->_uploadLimitKbps * 1024];
    [self->_hlsEngine setDownloadLimitBps:self->_downloadLimitKbps * 1024
                           uploadLimitBps:self->_uploadLimitKbps * 1024];
    [self persistManifestLocked];
    [self broadcastSnapshotLocked];
    NSDictionary *snap = [self snapshotDictionaryLocked];
    if (completion) OrvexDownloadRunOnMain(^{ completion(snap); });
  });
}

#pragma mark - Engine Delegates (Always routed into _authorityQueue)

- (void)libTorrentEngineDidUpdateTasks:(NSArray<NSDictionary<NSString *, id> *> *)rawSnapshots
                          resumeDataMap:(NSDictionary<NSString *, NSData *> *)resumeDataMap
                        finishedTaskIds:(NSArray<NSString *> *)finishedTaskIds
{
  dispatch_async(_authorityQueue, ^{
    [resumeDataMap enumerateKeysAndObjectsUsingBlock:^(NSString *tid, NSData *data, BOOL * __unused stop) {
      [data writeToFile:[OrvexDiskTruthStore resumeFilePathForTaskId:tid] atomically:YES];
    }];

    BOOL meaningfulChange = (resumeDataMap.count > 0 || finishedTaskIds.count > 0);
    BOOL telemetryChanged = NO;
    int64_t nowMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);

    for (NSDictionary *raw in rawSnapshots) {
      NSString *tid = [raw[@"taskId"] isKindOfClass:NSString.class] ? raw[@"taskId"] : @"";
      OrvexDownloadTaskRecord *task = [self taskWithIdLocked:tid];
      if (!task) continue;

      NSString *title = [raw[@"title"] isKindOfClass:NSString.class] ? raw[@"title"] : @"";
      if (title.length > 0 && ![title isEqualToString:task.title]) {
        task.title = title;
        meaningfulChange = YES;
      }
      NSString *ih = [raw[@"infoHash"] isKindOfClass:NSString.class] ? raw[@"infoHash"] : @"";
      if (ih.length > 0 && ![ih isEqualToString:task.infoHash ?: @""]) {
        task.infoHash = ih;
        meaningfulChange = YES;
      }

      BOOL hasMeta = [raw[@"hasMetadata"] boolValue];
      BOOL seq = [raw[@"sequential"] boolValue];
      double progress = [raw[@"progress"] doubleValue];
      int64_t totalBytes = [raw[@"totalBytes"] longLongValue];
      int64_t dlBytes = [raw[@"downloadedBytes"] longLongValue];
      int64_t dlRate = [raw[@"downloadRateBps"] longLongValue];
      int64_t ulRate = [raw[@"uploadRateBps"] longLongValue];
      NSInteger peers = [raw[@"numPeers"] integerValue];
      NSInteger seeds = [raw[@"numSeeds"] integerValue];
      NSString *rawErr = [raw[@"errorMessage"] isKindOfClass:NSString.class] ? raw[@"errorMessage"] : nil;
      NSString *errMsg = rawErr.length > 0 ? rawErr : nil;
      OrvexDownloadState nextState = OrvexDownloadStateFromString(raw[@"state"]);

      if (hasMeta != task.hasMetadata || seq != task.sequential || nextState != task.state ||
          !((task.errorMessage == nil && errMsg == nil) || [task.errorMessage isEqualToString:errMsg])) {
        meaningfulChange = YES;
      }
      if (dlBytes != task.downloadedBytes || totalBytes != task.totalBytes ||
          dlRate != task.downloadRateBps || ulRate != task.uploadRateBps ||
          peers != task.numPeers || seeds != task.numSeeds ||
          fabs(progress - task.progress) > 0.0005) {
        telemetryChanged = YES;
      }

      task.hasMetadata = hasMeta;
      task.sequential = seq;
      task.progress = progress;
      task.totalBytes = totalBytes;
      task.downloadedBytes = dlBytes;
      task.downloadRateBps = dlRate;
      task.uploadRateBps = ulRate;
      task.numPeers = peers;
      task.numSeeds = seeds;
      task.errorMessage = errMsg;
      task.state = nextState;

      NSMutableArray<OrvexDownloadFileItem *> *files = [NSMutableArray new];
      for (NSDictionary *rf in [raw[@"files"] isKindOfClass:NSArray.class] ? raw[@"files"] : @[]) {
        OrvexDownloadFileItem *item = [OrvexDownloadFileItem fromDictionary:rf];
        if (item) [files addObject:item];
      }
      if (files.count > 0) {
        if (task.files.count != files.count) meaningfulChange = YES;
        task.files = files;
      }
      if (meaningfulChange || telemetryChanged) {
        task.updatedAtMs = nowMs;
      }

      if (task.state == OrvexDownloadStateCompleted && ![self->_completedNotifiedIds containsObject:tid]) {
        [self->_completedNotifiedIds addObject:tid];
        meaningfulChange = YES;
        OrvexDownloadTaskRecord *doneCopy = [task copy];
        OrvexDownloadRunOnMain(^{
          [NSNotificationCenter.defaultCenter postNotificationName:OrvexDownloadTaskCompletedNotification
                                                            object:self
                                                          userInfo:[doneCopy toDictionary]];
        });
      }
    }

    for (NSString *finId in finishedTaskIds) {
      OrvexDownloadTaskRecord *task = [self taskWithIdLocked:finId];
      if (!task) continue;
      task.state = OrvexDownloadStateCompleted;
      task.progress = 1.0;
      task.downloadRateBps = 0;
      [OrvexDiskTruthStore cleanupForCompletionAtFinalPath:task.savePath taskId:task.taskId preserveResume:YES];
      if (![self->_completedNotifiedIds containsObject:finId]) {
        [self->_completedNotifiedIds addObject:finId];
        OrvexDownloadTaskRecord *doneCopy = [task copy];
        OrvexDownloadRunOnMain(^{
          [NSNotificationCenter.defaultCenter postNotificationName:OrvexDownloadTaskCompletedNotification
                                                            object:self
                                                          userInfo:[doneCopy toDictionary]];
        });
      }
      meaningfulChange = YES;
    }

    if (meaningfulChange || (telemetryChanged && nowMs - self->_lastManifestPersistMs >= 15000)) {
      [self persistManifestLocked];
    }
    if (meaningfulChange || telemetryChanged) {
      [self broadcastSnapshotLocked];
    }
  });
}

- (void)httpEngineTask:(NSString *)taskId
        updatedState:(OrvexDownloadState)state
     downloadedBytes:(int64_t)downloadedBytes
          totalBytes:(int64_t)totalBytes
     downloadRateBps:(int64_t)rateBps
      activeSegments:(NSInteger)activeSegments
                etag:(NSString * _Nullable)etag
        errorMessage:(NSString * _Nullable)errorMessage
{
  dispatch_async(_authorityQueue, ^{
    OrvexDownloadTaskRecord *task = [self taskWithIdLocked:taskId];
    if (!task) return;
    OrvexDownloadState prevState = task.state;
    int64_t nowMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
    task.state = state;
    task.downloadedBytes = downloadedBytes;
    if (totalBytes > 0) task.totalBytes = totalBytes;
    task.progress = task.totalBytes > 0
        ? MIN(1.0, MAX(0.0, (double)downloadedBytes / (double)task.totalBytes))
        : (state == OrvexDownloadStateCompleted ? 1.0 : 0.0);
    task.downloadRateBps = rateBps;
    task.activeSegments = activeSegments;
    if (etag.length > 0) task.etag = etag;
    task.errorMessage = errorMessage.length > 0 ? errorMessage : nil;
    task.updatedAtMs = nowMs;

    if (state == OrvexDownloadStateCompleted) {
      [OrvexDiskTruthStore cleanupForCompletionAtFinalPath:task.savePath taskId:task.taskId preserveResume:NO];
      task.partPath = nil;
      task.headers = nil;
      if (![self->_completedNotifiedIds containsObject:taskId]) {
        [self->_completedNotifiedIds addObject:taskId];
        OrvexDownloadTaskRecord *doneCopy = [task copy];
        OrvexDownloadRunOnMain(^{
          [NSNotificationCenter.defaultCenter postNotificationName:OrvexDownloadTaskCompletedNotification
                                                            object:self
                                                          userInfo:[doneCopy toPublicDictionary]];
        });
      }
    }

    if (state != prevState || state != OrvexDownloadStateDownloading || nowMs - self->_lastManifestPersistMs >= 15000) {
      [self persistManifestLocked];
    }
    [self broadcastSnapshotLocked];
  });
}

- (void)hlsEngineTask:(NSString *)taskId
        updatedState:(OrvexDownloadState)state
     downloadedBytes:(int64_t)downloadedBytes
          totalBytes:(int64_t)totalBytes
     downloadRateBps:(int64_t)rateBps
   completedSegments:(NSInteger)completedSegments
       totalSegments:(NSInteger)totalSegments
      activeSegments:(NSInteger)activeSegments
        errorMessage:(NSString * _Nullable)errorMessage
{
  dispatch_async(_authorityQueue, ^{
    OrvexDownloadTaskRecord *task = [self taskWithIdLocked:taskId];
    if (!task) return;
    OrvexDownloadState prevState = task.state;
    int64_t nowMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
    task.state = state;
    task.downloadedBytes = downloadedBytes;
    if (totalBytes > 0) task.totalBytes = totalBytes;
    task.completedSegments = completedSegments;
    task.totalSegments = totalSegments;
    task.activeSegments = activeSegments;
    if (state == OrvexDownloadStateCompleted) {
      task.progress = 1.0;
    } else if (totalSegments > 0) {
      task.progress = MIN(0.99, MAX(0.0, (double)completedSegments / (double)totalSegments));
    }
    task.downloadRateBps = rateBps;
    task.errorMessage = errorMessage.length > 0 ? errorMessage : nil;
    task.updatedAtMs = nowMs;

    if (state == OrvexDownloadStateCompleted) {
      [OrvexDiskTruthStore cleanupForCompletionAtFinalPath:task.savePath taskId:task.taskId preserveResume:NO];
      task.partPath = nil;
      task.headers = nil;
      if (![self->_completedNotifiedIds containsObject:taskId]) {
        [self->_completedNotifiedIds addObject:taskId];
        OrvexDownloadTaskRecord *doneCopy = [task copy];
        OrvexDownloadRunOnMain(^{
          [NSNotificationCenter.defaultCenter postNotificationName:OrvexDownloadTaskCompletedNotification
                                                            object:self
                                                          userInfo:[doneCopy toPublicDictionary]];
        });
      }
    }

    if (state != prevState || state != OrvexDownloadStateDownloading || nowMs - self->_lastManifestPersistMs >= 15000) {
      [self persistManifestLocked];
    }
    [self broadcastSnapshotLocked];
  });
}

@end
