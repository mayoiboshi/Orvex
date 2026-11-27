/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {readNativeComponentsSource} = require('../scripts/readNativeSource');
const native = readNativeComponentsSource();
const method = name => native.slice(native.indexOf(`- (${name.startsWith('uses') ? 'BOOL' : 'void'})${name}\n{`)).split(/\n- \(/)[0];

// Static bridge/layout contracts only; these do not prove actual device hit testing or playback.
test('portrait chrome is explicit, phone-only, and excluded from fullscreen', () => {
  expect(method('usesPortraitChrome')).toContain('_portraitChrome && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && !_isFullscreen');
  const spec = fs.readFileSync(path.join(__dirname, '../specs/OrvexVLCPlayerNativeComponent.ts'), 'utf8');
  expect(spec).toContain('portraitChrome?: boolean;');
  expect(spec).toContain('portraitSettingsOpen?: boolean;');
});
test('back stays in the fading controls while thin progress stays in the host', () => {
  const build = method('buildControls');
  expect(build).toContain('_portraitReturnGlass = [self overlayButton:@"返回"');
  expect(build).not.toMatch(/portraitReturnGlass (?:removeFromSuperview|addSubview)|addSubview:_portraitReturnGlass/);
  expect(build).toContain('[self addSubview:_portraitProgressTrack]');
  expect(method('layoutOverlayControls')).toContain('_portraitReturnGlass.hidden = !_playerVisible');
  expect(method('updatePortraitPersistentChrome')).not.toContain('_portraitReturnGlass');
  expect(method('buildControls')).toContain('_portraitProgressTrack.userInteractionEnabled = NO');
  expect(method('updatePortraitPersistentChrome')).toContain('[self usesPortraitChrome] && _playerVisible');
  expect(method('updatePortraitPersistentChrome')).toContain('_player.time.intValue / duration');
});
test('portrait navigation is an event request, never a direct native media teardown', () => {
  for (const name of ['requestPortraitClose', 'requestPortraitSettings']) {
    expect(method(name)).toContain('portraitActionRequested');
    expect(method(name)).not.toMatch(/releaseCurrentMedia|\[_player stop\]|createPlayerForCurrentSession/);
  }
  expect(method('showInlineControlsAndScheduleHide')).toContain('!_portraitSettingsOpen');
  expect(method('showInlineControlsAndScheduleHide')).toContain('!_isSeeking');
  expect(method('hideInlineControlsIfPlaying')).toContain('_controlsContainer.accessibilityElementsHidden = YES');
});

test('source-less portrait import keeps the existing picker and constant return reachable', () => {
  const layout = method('layoutOverlayControls');
  const empty = layout.slice(layout.indexOf('if (_player.media == nil)'));
  expect(empty).toContain('_pickGlass.hidden = NO');
  expect(method('buildControls')).toContain('action:@selector(pickVideo)');
  expect(method('requestPortraitClose')).not.toContain('_player.media == nil');
});

test('portrait played track uses the same dark blue in both chrome states', () => {
  expect(method('buildControls')).toContain('_portraitProgressFill.backgroundColor = [UIColor colorWithRed:40.0 / 255.0 green:88.0 / 255.0 blue:166.0 / 255.0 alpha:1.0]');
  expect(method('layoutOverlayControls')).toContain('playedTrackColor = portrait ? _portraitProgressFill.backgroundColor : UIColor.whiteColor');
  expect(method('layoutOverlayControls')).toContain('_timeline.minimumTrackTintColor = playedTrackColor');
});
