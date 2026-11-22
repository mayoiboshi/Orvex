#import <Foundation/Foundation.h>
@class VLCMediaPlayer;
NS_ASSUME_NONNULL_BEGIN
// Per-session bridge for RN numeric tokens; never owns or creates a decoder.
@interface OrvexModernTrackAdapter : NSObject
- (instancetype)initWithPlayer:(VLCMediaPlayer *)player session:(NSString *)session generation:(NSUInteger)generation;
- (NSDictionary *)snapshot;
// YES means request submitted, NOT confirmed selected/rendered.
- (BOOL)requestToken:(NSInteger)token subtitle:(BOOL)subtitle session:(NSString *)session generation:(NSUInteger)generation;
// Hidden one-shot control experiment. ACK is NOT SPU provenance or PiP readiness.
- (BOOL)requestEmbeddedTextOnce:(NSInteger)token session:(NSString *)session generation:(NSUInteger)generation;
// Fixture-only launch pin, before player start. Never submits a selection.
- (BOOL)armASSFixtureLaunch;
#if ORVEX_ASS_PIPELINE_TRACE
- (NSDictionary *)assFixtureTraceTrackSnapshot;
#endif
- (BOOL)isASSFixtureLaunch;
- (void)observeTextSelectionACK:(nullable NSString *)selectedId;
- (void)observeTextTrackMutation:(nullable NSString *)removedId;
- (NSDictionary *)embeddedTextControlSnapshot;
- (void)revokeEmbeddedTextControl;
- (void)invalidate;
@end
NS_ASSUME_NONNULL_END
