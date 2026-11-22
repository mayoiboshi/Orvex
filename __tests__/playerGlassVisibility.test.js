/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const read = file => fs.readFileSync(path.join(__dirname, '..', file), 'utf8');
test('retained playback host alone forwards presentation visibility, without remounting playback', () => {
  const app = read('App.tsx');
  expect(app.match(/glassVisible=\{playerOpen\}/g)).toHaveLength(1);
  expect(app).toContain('playerOpen || activePlayerMedia');
  const host = app.slice(app.indexOf('testID="player-edge-back-host"'), app.indexOf('testID="player-scroll-viewport"'));
  expect(host).toContain('playerClose');
  expect(host).toContain('glassVisible={playerOpen}');
  expect(host).not.toMatch(/key=\{/);
  expect(read('specs/OrvexEdgeBackViewNativeComponent.ts')).toContain('glassVisible?: boolean;');
  expect(read('src/native/OrvexEdgeBackView.types.ts')).toContain('glassVisible?: boolean;');
});
test('presentation intent never enters player source/session bridge', () => {
  expect(read('specs/OrvexVLCPlayerNativeComponent.ts')).not.toContain('glassVisible');
  expect(read('src/native/OrvexEdgeBackView.tsx')).toContain('glassVisible: _glassVisible');
});

test('retained route changes stacking only, never ancestor opacity or layout presence', () => {
  const styles = read('src/ui/styles.ts');
  expect(styles).toContain('playerOverlayHidden: { zIndex: -1 }');
  expect(styles).toContain('playerOverlayVisible: { zIndex: 2 }');
  const app = read('App.tsx');
  const host = app.slice(app.indexOf('testID="player-edge-back-host"'), app.indexOf('testID="player-scroll-viewport"'));
  expect(host).toContain("pointerEvents={playerOpen ? 'auto' : 'none'}");
  expect(host).toContain('accessibilityElementsHidden={!playerOpen}');
  expect(host).not.toMatch(/opacity|display:|key=|visualFloor/);
  expect(app).not.toContain('visualFloor=');
});
