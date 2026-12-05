#import "OrvexDLNACastManager.h"
#import "OrvexDLNAClient.h"
#import "OrvexDLNADiscovery.h"
#import "OrvexLocalMediaServer.h"
#import <Network/Network.h>

@implementation OrvexDLNACastManager {
  OrvexLocalMediaServer *_mediaServer;
  NSArray<id<OrvexDLNADiscoveryStrategy>> *_discoveryStrategies;
  NSMutableArray<OrvexDLNADevice *> *_devices;

  OrvexDLNACastState _state;
  OrvexDLNADevice *_activeDevice;
  NSString *_activeSessionId;
  NSString *_activeMediaTitle;
  double _positionSec;
  double _durationSec;
  NSInteger _volume;
  NSString *_lastErrorMessage;
  BOOL _discovering;

  // Retained independently of VLCMediaPlayer lifecycle for the duration of active cast.
  OrvexFolderScope *_mediaScope;
  OrvexFolderScope *_subtitleScope;

  NSTimer *_pollTimer;
  NSTimer *_discoveryStopTimer;
  nw_path_monitor_t _pathMonitor;
  BOOL _observedPlayingOnce;
  BOOL _pendingInitialSeekApplied;
  double _pendingSeekSec;
  NSUInteger _castEpoch;
  BOOL _naturalEndEmittedForEpoch;
  NSInteger _consecutivePollFailures;
  NSTimeInterval _lastSuccessfulPollAt;
  double _lastConfirmedNonZeroPosSec;
}

+ (instancetype)sharedManager
{
  static OrvexDLNACastManager *instance = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    instance = [[OrvexDLNACastManager alloc] init];
  });
  return instance;
}

- (instancetype)init
{
  if (self = [super init]) {
    _mediaServer = [OrvexLocalMediaServer new];
    OrvexDLNAUnicastDiscovery *unicast = [OrvexDLNAUnicastDiscovery new];
    OrvexDLNAMulticastDiscovery *multicast = [OrvexDLNAMulticastDiscovery new];
    _discoveryStrategies = @[unicast, multicast];
    _devices = [[OrvexDLNARecentDevicesStore loadRecentDevices] mutableCopy];
    _state = OrvexDLNACastStateIdle;
    _volume = 50;
    [self startPathMonitor];
  }
  return self;
}

- (void)dealloc
{
  [_pollTimer invalidate];
  [_discoveryStopTimer invalidate];
  if (_pathMonitor) {
    nw_path_monitor_cancel(_pathMonitor);
    _pathMonitor = nil;
  }
}

- (void)startPathMonitor
{
  _pathMonitor = nw_path_monitor_create();
  nw_path_monitor_set_queue(_pathMonitor, dispatch_get_main_queue());
  __weak OrvexDLNACastManager *weakSelf = self;
  nw_path_monitor_set_update_handler(_pathMonitor, ^(nw_path_t path) {
    OrvexDLNACastManager *owner = weakSelf;
    if (!owner) return;
    BOOL hasWifi = nw_path_get_status(path) == nw_path_status_satisfied &&
        (nw_path_uses_interface_type(path, nw_interface_type_wifi) ||
         nw_path_uses_interface_type(path, nw_interface_type_wired));
    if (!hasWifi && owner.isCastingActive) {
      owner->_lastErrorMessage = @"Wi-Fi 局域网已断开，投屏会话已安全停止";
      owner->_state = OrvexDLNACastStateDisconnected;
      [owner cleanupActiveMediaSessionResources];
      [owner broadcastState];
    }
  });
  nw_path_monitor_start(_pathMonitor);
}

- (BOOL)isCastingActive
{
  return _activeDevice != nil &&
      (_state == OrvexDLNACastStateConnecting ||
       _state == OrvexDLNACastStatePlaying ||
       _state == OrvexDLNACastStatePaused ||
       _state == OrvexDLNACastStateBuffering);
}

- (NSArray<OrvexDLNADevice *> *)discoveredDevices
{
  return [_devices copy];
}

- (void)broadcastState
{
  dispatch_block_t notifyBlock = ^{
    [NSNotificationCenter.defaultCenter postNotificationName:OrvexDLNACastStateDidChangeNotification
                                                      object:self
                                                    userInfo:[self snapshotDictionary]];
  };
  if (NSThread.isMainThread) notifyBlock();
  else dispatch_async(dispatch_get_main_queue(), notifyBlock);
}

