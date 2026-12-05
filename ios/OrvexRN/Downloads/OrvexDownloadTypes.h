#pragma once

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OrvexDownloadKind) {
  OrvexDownloadKindMagnet = 0,
  OrvexDownloadKindTorrentFile = 1,
  OrvexDownloadKindHTTP = 2,
  OrvexDownloadKindHLS = 3,
};

typedef NS_ENUM(NSInteger, OrvexDownloadState) {
  OrvexDownloadStateMetadata = 0,
  OrvexDownloadStateQueued = 1,
  OrvexDownloadStateDownloading = 2,
  OrvexDownloadStatePaused = 3,
  OrvexDownloadStateCompleted = 4,
  OrvexDownloadStateExpired = 5,
  OrvexDownloadStateError = 6,
};

typedef NS_ENUM(NSInteger, OrvexDownloadEngineKind) {
  OrvexDownloadEngineKindLocalLibTorrent = 0,
  OrvexDownloadEngineKindLocalHTTP = 1,
  OrvexDownloadEngineKindRemoteRPCReserved = 2,
  OrvexDownloadEngineKindLocalHLS = 3,
};

FOUNDATION_EXPORT NSNotificationName const OrvexDownloadsDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const OrvexDownloadTaskCompletedNotification;

FOUNDATION_EXPORT NSString *OrvexDownloadKindString(OrvexDownloadKind kind);
FOUNDATION_EXPORT OrvexDownloadKind OrvexDownloadKindFromString(NSString * _Nullable raw);
FOUNDATION_EXPORT NSString *OrvexDownloadStateString(OrvexDownloadState state);
FOUNDATION_EXPORT OrvexDownloadState OrvexDownloadStateFromString(NSString * _Nullable raw);
FOUNDATION_EXPORT NSString *OrvexDownloadEngineKindString(OrvexDownloadEngineKind kind);
FOUNDATION_EXPORT OrvexDownloadEngineKind OrvexDownloadEngineKindFromString(NSString * _Nullable raw);

FOUNDATION_EXPORT NSString *OrvexSanitizeDownloadFilename(NSString * _Nullable rawName);
FOUNDATION_EXPORT BOOL OrvexIsDownloadVideoFilename(NSString * _Nullable path);
FOUNDATION_EXPORT BOOL OrvexIsDownloadSideFileFilename(NSString * _Nullable path);

@interface OrvexDownloadFileItem : NSObject <NSCopying>
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, copy) NSString *path;
@property (nonatomic, assign) int64_t size;
@property (nonatomic, assign) double progress;
@property (nonatomic, assign) NSInteger priority;
@property (nonatomic, assign) BOOL isVideo;
@property (nonatomic, assign) BOOL isSideFile;

- (NSDictionary<NSString *, id> *)toDictionary;
- (NSDictionary<NSString *, id> *)toPublicDictionary;
+ (nullable instancetype)fromDictionary:(NSDictionary<NSString *, id> *)dict;
@end

@interface OrvexDownloadTaskRecord : NSObject <NSCopying>
@property (nonatomic, copy) NSString *taskId;
@property (nonatomic, assign) OrvexDownloadEngineKind engineKind;
@property (nonatomic, assign) OrvexDownloadKind kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *sourceURI;
@property (nonatomic, copy, nullable) NSString *infoHash;
@property (nonatomic, copy) NSString *savePath;
@property (nonatomic, copy, nullable) NSString *partPath;
@property (nonatomic, assign) OrvexDownloadState state;
@property (nonatomic, assign) double progress;
@property (nonatomic, assign) int64_t totalBytes;
@property (nonatomic, assign) int64_t downloadedBytes;
@property (nonatomic, assign) int64_t downloadRateBps;
@property (nonatomic, assign) int64_t uploadRateBps;
@property (nonatomic, assign) NSInteger numPeers;
@property (nonatomic, assign) NSInteger numSeeds;
@property (nonatomic, assign) BOOL hasMetadata;
@property (nonatomic, assign) BOOL sequential;
@property (nonatomic, assign) BOOL keepAwake;
@property (nonatomic, copy, nullable) NSString *errorMessage;
@property (nonatomic, copy, nullable) NSString *etag;
@property (nonatomic, assign) NSInteger activeSegments;
@property (nonatomic, assign) NSInteger totalSegments;
@property (nonatomic, assign) NSInteger completedSegments;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSString *> *headers;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *extractorHint;
@property (nonatomic, copy) NSArray<OrvexDownloadFileItem *> *files;
@property (nonatomic, assign) int64_t createdAtMs;
@property (nonatomic, assign) int64_t updatedAtMs;

- (NSDictionary<NSString *, id> *)toDictionary;
- (NSDictionary<NSString *, id> *)toPublicDictionary;
+ (nullable instancetype)fromDictionary:(NSDictionary<NSString *, id> *)dict;
@end

NS_ASSUME_NONNULL_END
