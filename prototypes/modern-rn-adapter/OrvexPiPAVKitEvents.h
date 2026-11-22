#import <Foundation/Foundation.h>
#ifndef ORVEX_PIP_HOST_TEST
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#endif
// Shared app/renderer contract. The renderer keeps its own AVKit delegate.
@protocol OrvexPiPAVKitEvents <NSObject>
- (void)didStart:(AVPictureInPictureController *)controller;
- (void)didStop:(AVPictureInPictureController *)controller;
- (void)didFail:(AVPictureInPictureController *)controller;
- (void)possibleDidChange;
- (void)requestStop;
- (void)retire;
@optional
// Main-only query for an already restored real route; never synthesizes didStop.
- (BOOL)restoreInlineForController:(AVPictureInPictureController *)controller;
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
- (void)restoreInlineForController:(AVPictureInPictureController *)controller
                        completion:(void (^)(BOOL))completion;
#endif
@end
@protocol OrvexPiPObservedDrawable <NSObject>
// Return nil when the specific session/renderer lacks compatible composition.
// Must not create another player/controller or enable proof-only terminal policy.
- (id<OrvexPiPAVKitEvents>)orvexObserverForController:(AVPictureInPictureController *)controller
                                             layer:(AVSampleBufferDisplayLayer *)layer;
@end

// Strong renderer-side handle survives core C teardown until queued main work ends.
@protocol OrvexPiPControllerPreparing <NSObject>
- (void)formalPrepare:(AVSampleBufferDisplayLayer *)layer;
- (void)formalClose;
@end

// Default-off stock/no-sub developer evidence. These getters are synchronous,
// thread-safe latest-state reads; notifications alone cannot authorize start.
@protocol OrvexStockFrameEvidence <NSObject>
- (BOOL)isValid;
- (BOOL)isRevoked;
@end
@protocol OrvexStockEvidenceObserver <OrvexPiPAVKitEvents>
- (void)stockFrameEvidenceDidChange:(id<OrvexStockFrameEvidence>)evidence
                       controller:(AVPictureInPictureController *)controller
                            layer:(AVSampleBufferDisplayLayer *)layer;
@end
@protocol OrvexStockEvidenceDrawable <NSObject>
// Main only. Ordinary non-opt-in and legacy controlled-sample modes return NO.
- (BOOL)orvexWantsStockFrameEvidence;
- (id<OrvexStockEvidenceObserver>)orvexStockObserverForController:(AVPictureInPictureController *)controller
                                                        layer:(AVSampleBufferDisplayLayer *)layer
                                                     evidence:(id<OrvexStockFrameEvidence>)evidence;
@end
// Renderer-only sink: positive requires the exact layer used for stock enqueue.
// NO invalidates synchronously, including when an early failure has no layer.
@protocol OrvexStockEvidenceController <NSObject>
- (void)formalObserveStockFrame:(BOOL)eligible layer:(AVSampleBufferDisplayLayer *)layer;
@end
