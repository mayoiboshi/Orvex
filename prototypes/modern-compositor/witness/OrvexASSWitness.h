#import "OrvexASSFixtureWitness.h"
#import "OrvexComposedPublisher.h"
@interface OrvexASSWitness:NSObject<OrvexASSFixtureEvidence>
- (instancetype)initWithContext:(id<OrvexASSFixtureContext>)context publisher:(OrvexComposedPublisher *)publisher drawable:(id<OrvexASSFixtureDrawable>)drawable;
// Read only current owned output pixels. NO synchronously revokes eligibility.
- (BOOL)inspectSample:(CMSampleBufferRef)sample tick:(int64_t)tick regionCount:(NSUInteger)count;
// Main, only after the exact same tuple was enqueued without observed Failed.
- (void)didEnqueueTuple:(OrvexOwnedCompositionTuple *)tuple binding:(OrvexPiPDrainBinding *)binding;
- (void)revoke;
@end
