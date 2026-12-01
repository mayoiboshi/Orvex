#pragma once

#import "OrvexDownloadEngine.h"

NS_ASSUME_NONNULL_BEGIN

@protocol OrvexLibTorrentEngineDelegate <NSObject>
- (void)libTorrentEngineDidUpdateTasks:(NSArray<NSDictionary<NSString *, id> *> *)rawSnapshots
                          resumeDataMap:(NSDictionary<NSString *, NSData *> *)resumeDataMap
                        finishedTaskIds:(NSArray<NSString *> *)finishedTaskIds;
@end

// Native libtorrent-rasterbar engine wrapper (C/C++ isolated inside .mm).
@interface OrvexLibTorrentEngine : NSObject <OrvexDownloadEngine>

@property (nonatomic, weak, nullable) id<OrvexLibTorrentEngineDelegate> delegate;

+ (nullable NSDictionary<NSString *, id> *)parseTorrentFileAtPath:(NSString *)torrentPath
                                                           error:(NSError * _Nullable * _Nullable)outError;

- (BOOL)addMagnetTask:(OrvexDownloadTaskRecord *)task
           resumeData:(NSData * _Nullable)resumeData
         metadataOnly:(BOOL)metadataOnly
                error:(NSError * _Nullable * _Nullable)outError;

- (BOOL)addTorrentFileTask:(OrvexDownloadTaskRecord *)task
               torrentPath:(NSString *)torrentPath
                resumeData:(NSData * _Nullable)resumeData
            filePriorities:(NSArray<NSNumber *> * _Nullable)priorities
                     error:(NSError * _Nullable * _Nullable)outError;

- (BOOL)setSequential:(BOOL)enabled forTask:(NSString *)taskId;
- (BOOL)setFilePriorities:(NSArray<NSNumber *> *)priorities forTask:(NSString *)taskId;

@end

NS_ASSUME_NONNULL_END
