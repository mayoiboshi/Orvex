#import "OrvexDownloadTypes.h"
#import "OrvexDiskTruthStore.h"

NSNotificationName const OrvexDownloadsDidChangeNotification = @"OrvexDownloadsDidChangeNotification";
NSNotificationName const OrvexDownloadTaskCompletedNotification = @"OrvexDownloadTaskCompletedNotification";

NSString *OrvexDownloadKindString(OrvexDownloadKind kind)
{
  switch (kind) {
    case OrvexDownloadKindMagnet: return @"magnet";
    case OrvexDownloadKindTorrentFile: return @"torrent";
    case OrvexDownloadKindHTTP: return @"http";
    case OrvexDownloadKindHLS: return @"hls";
  }
  return @"http";
}

OrvexDownloadKind OrvexDownloadKindFromString(NSString * _Nullable raw)
{
  if ([raw isEqualToString:@"magnet"]) return OrvexDownloadKindMagnet;
  if ([raw isEqualToString:@"torrent"]) return OrvexDownloadKindTorrentFile;
  if ([raw isEqualToString:@"hls"]) return OrvexDownloadKindHLS;
  return OrvexDownloadKindHTTP;
}

NSString *OrvexDownloadStateString(OrvexDownloadState state)
{
  switch (state) {
    case OrvexDownloadStateMetadata: return @"metadata";
    case OrvexDownloadStateQueued: return @"queued";
    case OrvexDownloadStateDownloading: return @"downloading";
    case OrvexDownloadStatePaused: return @"paused";
    case OrvexDownloadStateCompleted: return @"completed";
    case OrvexDownloadStateExpired: return @"expired";
    case OrvexDownloadStateError: return @"error";
  }
  return @"queued";
}

OrvexDownloadState OrvexDownloadStateFromString(NSString * _Nullable raw)
{
  if ([raw isEqualToString:@"metadata"]) return OrvexDownloadStateMetadata;
  if ([raw isEqualToString:@"queued"]) return OrvexDownloadStateQueued;
  if ([raw isEqualToString:@"downloading"]) return OrvexDownloadStateDownloading;
  if ([raw isEqualToString:@"paused"]) return OrvexDownloadStatePaused;
  if ([raw isEqualToString:@"completed"]) return OrvexDownloadStateCompleted;
  if ([raw isEqualToString:@"expired"]) return OrvexDownloadStateExpired;
  if ([raw isEqualToString:@"error"]) return OrvexDownloadStateError;
  return OrvexDownloadStateQueued;
}

NSString *OrvexDownloadEngineKindString(OrvexDownloadEngineKind kind)
{
  switch (kind) {
    case OrvexDownloadEngineKindLocalLibTorrent: return @"local-libtorrent";
    case OrvexDownloadEngineKindLocalHTTP: return @"local-http";
    case OrvexDownloadEngineKindRemoteRPCReserved: return @"remote-rpc";
    case OrvexDownloadEngineKindLocalHLS: return @"local-hls";
  }
  return @"local-http";
}

OrvexDownloadEngineKind OrvexDownloadEngineKindFromString(NSString * _Nullable raw)
{
  if ([raw isEqualToString:@"local-libtorrent"]) return OrvexDownloadEngineKindLocalLibTorrent;
  if ([raw isEqualToString:@"remote-rpc"]) return OrvexDownloadEngineKindRemoteRPCReserved;
  if ([raw isEqualToString:@"local-hls"]) return OrvexDownloadEngineKindLocalHLS;
  return OrvexDownloadEngineKindLocalHTTP;
}

