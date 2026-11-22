#import "OrvexASSPoolPressureEvidence.h"
#import "OrvexASSWitness.h"
@interface OrvexASSWitness (OrvexPoolPressureInternal)
- (BOOL)orvexSkipBusyAtTick:(int64_t)tick source:(OrvexASSPoolPressureSource)source;
- (BOOL)orvexPoolAllowsTuple:(OrvexOwnedCompositionTuple *)tuple binding:(OrvexPiPDrainBinding *)binding;
@end
