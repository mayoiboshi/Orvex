#pragma once
#import <UIKit/UIKit.h>
#import "OrvexMountedGlassPolicy.h"
#import "OrvexGlassTrace.h"

// Only scoped player presentation owners can impose an opaque-settled barrier.
// A generic disabled row at alpha 0.45 must retain its native material.
@protocol OrvexGlassPresentationOwner <NSObject>
- (BOOL)orvexAllowsMountedGlass;
@end

#ifdef __cplusplus
extern "C" {
#endif
UIGlassEffect *OrvexRegularGlassEffect(void);
BOOL OrvexGlassViewOpacityReady(UIView *view, BOOL presentationOwner);
BOOL OrvexGlassPresentationReady(UIView *view);
void OrvexInvalidateManagedGlassDescendants(UIView *root);
void OrvexRefreshManagedGlassDescendants(UIView *root);
#if ORVEX_TEST_DIAGNOSTICS
void OrvexTraceManagedGlassDescendants(UIView *root, OrvexGlassTraceEvent event,
    const OrvexGlassTraceOwnerState *owner);
#endif
#ifdef __cplusplus
}
#endif

// Regular glass is requested semantically, not inferred from UIGlassEffect's
// private style. First apply waits for an attached, nonempty surface. This is a
// bounded lifecycle repair hypothesis, not a claim about UIKit's root cause.
@interface OrvexMountedGlassView : UIVisualEffectView
- (void)setRegularGlassEnabled:(BOOL)enabled;
- (void)invalidateMountedMaterial;
- (void)refreshMountedMaterial;
#if ORVEX_TEST_DIAGNOSTICS
- (void)setGlassTraceRole:(OrvexGlassTraceRole)role;
- (void)traceGlassEvent:(OrvexGlassTraceEvent)event owner:(const OrvexGlassTraceOwnerState *)owner;
#endif
@end
