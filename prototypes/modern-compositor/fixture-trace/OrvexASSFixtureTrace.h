#ifndef ORVEX_ASS_FIXTURE_TRACE_H
#define ORVEX_ASS_FIXTURE_TRACE_H
#include <stdint.h>
#define ORVEX_ASS_TRACE_OPTION "orvex-ass-fixture-trace-token"
typedef enum {
    OrvexASSTraceAttempt, OrvexASSTraceOpened, OrvexASSTraceOpenFailure,
    OrvexASSTracePacket, OrvexASSTraceParsed, OrvexASSTraceAllocFail,
    OrvexASSTraceQueue, OrvexASSTraceASSImages,
    OrvexASSTracePrepareNull, OrvexASSTracePrepareEmpty, OrvexASSTracePrepareNonempty
} OrvexASSFixtureTraceEvent;

#ifdef __cplusplus
extern "C" {
#endif
__attribute__((visibility("hidden"))) void OrvexASSNoteTrace(uint32_t token,
    OrvexASSFixtureTraceEvent event, int64_t rawTick, uint32_t value);
#ifdef __cplusplus
}
#endif

#ifdef __OBJC__
#import <Foundation/Foundation.h>
@protocol OrvexASSFixtureTraceContextToken <NSObject>
- (uint32_t)orvexFixtureTraceToken;
@end
@protocol OrvexASSFixtureTraceRegistryAPI <NSObject>
+ (uint32_t)beginFixedFixtureTrace;
+ (nullable NSDictionary *)snapshotForToken:(uint32_t)token;
+ (nullable NSDictionary *)finishForToken:(uint32_t)token;
@end
#endif
#endif
