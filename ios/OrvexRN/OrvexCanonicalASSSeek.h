#import <Foundation/Foundation.h>
#import "../../prototypes/modern-rn-adapter/OrvexPendingASSSeekReceipt.h"
#if ORVEX_ASS_RENDERER_SEEK_MATCH
@class VLCMediaPlayer, VLCMedia;
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, OrvexCanonicalASSSeekResult) {
  OrvexCanonicalASSSeekRejected, OrvexCanonicalASSSeekTracked, OrvexCanonicalASSSeekOrdinaryOnly
};
// Main owns mutations; the render lane gets only immutable identity and an atomic
// strong opaque receipt. Never attaches a delegate, drawable, input or decoder.
@interface OrvexCanonicalASSSeek : NSObject
@property(atomic,readonly,getter=isRetired) BOOL retired;
@property(atomic,readonly,getter=isCommandRevoked) BOOL commandRevoked;
- (nullable instancetype)initWithPlayer:(VLCMediaPlayer *)player media:(VLCMedia *)media
    session:(NSString *)session generation:(NSUInteger)generation exactMain:(BOOL (^)(void))exactMain;
- (BOOL)ownsOnMain;
- (BOOL)ownsPlayerOnMain:(VLCMediaPlayer *)player;
#if ORVEX_CANONICAL_ASS_COLD_STAGING
- (BOOL)installColdWithdrawalNotification:(dispatch_block_t)withdraw
                     activeBindingOnMain:(BOOL (^)(void))activeBinding;
#endif
- (BOOL)installDiscontinuity:(dispatch_block_t)clear activeBindingOnMain:(BOOL (^)(void))activeBinding;
- (OrvexCanonicalASSSeekResult)seekToMilliseconds:(int64_t)target
                                      allowOrdinaryFallback:(BOOL)allowOrdinaryFallback;
- (nullable OrvexPendingASSSeekSupplier)supplierForSession:(NSString *)session
                                                 generation:(NSUInteger)generation;
- (void)retire;
@end
NS_ASSUME_NONNULL_END
#endif
