#import <Foundation/Foundation.h>
#include <stdint.h>
// Fixed numeric payload only. No file path, cue text, pixel bytes or user data.
typedef struct {
 uint32_t reason,status,fourcc,pictureChroma,sourceChroma,outputChroma;
 uint32_t width,height,placeWidth,placeHeight,regionCount,forced,stage;
 int64_t mediaTick;
 uint64_t attachmentMask;
 uint32_t descriptorMask;
 int32_t osStatus;
} OrvexASSFirstFailure;
typedef NS_ENUM(uint32_t,OrvexASSFailureReason) {
 OrvexASSFailureWitnessInit=101, OrvexASSFailurePrerollBudget=102,
 OrvexASSFailureCandidate=110, OrvexASSFailureRenderException=111,
 OrvexASSFailureNoSubmission=112,
 OrvexASSFailurePublisherRevoked=200,
 OrvexASSFailureMailbox=201, OrvexASSFailureLayer=202,
 OrvexASSFailureBindingUnavailable=203,
 OrvexASSFailureLayerAfterEnqueue=204,OrvexASSFailurePublisherException=205,
 OrvexASSFailureWitnessInput=301, OrvexASSFailureWitnessFormat=302,
 OrvexASSFailureWitnessLock=303, OrvexASSFailureWitnessPixels=304,
 OrvexASSFailureWitnessOrder=305, OrvexASSFailureWitnessAlreadyRevoked=306,
};
// Positive bits describe observations, never qualification. Both attachment modes
// are examined; malformed/conflicting values can coexist with positive bits.
typedef NS_OPTIONS(uint64_t,OrvexASSAttachmentMask) {
 OrvexASSAttachTopPresent=1ull<<0, OrvexASSAttachTopLeft=1ull<<1,
 OrvexASSAttachBottomPresent=1ull<<2, OrvexASSAttachBottomLeft=1ull<<3,
 OrvexASSAttachCleanAperture=1ull<<4, OrvexASSAttachPreferredCleanAperture=1ull<<5,
 OrvexASSAttachFieldCount=1ull<<6, OrvexASSAttachGamma=1ull<<7,
 OrvexASSAttachCGColorSpace=1ull<<8, OrvexASSAttachUnknown=1ull<<9,
 OrvexASSAttachPrimaries709=1ull<<10, OrvexASSAttachTransfer709=1ull<<11,
 OrvexASSAttachMatrix709=1ull<<12, OrvexASSAttachPARPresent=1ull<<13,
 OrvexASSAttachPARSquare=1ull<<14, OrvexASSAttachWrongType=1ull<<15,
 OrvexASSAttachPrimariesPresent=1ull<<16, OrvexASSAttachTransferPresent=1ull<<17,
 OrvexASSAttachMatrixPresent=1ull<<18,
};
@protocol OrvexASSFailureSink <NSObject>
// Any thread; MUST atomically keep only the first report for this exact context.
// UI delivery and current-session checks belong to sink. No callback under a
// renderer/publisher/witness lock. Never let diagnostics authorize playback/PiP.
- (void)orvexRecordFirstFailure:(OrvexASSFirstFailure)failure;
@end
