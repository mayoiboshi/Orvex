/* eslint-env node, jest */
const {readNativeComponentsSource} = require('../scripts/readNativeSource');
const s = readNativeComponentsSource();
const player = s.slice(s.indexOf('@implementation RCTOrvexVLCPlayer'), s.indexOf('@implementation RCTOrvexEdgeBackView'));
const method = signature => player.slice(player.indexOf(signature)).split(/\n- \(/)[0];
test('double tap uses video safe insets without stealing explicit controls', () => {
  const tap = method('- (void)handleGestureDoubleTap:');
  expect(tap).toContain('_videoView.safeAreaInsets');
  expect(tap).toContain('OrvexReachableDoubleTap');
  expect(tap).toContain('CGRectGetWidth(_videoView.bounds), safe.left, safe.right');
  expect(tap).not.toContain('lockRect');
  expect(tap).not.toContain('_lockGlass.hidden');
  expect(tap).toContain('if (direction == 2) return');
  expect(tap).toContain('skipBy:direction * 10000');
  expect(s).toContain('return hit == self ? nil : hit');
  expect(s).toContain('[_videoView addGestureRecognizer:_gestureDoubleTapRecognizer]');
});
test('phone double toggle owns a separate .9 second badge outside controls', () => {
  const tap = method('- (void)handleGestureDoubleTap:');
  expect(tap).toContain('_tapFeedbackPolicy.begin()');
  expect(tap).toContain('_fullscreenControlsAnimationGeneration += 1');
  expect(tap).toContain('[_controlsContainer.layer removeAllAnimations]');
  expect(tap).toContain('if (phone) [self showTapTransportFeedback:requestedAction]');
  const hud = method('- (void)showTapTransportFeedback:');
  expect(hud).toContain('scheduledTimerWithTimeInterval:0.9');
  expect(hud).toContain('acceptsTimer(sequence)');
  expect(hud).not.toContain('showFullscreenControls');
  expect(method('- (void)layoutTapTransportFeedback')).not.toContain('_controlsContainer');
  expect(method('- (void)cancelActiveGestureRestoringRate:')).not.toContain('_tapFeedback');
});
test('transport callbacks and command preserve hidden controls until explicit interaction', () => {
  expect(method('- (NSString *)togglePlaybackWithRequestedAction')).toContain('stateCallbackMayRevealControls()');
  expect(method('- (void)mediaPlayerStateChanged:')).toContain('[strongSelf processObservedPlaybackState:observedState]');
  const callback = method('- (void)processObservedPlaybackState:');
  expect(callback.match(/stateCallbackMayRevealControls/g)).toHaveLength(2);
  for(const signature of ['- (void)togglePlayback\n','- (void)handleFullscreenVideoTap:', '- (void)handleInlineVideoTap:', '- (void)beginSeeking', '- (void)fullscreenWillResignActive']) {
    expect(method(signature)).toContain('resetTapTransportFeedback');
  }
});

test('transport cleanup belongs only to VLC player, never system tab recycling', () => {
  expect(s.slice(0, s.indexOf('@implementation RCTOrvexVLCPlayer'))).not.toContain('[self resetTapTransportFeedback]');
  expect(method('- (void)prepareForRecycle')).toContain('resetTapTransportFeedback');
});

test('actual overlay buttons and existing gesture precedence remain intact', () => {
  const tap = method('- (void)handleGestureDoubleTap:');
  expect(tap).toContain('if ([self phoneGestureBlocked]) return');
  expect(method('- (void)updateTouchGestureAvailability')).toContain('!_controlsLocked');
  expect(s).toContain('[_inlineTapRecognizer requireGestureRecognizerToFail:_gestureDoubleTapRecognizer]');
  expect(s).toContain('[_fullscreenTapRecognizer requireGestureRecognizerToFail:_gestureDoubleTapRecognizer]');
  expect(method('- (void)buildControls')).toContain('[self addSubview:_controlsContainer]');
  expect(method('- (void)attachFullscreenContent')).toContain('[host addSubview:_controlsContainer]');
  expect(method('- (void)attachFullscreenContent')).toContain('[host addSubview:_videoView]');
  expect(method('- (BOOL)phoneGestureBlocked')).toContain('self.portraitEdgeTransitionActive');
  expect(method('- (BOOL)gestureRecognizer:')).toContain('return panLongPressPair');
  expect(s).toContain('portraitEdgeShouldPrecedeGesture:other');
});
