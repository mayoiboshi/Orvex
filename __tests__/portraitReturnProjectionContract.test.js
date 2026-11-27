/* eslint-env node, jest */
const {readNativeComponentsSource, readNativeFile} = require('../scripts/readNativeSource');
const source = readNativeComponentsSource();
const controlsMm = readNativeFile('Player/RCTOrvexVLCPlayer+ControlsAndPresentation.mm');
const capture = source.slice(source.indexOf('@implementation OrvexPortraitReturnProjection'), source.indexOf('@implementation OrvexFullscreenViewController'));
const projected = controlsMm.slice(controlsMm.indexOf('- (BOOL)beginProjectedPortraitReturn:'), controlsMm.indexOf('- (void)exitFullscreenAnimated:'));
const entry = source.slice(source.indexOf('- (void)enterFullscreen\n'), source.indexOf('- (void)attachFullscreenContent\n'));
const exit = source.slice(source.indexOf('- (void)exitFullscreenAnimated:'), source.indexOf('- (void)requestLandscapeForScene:'));
// Source-only safety contracts. Device compositing/timing/audio remain separate QA.
test('projection captures only attached below-stage player surface before normal entry', () => {
  expect(entry.indexOf('[OrvexPortraitReturnProjection capturePlayer:self]')).toBeLessThan(entry.indexOf('[self attachFullscreenContent]'));
  expect(entry).toContain('UIModalPresentationFullScreen');
  expect(entry).not.toContain('UIModalPresentationOverFullScreen');
  expect(capture).toContain('CGRectContainsRect(scrollInWindow,stage)');
  expect(capture).toContain('CGRectGetMaxY(stageInSurface)');
  expect(capture).toContain('resizableSnapshotViewFromRect:crop afterScreenUpdates:YES');
  expect(capture).toContain('scroll.dragging||scroll.tracking||scroll.decelerating');
  expect(capture).not.toMatch(/writeTo|UIImagePNGRepresentation|UIImageJPEGRepresentation|UIGraphics|NSURL|NSLog/);
});
test('snapshot guards committed semantic content, image replacement, source and original landing', () => {
  expect(capture).toContain('self.revision isEqual:OrvexProjectionRevision(self.surface)');
  expect(capture).toContain('current.count!=self.imageCount||self.images.count!=self.imageCount');
  expect(capture).toContain('[current objectForKey:view]!=[self.images objectForKey:view]');
  expect(capture).toContain('player!=self.playerHost');
  expect(capture).toContain('scroll.contentOffset.y,self.offset.y');
  expect(capture).toContain('UIEdgeInsetsEqualToEdgeInsets(scroll.adjustedContentInset,self.adjustedInsets)');
  expect(projected).toContain('owner->_viewGeneration==generation');
  expect(projected).toContain('[owner->_sessionId isEqual:session]');
  expect(projected).toContain('owner->_portraitReturnAttempt==attempt');
  expect(projected).toContain('owner->_player.drawable==video');
});
test('one existing coordinator animates fixed drawable wrapper then checks real landing', () => {
  expect(projected).toContain('controller.portraitReturnRotation=');
  expect(projected).toContain('animateAlongsideTransition:');
  expect(projected).toContain('projection.transform=CGAffineTransformMakeScale(scale,scale)');
  expect(projected).toContain('[window addSubview:cover]');
  expect(projected).toContain('[source landingMatchesPlayer:owner]');
  expect(projected).toContain('[source landingMatchesPlayer:live]');
  expect(projected).not.toMatch(/_player\.(drawable|media|time|position)\s*=(?!=)|\[_player (?:stop|play|pause)\]|setContentOffset/);
});
test('deadline and lifecycle remove projection without dismissing active rotation', () => {
  expect(projected).toContain('1.5*NSEC_PER_SEC');
  expect(projected).toContain('!rotating&&!weakController.transitionCoordinator');
  expect(projected).toContain('if(finished) return;');
  expect(projected).toContain('dispose();');
  expect(projected).toContain('[owner attachFullscreenContent]');
  expect(exit).toContain('if(_portraitReturnAwaitingUIKit)');
  for (const name of ['fullscreenWillResignActive', 'releaseCurrentMedia', 'prepareForRecycle']) {
    const body = source.slice(source.indexOf(`- (void)${name}`, source.indexOf('@implementation RCTOrvexVLCPlayer'))).split(/\n- \(/)[0];
    expect(body).toContain('[self discardPortraitReturnProjection];');
  }
  expect(source).toContain('[_portraitReturnCover removeFromSuperview]');
  expect(exit).toContain('strongSelf->_viewGeneration==exitGeneration');
});

test('projection lifecycle hooks belong only to the VLC component', () => {
  const beforePlayer = source.slice(0, source.indexOf('@implementation RCTOrvexVLCPlayer'));
  expect(beforePlayer).not.toContain('[self discardPortraitReturnProjection]');
});

test('recycle has deferred owner-independent dismissal instead of retry-only waiting', () => {
  expect(exit).toContain('if(!animated && !notify)');
  expect(exit).toContain('if(disposed || abandoned.transitionCoordinator) return');
  expect(exit).toContain('[abandoned dismissViewControllerAnimated:NO');
  expect(exit).toContain('owner->_fullscreenController==abandoned');
  const recycle = source.slice(source.indexOf('- (void)prepareForRecycle', source.indexOf('@implementation RCTOrvexVLCPlayer')));
  expect(recycle.indexOf('if(_portraitReturnAwaitingUIKit && _videoView.superview!=self) [self restoreContentToHost]')).toBeLessThan(recycle.indexOf('_viewGeneration += 1'));
});

test('source switch rescues old projection before generation mutation', () => {
  const open = source.slice(source.indexOf('- (void)openRelativePath:'), source.indexOf('- (void)emit', source.indexOf('- (void)openRelativePath:')));
  expect(open.indexOf('[self discardPortraitReturnProjection]')).toBeGreaterThan(-1);
  expect(open.indexOf('[self discardPortraitReturnProjection]')).toBeLessThan(open.indexOf('_viewGeneration += 1'));
});