- (NSDictionary<NSString *, id> *)snapshotDictionary
{
  NSMutableArray<NSDictionary *> *list = [NSMutableArray arrayWithCapacity:_devices.count];
  for (OrvexDLNADevice *d in _devices) {
    [list addObject:[d toDictionary]];
  }
  return @{
    @"active": @(self.isCastingActive),
    @"discovering": @(_discovering),
    @"state": OrvexDLNACastStateString(_state),
    @"sessionId": _activeSessionId ?: @"",
    @"mediaTitle": _activeMediaTitle ?: @"",
    @"deviceName": _activeDevice.friendlyName ?: @"",
    @"deviceUdn": _activeDevice.udn ?: @"",
    @"deviceHost": _activeDevice.host ?: @"",
    @"positionMs": @((NSInteger)llround(_positionSec * 1000.0)),
    @"durationMs": @((NSInteger)llround(_durationSec * 1000.0)),
    @"volume": @(_volume),
    @"error": _lastErrorMessage ?: @"",
    @"devices": list,
  };
}

- (void)mergeDiscoveredDevice:(OrvexDLNADevice *)device
{
  if (!device) return;
  NSString *key = [device identifierKey];
  NSInteger existingIdx = NSNotFound;
  for (NSUInteger i = 0; i < _devices.count; i++) {
    if ([[_devices[i] identifierKey] isEqualToString:key]) {
      existingIdx = (NSInteger)i;
      break;
    }
  }
  if (existingIdx != NSNotFound) {
    _devices[(NSUInteger)existingIdx] = device;
  } else {
    [_devices insertObject:device atIndex:0];
  }
  [self broadcastState];
}

- (void)startDiscovery
{
  [self stopDiscovery];
  _discovering = YES;
  _lastErrorMessage = nil;
  if (!self.isCastingActive) {
    _state = OrvexDLNACastStateDiscovering;
  }
  _devices = [[OrvexDLNARecentDevicesStore loadRecentDevices] mutableCopy];
  [self broadcastState];

  __weak OrvexDLNACastManager *weakSelf = self;
  for (id<OrvexDLNADiscoveryStrategy> strategy in _discoveryStrategies) {
    [strategy startDiscoveryWithHandler:^(OrvexDLNADevice *device) {
      OrvexDLNACastManager *owner = weakSelf;
      if (!owner) return;
      [owner mergeDiscoveredDevice:device];
    } errorHandler:^(NSString *errorMessage) {
      OrvexDLNACastManager *owner = weakSelf;
      if (!owner) return;
      owner->_lastErrorMessage = errorMessage;
      owner->_discovering = NO;
      if (!owner.isCastingActive) owner->_state = OrvexDLNACastStateError;
      [owner broadcastState];
    }];
  }

  _discoveryStopTimer = [NSTimer scheduledTimerWithTimeInterval:4.8 repeats:NO block:^(__unused NSTimer *t) {
    OrvexDLNACastManager *owner = weakSelf;
    if (!owner) return;
    owner->_discovering = NO;
    if (!owner.isCastingActive && owner->_state == OrvexDLNACastStateDiscovering) {
      owner->_state = OrvexDLNACastStateIdle;
    }
    [owner broadcastState];
  }];
}

- (void)stopDiscovery
{
  [_discoveryStopTimer invalidate];
  _discoveryStopTimer = nil;
  _discovering = NO;
  for (id<OrvexDLNADiscoveryStrategy> strategy in _discoveryStrategies) {
    [strategy stopDiscovery];
  }
  if (!self.isCastingActive && _state == OrvexDLNACastStateDiscovering) {
    _state = OrvexDLNACastStateIdle;
  }
}

- (void)probeManualHost:(NSString *)rawInput
             completion:(void (^ _Nullable)(OrvexDLNADevice * _Nullable device,
                                            NSString * _Nullable errorMessage))completion
{
  _lastErrorMessage = nil;
  __weak OrvexDLNACastManager *weakSelf = self;
  [OrvexDLNAUnicastDiscovery probeManualHost:rawInput completion:^(OrvexDLNADevice *device, NSString *errorMessage) {
    OrvexDLNACastManager *owner = weakSelf;
    if (device && owner) {
      [owner mergeDiscoveredDevice:device];
    } else if (errorMessage && owner) {
      owner->_lastErrorMessage = errorMessage;
      [owner broadcastState];
    }
    if (completion) completion(device, errorMessage);
  }];
}

- (void)cleanupActiveMediaSessionResources
{
  [_pollTimer invalidate];
  _pollTimer = nil;
  [_mediaServer stop];
  _mediaScope = nil;
  _subtitleScope = nil;
  _activeDevice = nil;
  _observedPlayingOnce = NO;
  _pendingInitialSeekApplied = NO;
}

