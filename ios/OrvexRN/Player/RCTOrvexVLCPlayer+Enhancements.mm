#import "RCTOrvexVLCPlayer+Private.h"
#import "../OrvexMountedGlassView.h"
#import "../OrvexGlassTrace.h"
#import "../OrvexGesturePolicy.h"
#import <React/UIView+React.h>
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#include <algorithm>
#include <cmath>

using namespace facebook::react;

@implementation RCTOrvexVLCPlayer (Enhancements)

- (void)playerDidEnterBackground
{
#if ORVEX_NATIVE_PIP_DRAWABLE
  OrvexNativePiPDrawable *pipDrawable = [_videoView isKindOfClass:OrvexNativePiPDrawable.class]
      ? (OrvexNativePiPDrawable *)_videoView : nil;
  if (pipDrawable != nil && pipDrawable.pipActive) {
    return;
  }
  if (_player != nil && _player.media != nil && _player.isPlaying &&
      OrvexAutoMiniWindowEnabled() && pipDrawable != nil && pipDrawable.pipReady &&
      [pipDrawable beginNativePictureInPicture]) {
    [self updateNowPlayingInfo];
    return;
  }
#endif
  if (_player == nil || _player.media == nil || !_player.isPlaying) {
    return;
  }
  if (OrvexBackgroundAudioEnabled()) {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    [session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:nil];
    [session setActive:YES error:nil];
    _player.drawable = nil;
    _detachedDrawableForBackground = YES;
    _pausedForBackground = NO;
    [self updateNowPlayingInfo];
  } else {
    _pausedForBackground = YES;
    [_player pause];
    [self updateNowPlayingInfo];
  }
}

- (void)ensureForegroundDrawableIfNeeded
{
  if (_detachedDrawableForBackground && _player != nil) {
    _player.drawable = _videoView;
    _detachedDrawableForBackground = NO;
  }
  if (_pausedForBackground) {
    _pausedForBackground = NO;
  }
}

- (void)playerWillEnterForeground
{
  [self ensureForegroundDrawableIfNeeded];
  [self updateNowPlayingInfo];
}

- (void)bindNowPlayingCommandsForCurrentMedia
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  [OrvexNowPlayingCoordinator.shared bindOwner:self
    onPlay:^{
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        if (!owner->_player.isPlaying) [owner togglePlaybackWithRequestedAction];
        [owner updateNowPlayingInfo];
      });
    }
    onPause:^{
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        if (owner->_player.isPlaying) [owner togglePlaybackWithRequestedAction];
        [owner updateNowPlayingInfo];
      });
    }
    onToggle:^{
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        [owner togglePlaybackWithRequestedAction];
        [owner updateNowPlayingInfo];
      });
    }
    onSkip:^(NSInteger seconds) {
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        [owner skipBy:(NSInteger)seconds * 1000];
        [owner updateNowPlayingInfo];
      });
    }
    onSeekMs:^(NSInteger ms) {
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner = weakSelf;
        if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] || owner->_player.media == nil) return;
        [owner seekPlaybackToMilliseconds:ms];
        [owner updateNowPlayingInfo];
      });
    }];
}

- (void)updateNowPlayingInfo
{
  if (_player == nil || _player.media == nil) return;
  NSString *title = _displayTitle.length > 0 ? _displayTitle : (_mediaName ?: @"正在播放");
  double durationSec = MAX(0.0, (double)_player.media.length.intValue / 1000.0);
  double elapsedSec = MAX(0.0, (double)_player.time.intValue / 1000.0);
  double rate = _player.rate > 0.05f ? _player.rate : 1.0;
  _lastNowPlayingUpdateAt = CACurrentMediaTime();
  [OrvexNowPlayingCoordinator.shared updateForOwner:self
                                             title:title
                                   durationSeconds:durationSec
                                    elapsedSeconds:elapsedSec
                                              rate:rate
                                         isPlaying:_player.isPlaying];
}

- (void)seekPlaybackToMilliseconds:(NSInteger)targetMs
{
  if (_castActive) {
    [[OrvexDLNACastManager sharedManager] seekToSeconds:((double)MAX(0, targetMs) / 1000.0)];
    return;
  }
  if (_player == nil || _player.media == nil || !_player.isSeekable) return;
  NSInteger durationMs = _player.media.length.intValue;
  if (durationMs <= 0) return;
  NSInteger clampedMs = MAX(0, MIN(durationMs - 500, targetMs));
  [self cancelPendingResumeForManualSeek];
  [self notifyPerfGuardDiscontinuity];
#if ORVEX_CANONICAL_ASS_SEEK
  if ([_canonicalASSSeek seekToMilliseconds:clampedMs allowOrdinaryFallback:YES] != OrvexCanonicalASSSeekRejected) {
    _resumeManualSubmittedAt = CACurrentMediaTime();
    [self emitEvent:@"progress" error:@""];
  }
#else
  _player.time = [VLCTime timeWithInt:(int)clampedMs];
  _resumeManualSubmittedAt = CACurrentMediaTime();
  [self emitEvent:@"progress" error:@""];
#endif
  [self syncDanmakuPlaybackForceSeek:YES];
}

