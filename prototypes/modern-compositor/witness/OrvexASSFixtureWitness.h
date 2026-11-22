#import <Foundation/Foundation.h>
@class AVPictureInPictureController,AVSampleBufferDisplayLayer;
#import "OrvexPiPAVKitEvents.h"
// Fixture-only development contract. These readonly identifiers remain immutable;
// validity is a synchronous, thread-safe ACK/live-selection gate. False before
// ACK is dormant; revoked is terminal. No arbitrary file may supply this context.
@protocol OrvexASSFixtureContext <NSObject>
@property(nonatomic,readonly,copy) NSString *session;
@property(nonatomic,readonly) NSUInteger generation;
@property(nonatomic,readonly,copy) NSString *assetSHA256;
@property(nonatomic,readonly,copy) NSString *selectedTrackID;
@property(nonatomic,readonly,copy) NSString *selectedCodec;
- (BOOL)isValid;
- (BOOL)isRevoked;
@end
@protocol OrvexASSFixtureEvidence <OrvexStockFrameEvidence>
@property(nonatomic,readonly,strong) id<OrvexASSFixtureContext> context;
@property(nonatomic,readonly,strong) NSUUID *rendererEpoch;
// 0 pending, 1 actual A tuple enqueued, 2 following gap, 3 B. This is NOT
// proof that AVKit presented pixels, nor evidence of font/text correctness.
@property(nonatomic,readonly) NSUInteger stage;
@end
@protocol OrvexASSFixtureDrawable <NSObject>
- (id<OrvexASSFixtureContext>)orvexASSFixtureContext;
// Main, before formalPrepare: register a dormant token. Existing
// orvexObserverForController:layer: consumes it once to create the actual broker.
- (void)orvexASSFixtureDidCreateEvidence:(id<OrvexASSFixtureEvidence>)evidence;
// Main, exact epoch/controller/layer; notification alone never authorizes start.
- (void)orvexASSFixtureWitnessDidChange:(id<OrvexASSFixtureEvidence>)evidence
 controller:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer;
@end
