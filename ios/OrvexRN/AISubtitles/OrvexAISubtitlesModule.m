#import <React/RCTBridgeModule.h>
#import <React/RCTEventEmitter.h>
#import "OrvexAISubtitleBridge.h"
#import "OrvexRN-Swift.h"

@implementation OrvexAISubtitleBridge

+ (NSNotificationName)modelStateChangedNotification
{
  return OrvexAIModelManager.stateChangedNotification;
}

+ (NSNotificationName)jobStateChangedNotification
{
  return OrvexAISubtitleService.jobStateChangedNotification;
}

+ (NSString *)selectedModelId
{
  return OrvexAIModelManager.shared.selectedModelId;
}

+ (NSString *)selectedTranslationModelId
{
  return OrvexAIModelManager.shared.selectedTranslationModelId;
}

+ (NSString *)selectedTranslationModelTitle
{
  return [OrvexAIModelManager.shared selectedTranslationModelTitle];
}

+ (NSString *)sourceLanguage
{
  return OrvexAIModelManager.shared.sourceLanguage;
}

+ (NSString *)outputMode
{
  return OrvexAIModelManager.shared.outputMode;
}

+ (NSString *)selectedModelTitle
{
  return [OrvexAIModelManager.shared selectedModelTitle];
}

+ (void)updatePreferencesModelId:(nullable NSString *)modelId
            translationModelId:(nullable NSString *)translationModelId
                      outputMode:(nullable NSString *)outputMode
                  sourceLanguage:(nullable NSString *)sourceLanguage
                    mirrorSource:(nullable NSString *)mirrorSource
{
  [OrvexAIModelManager.shared updatePreferencesModelId:modelId
                                  translationModelId:translationModelId
                                            outputMode:outputMode
                                        sourceLanguage:sourceLanguage
                                          mirrorSource:mirrorSource];
}

+ (BOOL)isGenerating
{
  return [OrvexAISubtitleService.shared isGenerating];
}

+ (NSDictionary<NSString *, id> *)jobStateDictionary
{
  return [OrvexAISubtitleService.shared jobStateDictionary];
}

+ (void)cancelCurrentGeneration
{
  [OrvexAISubtitleService.shared cancelCurrentGeneration];
}

+ (nullable NSDictionary<NSString *, id> *)cachedSubtitleForMediaURL:(NSURL *)mediaURL
{
  return [OrvexAISubtitleService.shared cachedSubtitleForMediaURL:mediaURL];
}

+ (BOOL)deleteCachedSubtitleForMediaURL:(NSURL *)mediaURL
{
  return [OrvexAISubtitleService.shared deleteCachedSubtitleForMediaURL:mediaURL];
}

+ (nullable NSString *)startGenerationForMediaURL:(NSURL *)mediaURL
                                     audioTrackId:(nullable NSString *)audioTrackId
                                   sourceLanguage:(nullable NSString *)sourceLanguage
                                       outputMode:(nullable NSString *)outputMode
                                       completion:(void (^)(NSURL * _Nullable srtURL,
                                                            NSString * _Nullable displayName,
                                                            NSString * _Nullable warning,
                                                            NSString * _Nullable errorMessage))completion
{
  return [OrvexAISubtitleService.shared startGenerationForMediaURL:mediaURL
                                                      audioTrackId:audioTrackId
                                                    sourceLanguage:sourceLanguage
                                                        outputMode:outputMode
                                                        completion:completion];
}

@end

@interface OrvexAISubtitlesModule : RCTEventEmitter <RCTBridgeModule>
@end

@implementation OrvexAISubtitlesModule {
  BOOL _hasListeners;
}

RCT_EXPORT_MODULE(OrvexAISubtitles)

+ (BOOL)requiresMainQueueSetup
{
  return NO;
}

- (instancetype)init
{
  if (self = [super init]) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self
               selector:@selector(emitCombinedState)
                   name:OrvexAIModelManager.stateChangedNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(emitCombinedState)
                   name:OrvexAISubtitleService.jobStateChangedNotification
                 object:nil];
  }
  return self;
}

