#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OrvexAISubtitleBridge : NSObject

+ (NSNotificationName)modelStateChangedNotification;
+ (NSNotificationName)jobStateChangedNotification;
+ (NSString *)selectedModelId;
+ (NSString *)selectedTranslationModelId;
+ (NSString *)selectedTranslationModelTitle;
+ (NSString *)sourceLanguage;
+ (NSString *)outputMode;
+ (NSString *)selectedModelTitle;
+ (void)updatePreferencesModelId:(nullable NSString *)modelId
            translationModelId:(nullable NSString *)translationModelId
                      outputMode:(nullable NSString *)outputMode
                  sourceLanguage:(nullable NSString *)sourceLanguage
                    mirrorSource:(nullable NSString *)mirrorSource;
+ (BOOL)isGenerating;
+ (NSDictionary<NSString *, id> *)jobStateDictionary;
+ (void)cancelCurrentGeneration;
+ (nullable NSDictionary<NSString *, id> *)cachedSubtitleForMediaURL:(NSURL *)mediaURL;
+ (BOOL)deleteCachedSubtitleForMediaURL:(NSURL *)mediaURL;
+ (nullable NSString *)startGenerationForMediaURL:(NSURL *)mediaURL
                                     audioTrackId:(nullable NSString *)audioTrackId
                                   sourceLanguage:(nullable NSString *)sourceLanguage
                                       outputMode:(nullable NSString *)outputMode
                                       completion:(void (^)(NSURL * _Nullable srtURL,
                                                            NSString * _Nullable displayName,
                                                            NSString * _Nullable warning,
                                                            NSString * _Nullable errorMessage))completion;

@end

NS_ASSUME_NONNULL_END
