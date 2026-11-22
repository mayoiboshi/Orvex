#import <Foundation/Foundation.h>
#ifndef ORVEX_SESSION_HOST_TEST
#import <VLCKit/VLCKit.h>
#endif
#import "OrvexModernTrackAdapter.h"
#import "OrvexPendingASSSeekReceipt.h"
NS_ASSUME_NONNULL_BEGIN
// Experimental one-shot owner. Requires the separately reviewed wrapper patch.
// Requires an exclusively owned player constructed with an immutable SERIAL
// events dispatch configuration; arbitrary/custom concurrent players unsupported.
// Not wired into RN/any app target; never creates or replaces a decoder/media.
@interface OrvexModernSession : NSObject <VLCMediaPlayerDelegate, VLCPictureInPictureMediaControlling>
@property(nonatomic, copy, nullable) dispatch_block_t changed;
// Fixture-only, synchronous main callback after actual control gate mutation.
@property(nonatomic, copy, nullable) dispatch_block_t fixtureControlChanged;
@property(nonatomic, copy, nullable) void (^terminal)(NSDictionary *event);
@property(nonatomic, strong, readonly) OrvexModernTrackAdapter *tracks;
#if ORVEX_LIVE_ASS_PUBLICATION
// Renderer reads this on its callback thread and again at main-thread enqueue.
@property(atomic, readonly, getter=isLiveASSCommandRevoked) BOOL liveASSCommandRevoked;
// Main-only, set by the exact drawable owner. Never a seek completion/re-arm.
@property(nonatomic, copy, nullable) dispatch_block_t liveASSSeekDiscontinuity;
#if ORVEX_ASS_RENDERER_SEEK_MATCH
// Snapshot only; getting a receipt neither clears the fence nor proves apply.
@property(atomic, strong, readonly, nullable) id<OrvexPendingASSSeekReceipt> pendingASSSeekSnapshot;
- (BOOL)ownsASSRendererSession:(NSString *)session generation:(NSUInteger)generation;
#endif
#endif
- (nullable instancetype)initWithPlayer:(VLCMediaPlayer *)player session:(NSString *)session
                            generation:(NSUInteger)generation releaseLease:(dispatch_block_t)releaseLease;
- (void)start;
- (void)retire;
@end
NS_ASSUME_NONNULL_END
