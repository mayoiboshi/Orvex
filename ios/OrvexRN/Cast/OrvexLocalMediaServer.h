#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OrvexLocalMediaServer : NSObject

@property (nonatomic, readonly, getter=isRunning) BOOL running;
@property (nonatomic, readonly, copy, nullable) NSString *activeHostIPv4;
@property (nonatomic, readonly) uint16_t activePort;
@property (nonatomic, readonly, copy, nullable) NSString *sessionToken;

+ (nullable NSString *)activeLANIPv4Address;

- (BOOL)startWithMediaFileURL:(NSURL *)mediaURL
                  subtitleURL:(NSURL * _Nullable)subtitleURL
                     outError:(NSError * _Nullable * _Nullable)outError;

- (void)stop;

- (nullable NSURL *)mediaHTTPURL;
- (nullable NSURL *)subtitleHTTPURL;
- (uint64_t)mediaFileSizeBytes;

@end

NS_ASSUME_NONNULL_END
