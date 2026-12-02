#pragma once

#import "OrvexDownloadTypes.h"

NS_ASSUME_NONNULL_BEGIN

// Single-authority serial download coordinator managing libtorrent, multi-segment HTTP, HLS, disk placeholders, and fast-resume.
@interface OrvexDownloadManager : NSObject

+ (instancetype)sharedManager;

- (void)fetchStateSnapshot:(void (^)(NSDictionary<NSString *, id> *snapshot))completion;

- (void)addMagnetURI:(NSString *)magnetURI
               title:(NSString * _Nullable)title
          sequential:(BOOL)sequential
        metadataOnly:(BOOL)metadataOnly
          completion:(void (^)(OrvexDownloadTaskRecord * _Nullable task, NSString * _Nullable errorMessage))completion;

- (void)addTorrentFileAtPath:(NSString *)torrentPath
                       title:(NSString * _Nullable)title
                  sequential:(BOOL)sequential
              filePriorities:(NSArray<NSNumber *> * _Nullable)priorities
                  completion:(void (^)(OrvexDownloadTaskRecord * _Nullable task, NSString * _Nullable errorMessage))completion;

- (void)parseTorrentFileAtPath:(NSString *)torrentPath
                    completion:(void (^)(NSDictionary<NSString *, id> * _Nullable parsed, NSString * _Nullable errorMessage))completion;

- (void)addHTTPURL:(NSString *)urlString
             title:(NSString * _Nullable)title
           headers:(NSDictionary<NSString *, NSString *> * _Nullable)headers
     extractorHint:(NSDictionary<NSString *, id> * _Nullable)extractorHint
        completion:(void (^)(OrvexDownloadTaskRecord * _Nullable task, NSString * _Nullable errorMessage))completion;

- (void)addHLSURL:(NSString *)urlString
            title:(NSString * _Nullable)title
          headers:(NSDictionary<NSString *, NSString *> * _Nullable)headers
    extractorHint:(NSDictionary<NSString *, id> * _Nullable)extractorHint
       completion:(void (^)(OrvexDownloadTaskRecord * _Nullable task, NSString * _Nullable errorMessage))completion;

- (void)relinkHTTPTask:(NSString *)taskId
                newURL:(NSString *)newURLString
               headers:(NSDictionary<NSString *, NSString *> * _Nullable)headers
            completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

- (void)pauseTask:(NSString *)taskId completion:(void (^ _Nullable)(BOOL ok))completion;
- (void)resumeTask:(NSString *)taskId completion:(void (^ _Nullable)(BOOL ok, NSString * _Nullable errorMessage))completion;
- (void)removeTask:(NSString *)taskId deleteFiles:(BOOL)deleteFiles completion:(void (^ _Nullable)(BOOL ok))completion;
- (void)setFilePriorities:(NSArray<NSNumber *> *)priorities forTask:(NSString *)taskId completion:(void (^ _Nullable)(BOOL ok))completion;
- (void)setSequential:(BOOL)enabled forTask:(NSString *)taskId completion:(void (^ _Nullable)(BOOL ok))completion;

- (void)updateConfigDownloadLimitKbps:(NSInteger)downloadLimitKbps
                      uploadLimitKbps:(NSInteger)uploadLimitKbps
                            keepAwake:(BOOL)keepAwake
                      httpMaxSegments:(NSInteger)httpMaxSegments
                           completion:(void (^ _Nullable)(NSDictionary<NSString *, id> *snapshot))completion;

@end

NS_ASSUME_NONNULL_END
