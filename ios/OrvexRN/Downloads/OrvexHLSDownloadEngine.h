#pragma once

#import "OrvexDownloadEngine.h"

NS_ASSUME_NONNULL_BEGIN

@protocol OrvexHLSDownloadEngineDelegate <NSObject>
- (void)hlsEngineTask:(NSString *)taskId
        updatedState:(OrvexDownloadState)state
     downloadedBytes:(int64_t)downloadedBytes
          totalBytes:(int64_t)totalBytes
     downloadRateBps:(int64_t)rateBps
   completedSegments:(NSInteger)completedSegments
       totalSegments:(NSInteger)totalSegments
      activeSegments:(NSInteger)activeSegments
        errorMessage:(NSString * _Nullable)errorMessage;
@end

// Native concurrent HLS (.m3u8) downloader with Master variant selection, AES-128-CBC decryption, and .orvexpart/ assembly.
@interface OrvexHLSDownloadEngine : NSObject <OrvexDownloadEngine>

@property (nonatomic, weak, nullable) id<OrvexHLSDownloadEngineDelegate> delegate;

- (BOOL)startOrResumeTask:(OrvexDownloadTaskRecord *)task
                    error:(NSError * _Nullable * _Nullable)outError;

@end

NS_ASSUME_NONNULL_END
