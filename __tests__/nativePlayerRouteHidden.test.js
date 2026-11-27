/* eslint-env node, jest */
const {readNativeComponentsSource, readNativeFile} = require('../scripts/readNativeSource');
const source = readNativeComponentsSource() + '\n' + readNativeFile('OrvexMountedGlassView.mm');
const edge = source.slice(source.indexOf('@implementation RCTOrvexEdgeBackView'));
function method(signature) {
  const start = edge.indexOf(signature);
  return edge.slice(start, edge.indexOf('\n- (', start + signature.length));
}
const props = method('- (void)updateProps:');

test('retained route hidden belongs only to explicit playerClose host, independent of opacity', () => {
  expect(props).toContain('_glassPresentationOwner = p.playerClose');
  expect(props).toContain('_glassVisibility.setVisible(p.playerClose && p.glassVisible)');
  expect(props).not.toContain('p.opacity');
  expect(props).toContain('if (_glassPresentationOwner) {');
  expect(props).toContain('[UIView performWithoutAnimation:^{ self.hidden = !p.glassVisible; }]');
  expect(props).toContain('else if (wasGlassPresentationOwner) {\n    self.hidden = NO;');
});

test('pending gate precedes Fabric, while every managed update enforces hidden after Fabric', () => {
  const gate = props.indexOf('_glassVisibility.setVisible');
  const fabric = props.indexOf('[super updateProps:');
  const hidden = props.indexOf('self.hidden = !p.glassVisible');
  expect(gate).toBeLessThan(fabric);
  expect(fabric).toBeLessThan(hidden);
  expect(hidden).toBeLessThan(props.indexOf('if (glassPresentationChanged)'));
});

test('hiding unwinds edge presentation and cancels its recognizer without a second close', () => {
  const hide = props.slice(props.indexOf('if (_glassPresentationOwner)'), props.indexOf('else if (wasGlassPresentationOwner)'));
  expect(hide).toContain('[self restoreEdgePresentation]');
  expect(hide).toContain('_edgeBackPan.enabled = NO');
  expect(hide.indexOf('[self restoreEdgePresentation]')).toBeLessThan(hide.indexOf('self.hidden = !p.glassVisible'));
  expect(hide).not.toMatch(/requestPortraitClose|requestPortraitEdgeClose|onBackRequest|emitEvent/);
  expect(props).toContain('!(_glassPresentationOwner && self.hidden)');
  expect(method('- (void)didMoveToWindow')).toContain('!(_glassPresentationOwner && self.hidden)');
});

test('recycle restores normal visible ownership and invalidates stale queued generations', () => {
  const recycle = method('- (void)prepareForRecycle');
  expect(recycle).toContain('_glassVisibility.reset()');
  expect(recycle).toContain('_glassPresentationOwner = NO');
  expect(recycle).toContain('self.hidden = NO');
  expect(recycle.indexOf('self.hidden = NO')).toBeLessThan(recycle.indexOf('[super prepareForRecycle]'));
  expect(edge).toContain('owner->_glassVisibility.generation != generation');
});

test('hidden retains hierarchy and media, with no new material, timing or fullscreen manipulation', () => {
  expect(props).not.toMatch(/removeFromSuperview|_player\.|_sessionId\s*=|_fullscreenController|dispatch_after|NSTimer|animateWithDuration|self\.alpha\s*=/);
  expect(source).not.toMatch(/OrvexPortraitVisualFloor|OrvexSyncPortraitVisualFloor|_portraitVisualFloors|newProps\.visualFloor/);
  expect(source).toContain('[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular]');
});

test('Fabric initial layout cannot reveal retained hidden route or override display none', () => {
  const layout = method('- (void)updateLayoutMetrics:');
  expect(layout).toContain('[super updateLayoutMetrics:layoutMetrics oldLayoutMetrics:oldLayoutMetrics]');
  expect(layout).toContain('if (_glassPresentationOwner)');
  expect(layout).toContain('self.hidden = !_glassVisibility.visible || layoutMetrics.displayType == DisplayType::None');
  expect(layout.indexOf('[super updateLayoutMetrics')).toBeLessThan(layout.indexOf('self.hidden ='));
  expect(layout).not.toMatch(/setNeedsLayout|layoutIfNeeded|dispatch_|invalidate|setEffect|removeFromSuperview/);
});