NSString *OrvexSanitizeDownloadFilename(NSString * _Nullable rawName)
{
  NSString *trimmed = [(rawName ?: @"") stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  trimmed = [trimmed stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
  trimmed = [trimmed stringByReplacingOccurrencesOfString:@"\\" withString:@"_"];
  trimmed = [trimmed stringByReplacingOccurrencesOfString:@":" withString:@"_"];
  NSMutableString *clean = [NSMutableString new];
  NSCharacterSet *ctrl = NSCharacterSet.controlCharacterSet;
  for (NSUInteger i = 0; i < trimmed.length; i++) {
    unichar ch = [trimmed characterAtIndex:i];
    if (![ctrl characterIsMember:ch]) {
      [clean appendFormat:@"%C", ch];
    }
  }
  while ([clean hasPrefix:@"."]) {
    [clean deleteCharactersInRange:NSMakeRange(0, 1)];
  }
  NSString *result = [clean stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (result.length == 0 || [result isEqualToString:@"."] || [result isEqualToString:@".."]) {
    return @"download_item";
  }
  if (result.length > 180) {
    NSString *ext = result.pathExtension;
    if (ext.length > 0 && ext.length <= 12) {
      NSString *stem = [[result stringByDeletingPathExtension] substringToIndex:165];
      return [NSString stringWithFormat:@"%@.%@", stem, ext];
    }
    return [result substringToIndex:180];
  }
  return result;
}

BOOL OrvexIsDownloadVideoFilename(NSString * _Nullable path)
{
  static NSSet<NSString *> *videoExts = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    videoExts = [NSSet setWithArray:@[@"mkv", @"mp4", @"m4v", @"mov", @"avi", @"ts", @"m2ts", @"flv", @"webm", @"wmv", @"rmvb"]];
  });
  NSString *ext = (path ?: @"").pathExtension.lowercaseString;
  return ext.length > 0 && [videoExts containsObject:ext];
}

BOOL OrvexIsDownloadSideFileFilename(NSString * _Nullable path)
{
  static NSSet<NSString *> *sideExts = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    sideExts = [NSSet setWithArray:@[@"srt", @"ass", @"ssa", @"vtt", @"xml", @"json"]];
  });
  NSString *ext = (path ?: @"").pathExtension.lowercaseString;
  return ext.length > 0 && [sideExts containsObject:ext];
}

@implementation OrvexDownloadFileItem

- (id)copyWithZone:(NSZone *)zone
{
  OrvexDownloadFileItem *copy = [[[self class] allocWithZone:zone] init];
  copy.index = _index;
  copy.path = [_path copy];
  copy.size = _size;
  copy.progress = _progress;
  copy.priority = _priority;
  copy.isVideo = _isVideo;
  copy.isSideFile = _isSideFile;
  return copy;
}

- (NSDictionary<NSString *, id> *)toDictionary
{
  return @{
    @"index": @(_index),
    @"path": _path ?: @"",
    @"size": @(_size),
    @"progress": @(_progress),
    @"priority": @(_priority),
    @"isVideo": @(_isVideo),
    @"isSideFile": @(_isSideFile),
  };
}

+ (nullable instancetype)fromDictionary:(NSDictionary<NSString *, id> *)dict
{
  if (![dict isKindOfClass:NSDictionary.class]) return nil;
  OrvexDownloadFileItem *item = [OrvexDownloadFileItem new];
  item.index = [dict[@"index"] isKindOfClass:NSNumber.class] ? [dict[@"index"] integerValue] : 0;
  item.path = [dict[@"path"] isKindOfClass:NSString.class] ? dict[@"path"] : @"";
  item.size = [dict[@"size"] isKindOfClass:NSNumber.class] ? [dict[@"size"] longLongValue] : 0;
  item.progress = [dict[@"progress"] isKindOfClass:NSNumber.class] ? [dict[@"progress"] doubleValue] : 0.0;
  item.priority = [dict[@"priority"] isKindOfClass:NSNumber.class] ? [dict[@"priority"] integerValue] : 4;
  item.isVideo = [dict[@"isVideo"] isKindOfClass:NSNumber.class] ? [dict[@"isVideo"] boolValue] : OrvexIsDownloadVideoFilename(item.path);
  item.isSideFile = [dict[@"isSideFile"] isKindOfClass:NSNumber.class] ? [dict[@"isSideFile"] boolValue] : OrvexIsDownloadSideFileFilename(item.path);
  return item;
}

@end

@implementation OrvexDownloadTaskRecord

- (instancetype)init
{
  if (self = [super init]) {
    _files = @[];
    _createdAtMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
    _updatedAtMs = _createdAtMs;
  }
  return self;
}

