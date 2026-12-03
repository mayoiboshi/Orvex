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

@implementation RCTOrvexVLCPlayer (GesturesAndHUD)

- (void)updateTouchGestureAvailability
{
  BOOL active = _playerVisible && _player.media != nil && !_controlsLocked;
  _inlineTapRecognizer.enabled = _playerVisible && !_isFullscreen;
  _gestureDoubleTapRecognizer.enabled = active && _touchGesturesEnabled;
  _gesturePanRecognizer.enabled = active && _touchGesturesEnabled;
  _gestureLongPressRecognizer.enabled = active && _touchGesturesEnabled;
  _fullscreenTapRecognizer.enabled = _playerVisible && _isFullscreen;
  _videoView.userInteractionEnabled = YES;
  if (!_touchGesturesEnabled || !_playerVisible) {
    [self cancelActiveGestureRestoringRate:YES];
  }
}

- (void)handleInlineVideoTap:(UITapGestureRecognizer *)recognizer
{
  if (recognizer.state != UIGestureRecognizerStateRecognized || !_playerVisible || _isFullscreen ||
      _episodePickerOverlay != nil || _controlPopover != nil || _portraitSettingsOpen) return;
  [self resetTapTransportFeedback];
  if ([self usesPortraitChrome] && (!_player.isPlaying || _isSeeking)) {
    [self showInlineControlsAndScheduleHide];
    return;
  }
  if ([self usesPortraitChrome] ? _controlsContainer.hidden : _controlsContainer.alpha < 0.05) {
    [self showInlineControlsAndScheduleHide];
  } else {
    [_fullscreenHideTimer invalidate];
    _fullscreenHideTimer = nil;
    if ([self usesPortraitChrome]) {
      [self setPortraitControlsVisible:NO];
    } else {
      _controlsContainer.userInteractionEnabled = NO;
      _controlsContainer.accessibilityElementsHidden = YES;
      _fullscreenControlsAnimationGeneration += 1;
      [UIView animateWithDuration:0.2 animations:^{ self->_controlsContainer.alpha = 0; }];
    }
    [self updatePortraitPersistentChrome];
  }
}

- (void)handleGestureDoubleTap:(UITapGestureRecognizer *)recognizer
{
  if (recognizer.state != UIGestureRecognizerStateRecognized || !_touchGesturesEnabled ||
      !_playerVisible || _player == nil || _player.media == nil) return;
  if ([self phoneGestureBlocked]) return;
  UIEdgeInsets safe = _videoView.safeAreaInsets;
  // The recognizer belongs to the drawable video view. Controls are sibling
  // overlays with their own UIKit hit targets, so only their actual buttons
  // intercept touches; do not reserve the lock's entire vertical column.
  const int direction = OrvexReachableDoubleTap([recognizer locationInView:_videoView].x,
      CGRectGetWidth(_videoView.bounds), safe.left, safe.right,
      UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone);
  if (direction == 2) return; // Reserved system/navigation gutter, not play/pause.
  if (direction != 0) {
    if ((_naturalEndReached || _player.isSeekable) && _player.media.length.intValue > 0) {
      [self skipBy:direction * 10000];
      [self showGestureFeedback:direction < 0 ? @"后退 10 秒" : @"前进 10 秒" persistent:NO];
    }
    return;
  }
  BOOL phone = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone;
  if (phone) {
    [self cancelActiveGestureRestoringRate:YES];
    _tapFeedbackPolicy.begin();
    [_fullscreenHideTimer invalidate]; _fullscreenHideTimer = nil;
    // Freeze only the controls' current presentation; an old fade completion must
    // not undo the visibility the user saw before the double tap.
    if ([self usesPortraitChrome]) {
      // Double tap preserves the user's semantic visibility, not a stale fade.
      [self setPortraitControlsVisible:!_controlsContainer.hidden];
    } else {
      CALayer *presentation = _controlsContainer.layer.presentationLayer;
      CGFloat alpha = presentation ? presentation.opacity : _controlsContainer.alpha;
      _fullscreenControlsAnimationGeneration += 1;
      [_controlsContainer.layer removeAllAnimations];
      _controlsContainer.alpha = alpha < 0.05 ? 0 : 1;
      _controlsContainer.userInteractionEnabled = _controlsContainer.alpha > 0;
      _controlsContainer.accessibilityElementsHidden = _controlsContainer.alpha == 0;
    }
  }
  NSString *requestedAction = [self togglePlaybackWithRequestedAction];
  if (phone) [self showTapTransportFeedback:requestedAction];
  else [self showGestureFeedback:requestedAction persistent:NO];
}

- (NSArray<NSNumber *> *)dynamicSpeedPresets
{
  return @[@1.25, @1.5, @2.0, @3.0, @4.0];
}

- (void)showSpeedBoostHUDWithIndex:(NSInteger)index lockArmed:(BOOL)lockArmed
{
  if (_speedBoostHUD == nil) {
    _speedBoostHUD = [OrvexSpeedBoostHUD new];
  }
  _speedBoostHUD.hidden = NO;
  [_speedBoostHUD updateSelectedIndex:index lockArmed:lockArmed];
  [self layoutSpeedBoostHUD];
}

