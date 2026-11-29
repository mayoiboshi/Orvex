#import "OrvexDanmakuBridge.h"
#import "OrvexDanmakuTypes.h"
#import "OrvexDanmakuService.h"

@implementation OrvexDanmakuBridge

RCT_EXPORT_MODULE(OrvexDanmaku);

+ (BOOL)requiresMainQueueSetup
{
  return NO;
}

- (NSDictionary<NSString *, id> *)buildStatePayload
{
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  NSInteger cachedCount = 0;
  unsigned long long cachedBytes = 0;
  OrvexDanmakuCacheStats(&cachedCount, &cachedBytes);
  NSMutableDictionary *dict = [[prefs toDictionary] mutableCopy];
  dict[@"cachedCount"] = @(cachedCount);
  dict[@"cachedBytes"] = @(cachedBytes);
  return dict;
}

RCT_EXPORT_METHOD(getState:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  resolve([self buildStatePayload]);
}

RCT_EXPORT_METHOD(updatePreferences:(NSDictionary *)patch
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences loadFromDefaults];
  [prefs applyDictionaryPatch:patch];
  [prefs saveToDefaultsAndNotify:YES];
  resolve([self buildStatePayload]);
}

RCT_EXPORT_METHOD(testConnection:(NSDictionary *)params
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  NSString *appId = [params[@"appId"] isKindOfClass:NSString.class] ? params[@"appId"] : @"";
  NSString *appSecret = [params[@"appSecret"] isKindOfClass:NSString.class] ? params[@"appSecret"] : @"";
  NSString *apiBaseUrl = [params[@"apiBaseUrl"] isKindOfClass:NSString.class]
      ? params[@"apiBaseUrl"]
      : OrvexDanmakuDefaultApiBaseURL;
  [[OrvexDanmakuService sharedService] verifyConnectionWithAppId:appId
                                                      appSecret:appSecret
                                                        baseUrl:apiBaseUrl
                                                     completion:^(BOOL ok, NSString *message) {
    resolve(@{
      @"ok": @(ok),
      @"message": message ?: @"",
    });
  }];
}

RCT_EXPORT_METHOD(clearCache:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  OrvexDanmakuClearCache();
  resolve([self buildStatePayload]);
}

@end