- (id)copyWithZone:(NSZone *)zone
{
  OrvexDownloadTaskRecord *copy = [[[self class] allocWithZone:zone] init];
  copy.taskId = [_taskId copy];
  copy.engineKind = _engineKind;
  copy.kind = _kind;
  copy.title = [_title copy];
  copy.sourceURI = [_sourceURI copy];
  copy.infoHash = [_infoHash copy];
  copy.savePath = [_savePath copy];
  copy.partPath = [_partPath copy];
  copy.state = _state;
  copy.progress = _progress;
  copy.totalBytes = _totalBytes;
  copy.downloadedBytes = _downloadedBytes;
  copy.downloadRateBps = _downloadRateBps;
  copy.uploadRateBps = _uploadRateBps;
  copy.numPeers = _numPeers;
  copy.numSeeds = _numSeeds;
  copy.hasMetadata = _hasMetadata;
  copy.sequential = _sequential;
  copy.keepAwake = _keepAwake;
  copy.errorMessage = [_errorMessage copy];
  copy.etag = [_etag copy];
  copy.activeSegments = _activeSegments;
  copy.totalSegments = _totalSegments;
  copy.completedSegments = _completedSegments;
  copy.headers = [_headers copy];
  copy.extractorHint = [_extractorHint copy];
  NSMutableArray<OrvexDownloadFileItem *> *copiedFiles = [NSMutableArray arrayWithCapacity:_files.count];
  for (OrvexDownloadFileItem *f in _files) {
    [copiedFiles addObject:[f copy]];
  }
  copy.files = copiedFiles;
  copy.createdAtMs = _createdAtMs;
  copy.updatedAtMs = _updatedAtMs;
  return copy;
}

static NSString *OrvexSanitizedPublicURI(NSString *rawURI)
{
  if (rawURI.length == 0) return @"";
  NSURLComponents *comps = [NSURLComponents componentsWithString:rawURI];
  if (!comps || comps.queryItems.count == 0) return rawURI;
  comps.query = nil;
  return comps.string ?: rawURI;
}

- (NSDictionary<NSString *, id> *)toDictionary
{
  NSMutableArray<NSDictionary *> *fileDicts = [NSMutableArray arrayWithCapacity:_files.count];
  for (OrvexDownloadFileItem *f in _files) {
    [fileDicts addObject:[f toDictionary]];
  }
  NSMutableDictionary<NSString *, id> *dict = [@{
    @"taskId": _taskId ?: @"",
    @"engineKind": OrvexDownloadEngineKindString(_engineKind),
    @"kind": OrvexDownloadKindString(_kind),
    @"title": _title ?: @"",
    @"sourceURI": _sourceURI ?: @"",
    @"savePath": [OrvexDiskTruthStore relativizeManagedPath:_savePath ?: @""],
    @"state": OrvexDownloadStateString(_state),
    @"progress": @(_progress),
    @"totalBytes": @(_totalBytes),
    @"downloadedBytes": @(_downloadedBytes),
    @"downloadRateBps": @(_downloadRateBps),
    @"uploadRateBps": @(_uploadRateBps),
    @"numPeers": @(_numPeers),
    @"numSeeds": @(_numSeeds),
    @"hasMetadata": @(_hasMetadata),
    @"sequential": @(_sequential),
    @"keepAwake": @(_keepAwake),
    @"files": fileDicts,
    @"createdAtMs": @(_createdAtMs),
    @"updatedAtMs": @(_updatedAtMs),
  } mutableCopy];
  if (_infoHash.length > 0) dict[@"infoHash"] = _infoHash;
  if (_partPath.length > 0) dict[@"partPath"] = [OrvexDiskTruthStore relativizeManagedPath:_partPath];
  if (_errorMessage.length > 0) dict[@"errorMessage"] = _errorMessage;
  if (_etag.length > 0) dict[@"etag"] = _etag;
  if (_activeSegments > 0) dict[@"activeSegments"] = @(_activeSegments);
  if (_totalSegments > 0) dict[@"totalSegments"] = @(_totalSegments);
  if (_completedSegments > 0) dict[@"completedSegments"] = @(_completedSegments);
  if (_headers.count > 0) dict[@"headers"] = _headers;
  if (_extractorHint.count > 0) dict[@"extractorHint"] = _extractorHint;
  return dict;
}

- (NSDictionary<NSString *, id> *)toPublicDictionary
{
  NSMutableDictionary<NSString *, id> *dict = [[self toDictionary] mutableCopy];
  dict[@"savePath"] = _savePath ?: @"";
  if (_partPath.length > 0) dict[@"partPath"] = _partPath;
  dict[@"sourceURI"] = OrvexSanitizedPublicURI(_sourceURI ?: @"");
  [dict removeObjectForKey:@"headers"];
  return dict;
}