- (void)layoutSpeedBoostHUD
{
  if (_speedBoostHUD == nil || _speedBoostHUD.hidden) return;
  UIView *host = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  if (_speedBoostHUD.superview != host) {
    [_speedBoostHUD removeFromSuperview];
    [host addSubview:_speedBoostHUD];
  }
  _speedBoostHUD.transform = CGAffineTransformIdentity;
  CGSize size = [_speedBoostHUD systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
  CGFloat hostW = CGRectGetWidth(host.bounds);
  CGFloat maxW = MAX(120.0, hostW - 16.0);
  CGFloat scale = (size.width > maxW && size.width > 0) ? (maxW / size.width) : 1.0;
  CGFloat topY = MAX(10.0, host.safeAreaInsets.top + 8.0);
  if (_controlsContainer.superview == host && CGRectGetHeight(_controlsContainer.bounds) > 0) {
    UIView *topRefView = _isFullscreen ? _fullscreenGlass : _portraitReturnGlass;
    if (topRefView != nil && CGRectGetHeight(topRefView.frame) > 0) {
      CGPoint bottomPt = [_controlsContainer convertPoint:CGPointMake(0, CGRectGetMaxY(topRefView.frame)) toView:host];
      topY = MAX(topY, bottomPt.y + 8.0);
    } else if (_isFullscreen) {
      topY = MAX(topY, host.safeAreaInsets.top + 80.0);
    }
  } else if (_isFullscreen) {
    topY = MAX(topY, host.safeAreaInsets.top + 80.0);
  }
  _speedBoostHUD.bounds = CGRectMake(0, 0, size.width, size.height);
  _speedBoostHUD.center = CGPointMake(hostW / 2.0, topY + (size.height * scale) / 2.0);
  _speedBoostHUD.transform = CGAffineTransformMakeScale(scale, scale);
  [host bringSubviewToFront:_speedBoostHUD];
}

- (void)hideSpeedBoostHUD
{
  [_speedBoostHUD stopAnimations];
  _speedBoostHUD.hidden = YES;
}

- (void)handleGestureLongPress:(UILongPressGestureRecognizer *)recognizer
{
  if (!_touchGesturesEnabled || !_playerVisible || _player == nil || _player.media == nil) return;
  if (recognizer.state == UIGestureRecognizerStateBegan) {
    [self resetTapTransportFeedback];
    if (!_player.isPlaying || _gestureTemporaryRateActive || [self phoneGestureBlocked] ||
        (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && _gestureAxis != OrvexGestureAxisUndecided)) return;
    _gestureSessionId = [_sessionId copy];
    _gestureViewGeneration = _viewGeneration;
    _gestureLongPressActive = YES;
    _gestureTemporaryRateActive = YES;
    _gestureRestoreRate = _player.rate > 0 ? _player.rate : _preferredRate;
    _gestureLongPressStartPoint = [recognizer locationInView:_videoView];
    NSArray<NSNumber *> *presets = [self dynamicSpeedPresets];
    NSInteger initialIndex = 2;
    if (_gestureRestoreRate >= 2.99f) initialIndex = 4;
    else if (_gestureRestoreRate >= 1.99f) initialIndex = 3;
    _gestureSpeedBaseIndex = initialIndex;
    _gestureSpeedCurrentIndex = initialIndex;
    _gestureSpeedLockArmed = NO;
    _player.rate = presets[initialIndex].floatValue;
    [self syncDanmakuPlaybackForceSeek:NO];
    if (_speedSelectionFeedback == nil) _speedSelectionFeedback = [UISelectionFeedbackGenerator new];
    [_speedSelectionFeedback prepare];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self showSpeedBoostHUDWithIndex:initialIndex lockArmed:NO];
    return;
  }
  if (![self gestureSessionIsCurrent]) {
    [self cancelActiveGestureRestoringRate:YES];
    return;
  }
  if (recognizer.state == UIGestureRecognizerStateChanged) {
    if (!_gestureLongPressActive || !_gestureTemporaryRateActive) return;
    NSArray<NSNumber *> *presets = [self dynamicSpeedPresets];
    CGPoint location = [recognizer locationInView:_videoView];
    CGFloat dx = location.x - _gestureLongPressStartPoint.x;
    CGFloat dy = location.y - _gestureLongPressStartPoint.y;
    NSInteger targetIndex = MAX(0, MIN((NSInteger)presets.count - 1,
        _gestureSpeedBaseIndex + (NSInteger)llround(dx / 44.0)));
    if (targetIndex != _gestureSpeedCurrentIndex) {
      _gestureSpeedCurrentIndex = targetIndex;
      _player.rate = presets[targetIndex].floatValue;
      [self syncDanmakuPlaybackForceSeek:NO];
      [_speedSelectionFeedback selectionChanged];
      [self showSpeedBoostHUDWithIndex:targetIndex lockArmed:_gestureSpeedLockArmed];
    }
    BOOL nextLocked = _gestureSpeedLockArmed ? (dy > 32.0) : (dy >= 56.0);
    if (nextLocked != _gestureSpeedLockArmed) {
      _gestureSpeedLockArmed = nextLocked;
      if (nextLocked) {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
      }
      [self showSpeedBoostHUDWithIndex:_gestureSpeedCurrentIndex lockArmed:_gestureSpeedLockArmed];
    }
    return;
  }
  if (recognizer.state == UIGestureRecognizerStateCancelled ||
      recognizer.state == UIGestureRecognizerStateFailed) {
    [self cancelActiveGestureRestoringRate:YES];
    return;
  }
  if (recognizer.state == UIGestureRecognizerStateEnded) {
    NSArray<NSNumber *> *presets = [self dynamicSpeedPresets];
    NSInteger safeIndex = MAX(0, MIN((NSInteger)presets.count - 1, _gestureSpeedCurrentIndex));
    float chosenRate = presets[safeIndex].floatValue;
    BOOL shouldLock = _gestureSpeedLockArmed && _gestureTemporaryRateActive;
    _gestureLongPressActive = NO;
    _gestureSpeedLockArmed = NO;
    [self hideSpeedBoostHUD];
    if (shouldLock) {
      _gestureTemporaryRateActive = NO;
      if (fabs(_player.rate - chosenRate) > 0.01f) _player.rate = chosenRate;
      _preferredRate = chosenRate;
      [self syncDanmakuPlaybackForceSeek:NO];
      [_speedButton setTitle:[NSString stringWithFormat:@"%@×", OrvexFormatRateValue(chosenRate)] forState:UIControlStateNormal];
      self->_activeControlType = @"rate";
      [self emitControlEvent:@"controlRequested" requestId:@"" value:OrvexFormatRateValue(chosenRate) error:nil];
      NSString *lockedText = [NSString stringWithFormat:@"已锁定 %@×", OrvexFormatRateValue(chosenRate)];
      if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showTapTransportFeedback:lockedText];
      else [self showGestureFeedback:lockedText persistent:NO];
      [self scheduleAudioVideoResyncIfNeeded];
    } else if (_gestureTemporaryRateActive) {
      float restoreRate = _gestureRestoreRate > 0 ? _gestureRestoreRate : 1.0f;
      if (fabs(_player.rate - restoreRate) > 0.01f) _player.rate = restoreRate;
      _gestureTemporaryRateActive = NO;
      [self syncDanmakuPlaybackForceSeek:NO];
      NSString *restoredText = [NSString stringWithFormat:@"%@×", OrvexFormatRateValue(self->_player.rate)];
      if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showTapTransportFeedback:restoredText];
      else [self showGestureFeedback:restoredText persistent:NO];
      [self scheduleAudioVideoResyncIfNeeded];
    }
  }
}