- (void)startCastingToDevice:(OrvexDLNADevice *)device
                mediaFileURL:(NSURL *)mediaURL
                  mediaScope:(OrvexFolderScope * _Nullable)mediaScope
                 subtitleURL:(NSURL * _Nullable)subtitleURL
               subtitleScope:(OrvexFolderScope * _Nullable)subtitleScope
                   sessionId:(NSString *)sessionId
                       title:(NSString *)title
             startPositionMs:(NSInteger)startPositionMs
                  completion:(void (^ _Nullable)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  if (!device || !mediaURL) {
    if (completion) completion(NO, @"缺少投屏设备或有效本地视频路径");
    return;
  }

  OrvexDLNADevice *previousDevice = _activeDevice;
  if (previousDevice && ![[previousDevice identifierKey] isEqualToString:[device identifierKey]]) {
    [[OrvexDLNAClient sharedClient] stopOnDevice:previousDevice completion:nil];
  }

  [self stopDiscovery];
  [self cleanupActiveMediaSessionResources];

  _castEpoch += 1;
  NSUInteger epoch = _castEpoch;
  _naturalEndEmittedForEpoch = NO;
  _observedPlayingOnce = NO;
  _consecutivePollFailures = 0;
  _lastSuccessfulPollAt = CACurrentMediaTime();
  _lastConfirmedNonZeroPosSec = MAX(0.0, startPositionMs / 1000.0);

  // Transfer independent ownership of security-scoped bookmark leases to cast session.
  _mediaScope = mediaScope;
  _subtitleScope = subtitleScope;
  _activeDevice = [device copy];
  _activeSessionId = [sessionId copy];
  _activeMediaTitle = [title copy];
  _positionSec = MAX(0.0, startPositionMs / 1000.0);
  _durationSec = 0.0;
  _pendingSeekSec = _positionSec;
  _pendingInitialSeekApplied = _positionSec < 2.0;
  _lastErrorMessage = nil;
  _state = OrvexDLNACastStateConnecting;
  [self broadcastState];

  NSError *srvErr = nil;
  if (![_mediaServer startWithMediaFileURL:mediaURL subtitleURL:subtitleURL outError:&srvErr]) {
    _lastErrorMessage = srvErr.localizedDescription ?: @"本地媒体流启动失败";
    _state = OrvexDLNACastStateError;
    [self cleanupActiveMediaSessionResources];
    [self broadcastState];
    if (completion) completion(NO, _lastErrorMessage);
    return;
  }

  NSURL *httpMediaURL = [_mediaServer mediaHTTPURL];
  NSURL *httpSubURL = [_mediaServer subtitleHTTPURL];
  uint64_t fileSize = [_mediaServer mediaFileSizeBytes];
  NSString *mimeType = OrvexMimeTypeForPath(mediaURL.path);

  [OrvexDLNARecentDevicesStore saveOrPromoteDevice:device];

  __weak OrvexDLNACastManager *weakSelf = self;
  [[OrvexDLNAClient sharedClient] setAVTransportURIOnDevice:device
                                                   mediaURL:httpMediaURL
                                                      title:(title.length > 0 ? title : mediaURL.lastPathComponent)
                                                   mimeType:mimeType
                                                   fileSize:fileSize
                                                subtitleURL:httpSubURL
                                                 completion:^(BOOL ok, NSString *errorMessage) {
    OrvexDLNACastManager *owner = weakSelf;
    if (!owner || owner->_castEpoch != epoch) return;
    if (!ok) {
      owner->_lastErrorMessage = errorMessage ?: @"推送媒体到电视失败";
      owner->_state = OrvexDLNACastStateError;
      [owner cleanupActiveMediaSessionResources];
      [owner broadcastState];
      if (completion) completion(NO, owner->_lastErrorMessage);
      return;
    }

    [[OrvexDLNAClient sharedClient] playOnDevice:device completion:^(BOOL playOK, NSString *playErr) {
      OrvexDLNACastManager *inner = weakSelf;
      if (!inner || inner->_castEpoch != epoch) return;
      if (!playOK) {
        inner->_lastErrorMessage = playErr ?: @"电视未能开始播放";
        inner->_state = OrvexDLNACastStateError;
        [inner cleanupActiveMediaSessionResources];
        [inner broadcastState];
        if (completion) completion(NO, inner->_lastErrorMessage);
        return;
      }

      inner->_state = OrvexDLNACastStatePlaying;
      inner->_observedPlayingOnce = YES;
      [inner startPollingForEpoch:epoch];
      [[OrvexDLNAClient sharedClient] getVolumeOnDevice:device completion:^(NSInteger vol, NSString * __unused err) {
        OrvexDLNACastManager *volOwner = weakSelf;
        if (volOwner && volOwner->_castEpoch == epoch) {
          volOwner->_volume = vol;
          [volOwner broadcastState];
        }
      }];
      if (!inner->_pendingInitialSeekApplied && inner->_pendingSeekSec >= 2.0) {
        double target = inner->_pendingSeekSec;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
          OrvexDLNACastManager *seekOwner = weakSelf;
          if (!seekOwner || seekOwner->_castEpoch != epoch) return;
          seekOwner->_pendingInitialSeekApplied = YES;
          [seekOwner seekToSeconds:target];
        });
      }
      [inner broadcastState];
      if (completion) completion(YES, nil);
    }];
  }];
}