- (void)jumpToChapterIndex:(NSInteger)chapterIndex fallbackMs:(NSInteger)startMs label:(nullable NSString *)label
{
  if (_player == nil || _player.media == nil) return;
  [self seekPlaybackToMilliseconds:startMs];
  if (chapterIndex >= 0 && [_player respondsToSelector:@selector(setCurrentChapterIndex:)] && startMs <= 0) {
    _player.currentChapterIndex = (int)chapterIndex;
  }
  [self updateNowPlayingInfo];
  if (label.length > 0) {
    [self showGestureFeedback:label persistent:NO];
  }
}

- (void)applySleepTimerOption:(nullable NSString *)option
{
  if (![option isKindOfClass:NSString.class]) return;
  NSArray<NSString *> *parts = [option componentsSeparatedByString:@":"];
  NSString *mode = parts.firstObject ?: @"off";
  NSInteger minutes = parts.count > 1 ? parts[1].integerValue : 0;
  if ([mode isEqualToString:@"countdown"] && minutes > 0) {
    _sleepTimerMode = OrvexSleepTimerModeCountdown;
    _sleepTimerMinutes = minutes;
    _sleepTimerDeadline = CACurrentMediaTime() + (NSTimeInterval)minutes * 60.0;
    [self showGestureFeedback:[NSString stringWithFormat:@"%ld 分钟后暂停", (long)minutes] persistent:NO];
  } else {
    _sleepTimerMode = OrvexSleepTimerModeOff;
    _sleepTimerMinutes = 0;
    _sleepTimerDeadline = 0;
    [self showGestureFeedback:@"定时关闭已取消" persistent:NO];
  }
}

- (BOOL)consumeSleepTimerAtNaturalEnd
{
  if (_sleepTimerMode == OrvexSleepTimerModeEndOfEpisode) {
    _sleepTimerMode = OrvexSleepTimerModeOff;
    _sleepTimerMinutes = 0;
    _sleepTimerDeadline = 0;
    return YES;
  }
  return NO;
}

- (nullable NSString *)skipPromptMediaKey
{
  if (_mediaId.length > 0) return _mediaId;
  if (_subtitleMemoryKey.length > 0) return _subtitleMemoryKey;
  if (_relativePath.length > 0) return _relativePath;
  return nil;
}

- (void)layoutSkipIntroButton
{
  if (_skipIntroButton == nil) return;
  BOOL hasActiveSkipPrompt = (_skipIntroBaseTitle.length > 0 && _skipIntroAutoHideDeadline > 0 &&
                              CACurrentMediaTime() < _skipIntroAutoHideDeadline);
  if (!hasActiveSkipPrompt || !_playerVisible || _controlsLocked || _episodePickerOverlay != nil ||
      _player.media == nil || _naturalEndReached || _controlPopover != nil || _isSeeking) {
    _skipIntroButton.hidden = YES;
    return;
  }
  UIView *host = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  if (host.window == nil) {
    _skipIntroButton.hidden = YES;
    return;
  }
  if (_skipIntroButton.superview != host) {
    [_skipIntroButton removeFromSuperview];
    [host addSubview:_skipIntroButton];
  }
  UIEdgeInsets safe = host.safeAreaInsets;
  CGFloat hostW = CGRectGetWidth(host.bounds);
  CGFloat hostH = CGRectGetHeight(host.bounds);
  if (hostW <= 0 || hostH <= 0) return;
  CGSize fit = [_skipIntroButton sizeThatFits:CGSizeMake(240, 34)];
  CGFloat btnW = MAX(124.0, MIN(220.0, ceil(fit.width)));
  BOOL portrait = [self usesPortraitChrome];
  CGFloat x = portrait
      ? MAX(8.0, hostW - btnW - 10.0)
      : MAX(safe.left + 12.0, hostW - safe.right - 16.0 - btnW);
  CGFloat y;
  if (portrait) {
    y = MAX(safe.top + 52.0, hostH - 48.0 - 40.0);
  } else {
    CGFloat bottomRef = (_controlsContainer.superview == host && CGRectGetMinY(_timeline.frame) > 0)
        ? [_controlsContainer convertPoint:CGPointMake(0, CGRectGetMinY(_timeline.frame)) toView:host].y
        : (hostH - safe.bottom - 96.0);
    y = MAX(safe.top + 52.0, bottomRef - 42.0);
  }
  _skipIntroButton.frame = CGRectMake(x, y, btnW, 34.0);
  _skipIntroButton.hidden = NO;
  [host bringSubviewToFront:_skipIntroButton];
}

