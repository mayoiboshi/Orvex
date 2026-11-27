#pragma once
#if ORVEX_TEST_DIAGNOSTICS
#import <UIKit/UIKit.h>

// Diagnostic-only whitelist. No labels, filenames, native IDs, frames or pointers
// enter this schema. A nonnil effect is state evidence, never rendered-pixel proof.
typedef NS_ENUM(NSInteger, OrvexGlassTraceRole) {
  OrvexGlassTraceNone, OrvexGlassTraceReturn, OrvexGlassTraceMore,
  OrvexGlassTracePlay, OrvexGlassTraceFullscreen, OrvexGlassTraceSearch, OrvexGlassTraceFilter
};
typedef NS_ENUM(NSInteger, OrvexGlassTraceEvent) {
  OrvexGlassTraceRoleReady, OrvexGlassTraceHide, OrvexGlassTraceShow,
  OrvexGlassTraceBarrierAttempt, OrvexGlassTraceBarrierPass, OrvexGlassTraceBarrierReject,
  OrvexGlassTraceControlsSettled, OrvexGlassTraceAttach, OrvexGlassTraceReturnHost,
  OrvexGlassTraceApply, OrvexGlassTraceClear, OrvexGlassTraceBarrierResult
};
struct OrvexGlassTraceOwnerState {
  bool present = false;
  unsigned long long generation = 0;
  bool visible = false;
  bool barrier = false;
  bool dirty = false;
};

#ifdef __cplusplus
extern "C" {
#endif
void OrvexGlassTraceAppend(NSDictionary *state, OrvexGlassTraceRole role, OrvexGlassTraceEvent event);
void OrvexGlassTraceFlush(void);
#ifdef __cplusplus
}
#endif
#endif