- (void)startPollingForEpoch:(NSUInteger)epoch
{
  [_pollTimer invalidate];
  __weak OrvexDLNACastManager *weakSelf = self;
  _pollTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(__unused NSTimer *timer) {
    OrvexDLNACastManager *owner = weakSelf;
    if (!owner || owner->_castEpoch != epoch || !owner->_activeDevice) return;
    OrvexDLNADevice *dev = owner->_activeDevice;

    [[OrvexDLNAClient sharedClient] getPositionInfoOnDevice:dev completion:^(OrvexDLNAPositionInfo *info, NSString *err) {
      OrvexDLNACastManager *posOwner = weakSelf;
      if (!posOwner || posOwner->_castEpoch != epoch) return;
      if (!info || err.length > 0) {
        posOwner->_consecutivePollFailures += 1;
        if (posOwner->_consecutivePollFailures >= 4 ||
            (CACurrentMediaTime() - posOwner->_lastSuccessfulPollAt >= 6.0)) {
          posOwner->_positionSec = MAX(posOwner->_positionSec, posOwner->_lastConfirmedNonZeroPosSec);
          posOwner->_lastErrorMessage = @"电视连接超时，投屏已断开";
          posOwner->_state = OrvexDLNACastStateDisconnected;
          posOwner->_castEpoch += 1;
          [posOwner cleanupActiveMediaSessionResources];
          [posOwner broadcastState];
        }
        return;
      }
      posOwner->_consecutivePollFailures = 0;
      posOwner->_lastSuccessfulPollAt = CACurrentMediaTime();
      double prevPos = posOwner->_positionSec;
      if (info.durationSec > 0) posOwner->_durationSec = info.durationSec;
      if (info.positionSec > 1.0) posOwner->_lastConfirmedNonZeroPosSec = info.positionSec;
      BOOL isZeroEOFDrop = (info.positionSec >= 0.0 && info.positionSec <= 0.5 &&
                            prevPos > 2.0 && posOwner->_observedPlayingOnce &&
                            posOwner->_durationSec > 5.0 &&
                            posOwner->_lastConfirmedNonZeroPosSec >= posOwner->_durationSec - 15.0);
      if (info.positionSec >= 0 && !isZeroEOFDrop) {
        posOwner->_positionSec = info.positionSec;
      }

      [[OrvexDLNAClient sharedClient] getTransportInfoOnDevice:dev completion:^(NSString *transportState, NSString *errMsg) {
        OrvexDLNACastManager *trOwner = weakSelf;
        if (!trOwner || trOwner->_castEpoch != epoch) return;
        if (errMsg && !transportState) {
          trOwner->_consecutivePollFailures += 1;
          if (trOwner->_consecutivePollFailures >= 4 ||
              (CACurrentMediaTime() - trOwner->_lastSuccessfulPollAt >= 6.0)) {
            trOwner->_positionSec = MAX(trOwner->_positionSec, trOwner->_lastConfirmedNonZeroPosSec);
            trOwner->_lastErrorMessage = @"电视连接超时，投屏已断开";
            trOwner->_state = OrvexDLNACastStateDisconnected;
            trOwner->_castEpoch += 1;
            [trOwner cleanupActiveMediaSessionResources];
            [trOwner broadcastState];
          }
          return;
        }
        trOwner->_consecutivePollFailures = 0;
        trOwner->_lastSuccessfulPollAt = CACurrentMediaTime();
        NSString *upper = (transportState ?: @"").uppercaseString;
        if ([upper isEqualToString:@"PLAYING"]) {
          trOwner->_state = OrvexDLNACastStatePlaying;
          trOwner->_observedPlayingOnce = YES;
        } else if ([upper isEqualToString:@"PAUSED_PLAYBACK"] || [upper isEqualToString:@"PAUSED"]) {
          trOwner->_state = OrvexDLNACastStatePaused;
        } else if ([upper isEqualToString:@"TRANSITIONING"]) {
          trOwner->_state = OrvexDLNACastStateBuffering;
        } else if ([upper isEqualToString:@"STOPPED"]) {
          double effectivePos = trOwner->_positionSec > 1.0 ? trOwner->_positionSec : trOwner->_lastConfirmedNonZeroPosSec;
          BOOL nearEnd = trOwner->_durationSec > 5.0 &&
              (effectivePos >= trOwner->_durationSec - 15.0);
          if (trOwner->_observedPlayingOnce && nearEnd && !trOwner->_naturalEndEmittedForEpoch) {
            trOwner->_naturalEndEmittedForEpoch = YES;
            if (trOwner->_durationSec > 0) trOwner->_positionSec = trOwner->_durationSec;
            NSString *endedSid = trOwner->_activeSessionId ?: @"";
            if (trOwner.onRemoteNaturalEnd) {
              dispatch_async(dispatch_get_main_queue(), ^{
                trOwner.onRemoteNaturalEnd(endedSid);
              });
            }
          }
        }
        [trOwner broadcastState];
      }];
    }];
  }];
}

