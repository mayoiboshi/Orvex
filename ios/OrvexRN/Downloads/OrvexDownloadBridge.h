#pragma once

#import <React/RCTBridgeModule.h>
#import <React/RCTEventEmitter.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface OrvexDownloadBridge : RCTEventEmitter <RCTBridgeModule, UIDocumentPickerDelegate>
@end

NS_ASSUME_NONNULL_END
