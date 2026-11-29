#import "OrvexDLNACastBridge.h"
#import "OrvexDLNACastManager.h"

@implementation OrvexDLNACastBridge {
  BOOL _hasListeners;
}

RCT_EXPORT_MODULE(OrvexDLNACast)

+ (BOOL)requiresMainQueueSetup
{
  return NO;
}

- (NSArray<NSString *> *)supportedEvents
{
  return @[@"orvexDLNACastStateChanged"];
}

- (void)startObserving
{
  _hasListeners = YES;
  [NSNotificationCenter.defaultCenter addObserver:self
                                         selector:@selector(handleCastStateChanged:)
                                             name:OrvexDLNACastStateDidChangeNotification
                                           object:nil];
}

- (void)stopObserving
{
  _hasListeners = NO;
  [NSNotificationCenter.defaultCenter removeObserver:self
                                                name:OrvexDLNACastStateDidChangeNotification
                                              object:nil];
}

- (void)dealloc
{
  [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)handleCastStateChanged:(NSNotification *)notification
{
  if (!_hasListeners) return;
  NSDictionary *payload = [notification.userInfo isKindOfClass:NSDictionary.class]
      ? notification.userInfo
      : [[OrvexDLNACastManager sharedManager] snapshotDictionary];
  [self sendEventWithName:@"orvexDLNACastStateChanged" body:payload];
}

RCT_EXPORT_METHOD(getState:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    resolve([[OrvexDLNACastManager sharedManager] snapshotDictionary]);
  });
}

RCT_EXPORT_METHOD(startDiscovery:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [[OrvexDLNACastManager sharedManager] startDiscovery];
    resolve([[OrvexDLNACastManager sharedManager] snapshotDictionary]);
  });
}

RCT_EXPORT_METHOD(stopDiscovery:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [[OrvexDLNACastManager sharedManager] stopDiscovery];
    resolve([[OrvexDLNACastManager sharedManager] snapshotDictionary]);
  });
}

RCT_EXPORT_METHOD(probeManualHost:(NSString *)host
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [[OrvexDLNACastManager sharedManager] probeManualHost:host completion:^(OrvexDLNADevice *device, NSString *errorMessage) {
      if (device) {
        resolve(@{@"ok": @YES, @"device": [device toDictionary], @"state": [[OrvexDLNACastManager sharedManager] snapshotDictionary]});
      } else {
        reject(@"DLNA_PROBE_FAILED", errorMessage ?: @"未找到 DLNA 设备", nil);
      }
    }];
  });
}

RCT_EXPORT_METHOD(disconnect:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [[OrvexDLNACastManager sharedManager] stopCastingSendingRemoteStop:YES completion:^{
      resolve([[OrvexDLNACastManager sharedManager] snapshotDictionary]);
    }];
  });
}

RCT_EXPORT_METHOD(togglePlayPause:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [[OrvexDLNACastManager sharedManager] togglePlayPause];
    resolve([[OrvexDLNACastManager sharedManager] snapshotDictionary]);
  });
}

RCT_EXPORT_METHOD(seekToMs:(double)positionMs
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [[OrvexDLNACastManager sharedManager] seekToSeconds:(positionMs / 1000.0)];
    resolve([[OrvexDLNACastManager sharedManager] snapshotDictionary]);
  });
}

RCT_EXPORT_METHOD(setVolume:(NSInteger)volume
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [[OrvexDLNACastManager sharedManager] setRemoteVolume:volume];
    resolve([[OrvexDLNACastManager sharedManager] snapshotDictionary]);
  });
}

RCT_EXPORT_METHOD(clearRecentDevices:(RCTPromiseResolveBlock)resolve
                  rejecter:(__unused RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [[OrvexDLNACastManager sharedManager] clearRecentDevices];
    resolve([[OrvexDLNACastManager sharedManager] snapshotDictionary]);
  });
}

@end
