const fs = require('fs');
const {readNativeComponentsSource, readNativeFile} = require('../scripts/readNativeSource');
const source = readNativeComponentsSource();
const commonMm = readNativeFile('Native/OrvexNativeCommon.mm');
const subtitlePanelMm = readNativeFile('Player/RCTOrvexVLCPlayer+SubtitlePanel.mm');
const playerImpl = source.slice(source.indexOf('@implementation RCTOrvexVLCPlayer'));
const method = name => playerImpl.slice(playerImpl.indexOf(name)).split(/\n- \(/)[0];
test('resolved media has stable per-file revision key and no dependency on progress writes', () => {
  const open = method('- (void)openResolvedURL:');
  for (const value of ['mediaId', 'sourceFileIdentity', 'NSURLFileSizeKey', 'NSURLContentModificationDateKey', 'OrvexSubtitleMemoryRead']) expect(open).toContain(value);
  expect(open).toContain('_subtitleRestorePending = YES');
  expect(open).not.toContain('savePlayback');
  const release = method('- (void)releaseCurrentMedia\n');
  expect(release).toContain('_subtitleMemoryKey = nil');
  expect(release).not.toContain('OrvexSubtitleMemoryWrite');
});
test('intrinsic inventory waits for actual parse Done and excludes injected active tracks', () => {
  const inventory = method('- (void)refreshEmbeddedSubtitleInventory');
  expect(inventory).toContain('![self subtitleInventoryParseCompleted]');
  expect(method('- (BOOL)subtitleInventoryParseCompleted')).toContain('_player.media.parsedStatus == VLCMediaParsedStatusDone');
  expect(inventory).toContain('_player.media.tracksInformation');
  expect(inventory).toContain('VLCMediaTracksInformationTypeText');
  expect(inventory).toContain('trackID.intValue < 0');
  expect(inventory).toContain('index == NSNotFound) return');
  expect(inventory).toContain('_subtitleInventoryResolved = YES');
  expect(method('- (BOOL)subtitleExternalActionsAllowed')).toContain('_subtitleInventoryResolved');
  expect(method('- (BOOL)subtitleExternalActionsAllowed')).not.toContain('_embeddedSubtitleTracks.count == 0');
  for (const entry of ['- (void)loadDirectorySubtitle:', '- (void)scanSubtitleDirectory\n', '- (void)pickExternalSubtitleForRequestId:', '- (void)importExternalSubtitleAtURL:(NSURL *)url directoryScope:']) expect(method(entry)).toContain('subtitleExternalActionsAllowed');
});
test('all external paths confirm actual selected unique new track before persisting', () => {
  const add = method('- (void)importExternalSubtitleAtURL:(NSURL *)url directoryScope:');
  expect(add).toContain('enforce:NO');
  expect(add).toContain('intent == strongSelf->_subtitleIntentRevision');
  expect(add).toContain('[requestId isEqualToString:strongSelf->_pendingSubtitleRequestId]');
  expect(add).toContain('[strongSelf confirmDirectorySubtitle:requestId');
  const confirm = method('- (void)confirmDirectorySubtitle:');
  expect(confirm).toContain('preauthorized:YES');
  expect(confirm).toContain('newTracks.count == 1 && actual == newTracks.firstObject.intValue');
  expect(confirm.indexOf('[self rememberSubtitleTrack:actual]')).toBeGreaterThan(confirm.indexOf('newTracks.count == 1 && actual'));
  expect(confirm).toContain('_pendingSubtitleRemember && !_pendingSubtitleRestore');
  expect(method('- (void)cancelPendingExternalSubtitlePicker\n')).toContain('if (_pendingSubtitleRegistered) _subtitleDirectoryQuarantined = YES');
});
test('only explicit successes are saved and reset follows successful native apply', () => {
  const control = method('- (void)applyControlCommand:');
  // Method name may evolve, inspect exact guarded command implementation below.
  const pos = source.indexOf('if (!audio && automatic) {');
  expect(pos).toBeGreaterThan(source.indexOf('if (self->_player.currentVideoSubTitleIndex != requested)'));
  expect(source.slice(pos, pos + 1500)).toContain('@"kind":@"default"');
  expect(source.slice(pos, pos + 1500)).toContain('if (!audio && !automatic)');
  expect(method('- (void)loadDirectorySubtitle:')).toContain('if (automatic) { _player.currentVideoSubTitleIndex = loaded.intValue; [self emitTrackSnapshot]; return; }');
  expect(method('- (void)restoreRememberedSubtitleIfReady')).toContain('OrvexSubtitleRestoreChoice');
  expect(method('- (void)restoreRememberedSubtitleIfReady')).not.toContain('OrvexSubtitleMemoryWrite');
  expect(control).not.toContain('rememberSubtitleTrack:default');
});
test('embedded source allows external routes alongside direct embedded rows and dual subtitle slots', () => {
  const panel = subtitlePanelMm.slice(subtitlePanelMm.indexOf('@implementation RCTOrvexVLCPlayer (SubtitlePanel)'));
  expect(panel).toContain('[pageId isEqual:@"local"] ? [self subtitleExternalActionsAllowed]');
  expect(panel).toContain('for (NSDictionary *track in _embeddedSubtitleTracks ?: @[])');
  expect(panel).toContain('@"track": trackId');
  expect(panel).toContain('字幕开关');
  expect(panel).toContain('toggleCurrentSlotSubtitleEnabled');
  const auth = method('- (BOOL)modernSubtitleTokenAuthorized:');
  expect(auth).toContain('NSDictionary *trackedFile = _subtitleTrackFiles[token];');
  expect(auth).toContain('verifiedSubtitleTokenForCopiedURL:copied');
  const tracksAdapter = fs.readFileSync('ios/OrvexRN/OrvexModernProductionTracks.mm', 'utf8');
  expect(tracksAdapter).toContain('selectTextTracks:');
  expect(tracksAdapter).toContain('deselectAllTextTracks');
});
test('softer foregrounds stay Clear-only and preserve system high contrast', () => {
  const palette = commonMm.slice(commonMm.indexOf('UIColor *OrvexSubtitleForeground('), commonMm.indexOf('NSURL *OrvexURLForRelativePath('));
  expect(palette).toContain('UIUserInterfaceStyleDark');
  expect(palette).toContain('UIAccessibilityContrastHigh');
  expect(palette).toContain('191.0 : 230.0');
  expect(palette).toContain('alpha:1');
  expect(palette).toContain('resolvedColorWithTraitCollection');
});

test('save failure and unstable identities remain visible after playback success', () => {
  const remember = method('- (BOOL)rememberSubtitleTrack:');
  expect(remember).toContain('当前来源缺少稳定身份，字幕选择仅本次有效');
  expect(remember).toContain('return NO');
  expect(remember).toContain('!saved && !_subtitleMemoryWarning');
  expect(method('- (void)finishExternalSubtitleRequest:')).toContain('_subtitleMemoryWarning ?: @"已应用所选字幕"');
  const open = method('- (void)openResolvedURL:');
  expect(open).toContain('[media addOption:@":sub-autodetect-file=0"]');
  expect(open.indexOf('sub-autodetect-file=0')).toBeLessThan(open.indexOf('_player.media = media'));
});
test('late metadata and live readiness can complete without another menu tap', () => {
  expect(method('- (void)refreshProgress\n')).toContain('[self refreshEmbeddedSubtitleInventory]');
  expect(method('- (void)restoreRememberedSubtitleIfReady')).toContain('_player.isPlaying');
  expect(method('- (void)restoreRememberedSubtitleIfReady')).toContain('_subtitlePlaybackPaused');
});

test('folder fallback scope is frozen from the actual resolver arguments, never guessed from display path', () => {
  const open = method('- (void)openRelativePath:');
  expect(open).toContain('!fileGrant.length && folderGrant.length');
  expect(open).toContain('@"root":folderRootId');
  expect(open).toContain('memoryScope:memoryScope');
  const resolved = method('- (void)openResolvedURL:');
  expect(resolved).toContain('nextFolderScope ? memoryScope : nil');
  const state = method('- (void)mediaPlayerStateChanged:');
  expect(state.indexOf('observedState = source.state')).toBeLessThan(state.indexOf('dispatch_async'));
  expect(state).toContain('[strongSelf processObservedPlaybackState:observedState]');
  expect(method('- (void)processObservedPlaybackState:')).toContain('[self observeSubtitleTransportState:observedState]');
});