- (void)scheduleAudioVideoResyncIfNeeded
{
  _avResyncGeneration += 1;
  NSUInteger resyncGen = _avResyncGeneration;
  NSUInteger viewGen = _viewGeneration;
  NSString *session = [_sessionId copy];
  VLCMediaPlayer *player = _player;
  NSTimeInterval manualSeekAt = _resumeManualSubmittedAt;
  if (!player || !session.length) return;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_avResyncGeneration != resyncGen ||
        owner->_viewGeneration != viewGen || ![owner->_sessionId isEqualToString:session] ||
        owner->_player != player || player.media == nil || !player.isPlaying || !player.isSeekable ||
        owner->_isSeeking || owner->_gestureLongPressActive || owner->_naturalEndReached ||
        owner->_resumeManualSubmittedAt != manualSeekAt) {
      return;
    }
    int curMs = player.time.intValue;
    if (curMs > 0) {
      player.time = [VLCTime timeWithInt:curMs];
    }
  });
}

- (void)handleGesturePan:(UIPanGestureRecognizer *)recognizer
{
  if (!_touchGesturesEnabled || !_playerVisible || _player == nil || _player.media == nil ||
      _episodePickerOverlay != nil) return;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone &&
      (_controlsLocked || _episodePickerOverlay != nil || _controlPopover != nil ||
       _portraitSettingsOpen || self.portraitEdgeTransitionActive ||
       (recognizer.state == UIGestureRecognizerStateBegan && _isSeeking))) {
    [self cancelActiveGestureRestoringRate:YES];
    return;
  }
  if (recognizer.state != UIGestureRecognizerStateBegan && ![self gestureSessionIsCurrent]) {
    [self cancelActiveGestureRestoringRate:YES];
    return;
  }
  if (_gestureLongPressActive) {
    if (recognizer.state == UIGestureRecognizerStateEnded ||
        recognizer.state == UIGestureRecognizerStateCancelled ||
        recognizer.state == UIGestureRecognizerStateFailed) {
      _gestureAxis = OrvexGestureAxisUndecided;
      _isSeeking = NO;
    }
    return;
  }
  CGPoint translation = [recognizer translationInView:_videoView];
  CGPoint location = [recognizer locationInView:_videoView];
  CGFloat width = MAX(1.0, CGRectGetWidth(_videoView.bounds));
  CGFloat height = MAX(1.0, CGRectGetHeight(_videoView.bounds));

  if (recognizer.state == UIGestureRecognizerStateBegan) {
    [self resetTapTransportFeedback];
    _gestureSessionId = [_sessionId copy];
    _gestureViewGeneration = _viewGeneration;
    _gestureAxis = OrvexGestureAxisUndecided;
    _gestureStartPoint = location;
    _gestureStartTimeMs = _pausedSeekTargetMs ? _pausedSeekTargetMs.integerValue : MAX(0, _player.time.intValue);
    _gesturePendingTimeMs = _gestureStartTimeMs;
    _gestureStartVolume = [self currentOutputVolumePercent];
    _gestureCurrentLevel = _gestureStartVolume;
    UIScreen *screen = [self currentDisplayScreen];
    _gestureStartBrightness = screen != nil ? screen.brightness * 100.0 : 0;
    _isSeeking = NO;
    return;
  }

  if (recognizer.state == UIGestureRecognizerStateChanged) {
    if (_gestureAxis == OrvexGestureAxisUndecided &&
        (fabs(translation.x) > 10.0 || fabs(translation.y) > 10.0)) {
      if (fabs(translation.x) > fabs(translation.y) * 1.2) {
        _gestureAxis = OrvexGestureAxisSeek;
      _pausedSeekTargetMs = nil; _seekTargetLabel.hidden = YES;
        _isSeeking = YES;
        [_fullscreenHideTimer invalidate];
        _fullscreenHideTimer = nil;
      } else if (_gestureStartPoint.x < width / 2.0) {
        if ([self currentDisplayScreen] == nil) {
          _gestureAxis = OrvexGestureAxisUnsupported;
          [self showGestureFeedback:@"亮度请使用系统控制" persistent:NO];
        } else {
          _gestureAxis = OrvexGestureAxisBrightness;
          if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showVolumeFeedback:[NSString stringWithFormat:@"亮度 %.0f%%", _gestureStartBrightness]];
          else [self showGestureFeedback:[NSString stringWithFormat:@"亮度 %.0f%%", _gestureStartBrightness] persistent:YES];
        }
      } else {
        _gestureAxis = OrvexGestureAxisVolume;
        _gestureVolumeType = [self systemVolumeAvailable] ? @"systemVolume" : @"playerVolume";
        [self showVolumeFeedback:[NSString stringWithFormat:@"%@ %.0f%%",
            [_gestureVolumeType isEqualToString:@"systemVolume"] ? @"系统音量" : @"音量",
            _gestureStartVolume]];
      }
    }
    if (_gestureAxis == OrvexGestureAxisSeek) {
      NSInteger durationMs = MAX(0, _player.media.length.intValue);
      _gesturePendingTimeMs = OrvexGestureSeekTargetMs((int)_gestureStartTimeMs, (int)durationMs,
          translation.x, width, UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone);
      if (durationMs > 0) _timeline.value = (float)_gesturePendingTimeMs / (float)durationMs;
      [self showGestureFeedback:[NSString stringWithFormat:@"%02ld:%02ld / %02ld:%02ld",
          (long)(_gesturePendingTimeMs / 60000), (long)((_gesturePendingTimeMs / 1000) % 60),
          (long)(durationMs / 60000), (long)((durationMs / 1000) % 60)] persistent:YES];
    } else if (_gestureAxis == OrvexGestureAxisBrightness) {
      UIScreen *screen = [self currentDisplayScreen];
      if (screen != nil) {
        double target = MAX(5.0, MIN(100.0, _gestureStartBrightness - translation.y / height * 100.0));
        if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
          if (![self setDisplayBrightnessPercent:target]) return;
          _gestureCurrentLevel = screen.brightness * 100.0;
          [self emitDisplayLevelChanged:@"brightness" value:[NSString stringWithFormat:@"%.0f", _gestureCurrentLevel]];
          [self showVolumeFeedback:[NSString stringWithFormat:@"亮度 %.0f%%", _gestureCurrentLevel]];
        } else {
          screen.brightness = target / 100.0;
          _gestureCurrentLevel = target;
          _brightnessScreen = screen;
          if (!_hasOriginalBrightness) {
            _originalBrightness = _gestureStartBrightness / 100.0;
            _hasOriginalBrightness = YES;
          }
          _brightnessAvailable = YES;
          [self emitDisplayLevelChanged:@"brightness" value:[NSString stringWithFormat:@"%.0f", target]];
          [self showGestureFeedback:[NSString stringWithFormat:@"亮度 %.0f%%", target] persistent:YES];
        }
      }
    } else if (_gestureAxis == OrvexGestureAxisVolume) {
      double target = MAX(0.0, MIN(100.0, _gestureStartVolume - translation.y / height * 100.0));
      if ([_gestureVolumeType isEqualToString:@"systemVolume"]) {
        if (![self setSystemVolumePercent:target]) {
          _gestureAxis = OrvexGestureAxisUnsupported;
          [self showVolumeFeedback:@"系统音量调节不可用，请使用系统控制"];
          _gestureCurrentLevel = _gestureStartVolume;
          return;
        }
      } else if (_player != nil) {
        _player.audio.volume = (int)llround(target);
        [self emitDisplayLevelChanged:@"playerVolume" value:[NSString stringWithFormat:@"%.0f", (double)_player.audio.volume]];
      }
      _gestureCurrentLevel = [self currentOutputVolumePercent];
      [self showVolumeFeedback:[NSString stringWithFormat:@"%@ %.0f%%",
          [_gestureVolumeType isEqualToString:@"systemVolume"] ? @"系统音量" : @"音量",
          [self currentOutputVolumePercent]]];
    }
    return;
  }

  if (recognizer.state == UIGestureRecognizerStateEnded ||
      recognizer.state == UIGestureRecognizerStateCancelled ||
      recognizer.state == UIGestureRecognizerStateFailed) {
    if (_gestureAxis == OrvexGestureAxisSeek && recognizer.state == UIGestureRecognizerStateEnded && (_naturalEndReached || _player.isSeekable)) {
      if (_naturalEndReached) [self stageEndedReplayPosition:_gesturePendingTimeMs];
      else {
        [self cancelPendingResumeForManualSeek];
#if ORVEX_CANONICAL_ASS_SEEK
        if ([_canonicalASSSeek seekToMilliseconds:_gesturePendingTimeMs allowOrdinaryFallback:YES] != OrvexCanonicalASSSeekRejected) {
#else
        _player.time = [VLCTime timeWithInt:(int)_gesturePendingTimeMs];
#endif
        _resumeManualSubmittedAt=CACurrentMediaTime();
        [self notifyPerfGuardDiscontinuity];
        [self emitEvent:@"progress" error:@""];
#if ORVEX_CANONICAL_ASS_SEEK
        }
#endif
      }
    }
    if (_gestureAxis == OrvexGestureAxisSeek) {
      _isSeeking = NO;
      _timeline.value = _naturalEndReached && _player.media.length.intValue > 0
          ? (float)((double)_endedReplayPositionMs / _player.media.length.intValue) : _player.position;
    }
    OrvexGestureAxis completedAxis = (OrvexGestureAxis)_gestureAxis;
    NSString *completedVolumeType = [_gestureVolumeType copy];
    double completedLevel = _gestureCurrentLevel;
    BOOL changedLevel = completedAxis == OrvexGestureAxisVolume ||
        (completedAxis == OrvexGestureAxisBrightness && _gestureStartBrightness >= 5.0);
    BOOL didRecognizeGesture = completedAxis != OrvexGestureAxisUndecided;
    _gestureAxis = OrvexGestureAxisUndecided;
    _gestureVolumeType = nil;
    // A paused finger adjustment may mount the public slider temporarily. Do
    // not leave it in the foreground when hardware observation is not allowed.
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && ![self phoneVolumeObservationAllowed])
      [_systemVolumeView removeFromSuperview];
    if (changedLevel && recognizer.state == UIGestureRecognizerStateEnded) {
      NSString *label = completedAxis == OrvexGestureAxisBrightness
          ? [NSString stringWithFormat:@"亮度 %.0f%%", completedLevel]
          : [NSString stringWithFormat:@"%@ %.0f%%",
              [completedVolumeType isEqualToString:@"systemVolume"] ? @"系统音量" : @"音量",
              completedLevel];
      if (completedAxis == OrvexGestureAxisVolume || UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showVolumeFeedback:label];
      else [self showGestureFeedback:label persistent:NO];
    } else if (didRecognizeGesture && completedAxis != OrvexGestureAxisUnsupported &&
        recognizer.state == UIGestureRecognizerStateEnded) {
      [self showGestureFeedback:@"" persistent:NO];
    }
    if (didRecognizeGesture) {
      if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
      else [self showInlineControlsAndScheduleHide];
    }
  }
}

