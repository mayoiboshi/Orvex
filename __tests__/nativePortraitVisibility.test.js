/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const source = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/NativeComponents.mm'), 'utf8');
const player = source.slice(source.indexOf('@implementation RCTOrvexVLCPlayer'), source.indexOf('@implementation RCTOrvexEdgeBackView'));
function method(name) {
  const start = player.indexOf(`- (void)${name}\n`);
  return player.slice(start, player.indexOf('\n- (', start + 10));
}
const setter = method('setPortraitControlsVisible:(BOOL)visible');

// Source-level regressions. Repeated real device reopening and compositor
// rendering remain user QA, not claimed by these structural checks.
test('portrait uses immediate hidden semantics at alpha one without changing playback', () => {
  expect(setter).toContain('if (![self usesPortraitChrome] || _controlsContainer == nil) return');
  expect(setter).toContain('[_controlsContainer.layer removeAllAnimations]');
  expect(setter).toContain('[UIView performWithoutAnimation:');
  expect(setter).toContain('self->_controlsContainer.alpha = 1');
  expect(setter).toContain('self->_controlsContainer.hidden = !visible');
  expect(setter).toContain('self->_controlsContainer.userInteractionEnabled = visible');
  expect(setter).toContain('self->_controlsContainer.accessibilityElementsHidden = !visible');
  expect(setter).not.toMatch(/animateWithDuration|dispatch_after|NSTimer|\[_player (?:play|pause|stop)\]|openRelativePath|_sessionId\s*=/);
});

test('first show and retained reopen reuse the same bounded setter and timer', () => {
  const show = method('showInlineControlsAndScheduleHide');
  expect(show).toContain('if ([self usesPortraitChrome]) {\n    [self setPortraitControlsVisible:YES];\n  } else {');
  expect(show).toContain('scheduledTimerWithTimeInterval:3.0');
  expect(show).toContain('!_portraitSettingsOpen && _controlPopover == nil && _episodePickerOverlay == nil');
  expect(setter).toContain('BOOL changed = _controlsContainer.hidden == visible');
  expect(setter).toContain('if (changed) OrvexInvalidateManagedGlassDescendants(self->_controlsContainer)');
  expect(setter).toContain('OrvexRefreshManagedGlassDescendants(_controlsContainer)');
  expect(setter.indexOf('[self layoutOverlayControls]')).toBeLessThan(setter.indexOf('OrvexRefreshManagedGlassDescendants(_controlsContainer)'));
});

test('single tap and auto-hide use hidden while paused, seeking and modal guards survive', () => {
  const tap = method('handleInlineVideoTap:(UITapGestureRecognizer *)recognizer');
  expect(tap).toContain('[self usesPortraitChrome] ? _controlsContainer.hidden : _controlsContainer.alpha < 0.05');
  expect(tap).toContain('[self usesPortraitChrome] && (!_player.isPlaying || _isSeeking)');
  expect(tap).toContain('_episodePickerOverlay != nil || _controlPopover != nil || _portraitSettingsOpen');
  expect(tap).toContain('[self setPortraitControlsVisible:NO]');
  const hide = method('hideInlineControlsIfPlaying');
  expect(hide).toContain('_controlPopover != nil || _portraitSettingsOpen || _episodePickerOverlay != nil');
  expect(hide).toContain('!_player.isPlaying || _isSeeking');
  expect(hide).toContain('[self setPortraitControlsVisible:NO];\n    return;');
});

test('center double tap preserves portrait visibility and independent pause/play policy', () => {
  const doubleTap = method('handleGestureDoubleTap:(UITapGestureRecognizer *)recognizer');
  expect(doubleTap).toContain('_tapFeedbackPolicy.begin()');
  expect(doubleTap).toContain('[self setPortraitControlsVisible:!_controlsContainer.hidden]');
  expect(doubleTap).toContain('[self togglePlaybackWithRequestedAction]');
  expect(doubleTap).toContain('[self showTapTransportFeedback:requestedAction]');
  expect(method('updatePortraitPersistentChrome')).toContain('!visible || !_controlsContainer.hidden || _player.media == nil');
});

test('fullscreen keeps its fades and mode boundaries clear inherited portrait hidden state', () => {
  expect(method('showFullscreenControlsAndScheduleHide')).toContain('[UIView animateWithDuration:0.2');
  expect(method('attachFullscreenContent')).toContain('if (_controlsContainer.superview == self)');
  expect(method('hideFullscreenControlsIfPlaying')).toContain('[UIView animateWithDuration:0.25');
  expect(method('handleFullscreenVideoTap:(UITapGestureRecognizer *)recognizer')).toContain('_controlsContainer.alpha < 0.05');
  for (const name of ['attachFullscreenContent', 'restoreContentToHost']) {
    const body = method(name);
    expect(body).toContain('[_controlsContainer.layer removeAllAnimations]');
    expect(body).toContain('self->_controlsContainer.hidden = NO');
    expect(body).toContain('self->_controlsContainer.alpha = 1');
  }
});

test('diagnostic settled snapshots are synchronous and only on meaningful portrait changes', () => {
  expect(setter).toContain('if (changed) {\n    OrvexTraceManagedGlassDescendants(_controlsContainer, OrvexGlassTraceControlsSettled, nullptr)');
  expect(setter).not.toMatch(/dispatch_async|completion:/);
  // Test49 scopes retained-route hidden semantics separately; controls stay immediate.
});

test('portrait to nonportrait inline restores hidden before the original fade', () => {
  const show = method('showInlineControlsAndScheduleHide');
  const nonportrait = show.slice(show.indexOf('  } else {'));
  expect(nonportrait).toContain('_controlsContainer.hidden = NO');
  expect(nonportrait.indexOf('_controlsContainer.hidden = NO')).toBeLessThan(nonportrait.indexOf('[UIView animateWithDuration:0.2'));
  expect(nonportrait).toContain('_controlsContainer.userInteractionEnabled = YES');
  expect(nonportrait).toContain('_controlsContainer.accessibilityElementsHidden = NO');
  expect(method('showFullscreenControlsAndScheduleHide')).toContain('[UIView animateWithDuration:0.2');
});
