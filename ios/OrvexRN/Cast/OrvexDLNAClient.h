#pragma once
#import <Foundation/Foundation.h>
#import "OrvexCastTypes.h"

NS_ASSUME_NONNULL_BEGIN

@interface OrvexDLNAClient : NSObject

+ (instancetype)sharedClient;

- (void)fetchDeviceDescriptionAtURL:(NSURL *)locationURL
                         completion:(void (^)(OrvexDLNADevice * _Nullable device,
                                              NSString * _Nullable errorMessage))completion;

- (void)setAVTransportURIOnDevice:(OrvexDLNADevice *)device
                         mediaURL:(NSURL *)mediaURL
                            title:(NSString *)title
                         mimeType:(NSString *)mimeType
                         fileSize:(uint64_t)fileSize
                      subtitleURL:(NSURL * _Nullable)subtitleURL
                       completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

- (void)playOnDevice:(OrvexDLNADevice *)device
          completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

- (void)pauseOnDevice:(OrvexDLNADevice *)device
           completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

- (void)stopOnDevice:(OrvexDLNADevice *)device
          completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

- (void)seekOnDevice:(OrvexDLNADevice *)device
           toSeconds:(double)seconds
          completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

- (void)getPositionInfoOnDevice:(OrvexDLNADevice *)device
                     completion:(void (^)(OrvexDLNAPositionInfo * _Nullable info,
                                          NSString * _Nullable errorMessage))completion;

- (void)getTransportInfoOnDevice:(OrvexDLNADevice *)device
                      completion:(void (^)(NSString * _Nullable transportState,
                                           NSString * _Nullable errorMessage))completion;

- (void)getVolumeOnDevice:(OrvexDLNADevice *)device
               completion:(void (^)(NSInteger volume, NSString * _Nullable errorMessage))completion;

- (void)setVolumeOnDevice:(OrvexDLNADevice *)device
                   volume:(NSInteger)volume
               completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion;

@end

NS_ASSUME_NONNULL_END
