#pragma once
#if ORVEX_CANONICAL_ASS_DRAWABLE
#import <UIKit/UIKit.h>
#import <VLCKit/VLCKit.h>
#import "OrvexCanonicalASSSeek.h"
#import "../../prototypes/modern-rn-adapter/OrvexPreparedASSOwnerContext.h"
#if ORVEX_CANONICAL_ASS_BINDER
#import "../../prototypes/modern-rn-adapter/OrvexPiPPresentation.h"
#endif

NS_ASSUME_NONNULL_BEGIN
// This is the original ordinary player view. It borrows no delegate ownership.
// The prepared context is renderer identity only; not an AVKit presenter.
@interface OrvexCanonicalASSDrawable : UIView <VLCDrawable, OrvexPreparedASSOwnerDrawable
#if ORVEX_CANONICAL_ASS_BINDER
  , VLCPictureInPictureDrawable, VLCPictureInPictureMediaControlling, OrvexPiPObservedDrawable
#endif
  >
- (nullable id<OrvexPreparedASSOwnerContext>)orvexColdSeekStructuralOwnerContext;
- (void)bindSeek:(nullable OrvexCanonicalASSSeek *)seek session:(NSString *)session
      generation:(NSUInteger)generation;
#if ORVEX_CANONICAL_ASS_BINDER
- (void)qualifyWarmAudioForSeek:(OrvexCanonicalASSSeek *)seek player:(VLCMediaPlayer *)player
                     appRoute:(BOOL (^)(void))route playback:(void (^)(BOOL playing))playback;
- (void)observedPlaybackStateDidChangeForSeek:(OrvexCanonicalASSSeek *)seek;
#if ORVEX_CANONICAL_ASS_MANUAL
@property(nonatomic,copy,nullable) dispatch_block_t manualOfferChanged;
- (BOOL)canOfferManualPictureInPicture;
- (BOOL)requestManualPictureInPicture;
#if ORVEX_CANONICAL_ASS_DIAGNOSTICS
- (NSString *)manualPictureInPictureDiagnosticStatus:(NSString * _Nullable * _Nullable)code;
- (void)orvexRecordRendererPiPStage:(NSUInteger)stage
                            owner:(nullable id<OrvexPreparedASSOwnerContext>)owner;
#endif
#endif
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
- (void)invalidateManualPictureInPictureForSeek:(OrvexCanonicalASSSeek *)seek;
#endif
#endif
- (void)retireSeek:(nullable OrvexCanonicalASSSeek *)seek;
- (nullable OrvexPendingASSSeekSupplier)orvexPendingASSSeekSupplierForSession:(NSString *)session
      generation:(NSUInteger)generation;
@end
NS_ASSUME_NONNULL_END
#endif
