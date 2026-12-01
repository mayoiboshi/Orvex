#pragma once
#import <Foundation/Foundation.h>
#import "../Native/OrvexFolderAccess.h"
#import "OrvexCastTypes.h"

NS_ASSUME_NONNULL_BEGIN

@interface OrvexDLNACastManager : NSObject

@property (nonatomic, readonly) OrvexDLNACastState state;
@property (nonatomic, readonly, copy) NSArray<OrvexDLNADevice *> *discoveredDevices;
@property (nonatomic, readonly, strong, nullable) OrvexDLNADevice *activeDevice;
@property (nonatomic, readonly, copy, nullable) NSString *activeSessionId;
@property (nonatomic, readonly, copy, nullable) NSString *activeMediaTitle;
@property (nonatomic, readonly) double positionSec;
@property (nonatomic, readonly) double durationSec;
@property (nonatomic, readonly) NSInteger volume;
@property (nonatomic, readonly, copy, nullable) NSString *lastErrorMessage;
@property (nonatomic, readonly, getter=isDiscovering) BOOL discovering;
@property (nonatomic, readonly, getter=isCastingActive) BOOL castingActive;

@property (nonatomic, copy, nullable) void (^onRemoteNaturalEnd)(NSString *sessionId);

+ (instancetype)sharedManager;

- (NSDictionary<NSString *, id> *)snapshotDictionary;

- (void)startDiscovery;
- (void)stopDiscovery;
- (void)probeManualHost:(NSString *)rawInput
             completion:(void (^ _Nullable)(OrvexDLNADevice * _Nullable device,
                                            NSString * _Nullable errorMessage))completion;

- (void)startCastingToDevice:(OrvexDLNADevice *)device
                mediaFileURL:(NSURL *)mediaURL
                  mediaScope:(OrvexFolderScope * _Nullable)mediaScope
                 subtitleURL:(NSURL * _Nullable)subtitleURL
               subtitleScope:(OrvexFolderScope * _Nullable)subtitleScope
                   sessionId:(NSString *)sessionId
                       title:(NSString *)title
             startPositionMs:(NSInteger)startPositionMs
                  completion:(void (^ _Nullable)(BOOL ok, NSString * _Nullable errorMessage))completion;

- (void)stopCastingSendingRemoteStop:(BOOL)sendRemoteStop
                          completion:(void (^ _Nullable)(void))completion;

- (void)togglePlayPause;
- (void)play;
- (void)pause;
- (void)seekToSeconds:(double)seconds;
- (void)setRemoteVolume:(NSInteger)volume;
- (void)clearRecentDevices;

@end

NS_ASSUME_NONNULL_END
