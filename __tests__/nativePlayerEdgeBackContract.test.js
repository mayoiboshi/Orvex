/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const source = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/NativeComponents.mm'), 'utf8');
const playerStart = source.indexOf('@implementation RCTOrvexVLCPlayer');
const method = name => source.slice(source.indexOf(`- (${name === 'portraitEdgeCloseIdentity' ? 'NSString *' : name === 'portraitEdgeShouldPrecedeGesture:' ? 'BOOL' : 'void'})${name}`, playerStart)).split(/\n- \(/)[0];
const edge = source.slice(source.indexOf('@interface RCTOrvexEdgeBackView'));
// Native wiring/safety only. Physical edge-vs-seek arbitration requires device QA.
test('player edge closes using the same fresh VLC checkpoint action as back button', () => {
  expect(method('requestPortraitEdgeCloseWithIdentity:')).toContain('[self requestPortraitClose]');
  expect(method('requestPortraitClose')).toContain('emitControlEvent:@"portraitActionRequested"');
  expect(method('requestPortraitClose')).toContain('value:@"close"');
  expect(edge).toContain('if(strongSelf->_edgeBackPlayerClose)');
});
test('begin/end bind original player instance and session generation, not a replacement', () => {
  expect(method('portraitEdgeCloseIdentity')).toContain('_viewGeneration,_sessionId');
  expect(method('requestPortraitEdgeCloseWithIdentity:')).toContain('![current isEqual:identity]');
  expect(edge).toContain('_edgeBackBeganPlayer=_edgeBackPlayerClose?[self uniqueEdgePlayer]:nil');
  expect(edge).toContain('RCTOrvexVLCPlayer *player=_edgeBackBeganPlayer');
  expect(edge).toContain('players.count==1?players.firstObject:nil');
  expect(edge).toContain('player.window==self.window');
});
test('native rejects empty, hidden, fullscreen transitions and every settings layer', () => {
  const identity=method('portraitEdgeCloseIdentity');
  for (const token of ['usesPortraitChrome', '!_playerVisible', '_player.media==nil', '_sessionId.length==0', '_isFullscreen', '_isExitingFullscreen', '_fullscreenController!=nil', '_portraitSettingsOpen', '_controlPopover!=nil', '_episodePickerOverlay!=nil', '_isSeeking']) expect(identity).toContain(token);
});
test('only the actual scoped video pan waits for native edge recognition', () => {
  expect(method('portraitEdgeShouldPrecedeGesture:')).toContain('gesture==_gesturePanRecognizer');
  expect(edge).toContain('![other.view isDescendantOfView:self]');
  expect(edge).toContain('portraitEdgeShouldPrecedeGesture:other');
  expect(edge).toContain('velocity.x>0 && fabs(velocity.x)>fabs(velocity.y)');
  expect(edge).not.toContain('[self.window addGestureRecognizer');
});

// These checks inspect production Objective-C++ control flow; no UIKit is executed.
const edgeMethod = name => {
  const start = edge.indexOf(`)${name}`);
  expect(start).toBeGreaterThanOrEqual(0);
  return edge.slice(start).split(/\n- \(/)[0];
};
test('drag changes only native transforms in a stable parent coordinate system', () => {
  const handle = edgeMethod('handleEdgeBack');
  const changed = handle.split('if(gesture.state==UIGestureRecognizerStateChanged)')[1].split('if(gesture.state==')[0];
  expect(handle).toContain('translationInView:_edgeCoordinateView');
  expect(changed).toContain('[self applyEdgeProgress:progress]');
  expect(changed).not.toMatch(/requestPortrait|onBackRequest|emitControlEvent|pause|stop/);
  const progress = edgeMethod('applyEdgeProgress');
  expect(progress).toContain('self.transform=CGAffineTransformTranslate');
  expect(progress).toContain('_edgeBackdrop.transform=CGAffineTransformTranslate');
  expect(progress).toContain('UIAccessibilityIsReduceMotionEnabled()');
  expect(edgeMethod('beginInteractiveEdge')).toContain('backdrop.superview!=self.superview');
});
test('animation completion checks epoch, current transaction and endpoint before one close', () => {
  const settle = edgeMethod('settleInteractiveEdge');
  expect(settle).toContain('if(_edgePhase!=1) return');
  expect(settle).toContain('_edgePhase=2; _edgeBackCommitted=YES');
  expect(settle).toContain('addCompletion:');
  expect(settle).toContain('_edgeAnimationEpoch!=epoch');
  expect(settle).toContain('!finish || position!=UIViewAnimatingPositionEnd || ![strongSelf edgeTransactionValid]');
  expect(settle.match(/requestPortraitEdgeCloseWithIdentity:/g)).toHaveLength(1);
  expect(settle.indexOf('requestPortraitEdgeCloseWithIdentity:')).toBeGreaterThan(settle.indexOf('addCompletion:'));
  const valid = edgeMethod('edgeTransactionValid');
  for (const token of ['_edgeBackEnabled && _edgeBackdropNativeId.length>0', '_edgeBackBeganRevision==_edgeBackRevision', '[_edgeBackBeganRoute isEqual:_edgeBackRoute]', '_edgeBackBeganWindow==window', 'CGSizeEqualToSize', 'RCTOrvexVLCPlayer *player=_edgeBackBeganPlayer', 'portraitEdgeCloseIdentity']) expect(valid).toContain(token);
});
test('cancellation and invalidation restore views without pausing or closing the session', () => {
  const restore = edgeMethod('restoreEdgePresentation');
  for (const token of ['_edgeAnimationEpoch++', 'stopAnimation:YES', 'self.transform=_edgeOriginalTransform', '_edgeBackdrop.transform=_edgeBackdropTransform', '_edgeBackdrop.alpha=_edgeBackdropAlpha', 'portraitEdgeTransitionActive=NO']) expect(restore).toContain(token);
  expect(restore).not.toMatch(/requestPortrait|emitControlEvent|\b(?:pause|play|stop)\]/);
  expect(edgeMethod('handleEdgeBack')).toContain('[self settleInteractiveEdge:NO]');
  expect(edgeMethod('edgeApplicationInactive')).toContain('restoreEdgePresentation');
  expect(edgeMethod('prepareForRecycle')).toContain('restoreEdgePresentation');
  expect(edgeMethod('edgeWatchTick')).toContain('![self edgeTransactionValid]');
  expect(edgeMethod('edgeWatchTick')).not.toContain('requestPortrait');
});
test('active interaction blocks ordinary close and fullscreen entry', () => {
  expect(method('requestPortraitClose')).toContain('self.portraitEdgeTransitionActive');
  expect(source).toContain('self.portraitEdgeTransitionActive || _isFullscreen || _player.media == nil');
  expect(edgeMethod('beginInteractiveEdge')).toContain('portraitEdgeTransitionActive=YES');
});
