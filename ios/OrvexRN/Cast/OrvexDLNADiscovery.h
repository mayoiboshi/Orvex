#pragma once
#import <Foundation/Foundation.h>
#import "OrvexCastTypes.h"

NS_ASSUME_NONNULL_BEGIN

@interface OrvexDLNAUnicastDiscovery : NSObject <OrvexDLNADiscoveryStrategy>

+ (void)probeManualHost:(NSString *)rawInput
             completion:(void (^)(OrvexDLNADevice * _Nullable device,
                                  NSString * _Nullable errorMessage))completion;

@end

/// Reserved discovery strategy hook for future `com.apple.developer.networking.multicast` entitlement adoption.
@interface OrvexDLNAMulticastDiscovery : NSObject <OrvexDLNADiscoveryStrategy>
@property (nonatomic, assign, getter=isEntitlementEnabled) BOOL entitlementEnabled;
@end

NS_ASSUME_NONNULL_END