- (void)dealloc
{
  [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (NSArray<NSString *> *)supportedEvents
{
  return @[@"OrvexAISubtitlesStateChanged"];
}

- (void)startObserving
{
  _hasListeners = YES;
}

- (void)stopObserving
{
  _hasListeners = NO;
}

- (NSDictionary<NSString *, id> *)combinedStateDictionary
{
  NSMutableDictionary *combined = [[OrvexAIModelManager.shared stateDictionary] mutableCopy];
  combined[@"job"] = [OrvexAISubtitleService.shared jobStateDictionary];
  NSDictionary<NSString *, id> *cacheStats = [OrvexAISubtitleService.shared cachedSubtitleStatsDictionary];
  combined[@"cachedSubtitleCount"] = cacheStats[@"count"] ?: @0;
  combined[@"cachedSubtitleBytes"] = cacheStats[@"bytes"] ?: @0;
  return combined;
}

- (void)emitCombinedState
{
  if (!_hasListeners) return;
  [self sendEventWithName:@"OrvexAISubtitlesStateChanged" body:[self combinedStateDictionary]];
}

RCT_EXPORT_METHOD(getState:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  (void)reject;
  resolve([self combinedStateDictionary]);
}

RCT_EXPORT_METHOD(setPreferences:(NSDictionary *)prefs
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  (void)reject;
  NSString *modelId = [prefs[@"modelId"] isKindOfClass:NSString.class] ? prefs[@"modelId"] : nil;
  NSString *translationModelId = [prefs[@"translationModelId"] isKindOfClass:NSString.class] ? prefs[@"translationModelId"] : nil;
  NSString *outputMode = [prefs[@"outputMode"] isKindOfClass:NSString.class] ? prefs[@"outputMode"] : nil;
  NSString *sourceLanguage = [prefs[@"sourceLanguage"] isKindOfClass:NSString.class] ? prefs[@"sourceLanguage"] : nil;
  NSString *mirrorSource = [prefs[@"mirrorSource"] isKindOfClass:NSString.class] ? prefs[@"mirrorSource"] : nil;
  [OrvexAIModelManager.shared updatePreferencesModelId:modelId
                                  translationModelId:translationModelId
                                            outputMode:outputMode
                                        sourceLanguage:sourceLanguage
                                          mirrorSource:mirrorSource];
  resolve([self combinedStateDictionary]);
}

RCT_EXPORT_METHOD(downloadModel:(NSString *)modelId
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  if (![modelId isKindOfClass:NSString.class] || modelId.length == 0) {
    reject(@"invalid_model", @"模型标识无效", nil);
    return;
  }
  [OrvexAIModelManager.shared downloadModel:modelId completion:^(BOOL success, NSString * _Nullable errorMessage) {
    if (success) {
      resolve([self combinedStateDictionary]);
    } else {
      reject(@"download_failed", errorMessage ?: @"下载失败", nil);
    }
  }];
}

RCT_EXPORT_METHOD(cancelDownload:(NSString *)modelId
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  (void)reject;
  if ([modelId isKindOfClass:NSString.class] && modelId.length > 0) {
    [OrvexAIModelManager.shared cancelDownload:modelId];
  }
  resolve([self combinedStateDictionary]);
}

RCT_EXPORT_METHOD(deleteModel:(NSString *)modelId
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  (void)reject;
  if ([modelId isKindOfClass:NSString.class] && modelId.length > 0) {
    [OrvexAIModelManager.shared deleteModel:modelId];
  }
  resolve([self combinedStateDictionary]);
}

RCT_EXPORT_METHOD(clearAllModels:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  (void)reject;
  [OrvexAIModelManager.shared clearAllModels];
  resolve([self combinedStateDictionary]);
}

RCT_EXPORT_METHOD(clearCachedSubtitles:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  if ([OrvexAISubtitleService.shared isGenerating]) {
    reject(@"AI_SUBTITLE_BUSY", @"AI 字幕正在生成中，请先取消后再清空缓存", nil);
    return;
  }
  [OrvexAISubtitleService.shared clearAllCachedSubtitles];
  [self emitCombinedState];
  resolve([self combinedStateDictionary]);
}

RCT_EXPORT_METHOD(cancelGeneration:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  (void)reject;
  [OrvexAISubtitleService.shared cancelCurrentGeneration];
  resolve([self combinedStateDictionary]);
}

@end
