#pragma once
#import <Foundation/Foundation.h>
#import "OrvexDanmakuTypes.h"

NS_ASSUME_NONNULL_BEGIN

@interface OrvexDanmakuEpisodeCandidate : NSObject
@property (nonatomic, assign) NSInteger episodeId;
@property (nonatomic, copy) NSString *animeTitle;
@property (nonatomic, copy) NSString *episodeTitle;
@property (nonatomic, copy) NSString *typeDescription;
@end

@interface OrvexDanmakuLoadResult : NSObject
@property (nonatomic, copy) NSArray<OrvexDanmakuComment *> *comments;
@property (nonatomic, copy) NSArray<OrvexDanmakuEpisodeCandidate *> *candidates;
@property (nonatomic, copy) NSString *sourceSummary;
@property (nonatomic, copy) NSString *episodeTitle;
@property (nonatomic, assign) NSInteger episodeId;
@property (nonatomic, assign) BOOL fromLocalFile;
@end

FOUNDATION_EXPORT NSString * _Nullable OrvexDanmakuComputeFile16MBMD5(
    NSURL *fileURL,
    uint64_t * _Nullable outFileSize);

FOUNDATION_EXPORT NSString *OrvexDanmakuBuildSignature(
    NSString *appId,
    int64_t timestamp,
    NSString *path,
    NSString *appSecret);

FOUNDATION_EXPORT void OrvexDanmakuCacheStats(NSInteger * _Nullable outCount,
                                             unsigned long long * _Nullable outBytes);
FOUNDATION_EXPORT void OrvexDanmakuClearCache(void);

@interface OrvexDanmakuService : NSObject

+ (instancetype)sharedService;

- (void)verifyConnectionWithAppId:(NSString *)appId
                        appSecret:(NSString *)appSecret
                          baseUrl:(NSString *)baseUrl
                       completion:(void (^)(BOOL ok, NSString * _Nullable message))completion;

- (void)autoLoadForMediaURL:(NSURL * _Nullable)mediaURL
                  mediaName:(NSString * _Nullable)mediaName
               displayTitle:(NSString * _Nullable)displayTitle
                durationSec:(double)durationSec
               forceRefresh:(BOOL)forceRefresh
                 tokenCheck:(BOOL (^ _Nullable)(void))tokenCheck
                 completion:(void (^)(OrvexDanmakuLoadResult * _Nullable result,
                                      NSString * _Nullable errorMessage))completion;

- (void)searchEpisodesWithQuery:(NSString *)query
                     completion:(void (^)(NSArray<OrvexDanmakuEpisodeCandidate *> *candidates,
                                          NSString * _Nullable errorMessage))completion;

- (void)fetchCommentsForEpisodeId:(NSInteger)episodeId
                     episodeTitle:(NSString *)episodeTitle
                         cacheKey:(NSString * _Nullable)cacheKey
                       completion:(void (^)(OrvexDanmakuLoadResult * _Nullable result,
                                            NSString * _Nullable errorMessage))completion;

- (void)loadLocalFileAtURL:(NSURL *)fileURL
                completion:(void (^)(OrvexDanmakuLoadResult * _Nullable result,
                                     NSString * _Nullable errorMessage))completion;

- (void)cancelActiveRequests;

@end

NS_ASSUME_NONNULL_END
