/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {readNativeComponentsSource, readNativeFile} = require('../scripts/readNativeSource');
const source = readNativeComponentsSource();
const subtitlePanelMm = readNativeFile('Player/RCTOrvexVLCPlayer+SubtitlePanel.mm');
const popoversMm = readNativeFile('Player/RCTOrvexVLCPlayer+Popovers.mm');
const styleHeader = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/OrvexSubtitleStyle.h'), 'utf8') + '\n' + fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/OrvexSubtitleStyle.mm'), 'utf8');
const implementation = source.slice(source.indexOf('@implementation RCTOrvexVLCPlayer'));
const method = signature => implementation.slice(implementation.indexOf(signature)).split(/\n- \(/)[0];
// Source contracts only; UIKit touch/VoiceOver and actual subtitle rendering need device review.
test('two-level subtitle UI is enabled for fullscreen playback on both iPhone and iPad, and menus never stop playback', () => {
  expect(method('- (void)showSubtitlePopover')).toContain('if (_isFullscreen) [self showSubtitlePanelPage:@"root"]');
  expect(method('- (void)showSubtitlePopover')).not.toContain('UIUserInterfaceIdiomPhone');
  expect(popoversMm).toContain('if (strongSelf->_isFullscreen) {\n        [strongSelf showSubtitlePanelPage:@"style"];');
  for (const name of ['showSubtitlePanelPage:', 'renderSubtitlePanel\n', 'closeControlPopover\n']) {
    expect(method(`- (void)${name}`)).not.toMatch(/\[_player (?:play|pause|stop|setTime)/);
  }
  const panel = subtitlePanelMm.slice(subtitlePanelMm.indexOf('@implementation RCTOrvexVLCPlayer (SubtitlePanel)'));
  for (const text of [
    '@"主", @"副"',
    '字幕开关',
    '本地字幕',
    '搜索字幕',
    'AI 字幕',
    '字幕设置',
    '从文件选择',
    '重新扫描',
    '智能匹配',
    '字幕延迟（秒）',
    '字幕尺寸',
    '字幕位置',
    '字幕透明度',
    '粗体',
    '阴影',
    '文字颜色',
    '描边颜色',
    '描边粗细',
    '字幕背景',
    '重置',
    'OrvexSubtitleBarSlider',
  ]) {
    expect(panel).toContain(text);
  }
  expect(source).toContain('#import "../OrvexSubtitleStyle.h"');
  expect(source).toContain('OrvexSubtitleStylePlayerOptions()');
  expect(source).toContain('initWithOptions:');
  expect(source).toContain('OrvexApplySubtitleStyleOptions(media)');
  expect(source).toContain('applyNativeSubtitleDelaySeconds:');
  expect(styleHeader).toContain('--text-renderer=freetype');
  expect(styleHeader).toContain('OrvexSubtitleStylePlayerOptions');
  expect(styleHeader).toContain('ssa-opacity=');
  expect(styleHeader).toContain('ssa-override-colors');
  expect(styleHeader).toContain('ssa-override-border');
  expect(styleHeader).toContain('ssa-border-style=');
  expect(styleHeader).toContain('OrvexSubtitleMarginPixelsForPercent');
  expect(styleHeader).toContain('ssa-font-name=');
  expect(styleHeader).toContain('ssa-font-file=');
  expect(styleHeader).toContain('freetype-font=');
  expect(styleHeader).toContain('orvex.subtitleStyle.shadowEnabled.v2');
  expect(styleHeader).toContain('style.shadowEnabled = NO;');
  const assStylePatch = fs.readFileSync(path.join(__dirname, '../patches/vlckit4-ass-style-overrides.patch'), 'utf8');
  expect(assStylePatch).toContain('ass_set_selective_style_override');
  expect(assStylePatch).toContain('ssa-font-name');
  expect(styleHeader).toContain('orvex_vlc_set_live_subtitle_style');
  expect(styleHeader).toContain('OrvexPushLiveSubtitleStyle');
  const liveSeekPatch = fs.readFileSync(path.join(__dirname, '../patches/vlckit4-subtitle-live-style-and-seek.patch'), 'utf8');
  expect(liveSeekPatch).toContain('orvex_vlc_set_live_subtitle_style');
  expect(liveSeekPatch).toContain('i_spu_preroll_end_fpos');
  expect(liveSeekPatch).toContain('ResetCurrentIndex');
  expect(panel).toContain('自定义字体');
  expect(panel).toContain('顶部');
  expect(panel).toContain('上移 ');
  expect(panel).toContain('UIScrollView');
  expect(panel).toContain('host.safeAreaInsets');
  expect(panel).toContain('NSLineBreakByTruncatingMiddle');
});
test('turning smart off and leaving panel invalidate pending work and roll back unconfirmed apply', () => {
  const panel = subtitlePanelMm.slice(subtitlePanelMm.indexOf('- (void)renderSubtitleGenericRows:'));
  expect(panel).toMatch(/else \{\s*\[owner invalidateSubtitleDirectoryContext:YES\];\s*owner->_subtitleDirectoryToken = nil;\s*owner->_subtitleIntentRevision \+= 1;\s*if \(owner->_pendingSubtitleCandidate.length\) \[owner cancelPendingExternalSubtitlePicker\]/);
  expect(method('- (void)closeControlPopover\n')).toContain('_subtitleIntentRevision += 1');
  expect(method('- (void)cancelPendingExternalSubtitlePicker\n')).toContain('_player.currentVideoSubTitleIndex = _pendingSubtitlePreviousTrack');
  expect(method('- (void)releaseCurrentMedia\n')).toContain('_subtitleSmartMatching = NO');
  expect(method('- (void)acceptSubtitleDirectoryResult:')).toContain('_subtitleSmartMatching && !_subtitleManualIntent');
});
test('local candidates revalidate authorization and async callbacks against latest intent', () => {
  const load = method('- (void)loadDirectorySubtitle:');
  for (const token of ['props.sourceFolderGrant', 'props.sourceFolderPath', 'OrvexURLForFolderPath(grant, path', 'NSURLIsRegularFileKey', 'owner->_subtitleIntentRevision != intent', 'owner->_pendingSubtitleRequestId isEqual:requestId']) expect(load).toContain(token);
  const copy = method('- (void)importExternalSubtitleAtURL:(NSURL *)url directoryScope:');
  expect(copy).toContain('OrvexFolderScope *retainedScope = directoryScope');
  expect(copy).toContain('intent == strongSelf->_subtitleIntentRevision');
  expect(copy).toContain('[fileManager removeItemAtURL:destination');
  const confirm = method('- (void)confirmDirectorySubtitle:');
  expect(confirm).toContain('_pendingSubtitleIntent != _subtitleIntentRevision');
  expect(confirm).toContain('newTracks.count == 1');
  expect(confirm).toContain('![baseline containsObject:track]');
  expect(copy).toContain('enforce:NO');
  expect(confirm).toContain('_player.currentVideoSubTitleIndex = previous');
});

test('unresolved registered slaves cannot masquerade as a later candidate', () => {
  const load = method('- (void)loadDirectorySubtitle:');
  expect(load).toContain('_subtitleDirectoryQuarantined');
  expect(load).toContain('[self subtitleInventoryParseCompleted] || _subtitleInventoryResolved');
  expect(implementation).toContain('return _player.media.parsedStatus == VLCMediaParsedStatusDone;');
  expect(load).toContain('VLCMediaTracksInformationId');
  expect(method('- (void)cancelPendingExternalSubtitlePicker\n')).toContain('_pendingSubtitleRegistered');
  expect(method('- (void)finishExternalSubtitleRequest:')).toContain('_pendingSubtitleRegistered && error.length');
  const copy = method('- (void)importExternalSubtitleAtURL:(NSURL *)url directoryScope:');
  expect(copy).toContain('strongSelf->_pendingSubtitleRegistered = YES');
  expect(copy).toContain('[strongSelf confirmDirectorySubtitle:requestId');
  expect(method('- (void)releaseCurrentMedia\n')).toContain('_subtitleDirectoryQuarantined = NO; _subtitleParseRequested = NO');
});

// Visual source contracts, not a screenshot or UIKit interaction test.
test('compact chrome keeps root mounted beneath a separate row-anchored child', () => {
  const panel = subtitlePanelMm.slice(subtitlePanelMm.indexOf('@implementation RCTOrvexVLCPlayer (SubtitlePanel)'));
  expect(panel).toContain('[_subtitleGlass convertRect:_subtitleGlass.bounds toView:host]');
  expect(panel).toContain('if (!parentScroll)');
  expect(panel).toContain('[_controlPopover addSubview:_subtitleChildGlass]');
  expect(panel).toContain('rootPageRowIndex * rowHeight - parentScroll.contentOffset.y');
  expect(panel).toContain('CGRectGetMaxX(_controlPopoverGlass.frame) - 36');
  expect(source).toContain('accessibilityPerformEscape');
  expect(panel).toContain('totalContentHeight');
  expect(panel).toContain('_controlPopoverGlass.contentView.alpha = root ? 1 : .64');
  expect(panel).not.toContain('for (UIView *child in _controlPopoverGlass.contentView.subviews)');
  expect(panel).not.toContain('heading.text = title');
  expect(panel).toContain('OrvexSubtitleForeground(NO)');
  expect(method('- (void)updateControlGlass:')).toContain('UIAccessibilityIsReduceTransparencyEnabled()');
  expect(method('- (void)showSubtitlePanelPage:')).toContain('UIAccessibilityLayoutChangedNotification');
  expect(method('- (void)closeControlPopover\n')).toContain('_subtitleChildGlass = nil');
});

test('episode matching scans retain explicit intent without a work confirmation workflow', () => {
  const scan = method('- (void)scanSubtitleDirectory\n');
  expect(scan).toContain('subtitleDirectoryRequestJSON:_subtitleDirectoryToken');
  const payload = method('- (NSString *)subtitleDirectoryRequestJSON:');
  expect(payload).toContain('@"smartEnabled":@(_subtitleSmartMatching)');
  expect(payload).toContain('@"explicitIntent":_subtitleManualIntent ? @"manual" : @"none"');
  expect(implementation).not.toContain('requestSubtitleTrustAction');
  expect(implementation).not.toContain('确认此目录属于当前作品');
  expect(implementation).not.toContain('_subtitleDirectoryTrust');
});
test('invalidation is explicit, source-scoped, and incoming invalidation does not echo', () => {
  const invalidate = method('- (void)invalidateSubtitleDirectoryContext:');
  expect(invalidate).toContain('_subtitleDirectoryToken = nil');
  expect(invalidate).toContain('_subtitleIntentRevision += 1');
  expect(invalidate).toContain('if (notifyJS && hadContext)');
  expect(invalidate).toContain('_activeControlType = previousType');
  expect(method('- (void)showSubtitlePanelPage:')).toContain('[self invalidateSubtitleDirectoryContext:YES]');
  expect(method('- (void)releaseCurrentMedia\n')).toContain('[self invalidateSubtitleDirectoryContext:NO]');
  expect(method('- (void)updateProps:')).toContain('if(sourceChanged) [self invalidateSubtitleDirectoryContext:YES]');
  expect(implementation).toContain('if ([type isEqualToString:@"subtitleDirectoryInvalidate"]) {\n      [self invalidateSubtitleDirectoryContext:NO]');
});
test('recommendation reasons are visible but selection remains the guarded manual load route', () => {
  const panel = subtitlePanelMm.slice(subtitlePanelMm.indexOf('@implementation RCTOrvexVLCPlayer (SubtitlePanel)'));
  expect(panel).toContain('candidate.subtitle = row[@"reason"]');
  expect(panel).toContain('@"推荐 · "');
  expect(panel).toContain('loadDirectorySubtitle:row[@"candidate"] automatic:NO');
  expect(panel).toContain('itemHeight = row[@"candidate"] ? 78 : 50');
  const accept = method('- (void)acceptSubtitleDirectoryResult:');
  expect(accept).toContain('[result[@"token"] isEqual:_subtitleDirectoryToken]');
  expect(accept).not.toContain('没有唯一匹配');
  expect(accept).toContain('已推荐候选，请查看原因并手动选择');
  const load = method('- (void)loadDirectorySubtitle:');
  expect(load).toContain('if (!automatic) { _subtitleRestorePending = NO; [self invalidateSubtitleDirectoryContext:YES]');
  expect(load).toContain('_subtitleDirectoryToken = nil');
  expect(load).not.toContain('_subtitleDirectoryTrust = nil');
});

test('online subtitle search supports both primary and secondary slots and uses isolated route', () => {
  const serviceHeader = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/OrvexOnlineSubtitleService.h'), 'utf8') + '\n' + fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/OrvexOnlineSubtitleService.mm'), 'utf8');
  expect(serviceHeader).toContain('api-shoulei-ssl.xunlei.com/oracle/subtitle');
  expect(serviceHeader).toContain('api.assrt.net/v1/sub/search');
  expect(serviceHeader).toContain('OrvexOnlineSubtitleDownload');
  expect(source).toContain('#import "../OrvexOnlineSubtitleService.h"');
  const panel = subtitlePanelMm.slice(subtitlePanelMm.indexOf('@implementation RCTOrvexVLCPlayer (SubtitlePanel)'));
  for (const token of ['onlineEditQuery', 'onlineSearch', 'onlineConfigAssrt', 'selectOnlineSubtitleItem:', 'promptOnlineSubtitleQuery']) {
    expect(panel).toContain(token);
  }
  expect(panel).toContain('[_subtitlePanelPage isEqual:@"online"]');
  const selectOnline = method('- (void)selectOnlineSubtitleItem:');
  expect(selectOnline).toContain('OrvexOnlineSubtitleDownload');
  expect(selectOnline).toContain('_pendingSubtitleRoute = @"online"');
  expect(selectOnline).toContain('_pendingSubtitleSlotIndex = targetSlot');
  expect(selectOnline).toContain('_pendingSubtitleRemember = (targetSlot == 0)');
  expect(selectOnline).toContain('importExternalSubtitleAtURL:fileURL directoryScope:nil');
  expect(serviceHeader).toContain('OrvexOnlineSubtitleSecureURL');
  expect(serviceHeader).toContain('isEqualToString:@"https"');
  expect(serviceHeader).not.toContain('[scheme isEqualToString:@"http"]');
});

test('in-player rate, audio, and settings popovers match dark-card style language', () => {
  const popover = method('- (void)showControlPopover:(NSString *)kind animated:');
  for (const token of [
    'OrvexSubtitleBarSlider',
    '音频延迟（秒）',
    '画面亮度',
    '自动',
    '拉伸',
    '填充',
    'applyNativePlaybackRate:',
    'applyNativeAudioDelaySeconds:',
    'applyNativeFitMode:',
  ]) {
    expect(popover).toContain(token);
  }
  expect(source).toContain('rateValue >= 0.249 && rateValue <= 4.001');
});

test('transient subtitle parse retry notice is cleared once inventory resolves', () => {
  const clearFn = method('- (void)clearTransientSubtitleParseStatus\n');
  expect(clearFn).toContain('字幕信息读取未完成，将自动重试…');
  expect(clearFn).toContain('_subtitleDirectoryStatus = nil');
  const req = method('- (void)requestSubtitleInventoryParseIfNeeded\n');
  expect(req).toContain('if (done || host->_subtitleInventoryResolved)');
  expect(req).toContain('[host clearTransientSubtitleParseStatus]');
  const refresh = method('- (void)refreshEmbeddedSubtitleInventory\n');
  expect(refresh).toContain('[self clearTransientSubtitleParseStatus]');
});

test('AI subtitle completion validates player, media, session, and generation before failure notice', () => {
  const startAI = method('- (void)startAISubtitleGenerationForRequestId:');
  const genGuardIndex = startAI.indexOf('owner->_viewGeneration != generation');
  const sessionGuardIndex = startAI.indexOf('![session isEqualToString:owner->_sessionId]');
  const failureNoticeIndex = startAI.indexOf('owner->_aiSubtitleStatusNotice = errorMessage');
  expect(genGuardIndex).toBeGreaterThan(-1);
  expect(sessionGuardIndex).toBeGreaterThan(-1);
  expect(failureNoticeIndex).toBeGreaterThan(-1);
  expect(genGuardIndex).toBeLessThan(failureNoticeIndex);
  expect(sessionGuardIndex).toBeLessThan(failureNoticeIndex);
});