+ (nullable instancetype)fromDictionary:(NSDictionary<NSString *, id> *)dict
{
  if (![dict isKindOfClass:NSDictionary.class]) return nil;
  NSString *taskId = [dict[@"taskId"] isKindOfClass:NSString.class] ? dict[@"taskId"] : @"";
  if (taskId.length == 0) return nil;
  OrvexDownloadTaskRecord *task = [OrvexDownloadTaskRecord new];
  task.taskId = taskId;
  task.engineKind = OrvexDownloadEngineKindFromString(dict[@"engineKind"]);
  task.kind = OrvexDownloadKindFromString(dict[@"kind"]);
  task.title = [dict[@"title"] isKindOfClass:NSString.class] ? dict[@"title"] : @"";
  task.sourceURI = [dict[@"sourceURI"] isKindOfClass:NSString.class] ? dict[@"sourceURI"] : @"";
  task.infoHash = [dict[@"infoHash"] isKindOfClass:NSString.class] ? dict[@"infoHash"] : nil;
  NSString *rawSave = [dict[@"savePath"] isKindOfClass:NSString.class] ? dict[@"savePath"] : @"";
  task.savePath = [OrvexDiskTruthStore resolveManagedPath:rawSave];
  NSString *rawPart = [dict[@"partPath"] isKindOfClass:NSString.class] ? dict[@"partPath"] : nil;
  task.partPath = rawPart.length > 0 ? [OrvexDiskTruthStore resolveManagedPath:rawPart] : nil;
  task.state = OrvexDownloadStateFromString(dict[@"state"]);
  task.progress = [dict[@"progress"] isKindOfClass:NSNumber.class] ? [dict[@"progress"] doubleValue] : 0.0;
  task.totalBytes = [dict[@"totalBytes"] isKindOfClass:NSNumber.class] ? [dict[@"totalBytes"] longLongValue] : 0;
  task.downloadedBytes = [dict[@"downloadedBytes"] isKindOfClass:NSNumber.class] ? [dict[@"downloadedBytes"] longLongValue] : 0;
  task.downloadRateBps = [dict[@"downloadRateBps"] isKindOfClass:NSNumber.class] ? [dict[@"downloadRateBps"] longLongValue] : 0;
  task.uploadRateBps = [dict[@"uploadRateBps"] isKindOfClass:NSNumber.class] ? [dict[@"uploadRateBps"] longLongValue] : 0;
  task.numPeers = [dict[@"numPeers"] isKindOfClass:NSNumber.class] ? [dict[@"numPeers"] integerValue] : 0;
  task.numSeeds = [dict[@"numSeeds"] isKindOfClass:NSNumber.class] ? [dict[@"numSeeds"] integerValue] : 0;
  task.hasMetadata = [dict[@"hasMetadata"] isKindOfClass:NSNumber.class] ? [dict[@"hasMetadata"] boolValue] : NO;
  task.sequential = [dict[@"sequential"] isKindOfClass:NSNumber.class] ? [dict[@"sequential"] boolValue] : NO;
  task.keepAwake = [dict[@"keepAwake"] isKindOfClass:NSNumber.class] ? [dict[@"keepAwake"] boolValue] : NO;
  task.errorMessage = [dict[@"errorMessage"] isKindOfClass:NSString.class] ? dict[@"errorMessage"] : nil;
  task.etag = [dict[@"etag"] isKindOfClass:NSString.class] ? dict[@"etag"] : nil;
  task.activeSegments = [dict[@"activeSegments"] isKindOfClass:NSNumber.class] ? [dict[@"activeSegments"] integerValue] : 0;
  task.totalSegments = [dict[@"totalSegments"] isKindOfClass:NSNumber.class] ? [dict[@"totalSegments"] integerValue] : 0;
  task.completedSegments = [dict[@"completedSegments"] isKindOfClass:NSNumber.class] ? [dict[@"completedSegments"] integerValue] : 0;
  task.headers = [dict[@"headers"] isKindOfClass:NSDictionary.class] ? dict[@"headers"] : nil;
  task.extractorHint = [dict[@"extractorHint"] isKindOfClass:NSDictionary.class] ? dict[@"extractorHint"] : nil;
  task.createdAtMs = [dict[@"createdAtMs"] isKindOfClass:NSNumber.class] ? [dict[@"createdAtMs"] longLongValue] : task.createdAtMs;
  task.updatedAtMs = [dict[@"updatedAtMs"] isKindOfClass:NSNumber.class] ? [dict[@"updatedAtMs"] longLongValue] : task.updatedAtMs;
  NSMutableArray<OrvexDownloadFileItem *> *parsedFiles = [NSMutableArray new];
  if ([dict[@"files"] isKindOfClass:NSArray.class]) {
    for (id row in (NSArray *)dict[@"files"]) {
      OrvexDownloadFileItem *item = [OrvexDownloadFileItem fromDictionary:row];
      if (item) [parsedFiles addObject:item];
    }
  }
  task.files = parsedFiles;
  return task;
}

@end
