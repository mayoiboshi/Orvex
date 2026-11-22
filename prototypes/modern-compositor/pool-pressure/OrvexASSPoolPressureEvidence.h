#ifndef ORVEX_ASS_POOL_PRESSURE_EVIDENCE_H
#define ORVEX_ASS_POOL_PRESSURE_EVIDENCE_H
#import <Foundation/Foundation.h>

// Orthogonal to terminal isRevoked. A held witness cannot authorize a new start.
@protocol OrvexASSPoolPressureEvidence <NSObject>
- (BOOL)orvexPoolPressurePending;
@end

typedef NS_ENUM(uint32_t, OrvexASSPoolPressureSource) {
    OrvexASSPoolPressureNone=0,
    OrvexASSPoolPressureNormalization=1,
    OrvexASSPoolPressureComposition=2,
};
#endif