- (void)stopCastingSendingRemoteStop:(BOOL)sendRemoteStop
                          completion:(void (^ _Nullable)(void))completion
{
  OrvexDLNADevice *deviceToStop = _activeDevice;
  _castEpoch += 1;
  [self cleanupActiveMediaSessionResources];
  _state = OrvexDLNACastStateIdle;
  _lastErrorMessage = nil;
  [self broadcastState];

  if (sendRemoteStop && deviceToStop) {
    [[OrvexDLNAClient sharedClient] stopOnDevice:deviceToStop completion:^(__unused BOOL ok, __unused NSString *err) {
      if (completion) dispatch_async(dispatch_get_main_queue(), completion);
    }];
  } else if (completion) {
    completion();
  }
}

- (void)togglePlayPause
{
  if (_state == OrvexDLNACastStatePlaying) [self pause];
  else [self play];
}

- (void)play
{
  if (!_activeDevice) return;
  NSUInteger epoch = _castEpoch;
  __weak OrvexDLNACastManager *weakSelf = self;
  [[OrvexDLNAClient sharedClient] playOnDevice:_activeDevice completion:^(BOOL ok, NSString *err) {
    OrvexDLNACastManager *owner = weakSelf;
    if (!owner || owner->_castEpoch != epoch) return;
    if (ok) owner->_state = OrvexDLNACastStatePlaying;
    else if (err) owner->_lastErrorMessage = err;
    [owner broadcastState];
  }];
}

- (void)pause
{
  if (!_activeDevice) return;
  NSUInteger epoch = _castEpoch;
  __weak OrvexDLNACastManager *weakSelf = self;
  [[OrvexDLNAClient sharedClient] pauseOnDevice:_activeDevice completion:^(BOOL ok, NSString *err) {
    OrvexDLNACastManager *owner = weakSelf;
    if (!owner || owner->_castEpoch != epoch) return;
    if (ok) owner->_state = OrvexDLNACastStatePaused;
    else if (err) owner->_lastErrorMessage = err;
    [owner broadcastState];
  }];
}

- (void)seekToSeconds:(double)seconds
{
  if (!_activeDevice) return;
  double clamped = MAX(0.0, seconds);
  if (_durationSec > 0) clamped = MIN(_durationSec, clamped);
  _positionSec = clamped;
  [self broadcastState];

  NSUInteger epoch = _castEpoch;
  __weak OrvexDLNACastManager *weakSelf = self;
  [[OrvexDLNAClient sharedClient] seekOnDevice:_activeDevice toSeconds:clamped completion:^(BOOL ok, NSString *err) {
    OrvexDLNACastManager *owner = weakSelf;
    if (!owner || owner->_castEpoch != epoch) return;
    if (!ok && err) owner->_lastErrorMessage = err;
    [owner broadcastState];
  }];
}

- (void)setRemoteVolume:(NSInteger)volume
{
  if (!_activeDevice) return;
  NSInteger clamped = MAX(0, MIN(100, volume));
  _volume = clamped;
  [self broadcastState];
  [[OrvexDLNAClient sharedClient] setVolumeOnDevice:_activeDevice volume:clamped completion:nil];
}

- (void)clearRecentDevices
{
  [OrvexDLNARecentDevicesStore clearAll];
  if (!self.isCastingActive) {
    _devices = [NSMutableArray new];
    [self broadcastState];
  }
}

@end
