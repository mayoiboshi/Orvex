#import <Foundation/Foundation.h>
#ifndef ORVEX_PIP_HOST_TEST
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#endif
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, OrvexPiPDrainOutcome) {
 OrvexPiPDrainOutcomeDidStop=1,
 OrvexPiPDrainOutcomeNeverStarted=2,
};
@interface OrvexPiPDrainBinding : NSObject
@property(nonatomic,readonly,copy) NSString *session;
@property(nonatomic,readonly) NSUInteger generation;
@property(nonatomic,readonly,copy) NSUUID *rendererEpoch;
@property(nonatomic,readonly,strong) AVPictureInPictureController *controller;
@property(nonatomic,readonly,strong) AVSampleBufferDisplayLayer *layer;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (nullable instancetype)initWithSession:(NSString *)session generation:(NSUInteger)generation rendererEpoch:(NSUUID *)epoch controller:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer;
@end
@protocol OrvexPiPDrainCompletionSink <NSObject>
// Main only, exact immutable identity. NO refuses publication and receives no ACK.
- (BOOL)pipDrainWillBindBinding:(OrvexPiPDrainBinding *)binding;
// Main, once, after old source/delegate cleanup; not a display restoration claim.
- (void)pipDrainDidDetachBinding:(OrvexPiPDrainBinding *)binding outcome:(OrvexPiPDrainOutcome)outcome;
@end
@protocol OrvexPiPDrainPreparing <NSObject>
- (void)formalPrepare:(AVSampleBufferDisplayLayer *)layer drainSession:(NSString *)session generation:(NSUInteger)generation rendererEpoch:(NSUUID *)rendererEpoch sink:(id<OrvexPiPDrainCompletionSink>)sink;
@end
NS_ASSUME_NONNULL_END
