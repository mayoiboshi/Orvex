#import <Foundation/Foundation.h>

#ifndef ORVEX_ASS_RENDERER_SEEK_MATCH
#define ORVEX_ASS_RENDERER_SEEK_MATCH 0
#endif

#if ORVEX_ASS_RENDERER_SEEK_MATCH
#if !ORVEX_LIVE_ASS_PUBLICATION || !ORVEX_ASS_TRACKED_SEEK || !ORVEX_ASS_RETAINED_SEEK
#error Renderer seek matching requires the gated live path and opaque tracked receipt
#endif
NS_ASSUME_NONNULL_BEGIN
struct orvex_seek_receipt;
// The wrapper box owns this reference; use its identity only while holding
// the box strongly. No decoder, input, display or frame pointer is exported.
@protocol OrvexPendingASSSeekReceipt <NSObject>
- (const struct orvex_seek_receipt *)orvexBorrowSeekReceipt;
@end
typedef id<OrvexPendingASSSeekReceipt> _Nullable (^OrvexPendingASSSeekSupplier)(void);
NS_ASSUME_NONNULL_END
#endif
