#import "OrvexLibTorrentEngine.h"
#import "OrvexDiskTruthStore.h"
#import <orvex_libtorrent/orvex_libtorrent.h>

@implementation OrvexLibTorrentEngine {
  dispatch_queue_t _workerQueue;
  OrvexLTSession *_session;
  dispatch_source_t _pollTimer;
  int64_t _downloadLimitBps;
  int64_t _uploadLimitBps;
}

- (NSString *)engineIdentifier
{
  return @"local-libtorrent";
}

- (OrvexDownloadEngineKind)engineKind
{
  return OrvexDownloadEngineKindLocalLibTorrent;
}

- (instancetype)init
{
  if (self = [super init]) {
    _workerQueue = dispatch_queue_create("dev.orvex.downloads.libtorrent", DISPATCH_QUEUE_SERIAL);
  }
  return self;
}

- (void)dealloc
{
  [self stop];
}

- (void)ensureSessionOnWorkerQueue
{
  if (_session != NULL) return;
  _session = orvex_lt_session_create("0.0.0.0:0,[::]:0", (int)_downloadLimitBps, (int)_uploadLimitBps);
}

- (void)start
{
  __weak OrvexLibTorrentEngine *weakSelf = self;
  dispatch_async(_workerQueue, ^{
    OrvexLibTorrentEngine *owner = weakSelf;
    if (!owner) return;
    [owner ensureSessionOnWorkerQueue];
    if (owner->_pollTimer == nil) {
      owner->_pollTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, owner->_workerQueue);
      dispatch_source_set_timer(owner->_pollTimer,
                                dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                                (uint64_t)(1.0 * NSEC_PER_SEC),
                                (uint64_t)(0.1 * NSEC_PER_SEC));
      dispatch_source_set_event_handler(owner->_pollTimer, ^{
        [weakSelf pollSessionSnapshots];
      });
      dispatch_resume(owner->_pollTimer);
    }
  });
}

- (void)stop
{
  dispatch_sync(_workerQueue, ^{
    if (self->_pollTimer != nil) {
      dispatch_source_cancel(self->_pollTimer);
      self->_pollTimer = nil;
    }
    if (self->_session != NULL) {
      orvex_lt_session_destroy(self->_session);
      self->_session = NULL;
    }
  });
}

- (void)pollSessionSnapshots
{
  if (_session == NULL) return;
  char *raw = orvex_lt_poll_snapshot_json(_session);
  if (raw == NULL) return;
  NSData *data = [NSData dataWithBytesNoCopy:raw length:strlen(raw) freeWhenDone:NO];
  NSDictionary *parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  orvex_lt_free_string(raw);
  if (![parsed isKindOfClass:NSDictionary.class]) return;

  NSArray *torrents = [parsed[@"torrents"] isKindOfClass:NSArray.class] ? parsed[@"torrents"] : @[];
  NSDictionary *rawResume = [parsed[@"resumeData"] isKindOfClass:NSDictionary.class] ? parsed[@"resumeData"] : @{};
  NSArray *finished = [parsed[@"finishedTaskIds"] isKindOfClass:NSArray.class] ? parsed[@"finishedTaskIds"] : @[];

  NSMutableDictionary<NSString *, NSData *> *resumeMap = [NSMutableDictionary new];
  [rawResume enumerateKeysAndObjectsUsingBlock:^(id key, id val, BOOL * __unused stop) {
    if ([key isKindOfClass:NSString.class] && [val isKindOfClass:NSString.class]) {
      NSData *decoded = [[NSData alloc] initWithBase64EncodedString:val options:0];
      if (decoded.length > 0) resumeMap[key] = decoded;
    }
  }];

  id<OrvexLibTorrentEngineDelegate> del = _delegate;
  if (del != nil) {
    [del libTorrentEngineDidUpdateTasks:torrents resumeDataMap:resumeMap finishedTaskIds:finished];
  }
}

- (void)setDownloadLimitBps:(int64_t)downloadBps uploadLimitBps:(int64_t)uploadBps
{
  dispatch_async(_workerQueue, ^{
    self->_downloadLimitBps = MAX(0, downloadBps);
    self->_uploadLimitBps = MAX(0, uploadBps);
    if (self->_session != NULL) {
      orvex_lt_session_set_rate_limits(self->_session, (int)self->_downloadLimitBps, (int)self->_uploadLimitBps);
    }
  });
}

- (void)reopenNetworkSockets
{
  dispatch_async(_workerQueue, ^{
    if (self->_session != NULL) {
      orvex_lt_session_reopen_network_sockets(self->_session);
    }
  });
}

- (void)saveAllResumeData
{
  dispatch_async(_workerQueue, ^{
    if (self->_session != NULL) {
      orvex_lt_session_save_all_resume_data(self->_session);
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), self->_workerQueue, ^{
        [self pollSessionSnapshots];
      });
    }
  });
}

+ (nullable NSDictionary<NSString *, id> *)parseTorrentFileAtPath:(NSString *)torrentPath
                                                           error:(NSError * _Nullable * _Nullable)outError
{
  if (torrentPath.length == 0) {
    if (outError) {
      *outError = [NSError errorWithDomain:@"OrvexLibTorrent" code:1 userInfo:@{NSLocalizedDescriptionKey: @"种子文件路径无效"}];
    }
    return nil;
  }
  char errBuf[512] = {0};
  char *raw = orvex_lt_parse_torrent_file_json(torrentPath.fileSystemRepresentation, errBuf, sizeof(errBuf));
  if (raw == NULL) {
    if (outError) {
      NSString *msg = errBuf[0] != '\0' ? [NSString stringWithUTF8String:errBuf] : @"无法解析种子文件";
      *outError = [NSError errorWithDomain:@"OrvexLibTorrent" code:2 userInfo:@{NSLocalizedDescriptionKey: msg}];
    }
    return nil;
  }
  NSData *data = [NSData dataWithBytesNoCopy:raw length:strlen(raw) freeWhenDone:NO];
  NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:outError];
  orvex_lt_free_string(raw);
  return [dict isKindOfClass:NSDictionary.class] ? dict : nil;
}

