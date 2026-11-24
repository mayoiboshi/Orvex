#pragma once
#import <UIKit/UIKit.h>
#import "OrvexMountedGlassPolicy.h"
#import "OrvexGlassTrace.h"

// Only scoped player presentation owners can impose an opaque-settled barrier.
// A generic disabled row at alpha 0.45 must retain its native material.
@protocol OrvexGlassPresentationOwner <NSObject>
- (BOOL)orvexAllowsMountedGlass;
@end

static BOOL OrvexGlassViewOpacityReady(UIView *view, BOOL presentationOwner)
{
  CALayer *presentation = view.layer.presentationLayer;
  // Static Fabric updates may precede CA's presentation commit. Consult the
  // presentation layer only while a real animation is running.
  BOOL animating = view.layer.animationKeys.count > 0 && presentation != nil;
  return OrvexGlassOpacityReady(view.hidden, view.alpha, view.layer.opacity,
      animating, presentation != nil ? presentation.opacity : 1, presentationOwner);
}

static BOOL OrvexGlassPresentationReady(UIView *view)
{
  if (!view.window || view.hidden || view.bounds.size.width <= 0 || view.bounds.size.height <= 0) return NO;
  for (UIView *ancestor = view.superview; ancestor != nil; ancestor = ancestor.superview) {
    if ([ancestor conformsToProtocol:@protocol(OrvexGlassPresentationOwner)] &&
        ![(id<OrvexGlassPresentationOwner>)ancestor orvexAllowsMountedGlass]) return NO;
    if (!OrvexGlassViewOpacityReady(ancestor, NO)) return NO;
  }
  return YES;
}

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

@implementation OrvexMountedGlassView {
  OrvexMountedGlassPolicy _materialState;
  __weak UIWindow *_materialWindow;
#if ORVEX_TEST_DIAGNOSTICS
  OrvexGlassTraceRole _glassTraceRole;
  NSDictionary *_glassTraceLastMutation;
#endif
}

- (instancetype)init { return [self initWithEffect:nil]; }
#if ORVEX_TEST_DIAGNOSTICS
- (void)setGlassTraceRole:(OrvexGlassTraceRole)role
{
  if (_glassTraceRole == role) return;
  _glassTraceRole = role;
  _glassTraceLastMutation = nil;
  [self traceGlassEvent:OrvexGlassTraceRoleReady owner:nullptr];
}

- (void)traceGlassEvent:(OrvexGlassTraceEvent)event owner:(const OrvexGlassTraceOwnerState *)owner
{
  if (_glassTraceRole == OrvexGlassTraceNone || !NSThread.isMainThread) return;
  UIVisualEffect *effect = self.effect;
  NSInteger effectClass = effect == nil ? 0 : [effect isKindOfClass:UIGlassEffect.class] ? 1 :
      [effect isKindOfClass:UIBlurEffect.class] ? 2 : 3;
  if (event == OrvexGlassTraceApply || event == OrvexGlassTraceClear) {
    NSDictionary *mutation = @{@"wanted": @(_materialState.enabled), @"applied": @(_materialState.applied),
      @"effectNil": @(effect == nil), @"effectClass": @(effectClass)};
    if ([_glassTraceLastMutation isEqualToDictionary:mutation]) return;
    _glassTraceLastMutation = mutation;
  }
  OrvexGlassTraceOwnerState observedOwner = owner != nullptr ? *owner : OrvexGlassTraceOwnerState{};
  CGFloat alpha = 1, model = 1, presentation = 1;
  NSInteger hiddenAncestors = 0;
  BOOL animated = NO, hasPresentation = NO;
  for (UIView *view = self; view != nil; view = view.superview) {
    alpha = MIN(alpha, MAX(0, MIN(1, view.alpha)));
    model = MIN(model, MAX(0, MIN(1, view.layer.opacity)));
    CALayer *layer = view.layer.presentationLayer;
    if (layer != nil) { hasPresentation = YES; presentation = MIN(presentation, MAX(0, MIN(1, layer.opacity))); }
    animated |= view.layer.animationKeys.count > 0;
    if (view != self && view.hidden) hiddenAncestors = MIN(32, hiddenAncestors + 1);
  }
  NSDictionary *state = @{
    @"wanted": @(_materialState.enabled), @"applied": @(_materialState.applied),
    @"effectNil": @(effect == nil), @"effectClass": @(effectClass),
    @"windowReady": @(self.window != nil), @"boundsReady": @(self.bounds.size.width > 0 && self.bounds.size.height > 0),
    @"alphaMin": @(lround(alpha * 1000)), @"modelMin": @(lround(model * 1000)),
    @"presentationMin": @(lround(presentation * 1000)), @"hasPresentation": @(hasPresentation), @"animated": @(animated),
    @"ownHidden": @(self.hidden), @"hiddenAncestors": @(hiddenAncestors),
    @"ownerSnapshot": @(owner != nullptr), @"ownerPresent": @(observedOwner.present), @"ownerGeneration": @(observedOwner.generation),
    @"ownerVisible": @(observedOwner.visible), @"ownerBarrier": @(observedOwner.barrier), @"ownerDirty": @(observedOwner.dirty),
    @"interfaceStyle": @(MIN(2, MAX(0, (NSInteger)self.traitCollection.userInterfaceStyle))),
    @"contrast": @(MIN(2, MAX(0, (NSInteger)self.traitCollection.accessibilityContrast))),
    @"reduceTransparency": @(UIAccessibilityIsReduceTransparencyEnabled())
  };
  OrvexGlassTraceAppend(state, _glassTraceRole, event);
}
#endif