- (void)updateSkipIntroButtonState
{
  NSTimeInterval now = CACurrentMediaTime();
  if (_skipIntroBaseTitle.length > 0 && _skipIntroAutoHideDeadline > 0 && now >= _skipIntroAutoHideDeadline) {
    _skipIntroBaseTitle = nil;
    _skipIntroAutoHideDeadline = 0;
    _skipIntroActiveIsFallback = NO;
    _skipIntroButton.hidden = YES;
  }
  UIView *skipHost = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  if (_player == nil || _player.media == nil || _naturalEndReached || !_playerVisible ||
      skipHost.window == nil || (_startPositionMs > 0 && !_startPositionApplied) ||
      _controlsLocked || _isSeeking || _controlPopover != nil || _episodePickerOverlay != nil) {
    _skipIntroButton.hidden = YES;
    return;
  }
  NSInteger durationMs = _player.media.length.intValue;
  NSInteger curMs = MAX(0, _player.time.intValue);
  if (durationMs <= 0) {
    _skipIntroButton.hidden = YES;
    return;
  }

  if (_cachedChapterPlayer != _player || _cachedChapterMedia != _player.media ||
      (_cachedChapters.count == 0 && now - _lastChapterScanAt >= 2.0)) {
    _cachedChapterPlayer = _player;
    _cachedChapterMedia = _player.media;
    _cachedChapters = OrvexExtractPlayerChapters(_player);
    _lastChapterScanAt = now;
  }

  NSString *promptKey = [self skipPromptMediaKey];
  NSString *baseTitle = nil;
  NSInteger targetMs = -1;
  BOOL triggerNext = NO;
  BOOL isFallbackCandidate = NO;
  BOOL promptIsED = NO;
  NSInteger triggeredChapterIndex = NSNotFound;

  if (_cachedChapters.count > 0) {
    OrvexChapterInfo *current = OrvexChapterAtMilliseconds(_cachedChapters, curMs);
    NSUInteger currentIdx = current ? [_cachedChapters indexOfObject:current] : NSNotFound;
    if (current != nil && currentIdx != NSNotFound && current.kind == OrvexChapterKindOP) {
      NSInteger chapterEndMs = current.durationMs > 0 ? (current.startMs + current.durationMs) : -1;
      if (chapterEndMs > curMs + 2000 && chapterEndMs < durationMs - 1000) {
        BOOL alreadyCounting = (!_skipIntroActiveIsFallback && _skipIntroBaseTitle.length > 0 &&
                                _skipIntroShownChapterIndex == (NSInteger)currentIdx &&
                                now < _skipIntroAutoHideDeadline);
        BOOL opAlreadyPrompted = OrvexHasPromptedSkipForMedia(promptKey, @"op");
        BOOL freshEligible = !opAlreadyPrompted &&
            (_skipIntroShownChapterIndex != (NSInteger)currentIdx) &&
            ((current.startMs <= 15000 && _skipIntroStartedNearBeginning && curMs <= 20000) ||
             (current.startMs > 15000 && _startPositionMs < current.startMs && curMs - current.startMs <= 15000));
        if (alreadyCounting || freshEligible) {
          baseTitle = @"跳过片头";
          targetMs = chapterEndMs;
          triggeredChapterIndex = (NSInteger)currentIdx;
        }
      }
    } else if (current != nil && currentIdx != NSNotFound && current.kind == OrvexChapterKindED) {
      NSInteger chapterEndMs = current.durationMs > 0 ? (current.startMs + current.durationMs) : durationMs;
      BOOL canSkipED = NO;
      NSString *edTitle = nil;
      if (chapterEndMs < durationMs - 3000 && chapterEndMs > curMs + 2000) {
        edTitle = @"跳过片尾";
        targetMs = chapterEndMs;
        canSkipED = YES;
      } else if (_episodeQueueItems.count > 1 && [_episodeQueueSessionId isEqualToString:_sessionId] &&
                 _episodeQueueCurrentIndex < (NSInteger)_episodeQueueItems.count - 1) {
        edTitle = @"跳过片尾 · 下一集";
        triggerNext = YES;
        canSkipED = YES;
      }
      if (canSkipED) {
        BOOL alreadyCounting = (!_skipIntroActiveIsFallback && _skipIntroBaseTitle.length > 0 &&
                                _skipIntroShownChapterIndex == (NSInteger)currentIdx &&
                                now < _skipIntroAutoHideDeadline);
        BOOL edAlreadyPrompted = OrvexHasPromptedSkipForMedia(promptKey, @"ed");
        BOOL freshEligible = !edAlreadyPrompted &&
            (_skipIntroShownChapterIndex != (NSInteger)currentIdx) &&
            (_startPositionMs < current.startMs) &&
            (curMs - current.startMs <= 15000);
        if (alreadyCounting || freshEligible) {
          baseTitle = edTitle;
          triggeredChapterIndex = (NSInteger)currentIdx;
          promptIsED = YES;
        }
      }
    }
  }

  if (baseTitle == nil && !_skipIntroDismissedForSession) {
    BOOL hasOPChapter = NO;
    for (OrvexChapterInfo *ch in _cachedChapters) {
      if (ch.kind == OrvexChapterKindOP) {
        hasOPChapter = YES;
        break;
      }
    }
    NSInteger skipSec = OrvexSkipIntroSeconds();
    if (!hasOPChapter && skipSec > 0 && durationMs >= MAX(180000, skipSec * 1000 + 30000)) {
      NSInteger jumpTarget = MIN(curMs + skipSec * 1000, durationMs - 2000);
      if (jumpTarget > curMs + 5000) {
        BOOL alreadyCounting = (_skipIntroActiveIsFallback && _skipIntroBaseTitle.length > 0 &&
                                now < _skipIntroAutoHideDeadline && curMs <= 35000);
        BOOL opAlreadyPrompted = OrvexHasPromptedSkipForMedia(promptKey, @"op");
        BOOL freshEligible = !opAlreadyPrompted &&
                              !_skipIntroFallbackShown && _skipIntroStartedNearBeginning &&
                              curMs >= 500 && curMs <= 20000;
        if (alreadyCounting || freshEligible) {
          baseTitle = [NSString stringWithFormat:@"跳过片头 +%lds", (long)skipSec];
          targetMs = _skipIntroTargetMs > curMs + 5000 && alreadyCounting ? _skipIntroTargetMs : jumpTarget;
          isFallbackCandidate = YES;
        }
      }
    }
  }

  if (baseTitle.length == 0) {
    _skipIntroBaseTitle = nil;
    _skipIntroAutoHideDeadline = 0;
    _skipIntroActiveIsFallback = NO;
    _skipIntroButton.hidden = YES;
    return;
  }

  BOOL newlyShown = (_skipIntroAutoHideDeadline <= 0 || ![_skipIntroBaseTitle isEqualToString:baseTitle]);
  if (newlyShown) {
    _skipIntroBaseTitle = [baseTitle copy];
    _skipIntroAutoHideDeadline = now + 8.0;
    _skipIntroActiveIsFallback = isFallbackCandidate;
    if (isFallbackCandidate) _skipIntroFallbackShown = YES;
    if (triggeredChapterIndex != NSNotFound) _skipIntroShownChapterIndex = triggeredChapterIndex;
    OrvexMarkSkipPromptedForMedia(promptKey, promptIsED ? @"ed" : @"op");
  }

  NSInteger remainingSec = MAX(1, (NSInteger)ceil(_skipIntroAutoHideDeadline - now));
  NSString *displayTitle = [NSString stringWithFormat:@"%@ · %lds", baseTitle, (long)remainingSec];
  _skipIntroTargetMs = targetMs;
  _skipIntroTriggersNext = triggerNext;
  if (![_skipIntroButton.configuration.title isEqualToString:displayTitle]) {
    UIButtonConfiguration *cfg = _skipIntroButton.configuration;
    cfg.title = displayTitle;
    _skipIntroButton.configuration = cfg;
  }
  [self layoutSkipIntroButton];
}

