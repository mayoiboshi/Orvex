#pragma once
#import <Foundation/Foundation.h>
#import "OrvexAISubtitleTypes.h"

NS_ASSUME_NONNULL_BEGIN

@interface OrvexWhisperEngine : NSObject

+ (nullable NSArray<OrvexAISubtitleSegment *> *)transcribeWAVAtURL:(NSURL *)wavURL
                                                         modelPath:(NSString *)modelPath
                                                      vadModelPath:(nullable NSString *)vadModelPath
                                                          language:(NSString *)language
                                                  detectedLanguage:(NSString * _Nullable * _Nullable)detectedLanguage
                                                       isCancelled:(BOOL (^)(void))isCancelled
                                                          progress:(void (^ _Nullable)(double progress))progress
                                                             error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
