/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {readNativeComponentsSource} = require('../scripts/readNativeSource');
const read = file => fs.readFileSync(path.join(__dirname, '..', file), 'utf8');
const native = readNativeComponentsSource();
const helper = read('ios/OrvexRN/OrvexMountedGlassView.h') + '\n' + read('ios/OrvexRN/OrvexMountedGlassView.mm');
const policy = read('ios/OrvexRN/OrvexMountedGlassPolicy.h');
const edge = native.slice(native.indexOf('@implementation RCTOrvexEdgeBackView'));
const player = native.slice(native.indexOf('@implementation RCTOrvexVLCPlayer'), native.indexOf('@implementation RCTOrvexEdgeBackView'));

// These structural contracts complement the production policy host tests;
// UIKit rendering and the reported retained-mini path require device QA.
test('only explicit player presentation transitions invalidate descendants', () => {
  expect(edge).toContain('_glassVisibility.setVisible(p.playerClose && p.glassVisible)');
  expect(edge).toContain('OrvexInvalidateManagedGlassDescendants(self)');
  expect(edge).toContain('if (_glassVisibility.dirty) [self refreshVisiblePlayerGlassForGeneration:');
  expect(policy).toContain('if (visible == next) return false');
  expect(policy).toContain('dirty = false;');
});

test('one deferred attempt per generation cannot consume newer visibility or another window', () => {
  expect(edge).toContain('if (self.window == nil || !_glassVisibility.schedule()) return');
  expect(edge).toContain('__weak RCTOrvexEdgeBackView *weakSelf = self');
  expect(edge).toContain('__weak UIWindow *window = self.window');
  expect(edge).toContain('owner.window != window');
  expect(edge).toContain('owner->_glassVisibility.generation != generation');
  expect(policy).toContain('scheduledGeneration == generation');
  expect(policy).toContain('expected != generation || !visible || !dirty || !barrierCrossed || !ready');
  expect(edge).toContain('_glassVisibility.reset()');
  const scheduler = edge.slice(edge.indexOf('- (void)scheduleVisiblePlayerGlassRefresh'), edge.indexOf('- (void)layoutSubviews'));
  expect(scheduler).not.toMatch(/dispatch_after|NSTimer|CADisplayLink|scheduleVisiblePlayerGlassRefresh\];/);
});

test('generic dimmed ancestors remain valid while scoped owners enforce settled visibility', () => {
  expect(helper).toContain('OrvexGlassViewOpacityReady(ancestor, NO)');
  expect(policy).toContain('return alpha > 0 && opacity > 0');
  expect(policy).toContain('if (presentationOwner) return alpha >= 0.999 && opacity >= 0.999');
  expect(helper).toContain('view.layer.animationKeys.count > 0 && presentation != nil');
  expect(edge).toContain('if (!_glassPresentationOwner) return YES');
  expect(edge).toContain('_glassVisibility.visible && _glassVisibility.barrierCrossed && OrvexGlassViewOpacityReady(self, YES)');
  expect(native).toContain('@interface OrvexFullscreenControlsContainer : UIView <OrvexGlassPresentationOwner>');
});

test('helper layout cannot bypass the post-Fabric scoped ancestor barrier', () => {
  expect(helper).toContain('[ancestor conformsToProtocol:@protocol(OrvexGlassPresentationOwner)]');
  expect(helper).toContain('![(id<OrvexGlassPresentationOwner>)ancestor orvexAllowsMountedGlass]');
  expect(policy).toContain('dirty = visible; barrierCrossed = false;');
  expect(policy).toContain('if (expected != generation || !visible) return false');
  expect(edge).toMatch(/if \(!owner->_glassVisibility\.crossBarrier\(generation\)\) (?:return|\{)/);
  const props = edge.slice(edge.indexOf('- (void)updateProps:'), edge.indexOf('- (BOOL)gestureRecognizerShouldBegin:'));
  expect(props.indexOf('_glassVisibility.setVisible')).toBeLessThan(props.indexOf('[super updateProps:'));
  const layout = edge.slice(edge.indexOf('- (void)layoutSubviews'), edge.indexOf('- (void)collectEdgePlayers:'));
  expect(layout).not.toContain('crossBarrier');
});

test('invalidating material preserves regular intent and never turns flat or opaque nil back on', () => {
  expect(policy).toContain('bool invalidatePresentation() { bool wasApplied = applied; applied = false; return wasApplied; }');
  expect(helper).toMatch(/if \(_materialState\.invalidatePresentation\(\)\)\s*(?:\{\s*)?\[super setEffect:nil\]/);
  expect(helper).toContain('_materialState.externalEffectAssigned()');
  expect(policy).toContain('enabled = false; applied = false;');
});

test('native controls refresh only after the existing current show animation completes', () => {
  for (const method of ['showInlineControlsAndScheduleHide', 'showFullscreenControlsAndScheduleHide']) {
    const start = player.indexOf(`- (void)${method}\n`);
    const body = player.slice(start, player.indexOf('\n- (void)', start + 10));
    expect(body).not.toContain('OrvexInvalidateManagedGlassDescendants');
    expect(body).toContain('completion:^(BOOL finished)');
    expect(body).toContain('finished && glassGeneration == self->_fullscreenControlsAnimationGeneration');
    expect(body).toContain('OrvexRefreshManagedGlassDescendants(self->_controlsContainer)');
    expect(body).not.toMatch(/\[_player (?:stop|play|pause)\]|openRelativePath/);
  }
});
