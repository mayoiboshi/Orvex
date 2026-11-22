#import <Foundation/Foundation.h>
#ifndef ORVEX_PIP_HOST_TEST
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#endif
#import "OrvexPiPAVKitEvents.h"
#import "OrvexPiPDrainGate.h"
NS_ASSUME_NONNULL_BEGIN
// Renderer must forward genuine AVKit callbacks; never synthesize these from a
// start request or VLCKit ready. Does NOT replace the renderer's AVKit delegate.
@interface OrvexPiPPresentation : NSObject <OrvexPiPAVKitEvents, OrvexStockEvidenceObserver, OrvexPiPDrainBindable>
@property(nonatomic,copy,nullable) void (^changed)(NSDictionary *state);
@property(nonatomic,copy,nullable) BOOL (^inlineRouteIsRestored)(void);
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
// Delivers success only if the exact original route can be observed as visible.
@property(nonatomic,copy,nullable) void (^activateInlineRoute)(void (^completion)(BOOL));
#endif
- (instancetype)initWithController:(AVPictureInPictureController *)controller
                             layer:(AVSampleBufferDisplayLayer *)layer
                           session:(NSString *)session generation:(NSUInteger)generation;
// Default initializer is dormant. Only the controlled-sample caller may opt in
// initially; real eligibility must be supplied by the current renderer owner.
- (instancetype)initWithController:(AVPictureInPictureController *)controller
                             layer:(AVSampleBufferDisplayLayer *)layer
                           session:(NSString *)session generation:(NSUInteger)generation
                 initiallyEligible:(BOOL)eligible;
// Experimental stock/no-sub binding starts dormant; callback is main-only and
// must weakly capture the live app owner. Evidence identity never changes.
- (instancetype)initWithController:(AVPictureInPictureController *)controller
                             layer:(AVSampleBufferDisplayLayer *)layer
                           session:(NSString *)session generation:(NSUInteger)generation
                          evidence:(id<OrvexStockFrameEvidence>)evidence
                    appEligibility:(BOOL (^)(void))appEligibility;
// Revocation is sticky for this binding. A new binding requires a new broker.
- (BOOL)setEligible:(BOOL)eligible forSession:(NSString *)session generation:(NSUInteger)generation
        controller:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer;
- (NSDictionary *)snapshot;
- (void)playbackDidChange;
#if ORVEX_ASS_WARM_MANUAL_START
- (BOOL)canOfferManualStartForSession:(NSString *)session generation:(NSUInteger)generation;
- (BOOL)requestManualStartForSession:(NSString *)session generation:(NSUInteger)generation;
#endif
- (BOOL)requestStartForSession:(NSString *)session generation:(NSUInteger)generation;
- (void)requestStop;
- (void)didStart:(AVPictureInPictureController *)controller;
- (void)didStop:(AVPictureInPictureController *)controller;
- (void)didFail:(AVPictureInPictureController *)controller;
- (void)retire;
@end
NS_ASSUME_NONNULL_END
