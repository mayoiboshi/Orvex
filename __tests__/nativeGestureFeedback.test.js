/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const source = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/NativeComponents.mm'), 'utf8');
const implementation = source.slice(source.indexOf('@implementation RCTOrvexVLCPlayer'));
const method = signature => implementation.slice(implementation.indexOf(signature)).split(/\n- \(/)[0];

// Source contracts only: actual VLC state timing and UIKit appearance need device review.
test('double tap uses the one toggle command decision, not asynchronous state readback', () => {
  const tap = method('- (void)handleGestureDoubleTap:');
  expect(tap).toContain('NSString *requestedAction = [self togglePlaybackWithRequestedAction]');
  expect(tap).toContain('[self showGestureFeedback:requestedAction persistent:NO]');
  expect(tap).not.toContain('_player.isPlaying');
  expect(tap.match(/togglePlaybackWithRequestedAction/g)).toHaveLength(1);
  const toggle = method('- (NSString *)togglePlaybackWithRequestedAction\n');
  expect(toggle.match(/_player.isPlaying/g)).toHaveLength(1);
  expect(toggle).toMatch(/if \(requestedPause\) \{[\s\S]*?\[_player pause\];\s*requestedAction = @"暂停"/);
  expect(toggle).toMatch(/else if \(_player.media != nil\) \{\s*\[_player play\];\s*requestedAction = @"播放"/);
  expect(toggle.match(/\[_player (?:play|pause)\]/g)).toHaveLength(2);
  expect(method('- (void)togglePlayback\n')).toContain('[self togglePlaybackWithRequestedAction]');
});

test('feedback badge measures content and recenters after both text and bounds changes', () => {
  const layout = method('- (void)layoutGestureFeedback\n');
  expect(layout).toContain('sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)');
  expect(layout).toContain('MAX(0, MIN(280, w - 24))');
  expect(layout).toContain('ceil(content.width) + 24');
  expect(layout).toContain('MAX(32, ceil(content.height) + 12)');
  expect(layout).toContain('CGRectMake((w - width) / 2, (h - height) / 2, width, height)');
  const show = method('- (void)showGestureFeedback:');
  expect(show.indexOf('[self layoutGestureFeedback]')).toBeGreaterThan(show.indexOf('_gestureFeedbackLabel.text = text'));
  expect(method('- (void)layoutOverlayControls\n')).toContain('[self layoutGestureFeedback]');
  expect(source).toContain('_gestureFeedbackLabel.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightMedium]');
  expect(source).toContain('_gestureFeedbackLabel.minimumScaleFactor = 0.75');
  expect(source).not.toContain('center - 130), MAX(56, h / 2 - 22), MIN(260');
  expect(source).toContain('@"%02ld:%02ld / %02ld:%02ld"');
});