- (void)skipIntroPressed
{
  if (_player == nil || _player.media == nil) return;
  _skipIntroDismissedForSession = YES;
  _skipIntroBaseTitle = nil;
  _skipIntroAutoHideDeadline = 0;
  _skipIntroActiveIsFallback = NO;
  _skipIntroButton.hidden = YES;
  if (_skipIntroTriggersNext) {
    [self showGestureFeedback:@"已跳过片尾" persistent:NO];
    [self nextEpisode];
    return;
  }
  if (_skipIntroTargetMs > 0) {
    NSString *msg = [_skipIntroButton.configuration.title containsString:@"片尾"] ? @"已跳过片尾" : @"已跳过片头";
    [self seekPlaybackToMilliseconds:_skipIntroTargetMs];
    [self updateNowPlayingInfo];
    [self showGestureFeedback:msg persistent:NO];
  }
}

- (void)tickSleepTimerCountdown
{
  if (_sleepTimerMode == OrvexSleepTimerModeCountdown && CACurrentMediaTime() >= _sleepTimerDeadline) {
    _sleepTimerMode = OrvexSleepTimerModeOff;
    _sleepTimerMinutes = 0;
    _sleepTimerDeadline = 0;
    if (_castActive) {
      OrvexDLNACastManager *mgr = [OrvexDLNACastManager sharedManager];
      if (mgr.state == OrvexDLNACastStatePlaying) {
        [mgr pause];
      }
      [self showGestureFeedback:@"定时关闭已暂停" persistent:NO];
      return;
    }
    if (_player != nil && _player.isPlaying) {
      [_player pause];
    }
    [self updateNowPlayingInfo];
    [self showGestureFeedback:@"定时关闭已暂停" persistent:NO];
  }
}

