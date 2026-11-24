#pragma once
#import <Foundation/Foundation.h>
#import "OrvexAISubtitleTypes.h"

NS_ASSUME_NONNULL_BEGIN

@interface OrvexLocalLLMTranslator : NSObject

+ (BOOL)translateSegments:(NSArray<OrvexAISubtitleSegment *> *)segments
                modelPath:(NSString *)modelPath
                  modelId:(NSString *)modelId
           sourceLanguage:(NSString *)sourceLanguage
              isCancelled:(BOOL (^)(void))isCancelled
                 progress:(void (^ _Nullable)(double progress))progress
                    error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
