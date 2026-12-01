#pragma once

#import "OrvexDownloadTypes.h"

NS_ASSUME_NONNULL_BEGIN

// Abstract engine contract isolating local libtorrent, HTTP Range, and future remote RPC backends.
@protocol OrvexDownloadEngine <NSObject>
@property (nonatomic, readonly, copy) NSString *engineIdentifier;
@property (nonatomic, readonly, assign) OrvexDownloadEngineKind engineKind;

- (void)start;
- (void)stop;
- (void)setDownloadLimitBps:(int64_t)downloadBps uploadLimitBps:(int64_t)uploadBps;
- (void)reopenNetworkSockets;
- (void)saveAllResumeData;

- (BOOL)pauseTask:(NSString *)taskId;
- (BOOL)resumeTask:(NSString *)taskId;
- (BOOL)removeTask:(NSString *)taskId deleteFiles:(BOOL)deleteFiles;
@end

NS_ASSUME_NONNULL_END