- (BOOL)gestureSessionIsCurrent
{
  return _gestureSessionId.length > 0 && [_gestureSessionId isEqualToString:_sessionId] &&
      _gestureViewGeneration == _viewGeneration;
}

- (void)cancelActiveGestureRestoringRate:(BOOL)restoreRate
{
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && ![self phoneVolumeObservationAllowed])
    [_systemVolumeView removeFromSuperview];
  [_gestureFeedbackTimer invalidate];
  _gestureFeedbackTimer = nil;
  _gestureFeedbackLabel.hidden = YES;
  if (_gestureAxis == OrvexGestureAxisSeek && _player != nil && _player.media != nil) {
    _isSeeking = NO;
    _timeline.value = _player.position;
  }
  _gestureAxis = OrvexGestureAxisUndecided;
  _gestureVolumeType = nil;
  _gestureLongPressActive = NO;
  _gestureSpeedLockArmed = NO;
  [self hideSpeedBoostHUD];
  BOOL ownsCurrentSession = [self gestureSessionIsCurrent];
  if (restoreRate && ownsCurrentSession && _gestureTemporaryRateActive && _player != nil && _player.media != nil) {
    float restoreTarget = _gestureRestoreRate > 0 ? _gestureRestoreRate : 1.0f;
    if (fabs(_player.rate - restoreTarget) > 0.01f) {
      _player.rate = restoreTarget;
    }
    _gestureTemporaryRateActive = NO;
    [self scheduleAudioVideoResyncIfNeeded];
  } else {
    _gestureTemporaryRateActive = NO;
  }
  _gestureSessionId = nil;
  _gestureViewGeneration = 0;
}

