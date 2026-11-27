/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const source = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/NativeComponents.mm'), 'utf8');
const player = source.slice(source.indexOf('@implementation RCTOrvexVLCPlayer'));
const method = signature => player.slice(player.indexOf(signature)).split(/\n- \(/)[0];
test('edge classification uses existing seek path, center keeps playback toggle', () => {
  const body = method('- (void)handleGestureDoubleTap:');
  expect(body).toContain('OrvexReachableDoubleTap');
  expect(body).toContain('locationInView:_videoView');
  expect(body).toContain('skipBy:direction * 10000');
  expect(body).toContain('[self phoneGestureBlocked]');
  expect(body.match(/togglePlaybackWithRequestedAction/g)).toHaveLength(1);
});
test('observer callbacks reject stale epochs and sample current real output', () => {
  const body = method('- (void)observeValueForKeyPath:');
  expect(body).toContain('OrvexVolumeCallbackCurrent');
  expect(body).toContain('[strongSelf currentOutputVolumePercent]');
  expect(body).not.toContain('newValue * 100.0');
  expect(method('- (void)stopSystemVolumeObservation')).toContain('_volumeObservationEpoch += 1');
  expect(method('- (void)startSystemVolumeObservation')).not.toContain('NSKeyValueObservingOptionInitial');
});
test('fade completion cannot hide a newer HUD and duplicates do not reschedule', () => {
  expect(method('- (void)showVolumeFeedback:')).toContain('OrvexHUDDuplicate');
  expect(method('- (void)fadeVolumeFeedback')).toContain('generation == self->_volumeHUDGeneration');
  expect(method('- (void)hideVolumeFeedback')).toContain('[_volumeFeedbackTimer invalidate]');
});
test('pause, interrupt, bounds and detach restore temporary speed and clear HUD', () => {
  for (const signature of ['- (NSString *)togglePlaybackWithRequestedAction', '- (void)phoneAudioInterrupted:', '- (void)fullscreenLayoutDidChange', '- (void)didMoveToWindow']) {
    const body = method(signature);
    expect(body).toContain('cancelActiveGestureRestoringRate:YES');
    expect(body).toContain('hideVolumeFeedback');
  }
  expect(method('- (void)handleGestureLongPress:')).toContain('_gestureAxis != OrvexGestureAxisUndecided');
});

test('foreground hardware volume HUD remains active when paused as well as playing', () => {
  const allowed = method('- (BOOL)phoneVolumeObservationAllowed');
  expect(allowed).toContain('_player != nil && _player.media != nil');
  expect(allowed).toContain('!_phoneAudioInterrupted');
  expect(allowed).not.toContain('!_phonePauseRequested');
  expect(allowed).not.toContain('_player.isPlaying');
  const obs = method('- (void)observeValueForKeyPath:');
  expect(obs).toContain('strongSelf->_player.media != nil');
  expect(obs).not.toContain('strongSelf->_player.isPlaying');
  const toggle = method('- (NSString *)togglePlaybackWithRequestedAction');
  expect(toggle).toContain('_phonePauseRequested = requestedPause');
  expect(toggle).not.toContain('stopSystemVolumeObservation');
  expect(source).toContain('self->_phonePauseRequested = !playing.boolValue');
  expect(method('- (void)mediaPlayerStateChanged:')).not.toContain('_phonePauseRequested = NO');
});
test('late volume readback after gesture end is not suppressed as a duplicate gesture', () => {
  const body = method('- (void)observeValueForKeyPath:');
  expect(body).toContain('? strongSelf->_volumeRouteFeedbackUntil : strongSelf->_ignoreVolumeFeedbackUntil');
  expect(body).not.toContain('_gestureAxis == OrvexGestureAxisVolume');
});

test('one existing system volume view follows only active foreground fullscreen host', () => {
  const body = method('- (void)ensureSystemVolumeViewAttached');
  expect(body.match(/MPVolumeView alloc/g)).toHaveLength(1);
  expect(body).toContain('BOOL active = [self phoneVolumeObservationAllowed]');
  expect(body).toContain('[self activePlaybackDisplayHost]');
  expect(body).toContain('_systemVolumeView.alpha = active ? 0.00001 : 1.0');
  expect(body).toContain('[_systemVolumeView removeFromSuperview]');
  expect(method('- (void)stopSystemVolumeObservation')).toContain('[_systemVolumeView removeFromSuperview]');
});

test('long-press speed HUD supports horizontal adjustment, downward lock and alternating arrow animation', () => {
  expect(source).toContain('@interface OrvexSpeedBoostHUD : UIView');
  expect(source).toContain('CAKeyframeAnimation');
  expect(source).toContain('UIAccessibilityIsReduceMotionEnabled()');
  expect(source).toContain('@"下滑锁定"');
  const longPress = method('- (void)handleGestureLongPress:');
  expect(longPress).toContain('UIGestureRecognizerStateChanged');
  expect(longPress).toContain('_gestureSpeedLockArmed');
  expect(longPress).toContain('hideSpeedBoostHUD');
  expect(longPress).toContain('emitControlEvent:@"controlRequested"');
  expect(longPress).toContain('scheduleAudioVideoResyncIfNeeded');
  expect(method('- (void)cancelActiveGestureRestoringRate:')).toContain('[self hideSpeedBoostHUD]');
});

test('timeline scrubbing defers VLC seeks and rate changes coalesce A/V resync', () => {
  const resync = method('- (void)scheduleAudioVideoResyncIfNeeded\n');
  expect(resync).toContain('_avResyncGeneration');
  expect(resync).toContain('owner->_resumeManualSubmittedAt != manualSeekAt');
  expect(resync).toContain('player.time = [VLCTime timeWithInt:curMs]');
  const seek = method('- (void)seekToValue:');
  expect(seek).toContain('if (_isSeeking)');
  expect(method('- (void)endSeeking\n')).toContain('[self seekToValue:_timeline]');
  const open = method('- (void)openResolvedURL:');
  expect(open).toContain(':file-caching=300');
  expect(open).toContain(':clock-jitter=0');
});
