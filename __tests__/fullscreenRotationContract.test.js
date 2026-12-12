/* eslint-env node, jest */
const {readNativeComponentsSource} = require('../scripts/readNativeSource');
const source = readNativeComponentsSource();
const entry = source.slice(source.indexOf('- (void)enterFullscreen\n'), source.indexOf('- (void)attachFullscreenContent\n'));
const exit = source.slice(source.indexOf('- (void)exitFullscreenAnimated:'), source.indexOf('- (void)requestLandscapeForScene:'));
// Source contracts, not proof of UIKit timing, native video continuity or device UX.
test('portrait-origin phone chooses destination orientation before live presentation', () => {
  expect(entry).toContain('UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone');
  expect(entry).toContain('_orientationBeforeFullscreen == UIInterfaceOrientationPortrait');
  expect(entry).toContain('orientationMask = UIInterfaceOrientationMaskLandscape');
  expect(entry.indexOf('if (_portraitFullscreenTransition) [self attachFullscreenContent]')).toBeLessThan(entry.indexOf('[presenter presentViewController:'));
  expect(entry).toContain('!UIInterfaceOrientationIsLandscape(scene.effectiveGeometry.interfaceOrientation)');
  expect(entry).not.toContain('orientationMask = UIInterfaceOrientationMaskAllButUpsideDown');
});
test('exit waits covered for UIKit rotation, with bounded error/disconnect recovery', () => {
  expect(exit).toContain('controller.rotationCompletion = ^{');
  expect(exit).toContain('scene.effectiveGeometry.interfaceOrientation == UIInterfaceOrientationPortrait) completeRotation()');
  expect(source).toContain('if (weakSelf.rotationCompletion) weakSelf.rotationCompletion()');
  expect(exit).toContain('if (completed) return');
  expect(exit).toContain('strongSelf->_fullscreenController != controller');
  expect(exit).toContain('errorHandler:^(NSError *error) {\n        completeRotation()');
  expect(exit).toContain('dispatch_get_main_queue(), completeRotation');
  expect(exit).toContain('[UIView performWithoutAnimation:');
  expect(exit).toContain('controller.rotationCompletion = nil');
});
test('transition does not replace drawable, media, time or playback session', () => {
  expect(entry + exit).not.toMatch(/_player\.(drawable|media|time|position)\s*=(?!=)|\[_player (?:stop|play|pause)\]|createPlayerForCurrentSession|releaseCurrentMedia/);
  expect(entry).toContain('strongSelf->_fullscreenController != fullscreenController');
});

test('portrait exit reveals mounted detail with the same live video, without changing entry', () => {
  expect(exit).toContain('UIView *cover = [[UIView alloc] initWithFrame:window.bounds]');
  expect(exit).toContain('[window addSubview:cover]');
  expect(exit).toContain('[cover addSubview:video]');
  expect(exit).toContain('[owner convertRect:owner.bounds toView:cover]');
  expect(exit).toContain('owner.window == window');
  expect(exit).toContain('cover.backgroundColor = UIColor.clearColor');
  expect(exit).toContain('[cover removeFromSuperview]');
  expect(exit).toContain('!UIAccessibilityIsReduceMotionEnabled()');
  expect(exit).not.toMatch(/snapshotView|drawViewHierarchy|transitioningDelegate|UIModalPresentationOverFullScreen/);
  expect(entry).not.toMatch(/UIView \*cover|ExitAnimator|transitioningDelegate/);
});

test('exit projects a fixed drawable uniformly and safely fades fill or unknown geometry', () => {
  expect(exit).not.toContain('video.frame = target');
  expect(exit).toContain('AVMakeRectWithAspectRatioInsideRect(mediaSize, video.bounds)');
  expect(exit).toContain('AVMakeRectWithAspectRatioInsideRect(mediaSize, target)');
  expect(exit).toContain('projection.clipsToBounds = YES');
  expect(exit).toContain('CGAffineTransformMakeScale(uniformScale, uniformScale)');
  expect(exit).toContain('[owner->_currentFit isEqualToString:@"full"]');
  expect(exit).toContain('std::isfinite(mediaSize.width)');
  expect(exit).toContain('cover.alpha = 0');
  expect(exit).toContain('[owner applyFit:@"fill" requestId:nil]');
  const animation = exit.slice(exit.indexOf('projection.center ='), exit.indexOf('// Atomically reparent'));
  expect(animation).not.toMatch(/video\.(frame|bounds|transform)\s*=/);
});

test('iPad fullscreen enter and exit reparent live video without animated black gap', () => {
  expect(entry).toContain('BOOL padFullscreenTransition = (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad);');
  expect(entry).toContain('else if (padFullscreenTransition) [self attachFullscreenContent];');
  expect(entry).toContain('animated:!padFullscreenTransition');
  expect(entry).toContain('if (!padFullscreenTransition &&');
  expect(exit).toContain('} else if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {');
  expect(exit.slice(exit.indexOf('UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad'))).toContain('[self restoreContentToHost];\n        [controller dismissViewControllerAnimated:NO completion:finishExit];');
});