- (void)resetTapTransportFeedback
{
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone) return;
  _tapFeedbackPolicy.reset();
  [_tapFeedbackTimer invalidate]; _tapFeedbackTimer = nil;
  _tapFeedbackLabel.hidden = YES;
}

- (CGRect)centeredFeedbackFrameInHost:(UIView *)host width:(CGFloat)width height:(CGFloat)height
{
  return CGRectMake((CGRectGetWidth(host.bounds) - width) / 2.0,
      MAX(0, (CGRectGetHeight(host.bounds) - height) / 2.0), width, height);
}

- (void)layoutTapTransportFeedback
{
  if (!_tapFeedbackLabel) return;
  UIView *host = (_isFullscreen && _fullscreenController) ? _fullscreenController.view : self;
  if (_tapFeedbackLabel.superview != host) {
    [_tapFeedbackLabel removeFromSuperview];
    [host addSubview:_tapFeedbackLabel];
  }
  CGSize size = [_tapFeedbackLabel sizeThatFits:CGSizeMake(240, 48)];
  CGFloat width = MIN(MAX(0, host.bounds.size.width - 24), MAX(64, ceil(size.width) + 28));
  _tapFeedbackLabel.frame = [self centeredFeedbackFrameInHost:host width:width height:40];
  [host bringSubviewToFront:_tapFeedbackLabel];
}

- (void)showTapTransportFeedback:(NSString *)text
{
  if (!_tapFeedbackLabel) {
    _tapFeedbackLabel = [UILabel new];
    _tapFeedbackLabel.userInteractionEnabled = NO;
    _tapFeedbackLabel.textColor = UIColor.whiteColor;
    _tapFeedbackLabel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.86];
    _tapFeedbackLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _tapFeedbackLabel.textAlignment = NSTextAlignmentCenter;
    _tapFeedbackLabel.layer.cornerRadius = 12; _tapFeedbackLabel.clipsToBounds = YES;
    _tapFeedbackLabel.accessibilityIdentifier = @"player-double-tap-feedback";
  }
  [_tapFeedbackTimer invalidate];
  _tapFeedbackLabel.text = text;
  _tapFeedbackLabel.hidden = NO;
  [self layoutTapTransportFeedback];
  unsigned long sequence = _tapFeedbackPolicy.sequence;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  _tapFeedbackTimer = [NSTimer scheduledTimerWithTimeInterval:0.9 repeats:NO block:^(NSTimer *timer) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || !owner->_tapFeedbackPolicy.acceptsTimer(sequence)) return;
    owner->_tapFeedbackLabel.hidden = YES;
    owner->_tapFeedbackTimer = nil;
  }];
}

