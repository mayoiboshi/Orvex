#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OrvexAudioExtractor : NSObject

+ (nullable NSURL *)extract16kMonoWAVFromVideoURL:(NSURL *)videoURL
                                     audioTrackId:(nullable NSString *)audioTrackId
                                      isCancelled:(BOOL (^)(void))isCancelled
                                         progress:(void (^ _Nullable)(double progress))progress
                                            error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
