/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const source = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/NativeComponents.mm'), 'utf8');
const implementation = source.slice(source.indexOf('@implementation RCTOrvexVLCPlayer'));
const method = signature => implementation.slice(implementation.indexOf(signature)).split(/\n- \(/)[0];
// Static contracts: not real UIKit touch or media-playback tests.
test('episode opening and dismissal do not command transport; same card only dismisses', () => {
  for (const name of ['showEpisodePicker', 'closeEpisodePickerOverlay']) {
    const body = method(`- (void)${name}\n`);
    expect(body).not.toMatch(/\[_player (?:play|pause|stop|setTime)/);
  }
  const selected = method('- (void)episodePickerItemSelectedAtIndex:');
  expect(selected).toMatch(/if \(index == _episodeQueueCurrentIndex\) \{\s*\[self closeEpisodePickerOverlay\];\s*return;/);
  for (const guard of ['_episodePickerViewGeneration != _viewGeneration', '_episodePickerSessionId isEqualToString:_sessionId', 'index >= (NSInteger)_episodeQueueItems.count']) expect(selected).toContain(guard);
});
test('picker keeps actual thumbnail cache identity and late-result guards', () => {
  for (const token of ['requestMediaId:mediaId relativePath:relativePath', 'fileIdentity:[item[@"fileIdentity"]', 'strongSelf->_episodePickerRevision != capturedRevision', 'strongCell.representedMediaId isEqualToString:mediaId', 'UICollectionViewScrollPositionLeft']) expect(source).toContain(token);
  expect(source).toContain('episodeLabel:[item[@"episodeLabel"]');
  expect(source).toContain('_episodeLabel.text = episodeLabel');
});
test('all player overlay buttons use unified flat icons with soft shadow while popovers keep glass', () => {
  const update = method('- (void)updateControlGlass:');
  expect(update).toContain('glass.effect = nil;');
  expect(update).toContain('glass.backgroundColor = UIColor.clearColor;');
  expect(update).toContain('glass.clipsToBounds = NO;');
  expect(update).toContain('subview.layer.shadowOpacity = 0.65;');
  expect(update).not.toContain('setRegularGlassEnabled:YES');
  expect(source).toContain('overlayButton:@"选集" symbol:@"list.bullet"');
  expect(method('- (UIVisualEffectView *)overlayButton:')).toContain('[button setTitle:nil');
});