- (void)showGestureFeedback:(NSString *)text persistent:(BOOL)persistent
{
  if (_gestureFeedbackLabel == nil) return;
  [_gestureFeedbackTimer invalidate];
  _gestureFeedbackTimer = nil;
  _gestureFeedbackLabel.text = text;
  [self layoutGestureFeedback];
  _gestureFeedbackLabel.hidden = text.length == 0;
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
  if (!persistent && text.length > 0) {
    __weak __typeof__(self) weakSelf = self;
    _gestureFeedbackTimer = [NSTimer scheduledTimerWithTimeInterval:1.1 repeats:NO block:^(NSTimer * _Nonnull timer) {
      __strong __typeof__(weakSelf) owner = weakSelf;
      if (!owner) { [timer invalidate]; return; }
      [owner hideGestureFeedback];
    }];
  }
}

- (void)layoutGestureFeedback
{
  if (_gestureFeedbackLabel == nil) return;
  CGFloat w = CGRectGetWidth(_controlsContainer.bounds);
  CGFloat h = CGRectGetHeight(_controlsContainer.bounds);
  CGFloat maxWidth = MAX(0, MIN(280, w - 24));
  CGSize content = [_gestureFeedbackLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
  CGFloat width = MIN(maxWidth, ceil(content.width) + 24);
  CGFloat height = MIN(MAX(0, h - 12), MAX(32, ceil(content.height) + 12));
  _gestureFeedbackLabel.frame = CGRectMake((w - width) / 2, (h - height) / 2, width, height);
}

- (void)hideGestureFeedback
{
  _gestureFeedbackTimer = nil;
  _gestureFeedbackLabel.hidden = YES;
}

- (void)layoutVolumeFeedback
{
  if (_volumeFeedbackLabel == nil) return;
  UIView *host = (_isFullscreen && _fullscreenController != nil) ? _fullscreenController.view : self;
  if (_volumeFeedbackLabel.superview != host) {
    [_volumeFeedbackLabel removeFromSuperview];
    [host addSubview:_volumeFeedbackLabel];
  }
  UIEdgeInsets insets = host.safeAreaInsets;
  CGFloat width = MIN(260.0, MAX(180.0, CGRectGetWidth(host.bounds) - 32.0));
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    // Keep the existing centered, 38-point badge; only its horizontal padding
    // follows content like the pause/play feedback. Long fallback text truncates.
    CGFloat textWidth = [_volumeFeedbackLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 38)].width;
    width = OrvexCompactFeedbackWidth(CGRectGetWidth(host.bounds), insets.left, insets.right, textWidth);
  }
  _volumeFeedbackLabel.frame = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone
      ? [self centeredFeedbackFrameInHost:host width:width height:38]
      : CGRectMake((CGRectGetWidth(host.bounds) - width) / 2.0, insets.top + 8.0, width, 38.0);
  [host bringSubviewToFront:_volumeFeedbackLabel];
}

- (void)showVolumeFeedback:(NSString *)text
{
  if (!_playerVisible || text.length == 0 || _volumeFeedbackLabel == nil) return;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (OrvexHUDDuplicate(_volumeFeedbackLabel.hidden, _volumeFeedbackTimer != nil, [_volumeFeedbackLabel.text isEqualToString:text])) return;
    _volumeHUDGeneration += 1;
    [_volumeFeedbackLabel.layer removeAllAnimations];
  }
  [_volumeFeedbackTimer invalidate];
  _volumeFeedbackLabel.text = text;
  _volumeFeedbackLabel.accessibilityLabel = text;
  _volumeFeedbackLabel.hidden = NO;
  _volumeFeedbackLabel.alpha = 1;
  [self layoutVolumeFeedback];
  __weak __typeof__(self) weakSelf = self;
  _volumeFeedbackTimer = [NSTimer scheduledTimerWithTimeInterval:1.1 repeats:NO block:^(NSTimer * _Nonnull timer) {
    __strong __typeof__(weakSelf) owner = weakSelf;
    if (!owner) { [timer invalidate]; return; }
    [owner fadeVolumeFeedback];
  }];
}

- (void)fadeVolumeFeedback
{
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone) { [self hideVolumeFeedback]; return; }
  _volumeFeedbackTimer = nil;
  NSUInteger generation = _volumeHUDGeneration;
  [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.18 animations:^{
    self->_volumeFeedbackLabel.alpha = 0;
  } completion:^(BOOL finished) {
    if (finished && generation == self->_volumeHUDGeneration) self->_volumeFeedbackLabel.hidden = YES;
  }];
}

