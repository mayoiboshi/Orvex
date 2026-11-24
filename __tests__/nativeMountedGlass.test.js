/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const read = file => fs.readFileSync(path.join(__dirname, '..', file), 'utf8');
const native = read('ios/OrvexRN/NativeComponents.mm');
const helper = read('ios/OrvexRN/OrvexMountedGlassView.h');
const policy = read('ios/OrvexRN/OrvexMountedGlassPolicy.h');
const surface = native.slice(native.indexOf('@implementation RCTOrvexGlassSurface'), native.indexOf('@interface RCTOrvexThumbnail'));
const factory = native.slice(native.indexOf('- (UIVisualEffectView *)glassButtonWithTitle:'), native.indexOf('- (void)subtitleTransparencyChanged:'));
const update = native.slice(native.indexOf('- (void)updateControlGlass:(UIVisualEffectView *)glass\n'), native.indexOf('- (void)didMoveToWindow\n', native.indexOf('- (void)updateControlGlass:(UIVisualEffectView *)glass\n')));

// Structural contracts plus executable pure policy tests, not device visual QA.
test('RN surfaces and overlay button factory share mounted regular-glass readiness', () => {
  for (const source of [surface, factory]) {
    expect(source).toContain('[OrvexMountedGlassView new]');
    expect(source).toContain('setRegularGlassEnabled:YES');
    expect(source).not.toContain('initWithEffect:OrvexRegularGlassEffect()');
  }
  expect(surface).toContain('[_glassView setRegularGlassEnabled:NO]');
  expect(surface).toContain('_glassView.frame = self.bounds');
  expect(surface).toContain('[self sendSubviewToBack:_glassView]');
});

test('first native effect waits for window and nonzero geometry, then applies meaningfully', () => {
  expect(helper).toContain('self.window != nil && CGRectGetWidth(self.bounds) > 0 && CGRectGetHeight(self.bounds) > 0');
  expect(helper).toContain('return [self initWithEffect:nil]');
  expect(helper).toContain('_materialWindow != self.window');
  expect(helper).toContain('if (_materialState.enabled && _materialState.applied && !attachmentChanged && geometryReady)');
  expect(helper).toContain('[UIView performWithoutAnimation:^{\n      [super setEffect:nil];\n      [super setEffect:OrvexRegularGlassEffect()]');
  expect(helper).toContain('- (void)didMoveToWindow');
  expect(helper).toContain('- (void)layoutSubviews');
  expect(policy).toContain('if (!applied || attachmentChanged)');
  expect(policy).toContain('applied = true');
  expect(helper).not.toMatch(/dispatch_after|dispatch_async|NSTimer|CADisplayLink|tintColor|backgroundColor|valueForKey/);
});

test('ordinary nil assignment disables cached regular mode and cannot resurrect flat controls', () => {
  expect(helper).toContain('- (void)setEffect:(UIVisualEffect *)effect');
  expect(helper).toContain('_materialState.externalEffectAssigned()');
  expect(policy).toContain('enabled = false; applied = false;');
  expect(update).toContain('if (flatUtility) {\n    glass.effect = nil;');
  expect(update).toContain('if (_reduceTransparency) {\n    glass.effect = nil;');
  expect(update).toContain('[(OrvexMountedGlassView *)glass setRegularGlassEnabled:YES]');
});

test('subtitle materials and original regular-glass appearance stay outside repair', () => {
  expect(native).toContain('_controlPopoverGlass = [[UIVisualEffectView alloc] initWithEffect:OrvexSubtitleGlassEffect()]');
  expect(update).toContain('glass.effect = opaque ? nil : (glass == _subtitleChildGlass ? OrvexSubtitleChildGlassEffect() : OrvexSubtitleGlassEffect())');
  const regular = native.slice(native.indexOf('static UIGlassEffect *OrvexRegularGlassEffect'), native.indexOf('#import "OrvexMountedGlassView.h"'));
  expect(regular).toContain('UIGlassEffectStyleRegular');
  expect(regular).toContain('effect.interactive = YES');
  expect(regular).not.toMatch(/tintColor|UIBlurEffect|backgroundColor/);
});
