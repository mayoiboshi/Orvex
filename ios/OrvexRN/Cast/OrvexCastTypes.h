#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OrvexDLNACastState) {
  OrvexDLNACastStateIdle = 0,
  OrvexDLNACastStateDiscovering = 1,
  OrvexDLNACastStateConnecting = 2,
  OrvexDLNACastStatePlaying = 3,
  OrvexDLNACastStatePaused = 4,
  OrvexDLNACastStateBuffering = 5,
  OrvexDLNACastStateError = 6,
  OrvexDLNACastStateDisconnected = 7,
};

typedef struct {
  uint64_t start;
  uint64_t end;
  BOOL valid;
} OrvexHTTPByteRange;

extern NSNotificationName const OrvexDLNACastStateDidChangeNotification;
extern NSString *const OrvexDLNARecentDevicesDefaultsKey;

@interface OrvexDLNADevice : NSObject <NSCopying>
@property (nonatomic, copy) NSString *udn;
@property (nonatomic, copy) NSString *friendlyName;
@property (nonatomic, copy) NSString *manufacturer;
@property (nonatomic, copy) NSString *modelName;
@property (nonatomic, copy) NSString *host;
@property (nonatomic, assign) NSInteger port;
@property (nonatomic, copy) NSString *locationURL;
@property (nonatomic, copy) NSString *avTransportControlURL;
@property (nonatomic, copy, nullable) NSString *renderingControlURL;
@property (nonatomic, assign) BOOL isCached;
@property (nonatomic, assign) int64_t lastSeenMs;

- (NSString *)identifierKey;
- (NSDictionary<NSString *, id> *)toDictionary;
+ (nullable instancetype)fromDictionary:(NSDictionary<NSString *, id> *)dict;
@end

@interface OrvexDLNAPositionInfo : NSObject
@property (nonatomic, assign) double positionSec;
@property (nonatomic, assign) double durationSec;
@property (nonatomic, copy) NSString *transportState;
@end

@protocol OrvexDLNADiscoveryStrategy <NSObject>
@property (nonatomic, readonly, copy) NSString *strategyIdentifier;
- (void)startDiscoveryWithHandler:(void (^)(OrvexDLNADevice *device))onDevice
                     errorHandler:(void (^ _Nullable)(NSString *errorMessage))onError;
- (void)stopDiscovery;
@end

FOUNDATION_EXPORT NSString *OrvexDLNACastStateString(OrvexDLNACastState state);
FOUNDATION_EXPORT BOOL OrvexParseHTTPByteRange(NSString * _Nullable rangeHeader,
                                               uint64_t fileSize,
                                               OrvexHTTPByteRange *outRange,
                                               BOOL *outUnsatisfiable);
FOUNDATION_EXPORT NSString *OrvexEscapeXML(NSString * _Nullable text);
FOUNDATION_EXPORT NSString *OrvexFormatDLNATimeSeconds(double seconds);
FOUNDATION_EXPORT double OrvexParseDLNATimeString(NSString * _Nullable timeString);
FOUNDATION_EXPORT NSString *OrvexMimeTypeForPath(NSString * _Nullable path);
FOUNDATION_EXPORT NSString * _Nullable OrvexConvertSubtitleTextToSRT(NSString * _Nullable rawText,
                                                                   NSString * _Nullable fileExtension);
FOUNDATION_EXPORT NSString *OrvexBuildDIDLLiteMetadata(NSString *mediaURL,
                                                      NSString *title,
                                                      NSString *mimeType,
                                                      uint64_t fileSize,
                                                      NSString * _Nullable subtitleURL);
FOUNDATION_EXPORT NSArray<NSURL *> *OrvexCandidateDescriptionURLsForManualInput(NSString * _Nullable rawInput);

@interface OrvexDLNARecentDevicesStore : NSObject
+ (NSArray<OrvexDLNADevice *> *)loadRecentDevices;
+ (void)saveOrPromoteDevice:(OrvexDLNADevice *)device;
+ (void)clearAll;
@end

NS_ASSUME_NONNULL_END