- (BOOL)addMagnetTask:(OrvexDownloadTaskRecord *)task
           resumeData:(NSData * _Nullable)resumeData
         metadataOnly:(BOOL)metadataOnly
                error:(NSError * _Nullable * _Nullable)outError
{
  __block int rc = -1;
  __block NSString *errMsg = nil;
  dispatch_sync(_workerQueue, ^{
    [self ensureSessionOnWorkerQueue];
    char errBuf[512] = {0};
    rc = orvex_lt_add_magnet(self->_session,
                             task.taskId.UTF8String,
                             task.sourceURI.UTF8String,
                             task.savePath.fileSystemRepresentation,
                             (const uint8_t *)resumeData.bytes,
                             resumeData.length,
                             task.sequential ? 1 : 0,
                             metadataOnly ? 1 : 0,
                             errBuf,
                             sizeof(errBuf));
    if (rc != 0 && errBuf[0] != '\0') {
      errMsg = [NSString stringWithUTF8String:errBuf];
    }
  });
  if (rc != 0 && outError) {
    *outError = [NSError errorWithDomain:@"OrvexLibTorrent" code:3
                                userInfo:@{NSLocalizedDescriptionKey: errMsg ?: @"无法添加磁力任务"}];
  }
  return rc == 0;
}

- (BOOL)addTorrentFileTask:(OrvexDownloadTaskRecord *)task
               torrentPath:(NSString *)torrentPath
                resumeData:(NSData * _Nullable)resumeData
            filePriorities:(NSArray<NSNumber *> * _Nullable)priorities
                     error:(NSError * _Nullable * _Nullable)outError
{
  NSMutableData *prioBytes = [NSMutableData dataWithCapacity:priorities.count];
  for (NSNumber *n in priorities ?: @[]) {
    uint8_t v = (uint8_t)MAX(0, MIN(7, n.integerValue));
    [prioBytes appendBytes:&v length:1];
  }
  __block int rc = -1;
  __block NSString *errMsg = nil;
  dispatch_sync(_workerQueue, ^{
    [self ensureSessionOnWorkerQueue];
    char errBuf[512] = {0};
    rc = orvex_lt_add_torrent_file(self->_session,
                                   task.taskId.UTF8String,
                                   torrentPath.fileSystemRepresentation,
                                   task.savePath.fileSystemRepresentation,
                                   (const uint8_t *)resumeData.bytes,
                                   resumeData.length,
                                   task.sequential ? 1 : 0,
                                   (const uint8_t *)prioBytes.bytes,
                                   prioBytes.length,
                                   errBuf,
                                   sizeof(errBuf));
    if (rc != 0 && errBuf[0] != '\0') {
      errMsg = [NSString stringWithUTF8String:errBuf];
    }
  });
  if (rc != 0 && outError) {
    *outError = [NSError errorWithDomain:@"OrvexLibTorrent" code:4
                                userInfo:@{NSLocalizedDescriptionKey: errMsg ?: @"无法添加种子任务"}];
  }
  return rc == 0;
}

- (BOOL)pauseTask:(NSString *)taskId
{
  dispatch_async(_workerQueue, ^{
    if (self->_session != NULL) {
      orvex_lt_pause(self->_session, taskId.UTF8String);
      orvex_lt_save_resume_data(self->_session, taskId.UTF8String);
    }
  });
  return YES;
}

- (BOOL)resumeTask:(NSString *)taskId
{
  dispatch_async(_workerQueue, ^{
    if (self->_session != NULL) {
      orvex_lt_resume(self->_session, taskId.UTF8String);
    }
  });
  return YES;
}

- (BOOL)removeTask:(NSString *)taskId deleteFiles:(BOOL)deleteFiles
{
  dispatch_async(_workerQueue, ^{
    if (self->_session != NULL) {
      orvex_lt_remove(self->_session, taskId.UTF8String, deleteFiles ? 1 : 0);
    }
  });
  return YES;
}

- (BOOL)setSequential:(BOOL)enabled forTask:(NSString *)taskId
{
  dispatch_async(_workerQueue, ^{
    if (self->_session != NULL) {
      orvex_lt_set_sequential(self->_session, taskId.UTF8String, enabled ? 1 : 0);
    }
  });
  return YES;
}

- (BOOL)setFilePriorities:(NSArray<NSNumber *> *)priorities forTask:(NSString *)taskId
{
  NSMutableData *prioBytes = [NSMutableData dataWithCapacity:priorities.count];
  for (NSNumber *n in priorities) {
    uint8_t v = (uint8_t)MAX(0, MIN(7, n.integerValue));
    [prioBytes appendBytes:&v length:1];
  }
  dispatch_async(_workerQueue, ^{
    if (self->_session != NULL && prioBytes.length > 0) {
      orvex_lt_set_file_priorities(self->_session,
                                   taskId.UTF8String,
                                   (const uint8_t *)prioBytes.bytes,
                                   prioBytes.length);
    }
  });
  return YES;
}

@end