- (void)hideVolumeFeedback
{
  _volumeHUDGeneration += 1;
  [_volumeFeedbackTimer invalidate];
  [_volumeFeedbackLabel.layer removeAllAnimations];
  _volumeFeedbackTimer = nil;
  _volumeFeedbackLabel.alpha = 0;
  _volumeFeedbackLabel.hidden = YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer
{
  BOOL panLongPressPair = (gestureRecognizer == _gesturePanRecognizer && otherGestureRecognizer == _gestureLongPressRecognizer) ||
      (gestureRecognizer == _gestureLongPressRecognizer && otherGestureRecognizer == _gesturePanRecognizer);
  return panLongPressPair;
}

- (BOOL)phoneGestureBlocked
{
  return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone &&
      OrvexGestureBlocked(_controlsLocked, _episodePickerOverlay != nil || _controlPopover != nil,
          _portraitSettingsOpen, _isSeeking, self.portraitEdgeTransitionActive);
}

- (BOOL)phoneVolumeObservationAllowed
{
  return !_phoneAudioInterrupted &&
      OrvexVolumeHUDAllowed(_playerVisible, _player != nil && _player.media != nil,
      UIApplication.sharedApplication.applicationState == UIApplicationStateActive,
      [self activePlaybackDisplayHost] != nil, _sessionId.length > 0);
}

- (void)phoneAudioInterrupted:(NSNotification *)notification
{
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone) return;
  BOOL began = [notification.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue] == AVAudioSessionInterruptionTypeBegan;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *strongSelf = weakSelf;
    if (!strongSelf) return;
    strongSelf->_phoneAudioInterrupted = began;
    if (began) {
      [strongSelf resetTapTransportFeedback];
      [strongSelf cancelActiveGestureRestoringRate:YES];
      [strongSelf stopSystemVolumeObservation];
      [strongSelf hideVolumeFeedback];
    } else if ([strongSelf phoneVolumeObservationAllowed]) {
      [strongSelf startSystemVolumeObservation];
    }
  });
}

- (BOOL)systemVolumeAvailable
{
#if TARGET_OS_SIMULATOR
  return NO;
#else
  return YES;
#endif
}

- (UIView *)activePlaybackDisplayHost
{
  if (!_playerVisible || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return nil;
  UIView *host = (_isFullscreen && !_isExitingFullscreen) ? _fullscreenController.view : self;
  UIWindow *window = host.window;
  UIWindowScene *scene = window.windowScene;
  if (!window || window.hidden || host.hidden || !scene || scene.activationState != UISceneActivationStateForegroundActive) return nil;
  return host;
}

- (UIScreen *)currentDisplayScreen
{
#if TARGET_OS_SIMULATOR
  return nil;
#else
  // Fullscreen video lives in the presented controller, not necessarily the RN
  // source window. Never substitute a global/foreign window when detached.
  UIView *host = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone ? [self activePlaybackDisplayHost] : self;
  UIScreen *screen = host.window.windowScene.screen;
  return screen == UIScreen.mainScreen ? screen : nil;
#endif
}

- (void)ensureSystemVolumeViewAttached
{
  if (![self systemVolumeAvailable]) return;
  UIView *volumeHost = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone ? [self activePlaybackDisplayHost] : self;
  if (!volumeHost.window) return;
  if (_systemVolumeView == nil) {
    _systemVolumeView = [[MPVolumeView alloc] initWithFrame:CGRectMake(0, 0, 160, 44)];
    UIImage *clearImage = OrvexClearVolumeImage();
    [_systemVolumeView setMinimumVolumeSliderImage:clearImage forState:UIControlStateNormal];
    [_systemVolumeView setMaximumVolumeSliderImage:clearImage forState:UIControlStateNormal];
    [_systemVolumeView setVolumeThumbImage:clearImage forState:UIControlStateNormal];
    _systemVolumeView.showsRouteButton = NO;
    _systemVolumeView.userInteractionEnabled = NO;
    _systemVolumeView.accessibilityElementsHidden = YES;
    _systemVolumeView.isAccessibilityElement = NO;
  }
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    // Reuse the same public view in the actual foreground player host. Hardware
    // HUD suppression is system behavior, not guaranteed by this placement.
    BOOL active = [self phoneVolumeObservationAllowed];
    _systemVolumeView.alpha = active ? 0.00001 : 1.0;
  }
  if (_systemVolumeView.superview != volumeHost) {
    [_systemVolumeView removeFromSuperview];
    [volumeHost insertSubview:_systemVolumeView atIndex:0];
  }
  _systemVolumeView.frame = CGRectMake(0, 0, 160, 44);
  [_systemVolumeView layoutIfNeeded];
}

- (float)currentOutputVolumePercent
{
  if ([self systemVolumeAvailable]) return _audioSession.outputVolume * 100.0f;
  return _player != nil ? (float)_player.audio.volume : 100.0f;
}

- (BOOL)setSystemVolumePercent:(double)percent
{
  if (![self systemVolumeAvailable] || !isfinite(percent)) return NO;
  [self ensureSystemVolumeViewAttached];
  UISlider *slider = nil;
  for (UIView *subview in _systemVolumeView.subviews) {
    if ([subview isKindOfClass:UISlider.class]) { slider = (UISlider *)subview; break; }
  }
  if (slider == nil || !slider.isEnabled) return NO;
  slider.value = (float)(MAX(0.0, MIN(100.0, percent)) / 100.0);
  _ignoreVolumeFeedbackUntil = NSProcessInfo.processInfo.systemUptime + 0.4;
  [slider sendActionsForControlEvents:UIControlEventValueChanged];
  [slider sendActionsForControlEvents:UIControlEventTouchUpInside];
  return YES;
}

- (BOOL)setDisplayBrightnessPercent:(double)percent
{
  UIScreen *screen = [self currentDisplayScreen];
  if (screen == nil || !isfinite(percent)) return NO;
  if (!_hasOriginalBrightness || _brightnessScreen != screen) {
    [self restoreBrightness];
    _brightnessScreen = screen;
    _originalBrightness = screen.brightness;
    _hasOriginalBrightness = YES;
  }
  _brightnessAvailable = YES;
  screen.brightness = (CGFloat)(MAX(5.0, MIN(100.0, percent)) / 100.0);
  return YES;
}

- (void)restoreBrightness
{
  if (_hasOriginalBrightness && _brightnessScreen != nil) {
    _brightnessScreen.brightness = _originalBrightness;
  }
  _brightnessScreen = nil;
  _hasOriginalBrightness = NO;
  _brightnessAvailable = NO;
}

