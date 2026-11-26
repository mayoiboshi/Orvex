#import <Foundation/Foundation.h>
@class VLCMedia, VLCMediaPlayer;
NS_ASSUME_NONNULL_BEGIN

// Candidate-private facade for the production Fabric player's numeric row IDs.
// One instance for one exact playback owner; never persists tokens.
@interface OrvexModernProductionTracks : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithPlayer:(VLCMediaPlayer *)player
                                  media:(VLCMedia *)media
                                session:(NSString *)session
                             generation:(NSUInteger)generation NS_DESIGNATED_INITIALIZER;
- (BOOL)isOwnedByPlayer:(VLCMediaPlayer *)player media:(VLCMedia *)media
                session:(NSString *)session generation:(NSUInteger)generation;
// Rows have id/name/selected.
- (NSArray<NSDictionary *> *)rowsForSubtitles:(BOOL)subtitles;
// Call only after this exact media has been parsed and before external slaves
// are admitted. Nil is unresolved; an empty array is a known empty result.
- (nullable NSArray<NSDictionary *> *)intrinsicSubtitleRowsAfterLocalParse;
// Selection is nil while ambiguous, or -1 for known no selection.
- (nullable NSNumber *)observedSelectionForSubtitles:(BOOL)subtitles;
- (NSArray<NSNumber *> *)observedSelectedSubtitleTokens;
// Unique typed ES derived by the pinned engine from the exact file URI.
- (nullable NSNumber *)verifiedSubtitleTokenForCopiedURL:(NSURL *)url;
- (void)forgetTrackID:(NSString *)trackID subtitles:(BOOL)subtitles;
- (void)invalidate;
// Success means submission only: no production controlApplied or preference
// update is permitted until the caller correlates a real selection result.
- (BOOL)submitToken:(NSInteger)token subtitles:(BOOL)subtitles
            session:(NSString *)session generation:(NSUInteger)generation;
- (BOOL)submitSubtitleTokens:(NSArray<NSNumber *> *)tokens
                     session:(NSString *)session generation:(NSUInteger)generation;
@end

NS_ASSUME_NONNULL_END
