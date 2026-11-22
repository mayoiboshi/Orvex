#import "OrvexComposedPublisher.h"
#import "OrvexPiPAVKitEvents.h"
@class OrvexVisualFallback;
@interface OrvexStockVisualHost:NSObject
@property(nonatomic,readonly,strong) UIView *videoView,*subtitleView;
@property(nonatomic,readonly,strong) AVSampleBufferDisplayLayer *layer;
- (instancetype)initWithVideo:(UIView *)video subtitle:(UIView *)subtitle layer:(AVSampleBufferDisplayLayer *)layer;
@end
@protocol OrvexFallbackRenderer <NSObject>
// Main, no C renderer state may be read by these callbacks.
- (OrvexStockVisualHost *)orvexCreateStockHostForFallback:(OrvexVisualFallback *)fallback;
- (BOOL)orvexOwnsStockHost:(OrvexStockVisualHost *)host fallback:(OrvexVisualFallback *)fallback;
@end
@interface OrvexVisualFallback:NSObject<OrvexComposedVisualObserver>
@property(nonatomic,readonly) BOOL requested,closed;
@property(nonatomic,readonly,strong) OrvexStockVisualHost *host;
@property(nonatomic,readonly,weak) OrvexComposedPublisher *publisher;
- (instancetype)initWithRenderer:(id<OrvexFallbackRenderer>)renderer publisher:(OrvexComposedPublisher *)publisher oldVideo:(UIView *)oldVideo oldSubtitle:(UIView *)oldSubtitle;
- (void)request;
// sample is the original same-call stock sample; cue is an owned immutable copy
// of that call's SPU. nil explicitly clears the previous cue. No raw borrow.
- (BOOL)offerSample:(CMSampleBufferRef)sample cue:(id)cue;
- (void)close; // Current new host closes; old bound visual lease awaits typed ACK.
@end