- (void)emitDisplayLevelChanged:(NSString *)controlType value:(NSString *)value
{
  if (_eventEmitter == nullptr || _sessionId.length == 0) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  emitter->onPlaybackEvent({
      "displayLevelChanged",
      _sessionId.UTF8String ?: "",
      _mediaId.UTF8String ?: "",
      _relativePath.UTF8String ?: "",
      _mediaName.UTF8String ?: "",
      (int)position,
      (int)duration,
      _player.isPlaying,
      "",
      "",
      controlType.UTF8String ?: "",
      value.UTF8String ?: "",
      "",
      "",
      std::to_string(_viewGeneration),
  });
}

- (void)emitDisplayLevels
{
  if (_sessionId.length == 0 || _player == nil || _player.media == nil) return;
  NSString *volumeType = [self systemVolumeAvailable] ? @"systemVolume" : @"playerVolume";
  [self emitDisplayLevelChanged:volumeType
                          value:[NSString stringWithFormat:@"%.0f", [self currentOutputVolumePercent]]];
  UIScreen *screen = [self currentDisplayScreen];
  if (screen == nil) {
    _brightnessAvailable = NO;
    [self emitDisplayLevelChanged:@"brightness" value:@"unavailable"];
  } else {
    _brightnessAvailable = YES;
    [self emitDisplayLevelChanged:@"brightness"
                            value:[NSString stringWithFormat:@"%.0f", screen.brightness * 100.0]];
  }
}

- (void)startSystemVolumeObservation
{
  if (_sessionId.length == 0 || _player == nil || _player.media == nil) return;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && ![self phoneVolumeObservationAllowed]) return;
  if ([self systemVolumeAvailable]) {
    [self ensureSystemVolumeViewAttached];
    if (!_observingSystemVolume) {
      _observingSystemVolume = YES;
      _volumeObservationEpoch += 1;
      [_audioSession addObserver:self forKeyPath:@"outputVolume"
                         options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld
                         context:OrvexOutputVolumeObservationContext];
      __weak RCTOrvexVLCPlayer *weakSelf = self;
      _volumeRouteObserver = [NSNotificationCenter.defaultCenter
          addObserverForName:AVAudioSessionRouteChangeNotification object:_audioSession
          queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *notification) {
        RCTOrvexVLCPlayer *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_playerVisible) {
          strongSelf->_ignoreVolumeFeedbackUntil = NSProcessInfo.processInfo.systemUptime + 0.4;
          strongSelf->_volumeRouteFeedbackUntil = strongSelf->_ignoreVolumeFeedbackUntil;
          [strongSelf emitDisplayLevelChanged:@"systemVolume"
                                       value:[NSString stringWithFormat:@"%.0f", [strongSelf currentOutputVolumePercent]]];
        }
      }];
    }
  }
  [self emitDisplayLevels];
}

- (void)stopSystemVolumeObservation
{
  _volumeObservationEpoch += 1;
  if (_observingSystemVolume) {
    @try {
      [_audioSession removeObserver:self forKeyPath:@"outputVolume" context:OrvexOutputVolumeObservationContext];
    } @catch (__unused NSException *exception) {}
    _observingSystemVolume = NO;
  }
  if (_volumeRouteObserver != nil) {
    [NSNotificationCenter.defaultCenter removeObserver:_volumeRouteObserver];
    _volumeRouteObserver = nil;
  }
  [_systemVolumeView removeFromSuperview];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context
{
  if (context == OrvexOutputVolumeObservationContext && [keyPath isEqualToString:@"outputVolume"]) {
    NSNumber *oldNumber = [change[NSKeyValueChangeOldKey] respondsToSelector:@selector(doubleValue)]
        ? change[NSKeyValueChangeOldKey] : nil;
    NSNumber *newNumber = [change[NSKeyValueChangeNewKey] respondsToSelector:@selector(doubleValue)]
        ? change[NSKeyValueChangeNewKey] : nil;
    __weak __typeof__(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
      __strong __typeof__(weakSelf) strongSelf = weakSelf;
      if (strongSelf == nil) return;
      double currentVolume = strongSelf->_audioSession.outputVolume;
      double oldValue = oldNumber != nil ? oldNumber.doubleValue : currentVolume;
      double newValue = newNumber != nil ? newNumber.doubleValue : currentVolume;
      NSUInteger observationEpoch = strongSelf->_volumeObservationEpoch;
      NSUInteger generation = strongSelf->_viewGeneration;
      NSString *session = [strongSelf->_sessionId copy];
      if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone &&
          !OrvexVolumeCallbackCurrent(strongSelf->_observingSystemVolume, strongSelf->_volumeObservationEpoch, observationEpoch,
              strongSelf->_viewGeneration, generation, [session isEqualToString:strongSelf->_sessionId],
              [strongSelf phoneVolumeObservationAllowed])) return;
      if (strongSelf->_playerVisible && strongSelf->_sessionId.length > 0) {
        [strongSelf emitDisplayLevelChanged:@"systemVolume"
                                     value:[NSString stringWithFormat:@"%.0f", [strongSelf currentOutputVolumePercent]]];
        if (fabs(oldValue - newValue) > 0.001 && strongSelf->_player.media != nil &&
            NSProcessInfo.processInfo.systemUptime >= (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone
                ? strongSelf->_volumeRouteFeedbackUntil : strongSelf->_ignoreVolumeFeedbackUntil)) {
          [strongSelf showVolumeFeedback:[NSString stringWithFormat:@"系统音量 %.0f%%", [strongSelf currentOutputVolumePercent]]];
        }
      }
    });
    return;
  }
  [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

@end