- (void)tickPlaybackEnhancements
{
  [self tickSleepTimerCountdown];
  [self updateSkipIntroButtonState];
  if (_player != nil && _player.media != nil && _player.isPlaying &&
      CACurrentMediaTime() - _lastNowPlayingUpdateAt >= 2.0) {
    [self updateNowPlayingInfo];
  }
}

- (void)hideScrubPreview
{
  _scrubPreviewView.hidden = YES;
  [_scrubPreviewEngine cancel];
}

- (void)updateScrubPreviewForSlider:(UISlider *)slider clearPrevious:(BOOL)clearPrevious
{
  if (_player == nil || _player.media == nil || _controlsLocked || _episodePickerOverlay != nil) {
    _scrubPreviewView.hidden = YES;
    return;
  }
  NSInteger durationMs = _player.media.length.intValue;
  if (durationMs <= 0) {
    _scrubPreviewView.hidden = YES;
    return;
  }
  float pos = MAX(0.0f, MIN(1.0f, slider.value));
  NSInteger targetMs = MAX(0, llround((double)pos * (double)durationMs));
  NSArray<OrvexChapterInfo *> *chapters = _cachedChapters.count > 0 ? _cachedChapters : OrvexExtractPlayerChapters(_player);
  OrvexChapterInfo *ch = OrvexChapterAtMilliseconds(chapters, targetMs);
  [_scrubPreviewView updateWithTimeSeconds:(targetMs / 1000)
                              chapterTitle:ch.title
                                     image:nil
                             clearPrevious:clearPrevious];

  CGRect trackRect = [slider trackRectForBounds:slider.bounds];
  CGRect thumbRect = [slider thumbRectForBounds:slider.bounds trackRect:trackRect value:pos];
  CGPoint thumbCenter = [slider convertPoint:CGPointMake(CGRectGetMidX(thumbRect), CGRectGetMinY(thumbRect))
                                      toView:_controlsContainer];
  CGFloat pw = CGRectGetWidth(_scrubPreviewView.bounds);
  CGFloat ph = CGRectGetHeight(_scrubPreviewView.bounds);
  CGFloat boundsW = CGRectGetWidth(_controlsContainer.bounds);
  CGFloat x = MAX(8.0, MIN(MAX(8.0, boundsW - pw - 8.0), thumbCenter.x - pw * 0.5));
  CGFloat heatmapOffset = (_danmakuHeatmapView != nil && !_danmakuHeatmapView.hidden) ? 14.0 : 0.0;
  CGFloat y = MAX(8.0, CGRectGetMinY(_timeline.frame) - ph - 10.0 - heatmapOffset);
  _scrubPreviewView.frame = CGRectMake(x, y, pw, ph);
  _scrubPreviewView.hidden = NO;
  [_controlsContainer bringSubviewToFront:_scrubPreviewView];

  __weak RCTOrvexVLCPlayer *weakSelf = self;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  [_scrubPreviewEngine requestFrameForURL:_player.media.url
                                 position:pos
                                   timeMs:targetMs
                               completion:^(UIImage * _Nullable image) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
        !owner->_isSeeking || image == nil) {
      return;
    }
    [owner->_scrubPreviewView updateWithTimeSeconds:(targetMs / 1000)
                                        chapterTitle:ch.title
                                               image:image
                                       clearPrevious:NO];
  }];
}

@end
