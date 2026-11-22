/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const source = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/NativeComponents.mm'), 'utf8');
const player = source.slice(source.indexOf('@implementation RCTOrvexVLCPlayer'));
const method = name => player.slice(player.indexOf(name)).split(/\n- \(/)[0];
test('brightness and volume resolve the actual foreground playback host, never arbitrary windows', () => {
  const host = method('- (UIView *)activePlaybackDisplayHost');
  expect(host).toContain('_isFullscreen && !_isExitingFullscreen');
  expect(host).toContain('_fullscreenController.view : self');
  expect(host).toContain('!_playerVisible');
  expect(host).toContain('!scene || scene.activationState != UISceneActivationStateForegroundActive');
  expect(host).not.toContain('connectedScenes');
  expect(method('- (UIScreen *)currentDisplayScreen')).toContain('screen == UIScreen.mainScreen ? screen : nil');
  expect(method('- (void)ensureSystemVolumeViewAttached')).toContain('[self activePlaybackDisplayHost]');
  expect(method('- (BOOL)phoneVolumeObservationAllowed')).toContain('[self activePlaybackDisplayHost] != nil');
});
test('left pan reaches actual brightness setter and displays readback rather than a synthetic percent', () => {
  const pan = method('- (void)handleGesturePan:');
  expect(pan).toContain('_gestureStartPoint.x < width / 2.0');
  expect(pan).toContain('if (![self setDisplayBrightnessPercent:target]) return');
  expect(pan).toContain('_gestureCurrentLevel = screen.brightness * 100.0');
});
test('phone volume and transport badges share a center anchor without changing timer durations', () => {
  expect(method('- (void)layoutVolumeFeedback')).toContain('[self centeredFeedbackFrameInHost:host width:width height:38]');
  expect(method('- (void)layoutTapTransportFeedback')).toContain('[self centeredFeedbackFrameInHost:host width:width height:40]');
  expect(method('- (void)showVolumeFeedback:')).toContain('scheduledTimerWithTimeInterval:1.1');
  expect(method('- (void)showTapTransportFeedback:')).toContain('scheduledTimerWithTimeInterval:0.9');
});

test('paused temporary volume mounting is removed on terminal and interrupted gesture teardown', () => {
  for (const name of ['- (void)handleGesturePan:', '- (void)cancelActiveGestureRestoringRate:']) {
    const body = method(name);
    expect(body).toContain('UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && ![self phoneVolumeObservationAllowed]');
    expect(body).toContain('[_systemVolumeView removeFromSuperview]');
  }
  const pan = method('- (void)handleGesturePan:');
  expect(pan.indexOf('[_systemVolumeView removeFromSuperview]')).toBeGreaterThan(pan.indexOf('UIGestureRecognizerStateCancelled'));
});

test('inline relayout leaves volume/brightness feedback above video, but below popovers', () => {
  const layout = method('- (void)layoutSubviews');
  const finalHUD = layout.lastIndexOf('[self layoutVolumeFeedback]');
  expect(finalHUD).toBeGreaterThan(layout.indexOf('[self bringSubviewToFront:_videoView]'));
  expect(finalHUD).toBeGreaterThan(layout.indexOf('[self bringSubviewToFront:_controlsContainer]'));
  expect(finalHUD).toBeGreaterThan(layout.indexOf('[self bringSubviewToFront:_portraitProgressTrack]'));
  expect(finalHUD).toBeGreaterThan(layout.indexOf('[self layoutOverlayControls]'));
  expect(layout.lastIndexOf('[self bringSubviewToFront:_controlPopover]')).toBeGreaterThan(finalHUD);
  expect(layout).toContain('if (_isFullscreen) [self layoutVolumeFeedback];');
  expect(layout).toContain('if (!_isFullscreen) {');
  const hud = method('- (void)layoutVolumeFeedback');
  expect(hud).toContain('[host bringSubviewToFront:_volumeFeedbackLabel]');
  expect(hud).toContain('_fullscreenController.view : self');
  expect(hud).toContain('centeredFeedbackFrameInHost:host');
  expect(layout).not.toContain('zPosition');
});
