/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const enhancements = fs.readFileSync(path.join(root, 'ios/OrvexRN/OrvexPlaybackEnhancements.h'), 'utf8') + '\n' + fs.readFileSync(path.join(root, 'ios/OrvexRN/OrvexPlaybackEnhancements.mm'), 'utf8');
const native = fs.readFileSync(path.join(root, 'ios/OrvexRN/NativeComponents.mm'), 'utf8');
const pipDrawable = fs.readFileSync(path.join(root, 'ios/OrvexRN/OrvexNativePiPDrawable.mm'), 'utf8');
const app = fs.readFileSync(path.join(root, 'App.tsx'), 'utf8');

test('playback enhancements module defines chapters, OP/ED classifier, scrub preview, sleep timer, and Now Playing', () => {
  for (const symbol of [
    'OrvexBackgroundAudioEnabled',
    'OrvexSetBackgroundAudioEnabled',
    'OrvexSkipIntroSeconds',
    'OrvexSetSkipIntroSeconds',
    'OrvexPlaybackEndModeValue',
    'OrvexSetPlaybackEndModeValue',
    'OrvexAutoMiniWindowEnabled',
    'OrvexSetAutoMiniWindowEnabled',
    'orvex.player.skipPromptMemory.v2',
    'OrvexHasPromptedSkipForMedia',
    'OrvexMarkSkipPromptedForMedia',
    'OrvexClearSkipPromptForMedia',
    'OrvexClassifyChapterTitle',
    'OrvexExtractPlayerChapters',
    'OrvexScrubPreviewView',
    'OrvexScrubPreviewEngine',
    'AVAssetImageGenerator',
    'VLCMediaThumbnailer',
    'OrvexSleepTimerModeCountdown',
    'OrvexSleepTimerModeEndOfEpisode',
    'OrvexNowPlayingCoordinator',
    'MPNowPlayingInfoCenter',
    'MPRemoteCommandCenter',
  ]) {
    expect(enhancements).toContain(symbol);
  }
});

test('RCTOrvexVLCPlayer wires chapters, skip OP/ED, scrub preview, sleep timer, and PiP-safe background audio', () => {
  expect(native).toContain('#import "OrvexPlaybackEnhancements.h"');
  for (const token of [
    'player-skip-intro',
    'player-scrub-preview',
    '[kind isEqualToString:@"chapters"]',
    '[kind isEqualToString:@"sleepTimer"]',
    '后台播放声音',
    '章节导航',
    '跳过片头',
    '内嵌字幕',
    'liveEmbeddedSubtitleRowsFromPlayer',
    'rescanEmbedded',
    '_skipIntroStartedNearBeginning',
    '_skipIntroAutoHideDeadline',
    '(_startPositionMs > 0 && !_startPositionApplied)',
    'view != _skipIntroButton && view != _scrubPreviewView',
    'BOOL hasActiveSkipPrompt',
    'layoutSkipIntroButton',
    'OrvexHasPromptedSkipForMedia',
    'OrvexMarkSkipPromptedForMedia',
    'OrvexClearSkipPromptForMedia',
    '定时关闭',
    '播完后行为',
    '单集循环',
    '退出自动小窗',
    'fitModeDisplayName:',
    '画面尺寸：%@',
    'CGRectGetMaxY(topRefView.frame)',
    'beginNativePictureInPicture',
    'UIApplicationDidEnterBackgroundNotification',
    'UIApplicationWillEnterForegroundNotification',
    'consumeSleepTimerAtNaturalEnd',
    'sleepTimerEnded',
    'OrvexNowPlayingCoordinator.shared',
  ]) {
    expect(native).toContain(token);
  }
  expect(native).not.toContain('检测未完成，请重开菜单');
  expect(native).not.toContain('播完当前集后暂停');
  expect(native).not.toContain('vidLabel.text = @"选择视频"');
  const bgMethod = native.slice(
    native.indexOf('- (void)playerDidEnterBackground'),
    native.indexOf('- (void)ensureForegroundDrawableIfNeeded'),
  );
  expect(bgMethod).toContain('pipDrawable.pipActive');
  expect(bgMethod).toContain('OrvexBackgroundAudioEnabled()');
  expect(bgMethod).toContain('_player.drawable = nil');
  expect(pipDrawable).toContain('canStartPictureInPictureAutomaticallyFromInline');
  expect(pipDrawable).toContain('OrvexAutoMiniWindowChangedNotification');
  expect(pipDrawable).toContain('OrvexAutoMiniWindowEnabled()');
  expect(pipDrawable).toContain('_manualPiPRequestedUntil');
  expect(pipDrawable).toContain('[_pipController invalidatePlaybackState]');
  expect(pipDrawable).toContain('UIApplicationWillResignActiveNotification');
});

test('App.tsx suppresses autoNext when sleep timer ends current episode', () => {
  expect(app).toContain("event.error !== 'sleepTimerEnded'");
});
