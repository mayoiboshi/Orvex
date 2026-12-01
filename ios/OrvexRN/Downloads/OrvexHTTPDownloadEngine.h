#pragma once

#import "OrvexDownloadEngine.h"

NS_ASSUME_NONNULL_BEGIN

@protocol OrvexHTTPDownloadEngineDelegate <NSObject>
- (void)httpEngineTask:(NSString *)taskId
        updatedState:(OrvexDownloadState)state
     downloadedBytes:(int64_t)downloadedBytes
          totalBytes:(int64_t)totalBytes
     downloadRateBps:(int64_t)rateBps
                etag:(NSString * _Nullable)etag
        errorMessage:(NSString * _Nullable)errorMessage;
@end

// In-place Range HTTP(S) downloader with uncompressed Content-Length checks, .orvexpart tracking, and Relink.
@interface OrvexHTTPDownloadEngine : NSObject <OrvexDownloadEngine>

@property (nonatomic, weak, nullable) id<OrvexHTTPDownloadEngineDelegate> delegate;

- (BOOL)startOrResumeTask:(OrvexDownloadTaskRecord *)task
                    error:(NSError * _Nullable * _Nullable)outError;

- (void)relinkTask:(OrvexDownloadTaskRecord *)task
            newURL:(NSString *)newURLString
        completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

@end

NS_ASSUME_NONNULL_END
