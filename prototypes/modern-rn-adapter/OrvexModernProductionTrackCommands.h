#import <Foundation/Foundation.h>
@class VLCMedia, VLCMediaPlayer, OrvexModernProductionTracks;

NS_ASSUME_NONNULL_BEGIN
#ifndef ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS
#ifdef ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#define ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#else
#define ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS 0
#endif
#endif

#if ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS
// Private command lane for one exact mounted production player generation.
// Neither a queue admission nor an old backend delegate auto-persists state.
// Callers may update preferences only from a matched controlApplied receipt.
@interface OrvexModernProductionTrackCommands : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithPlayer:(VLCMediaPlayer *)player
                                  media:(VLCMedia *)media
                                session:(NSString *)session
                                mediaID:(NSString *)mediaID
                             generation:(NSUInteger)generation
                                 tracks:(OrvexModernProductionTracks *)tracks
                              isCurrent:(BOOL (^)(void))isCurrent NS_DESIGNATED_INITIALIZER;
- (NSArray<NSDictionary *> *)rowsForSubtitles:(BOOL)subtitles;
// Other real mutations (restore and external subtitles) must not run while
// this lane is pending or uncertain. A caller must also exclude its own
// asynchronous sidecar mutations before admitting a new command.
- (BOOL)writesAvailable;
// Consume only production audioTrack/subtitleTrack/audioAuto/subtitleAuto.
// An Auto token must have been captured from the actual current backend.
// Pass a weak-owner isCurrent block. The host must retain canonical intrinsic/
// sidecar authorization, route all conflicting track mutations exclusively, and
// invalidate before replacing the player/media or relinquishing its generation.
- (BOOL)consumeCommand:(NSDictionary *)command
          defaultToken:(nullable NSNumber *)defaultToken
            completion:(void (^)(NSDictionary<NSString *, NSString *> *))completion;
// Call only for this exact backend's track removal before re-reading inventory.
- (void)forgetTrackID:(NSString *)trackID subtitles:(BOOL)subtitles;
- (void)invalidate;
@end
#endif
NS_ASSUME_NONNULL_END
