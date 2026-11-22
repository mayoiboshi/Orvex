#import <Foundation/Foundation.h>
#ifndef ORVEX_ASS_WARM_MANUAL_START
#define ORVEX_ASS_WARM_MANUAL_START 0
#endif
#ifndef ORVEX_ASS_WARM_ACTIVE_SEEK
#define ORVEX_ASS_WARM_ACTIVE_SEEK 0
#endif
#if ORVEX_ASS_WARM_ACTIVE_SEEK && (!ORVEX_ASS_WARM_MANUAL_START || !ORVEX_ASS_RENDERER_SEEK_MATCH || !ORVEX_ASS_SEEK_RESERVATION || !ORVEX_ASS_SEEK_RECOVERY)
#error Warm active ASS seek requires the complete typed manual and retained seek recovery lanes
#endif
#if ORVEX_ASS_WARM_MANUAL_START && (!ORVEX_ASS_WARM_TYPED_BIND || !ORVEX_ASS_WARM_HIDDEN_ADOPTION)
#error Manual ASS PiP requires the exact typed adopted frame lane
#endif

#if ORVEX_ASS_WARM_HIDDEN_ADOPTION && (!ORVEX_PREPARED_ASS_OWNER_INTENT || !ORVEX_ASS_WARM_OWNER_EXPORT)
#error Hidden warm-layer adoption requires the exact prepared owner export
#endif

#if ORVEX_PREPARED_ASS_OWNER_INTENT
#if !ORVEX_LIVE_ASS_PUBLICATION
#error Prepared ASS owner intent requires the exact live command owner guard
#endif

NS_ASSUME_NONNULL_BEGIN
#if ORVEX_ASS_WARM_OWNER_EXPORT
@class AVSampleBufferDisplayLayer, CALayer;
@protocol OrvexPreparedASSOwnerContext;
// A detached prewarm observation only. No continuous-feed, presentation or
// AVKit readiness follows from acquiring this capability.
@protocol OrvexASSWarmLayerObservation <NSObject>
// Main only. All identity, live evidence and layer state are checked afresh.
- (nullable AVSampleBufferDisplayLayer *)detachedLayerForOwner:(id<OrvexPreparedASSOwnerContext>)owner;
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
// This allows only inspecting the still-hidden layer of the exact owner.
- (nullable AVSampleBufferDisplayLayer *)warmLayerForOwner:(id<OrvexPreparedASSOwnerContext>)owner;
#endif
@end
#endif
// Identity of a prepared ordinary-media owner, not renderer authorization,
// subtitle evidence, PiP readiness, or a request to suppress inline video.
@protocol OrvexPreparedASSOwnerContext <NSObject>
@property(nonatomic,readonly,copy) NSString *session;
@property(nonatomic,readonly) NSUInteger generation;
@property(atomic,readonly,getter=isCurrent) BOOL current;
#if ORVEX_ASS_WARM_OWNER_EXPORT
@optional
// Main only; accept only after the exact layer enqueue. Neither method is
// a request to mount the layer, configure AVKit, or expose an entry point.
- (BOOL)orvexRecordWarmLayer:(id<OrvexASSWarmLayerObservation>)observation;
- (nullable id<OrvexASSWarmLayerObservation>)orvexCurrentWarmLayerObservation;
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
// Main only. Exact live drawable backing layer, never the stock presentation layer.
- (nullable CALayer *)orvexWarmAdoptionHost;
#if ORVEX_ASS_WARM_ACTIVE_SEEK
// Main only. Structural identity may survive command revocation; this
// never authorizes ordinary capture, admission, or a frame after seek.
- (nullable CALayer *)orvexWarmSeekStructuralHost;
#endif
- (BOOL)orvexRegisterWarmRemoval:(dispatch_block_t)remove;
#if ORVEX_ASS_WARM_TYPED_BIND
// Scoped, main-only ticket used during native synchronous preparation.
- (void)orvexPrepareWarmControllerForLayer:(AVSampleBufferDisplayLayer *)layer
                                    using:(dispatch_block_t)prepare;
#if ORVEX_ASS_WARM_MANUAL_START
- (void)orvexSetWarmManualAdmissionForLayer:(AVSampleBufferDisplayLayer *)layer proof:(BOOL (^)(void))proof;
#endif
#endif
#endif
#endif
@end

@protocol OrvexPreparedASSOwnerDrawable <NSObject>
// A query may happen off-main. It grants only immutable owner identity;
// never use it as a substitute for exact renderer/AVKit/track proof.
- (nullable id<OrvexPreparedASSOwnerContext>)orvexPreparedASSOwnerContext;
@end
NS_ASSUME_NONNULL_END
#endif