- (void)setRegularGlassEnabled:(BOOL)enabled
{
  _materialState.enabled = enabled;
  [self refreshMountedMaterial];
  if (!enabled && self.effect != nil) [super setEffect:nil];
}

// Existing flat/opaque callers assigning nil remain authoritative. Never bring
// a cached regular effect back after an explicit ordinary effect assignment.
- (void)setEffect:(UIVisualEffect *)effect
{
  _materialState.externalEffectAssigned();
  [super setEffect:effect];
#if ORVEX_TEST_DIAGNOSTICS
  [self traceGlassEvent:effect == nil ? OrvexGlassTraceClear : OrvexGlassTraceApply owner:nullptr];
#endif
}

- (void)invalidateMountedMaterial
{
  // Preserve semantic regular/flat/opaque intent. Invalidating a presentation
  // must not turn a previously explicit nil into regular glass.
  if (_materialState.invalidatePresentation()) {
    [super setEffect:nil];
#if ORVEX_TEST_DIAGNOSTICS
    [self traceGlassEvent:OrvexGlassTraceClear owner:nullptr];
#endif
  }
}

- (void)refreshMountedMaterial
{
  BOOL attachmentChanged = _materialWindow != self.window;
  _materialWindow = self.window;
  BOOL geometryReady = self.window != nil && CGRectGetWidth(self.bounds) > 0 && CGRectGetHeight(self.bounds) > 0;
  // Once mounted glass is active in the same window with valid bounds, do not
  // tear down UIGlassEffect during transient controlsContainer fade/hide cycles;
  // explicit route transitions still clear via invalidateMountedMaterial.
  if (_materialState.enabled && _materialState.applied && !attachmentChanged && geometryReady) {
    return;
  }
  BOOL ready = geometryReady && OrvexGlassPresentationReady(self);
  OrvexMountedGlassPolicy::Action action = _materialState.update(_materialState.enabled, ready, attachmentChanged);
  if (action == OrvexMountedGlassPolicy::Clear) {
    [super setEffect:nil];
#if ORVEX_TEST_DIAGNOSTICS
    [self traceGlassEvent:OrvexGlassTraceClear owner:nullptr];
#endif
  } else if (action == OrvexMountedGlassPolicy::ApplyRegular) {
    // nil -> fresh native effect is meaningful even if UIKit retained an older
    // compositor object across detach/attach. No retry timer or layout loop.
    [UIView performWithoutAnimation:^{
      [super setEffect:nil];
      [super setEffect:OrvexRegularGlassEffect()];
    }];
#if ORVEX_TEST_DIAGNOSTICS
    [self traceGlassEvent:OrvexGlassTraceApply owner:nullptr];
#endif
  }
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  [self refreshMountedMaterial];
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  [self refreshMountedMaterial];
}
@end

// Only explicit player-host presentation transitions invoke these traversals.
// Ordinary progress/props/layout ticks never invalidate a settled subtree.
static void OrvexInvalidateManagedGlassDescendants(UIView *root)
{
  if ([root isKindOfClass:OrvexMountedGlassView.class]) {
    [(OrvexMountedGlassView *)root invalidateMountedMaterial];
    return;
  }
  for (UIView *child in root.subviews) OrvexInvalidateManagedGlassDescendants(child);
}

static void OrvexRefreshManagedGlassDescendants(UIView *root)
{
  if ([root isKindOfClass:OrvexMountedGlassView.class]) {
    [(OrvexMountedGlassView *)root refreshMountedMaterial];
    return;
  }
  for (UIView *child in root.subviews) OrvexRefreshManagedGlassDescendants(child);
}

#if ORVEX_TEST_DIAGNOSTICS
static void OrvexTraceManagedGlassDescendants(UIView *root, OrvexGlassTraceEvent event,
    const OrvexGlassTraceOwnerState *owner)
{
  if ([root isKindOfClass:OrvexMountedGlassView.class]) {
    [(OrvexMountedGlassView *)root traceGlassEvent:event owner:owner];
    return;
  }
  for (UIView *child in root.subviews) OrvexTraceManagedGlassDescendants(child, event, owner);
}
#endif
