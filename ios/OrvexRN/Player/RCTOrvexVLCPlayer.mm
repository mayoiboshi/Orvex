#import "RCTOrvexVLCPlayer+Private.h"
#import "../OrvexMountedGlassView.h"
#import "../OrvexGlassTrace.h"
#import "../OrvexGesturePolicy.h"
#import <React/UIView+React.h>
#import <react/renderer/components/OrvexNativeSpec/ComponentDescriptors.h>
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#include <algorithm>
#include <cmath>

using namespace facebook::react;

static NSURL *OrvexBuildAuthorizedRemoteURL(NSURL *cleanURL, NSString *authKey, NSString *authUser, NSString *expectedHost)
{
  if (!cleanURL || cleanURL.isFileURL || authKey.length == 0 || expectedHost.length == 0) {
    return cleanURL;
  }
  NSString *scheme = cleanURL.scheme.lowercaseString;
  NSString *host = cleanURL.host.lowercaseString;
  if ((![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) ||
      host.length == 0 || ![host isEqualToString:expectedHost.lowercaseString]) {
    return cleanURL;
  }
  NSURLComponents *components = [NSURLComponents componentsWithURL:cleanURL resolvingAgainstBaseURL:NO];
  if (!components || components.user.length > 0 || components.password.length > 0) {
    return cleanURL;
  }
  NSString *secret = OrvexSecureStoreCopySecretForKey(authKey);
  if (secret.length == 0) {
    return cleanURL;
  }
  components.user = authUser.length > 0 ? authUser : @"";
  components.password = secret;
  return components.URL ?: cleanURL;
}

@implementation RCTOrvexVLCPlayer

- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexVLCPlayerProps>();
    _props = defaultProps;
    _preferredFit = @"full";
    _currentFit = @"full";
    _subtitleFontScale = OrvexSubtitleStyleLoad().fontScale;
    _touchGesturesEnabled = YES;
    _playerVisible = YES;
    _audioSession = AVAudioSession.sharedInstance;
    OrvexTestDiagnostic(@"player_host_created");
    _gestureAxis = OrvexGestureAxisUndecided;
    _episodeQueueItems = @[];
    _episodeQueueCurrentIndex = -1;
    _episodeAccentColor = OrvexColorFromHex(@"#366DC2");
    _episodeThumbnailRequests = [NSMutableSet new];
    _cancelledSubtitlePickers = [NSHashTable weakObjectsHashTable];
    self.backgroundColor = UIColor.blackColor;
    self.clipsToBounds = YES;

#if ORVEX_CANONICAL_ASS_DRAWABLE
    _videoView = [[OrvexCanonicalASSDrawable alloc] initWithFrame:CGRectZero];
#elif ORVEX_NATIVE_PIP_DRAWABLE
    OrvexNativePiPDrawable *pipDrawable = [[OrvexNativePiPDrawable alloc] initWithFrame:CGRectZero];
    __weak RCTOrvexVLCPlayer *weakPiPViewHost = self;
    pipDrawable.onPiPStateChanged = ^(BOOL ready, BOOL active) {
      dispatch_async(dispatch_get_main_queue(), ^{
        [weakPiPViewHost handleNativePiPStateChangedReady:ready active:active];
      });
    };
    _videoView = pipDrawable;
#else
    _videoView = [[UIView alloc] initWithFrame:CGRectZero];
#endif
    _videoView.backgroundColor = UIColor.blackColor;
    _videoView.userInteractionEnabled = YES;
    [self addSubview:_videoView];
    [self setupDanmakuViews];
    [self setupStatsHUDView];
    [self setupCastViews];

    _inlineTapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleInlineVideoTap:)];
    _inlineTapRecognizer.cancelsTouchesInView = NO;
    _inlineTapRecognizer.delegate = self;
    [_videoView addGestureRecognizer:_inlineTapRecognizer];
    _gestureDoubleTapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleGestureDoubleTap:)];
    _gestureDoubleTapRecognizer.numberOfTapsRequired = 2;
    _gestureDoubleTapRecognizer.cancelsTouchesInView = NO;
    _gestureDoubleTapRecognizer.delegate = self;
    [_videoView addGestureRecognizer:_gestureDoubleTapRecognizer];
    [_inlineTapRecognizer requireGestureRecognizerToFail:_gestureDoubleTapRecognizer];
    _gesturePanRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleGesturePan:)];
    _gesturePanRecognizer.maximumNumberOfTouches = 1;
    _gesturePanRecognizer.cancelsTouchesInView = NO;
    _gesturePanRecognizer.delegate = self;
    [_videoView addGestureRecognizer:_gesturePanRecognizer];
    _gestureLongPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleGestureLongPress:)];
    _gestureLongPressRecognizer.minimumPressDuration = 0.5;
    _gestureLongPressRecognizer.cancelsTouchesInView = NO;
    _gestureLongPressRecognizer.delegate = self;
    [_videoView addGestureRecognizer:_gestureLongPressRecognizer];

    [self createPlayerForCurrentSession];

    [self buildControls];
    [self startProgressTimerIfNeeded];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(phoneAudioInterrupted:)
                   name:AVAudioSessionInterruptionNotification object:_audioSession];
    [center addObserver:self selector:@selector(fullscreenWillResignActive)
                   name:UIApplicationWillResignActiveNotification object:nil];
    [center addObserver:self selector:@selector(subtitleTransparencyChanged:)
                   name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(fullscreenDidBecomeActive)
                   name:UIApplicationDidBecomeActiveNotification object:nil];
    [center addObserver:self selector:@selector(playerDidEnterBackground)
                   name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:self selector:@selector(playerWillEnterForeground)
                   name:UIApplicationWillEnterForegroundNotification object:nil];
    [center addObserver:self selector:@selector(aiSubtitleStateDidChange:)
                   name:OrvexAISubtitleBridge.jobStateChangedNotification object:nil];
    [center addObserver:self selector:@selector(aiSubtitleStateDidChange:)
                   name:OrvexAISubtitleBridge.modelStateChangedNotification object:nil];
    [center addObserver:self selector:@selector(handleDanmakuPreferencesChanged:)
                   name:OrvexDanmakuPreferencesDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(handleCastStateNotification:)
                   name:OrvexDLNACastStateDidChangeNotification object:nil];
  }
  return self;
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  // Fabric may pass an empty oldProps shared_ptr on the first mount. Prefer
  // that snapshot when present, otherwise compare against the cached/default
  // props captured before the superclass installs the new props.
  Props::Shared previousPropsSnapshot = oldProps ? oldProps : _props;
  if (!previousPropsSnapshot) {
    static const auto fallbackProps = std::make_shared<const OrvexVLCPlayerProps>();
    previousPropsSnapshot = fallbackProps;
  }
  [super updateProps:props oldProps:oldProps];
  const auto &newProps = static_cast<const OrvexVLCPlayerProps &>(*props);
  const auto &previousProps = static_cast<const OrvexVLCPlayerProps &>(*previousPropsSnapshot);
  // Metadata-only changes must never reopen the source or reset playback.
  _displayTitle = [NSString stringWithUTF8String:newProps.displayTitle.c_str()];
  _landscapeStatus.displayTitle = _displayTitle.length > 0 ? _displayTitle : _mediaName;
  const BOOL preferredRateChanged = fabs(newProps.preferredRate - previousProps.preferredRate) > 0.001;
  const BOOL preferredFitChanged = newProps.preferredFit != previousProps.preferredFit;
  const BOOL sourceChanged = newProps.sourcePath != previousProps.sourcePath ||
      newProps.sourceFolderGrant != previousProps.sourceFolderGrant ||
      newProps.sourceFolderPath != previousProps.sourceFolderPath ||
      newProps.sourceFolderRootId != previousProps.sourceFolderRootId ||
      newProps.sourceFolderEntryId != previousProps.sourceFolderEntryId ||
      newProps.sourceFileGrant != previousProps.sourceFileGrant ||
      newProps.sourceFileIdentity != previousProps.sourceFileIdentity ||
      newProps.sourceHttpAuthKey != previousProps.sourceHttpAuthKey ||
      newProps.sourceHttpAuthUser != previousProps.sourceHttpAuthUser ||
      newProps.sourceHttpUserAgent != previousProps.sourceHttpUserAgent ||
      newProps.sessionId != previousProps.sessionId ||
      newProps.startPositionMs != previousProps.startPositionMs;
  _sourceHttpAuthKey = newProps.sourceHttpAuthKey.empty()
      ? nil
      : [NSString stringWithUTF8String:newProps.sourceHttpAuthKey.c_str()];
  _sourceHttpAuthUser = newProps.sourceHttpAuthUser.empty()
      ? nil
      : [NSString stringWithUTF8String:newProps.sourceHttpAuthUser.c_str()];
  _sourceHttpUserAgent = newProps.sourceHttpUserAgent.empty()
      ? nil
      : [NSString stringWithUTF8String:newProps.sourceHttpUserAgent.c_str()];
  if(sourceChanged) _sourceOpenRequest += 1;
  if(sourceChanged) [self invalidateSubtitleDirectoryContext:YES];
  if(sourceChanged) {
    [self teardownDanmaku];
    [self notifyPerfGuardDiscontinuity];
    [self updateStatsHUDVisibilityAndTimer];
  }
  _reduceTransparency = newProps.reduceTransparency;
  BOOL wasPlayerVisible = _playerVisible;
  _playerVisible = newProps.playerVisible;
  if (!_playerVisible) _landscapeStatus.enabled = NO;
  BOOL portraitChanged = _portraitChrome != newProps.portraitChrome;
  BOOL portraitSettingsChanged = _portraitSettingsOpen != newProps.portraitSettingsOpen;
  _portraitChrome = newProps.portraitChrome;
  _portraitSettingsOpen = newProps.portraitSettingsOpen;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && portraitSettingsChanged && _portraitSettingsOpen) {
    [self resetTapTransportFeedback];
    [self cancelActiveGestureRestoringRate:YES];
    [self hideVolumeFeedback];
  }
  if (portraitChanged || portraitSettingsChanged || (_portraitChrome && wasPlayerVisible != _playerVisible)) {
    [self showInlineControlsAndScheduleHide];
    [self setNeedsLayout];
  }
  _touchGesturesEnabled = newProps.touchGestures;
  [self updateTouchGestureAvailability];
  if (wasPlayerVisible && !_playerVisible) {
    [self resetTapTransportFeedback];
    [self restoreBrightness];
    [self updateDanmakuVisibilityAndChrome];
    [self updateStatsHUDVisibilityAndTimer];
    [self cancelActiveGestureRestoringRate:YES];
    [self stopSystemVolumeObservation];
    [self hideVolumeFeedback];
    _skipIntroButton.hidden = YES;
  } else if (!wasPlayerVisible && _playerVisible && _player.media != nil) {
    [self startSystemVolumeObservation];
    [self emitDisplayLevels];
    [self updateDanmakuVisibilityAndChrome];
    [self updateStatsHUDVisibilityAndTimer];
    [self syncDanmakuPlaybackForceSeek:NO];
  }
  _preferredRate = newProps.preferredRate > 0 ? newProps.preferredRate : 1.0f;
  _preferredFit = newProps.preferredFit.empty()
      ? @"full"
      : [NSString stringWithUTF8String:newProps.preferredFit.c_str()];
  NSString *controlCommand = newProps.controlCommand.empty()
      ? @""
      : [NSString stringWithUTF8String:newProps.controlCommand.c_str()];
  NSString *opaqueColor = [NSString stringWithUTF8String:newProps.opaqueColor.c_str()];
  _opaqueControlColor = OrvexColorFromHex(opaqueColor);
  NSString *episodeAccentColor = [NSString stringWithUTF8String:newProps.episodeAccentColor.c_str()];
  if (episodeAccentColor.length > 0) _episodeAccentColor = OrvexColorFromHex(episodeAccentColor);
  NSString *episodeQueueJSON = [NSString stringWithUTF8String:newProps.episodeQueueJson.c_str()];
  if (![_episodeQueueJSON isEqualToString:episodeQueueJSON]) {
    _episodeQueueJSON = [episodeQueueJSON copy];
    [self updateEpisodeQueueFromJSON:episodeQueueJSON];
  }
  [self updateControlGlassEffects];
  if (sourceChanged) {
    if (!newProps.sourcePath.empty()) {
      NSString *path = [NSString stringWithUTF8String:newProps.sourcePath.c_str()];
      NSString *mediaId = newProps.sourceMediaId.empty()
          ? @""
          : [NSString stringWithUTF8String:newProps.sourceMediaId.c_str()];
      NSString *sessionId = newProps.sessionId.empty()
          ? NSUUID.UUID.UUIDString.lowercaseString
          : [NSString stringWithUTF8String:newProps.sessionId.c_str()];
      NSString *folderGrant = newProps.sourceFolderGrant.empty()
          ? @""
          : [NSString stringWithUTF8String:newProps.sourceFolderGrant.c_str()];
      NSString *folderPath = newProps.sourceFolderPath.empty()
          ? @""
          : [NSString stringWithUTF8String:newProps.sourceFolderPath.c_str()];
      [self openRelativePath:path
                    mediaId:mediaId
                  sessionId:sessionId
             startPositionMs:newProps.startPositionMs
                 folderGrant:folderGrant
                  folderPath:folderPath
                   fileGrant:[NSString stringWithUTF8String:newProps.sourceFileGrant.c_str()]
                fileIdentity:[NSString stringWithUTF8String:newProps.sourceFileIdentity.c_str()]
                folderRootId:[NSString stringWithUTF8String:newProps.sourceFolderRootId.c_str()]
               folderEntryId:[NSString stringWithUTF8String:newProps.sourceFolderEntryId.c_str()]];
    }
  }
  [self updateEpisodePickerButton];
  if (![controlCommand isEqualToString:_lastControlCommand]) {
    _lastControlCommand = [controlCommand copy];
    [self applyControlCommand:controlCommand];
  }
  if (!sourceChanged && _player.media != nil && (preferredRateChanged || preferredFitChanged)) {
    NSUInteger generation = _viewGeneration;
    NSString *sessionId = [_sessionId copy];
    dispatch_async(dispatch_get_main_queue(), ^{
      if (generation != self->_viewGeneration || ![sessionId isEqualToString:self->_sessionId] || self->_player.media == nil) return;
      if (preferredRateChanged) {
        self->_activeControlType = @"rate";
        if (fabs(self->_player.rate - self->_preferredRate) > 0.01f) {
          self->_player.rate = self->_preferredRate;
        }
        [self syncDanmakuPlaybackForceSeek:NO];
        float actualRate = self->_player.rate;
        BOOL applied = fabs(actualRate - self->_preferredRate) <= 0.01;
        [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                     requestId:@"" value:OrvexFormatRateValue(actualRate)
                         error:applied ? nil : @"VLC 未应用保存的播放速度"];
      }
      if (preferredFitChanged) {
        self->_activeControlType = @"fit";
        self->_currentFit = self->_preferredFit;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      [self updateNowPlayingInfo];
#endif
        BOOL applied = [self applyFit:self->_preferredFit requestId:nil];
        [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                     requestId:@"" value:self->_preferredFit
                         error:applied ? nil : @"VLC 未应用保存的画面适配"];
      }
    });
  }
}

- (void)createPlayerForCurrentSession
{
  if (_player != nil) return;
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  VLCMediaPlayer *player = OrvexSubtitleStyleIsDefault(style)
      ? [[VLCMediaPlayer alloc] init]
      : [[VLCMediaPlayer alloc] initWithOptions:OrvexSubtitleStylePlayerOptions()];
  player.drawable = _videoView;
#if ORVEX_NATIVE_PIP_DRAWABLE
  if ([_videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
    [(OrvexNativePiPDrawable *)_videoView bindPlayer:player];
  }
#endif
  @synchronized(self) {
    _player = player;
  }
  [self applySavedVideoAdjustToPlayer];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  VLCMediaPlayer *source = _player;
  __weak VLCMediaPlayer *weakSource = source;
  __weak RCTOrvexVLCPlayer *weakHost = self;
  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  BOOL (^matchesOwner)(RCTOrvexVLCPlayer *, VLCMediaPlayer *) = ^BOOL(RCTOrvexVLCPlayer *host, VLCMediaPlayer *player) {
    return host && player && player == host->_player && session.length > 0 &&
        generation == host->_viewGeneration && [session isEqualToString:host->_sessionId];
  };
  OrvexModernProductionTransportRelay *relay = [OrvexModernProductionTransportRelay new];
  relay.onState = ^(VLCMediaPlayerState state) {
    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *host = weakHost;
      if (matchesOwner(host, weakSource)) [host processObservedPlaybackState:state];
    });
  };
  relay.onTime = ^(NSNotification *notification) {
    VLCMediaPlayer *callbackPlayer = notification.object;
    if (callbackPlayer != weakSource) return;
    BOOL playing = callbackPlayer.isPlaying;
    NSInteger position = MAX(0, callbackPlayer.time.intValue);
    NSTimeInterval observedAt = CACurrentMediaTime();
    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *host = weakHost;
      if (matchesOwner(host, callbackPlayer))
        [host processObservedTimeAt:observedAt position:position playing:playing];
    });
  };
  relay.onStopping = ^(VLCMediaPlayer *player, VLCMedia *media, VLCMediaPlayerStoppingReason reason) {
    if (player != weakSource || media == nil) return;
    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *host = weakHost;
      if (!matchesOwner(host, player) || player.media != media) return;
      if (reason == VLCMediaPlayerStoppingReasonError) host->_playbackErrorObserved = YES;
      if (reason == VLCMediaPlayerStoppingReasonEndOfStream && !host->_playbackErrorObserved &&
          player.state != VLCMediaPlayerStateError && !host->_naturalEndReached) {
        host->_subtitlePlaybackPaused = NO;
        if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
          [host stopSystemVolumeObservation];
          [host hideVolumeFeedback];
          [host cancelActiveGestureRestoringRate:YES];
        }
        [host completeNaturalPlaybackEnd];
      }
    });
  };
  _modernTransportRelay = relay;
  source.delegate = relay;
#else
  _player.delegate = self;
#endif
}

- (void)startProgressTimerIfNeeded
{
  if (_progressTimer != nil) return;
  __weak __typeof__(self) weakSelf = self;
  _progressTimer = [NSTimer scheduledTimerWithTimeInterval:0.4 repeats:YES block:^(NSTimer * _Nonnull timer) {
    __strong __typeof__(weakSelf) owner = weakSelf;
    if (!owner) { [timer invalidate]; return; }
    [owner refreshProgress];
  }];
}

- (void)stageEndedReplayPosition:(NSInteger)milliseconds
{
  if (!_naturalEndReached || _player.media == nil) return;
  NSInteger duration = MAX(0, _player.media.length.intValue);
  if (duration <= 0) return;
  _endedReplayPositionMs = MAX(0, MIN(duration, milliseconds));
  _pausedSeekTargetMs = @(_endedReplayPositionMs);
  _timeline.value = (float)((double)_endedReplayPositionMs / duration);
  NSInteger seconds = _endedReplayPositionMs / 1000;
  _seekTargetLabel.text = [NSString stringWithFormat:@"定位目标 %02ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
  _seekTargetLabel.hidden = NO;
  // Keep completed history terminal. Play explicitly opens this position in a
  // new session; scrubbing at EOF never resumes or checkpoints the dead input.
  [self layoutOverlayControls];
}

- (void)skipBy:(NSInteger)milliseconds
{
  [self resetTapTransportFeedback];
  if (_castActive) {
    OrvexDLNACastManager *mgr = [OrvexDLNACastManager sharedManager];
    double nextSec = MAX(0.0, mgr.positionSec + ((double)milliseconds / 1000.0));
    [mgr seekToSeconds:nextSec];
    return;
  }
  if (_naturalEndReached) {
    NSInteger base = _pausedSeekTargetMs ? _pausedSeekTargetMs.integerValue : _player.time.intValue;
    [self stageEndedReplayPosition:base + milliseconds];
    return;
  }
  if (_player.media == nil || !_player.isSeekable || _player.media.length.intValue <= 0) {
#if ORVEX_TEST_DIAGNOSTICS
    NSLog(@"[OrvexTestDiagnostic] skip unavailable seekable=%d duration=%d", _player.isSeekable, _player.media.length.intValue);
#endif
    return;
  }
  [self cancelPendingResumeForManualSeek];
  NSInteger base = (!_player.isPlaying && _pausedSeekTargetMs) ? _pausedSeekTargetMs.integerValue : _player.time.intValue;
  NSInteger target = MAX(0, MIN(_player.media.length.intValue, base + milliseconds));
  // Use the same normalized seek path as the timeline. Do not resume a paused
  // player and do not synthesize progress: the label remains VLC's readback.
  BOOL wasPaused = !_player.isPlaying;
#if ORVEX_CANONICAL_ASS_SEEK
  if ([_canonicalASSSeek seekToMilliseconds:target allowOrdinaryFallback:YES] == OrvexCanonicalASSSeekRejected) return;
#else
  _player.position = (float)((double)target / (double)_player.media.length.intValue);
#endif
  _resumeManualSubmittedAt=CACurrentMediaTime();
  // VLCKit 3 keeps public time/position cached while paused even though the
  // decoded video frame seeks. Keep requested intent explicit and separate from
  // confirmed progress; never write this value to events or playback history.
  if (wasPaused) {
    _pausedSeekTargetMs = @(target);
    NSInteger seconds = target / 1000;
    _seekTargetLabel.text = [NSString stringWithFormat:@"定位目标 %02ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
  } else {
    _pausedSeekTargetMs = nil; _seekTargetLabel.hidden = YES;
  }
#if ORVEX_TEST_DIAGNOSTICS
  NSLog(@"[OrvexTestDiagnostic] skip accepted target=%ld actual=%d seekable=%d playing=%d position=%.4f", (long)target, _player.time.intValue, _player.isSeekable, _player.isPlaying, _player.position);
  NSUInteger generation = _viewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *strongSelf = weakSelf;
    if (strongSelf == nil || strongSelf->_viewGeneration != generation) return;
    NSLog(@"[OrvexTestDiagnostic] skip readback actual=%d seekable=%d playing=%d position=%.4f", strongSelf->_player.time.intValue, strongSelf->_player.isSeekable, strongSelf->_player.isPlaying, strongSelf->_player.position);
  });
#endif
  [self refreshProgress];
  [self syncDanmakuPlaybackForceSeek:YES];
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
}
- (void)skipBack { [self skipBy:-10000]; }
- (void)skipForward { [self skipBy:10000]; }
- (void)selectAdjacentEpisode:(NSInteger)offset
{
  NSInteger index = _episodeQueueCurrentIndex + offset;
  if (![_episodeQueueSessionId isEqualToString:_sessionId] || index < 0 || index >= (NSInteger)_episodeQueueItems.count) return;
  _activeControlType = @"episodeSelection";
  [self emitControlEvent:@"episodeSelected" requestId:@"" value:[NSString stringWithFormat:@"%ld", (long)index] error:nil];
}
- (void)previousEpisode { [self selectAdjacentEpisode:-1]; }
- (void)nextEpisode { [self selectAdjacentEpisode:1]; }
- (void)requestOverlayControl:(NSString *)type value:(NSString *)value
{
  if (_player.media == nil || _sessionId.length == 0) return;
  [self closeControlPopover];
  _activeControlType = type;
  [self emitControlEvent:@"controlRequested" requestId:@"" value:value error:nil];
}
- (void)toggleVideoFit
{
  NSString *nextFit = [_currentFit isEqualToString:@"full"] ? @"stretch"
      : ([_currentFit isEqualToString:@"stretch"] ? @"fill" : @"full");
  [self applyNativeFitMode:nextFit];
}
- (void)showSpeedPopover { [self showControlPopover:@"rate"]; }
- (void)showSubtitlePopover {
  if (_isFullscreen && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) [self showSubtitlePanelPage:@"root"];
  else [self showControlPopover:@"subtitle"];
}
- (void)showAudioPopover { [self showControlPopover:@"audio"]; }
- (void)showSettingsPopover { [self showControlPopover:@"settings"]; }

- (NSString *)safeFileNameFromURL:(NSURL *)url
{
  NSString *name = url.lastPathComponent ?: @"video";
  NSCharacterSet *unsafe = [NSCharacterSet characterSetWithCharactersInString:@"/\\:\n\r\t"];
  NSArray<NSString *> *parts = [name componentsSeparatedByCharactersInSet:unsafe];
  name = [parts componentsJoinedByString:@"_"];
  NSMutableString *safe = [NSMutableString string];
  NSCharacterSet *controls = NSCharacterSet.controlCharacterSet;
  for (NSUInteger index = 0; index < name.length; index++) {
    unichar character = [name characterAtIndex:index];
    if ([controls characterIsMember:character]) {
      [safe appendString:@"_"];
    } else {
      [safe appendFormat:@"%C", character];
    }
  }
  if (safe.length == 0 || [safe isEqualToString:@"."] || [safe isEqualToString:@".."] ) {
    return @"video";
  }
  return safe;
}

- (NSURL *)URLForRelativePath:(NSString *)relativePath
{
  return OrvexURLForRelativePath(relativePath);
}

- (void)openRelativePath:(NSString *)relativePath
                 mediaId:(NSString *)mediaId
               sessionId:(NSString *)sessionId
          startPositionMs:(int)startPositionMs
             folderGrant:(NSString *)folderGrant
              folderPath:(NSString *)folderPath
               fileGrant:(NSString *)fileGrant
            fileIdentity:(NSString *)fileIdentity
            folderRootId:(NSString *)folderRootId
           folderEntryId:(NSString *)folderEntryId
{
  NSDictionary *memoryScope = !fileGrant.length && folderGrant.length
    ? @{@"root":folderRootId ?: @"", @"entry":folderEntryId ?: @"", @"path":folderPath ?: @"", @"grant":folderGrant} : nil;
  NSUInteger request=++_sourceOpenRequest;
  NSUInteger generation=_viewGeneration;
  NSString *previousSession=[_sessionId copy];
  NSString *lowerPath = relativePath.lowercaseString;
  if ([lowerPath hasPrefix:@"http://"] || [lowerPath hasPrefix:@"https://"]) {
    NSURL *remoteUrl = [NSURL URLWithString:relativePath];
    BOOL validRemote = (remoteUrl != nil && remoteUrl.host.length > 0);
    NSError *remoteError = validRemote ? nil : [NSError errorWithDomain:@"OrvexRemoteStream" code:1 userInfo:@{NSLocalizedDescriptionKey: @"远端视频直链无效"}];
    [self openResolvedURL:(validRemote ? remoteUrl : nil) scope:nil sourceError:remoteError relativePath:relativePath
                    mediaId:mediaId sessionId:sessionId startPositionMs:startPositionMs
               externalSource:NO memoryScope:nil];
    return;
  }
  if(fileGrant.length || folderGrant.length) {
    _sourceOpeningPending = YES;
    if (_player.media == nil) {
      _titleLabel.text = @"正在打开视频…";
      [self setNeedsLayout];
    }
    BOOL useAuthorizedReference = fileGrant.length || (folderGrant.length && fileIdentity.length);
    __weak RCTOrvexVLCPlayer *weakSelf=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
      OrvexFolderScope *scope=nil; NSError *error=nil;
      NSURL *url = useAuthorizedReference
          ? OrvexURLForAuthorizedReference(fileGrant,fileIdentity,folderGrant,folderPath,&scope,&error)
          : OrvexURLForFolderPath(folderGrant,folderPath,&scope,&error);
      if(useAuthorizedReference && !url) error=OrvexFileReferenceError(5); // Never forward provider URLs in localized errors.
      dispatch_async(dispatch_get_main_queue(), ^{
        RCTOrvexVLCPlayer *owner=weakSelf;
        if(!owner || owner->_sourceOpenRequest!=request || owner->_viewGeneration!=generation ||
           ![(owner->_sessionId ?: @"") isEqualToString:previousSession ?: @""]) return;
        // Completion owns the scope until transferred; stale callbacks only release it.
        [owner openResolvedURL:url scope:scope sourceError:error relativePath:relativePath
                        mediaId:mediaId sessionId:sessionId startPositionMs:startPositionMs
                   externalSource:YES memoryScope:memoryScope];
      });
    });
    return;
  }
  OrvexFolderScope *scope=nil; NSError *error=nil;
  NSURL *url=[self URLForRelativePath:relativePath];
  [self openResolvedURL:url scope:scope sourceError:error relativePath:relativePath
               mediaId:mediaId sessionId:sessionId startPositionMs:startPositionMs
          externalSource:NO memoryScope:memoryScope];
}

- (void)openResolvedURL:(NSURL *)url scope:(OrvexFolderScope *)nextFolderScope
           sourceError:(NSError *)folderSourceError relativePath:(NSString *)relativePath
               mediaId:(NSString *)mediaId sessionId:(NSString *)sessionId
       startPositionMs:(int)startPositionMs externalSource:(BOOL)externalSource memoryScope:(NSDictionary *)memoryScope
{
  [self resetTapTransportFeedback];
  _sourceOpeningPending = NO;
  OrvexTestDiagnostic(@"media_open_requested");
  _phonePauseRequested = NO;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    [self stopSystemVolumeObservation];
    [self hideVolumeFeedback];
    _skipIntroButton.hidden = YES;
  }
  [self cancelActiveGestureRestoringRate:YES];
  [self restoreBrightness];
  [self teardownDanmaku];
  [self notifyPerfGuardDiscontinuity];
  [self closeEpisodePickerOverlay];
  [self cancelPendingExternalSubtitlePicker];
  // Rescue the old live surface before changing the session/generation guard.
  [self discardPortraitReturnProjection];
  @synchronized(self) {
    _viewGeneration += 1;
  }
  _lastControlRequestId = 0;
  _lastTracksJSON = nil;
  _defaultAudioTrackIndex = -1;
  _defaultSubtitleTrackIndex = -1;
  _audioTracksReady = NO;
  _subtitleTracksReady = NO;
  _audioDefaultCaptured = NO;
  _subtitleDefaultCaptured = NO;
  _subtitleSlotIndex = 0;
  _primarySubtitleToken = nil;
  _secondarySubtitleToken = nil;
  _lastSyncedObservedSubtitles = @[];
  if (url == nil) {
    OrvexTestDiagnostic(@"media_open_unavailable");
    [self stopCastingAndRestoreLocal:NO];
    _preservingSleepTimerForOpen = YES;
  [self releaseCurrentMedia];
  _preservingSleepTimerForOpen = NO;
    _mediaId = mediaId;
    _relativePath = relativePath;
    @synchronized(self) {
      _sessionId = sessionId;
    }
    _titleLabel.text = externalSource ? @"文件授权不可用，请重新授权" : @"媒体文件已不可用，请重新导入";
    [self setNeedsLayout];
    _playButton.enabled = NO;
    _timeline.value = 0;
    if ([self usesPortraitChrome]) [self showInlineControlsAndScheduleHide];
    [self emitEvent:@"error" error:externalSource
        ? (folderSourceError.localizedDescription ?: @"文件夹授权已失效或文件路径无效，请重新授权")
        : @"媒体文件不存在或路径无效，请重新导入"];
    [self updateTouchGestureAvailability];
    [self stopSystemVolumeObservation];
    [self updateEpisodePickerButton];
    return;
  }

  _preservingSleepTimerForOpen = YES;
  [self releaseCurrentMedia];
  _preservingSleepTimerForOpen = NO;
  _lastOpenMemoryScope = [memoryScope copy];
  _folderPlaybackScope = nextFolderScope;
  _castCurrentMediaURL = [url copy];
  _externalSubtitleSessionFolderName = NSUUID.UUID.UUIDString.lowercaseString;
  _relativePath = relativePath;
  _sourceHttpAuthHost = url.isFileURL ? nil : [url.host.lowercaseString copy];
  _mediaId = mediaId;
  @synchronized(self) {
    _sessionId = sessionId;
  }
  _mediaName = url.lastPathComponent;
  const auto &memoryProps = *std::static_pointer_cast<const OrvexVLCPlayerProps>(_props);
  NSString *identity = [NSString stringWithUTF8String:memoryProps.sourceFileIdentity.c_str()];
  NSNumber *size = nil;
  NSDate *modified = nil;
  if (url.isFileURL) {
    NSDictionary *revision = [url resourceValuesForKeys:@[NSURLFileSizeKey, NSURLContentModificationDateKey] error:nil];
    size = revision[NSURLFileSizeKey];
    modified = revision[NSURLContentModificationDateKey];
  }
  _subtitleMemoryKey = OrvexSubtitleMediaMemoryKey(mediaId, identity, relativePath, externalSource,
      nextFolderScope ? memoryScope : nil, size, modified);
  _subtitleRestoreRecord = _subtitleMemoryKey ? OrvexSubtitleMemoryRead(_subtitleMemoryKey) : nil;
  _subtitleRestorePending = YES;
  _subtitleManualIntent = [@[@"off", @"embedded", @"file"] containsObject:_subtitleRestoreRecord[@"kind"] ?: @""];

  _naturalEndReached = NO; _playbackErrorObserved = NO; _endedReplayPositionMs = 0;
  _startPositionMs = OrvexStartupResumePositionMs(startPositionMs);
  _startPositionApplied = (_startPositionMs == 0);
  _skipIntroStartedNearBeginning = (_startPositionMs <= 3000);
  _resumeRestoreFailed=NO; _resumeSeekAttempts=0; _resumeTargetMs=0;
  _resumeManualAwaitingTime=NO; _resumeManualSubmittedAt=0;
  _resumeRestoreStartedAt=CACurrentMediaTime(); _resumeLastAttemptAt=0; _resumePausedAt=0;
  _lastProgressEvent = 0;
  [self startProgressTimerIfNeeded];
  [self createPlayerForCurrentSession];
  _subtitleFontScale = _subtitleFontScale > 0 ? _subtitleFontScale : 1.0f;
  _player.currentSubTitleFontScale = _subtitleFontScale;
  NSURL *vlcMediaURL = url.isFileURL
      ? url
      : OrvexBuildAuthorizedRemoteURL(url, _sourceHttpAuthKey, _sourceHttpAuthUser, _sourceHttpAuthHost);
  VLCMedia *media = [VLCMedia mediaWithURL:vlcMediaURL];
  OrvexConfigureASSFallback(media);
  OrvexApplySubtitleStyleOptions(media);
  // Pinned VLC input.c loads automatic sidecars before playback. Disable only
  // that implicit scan: app-authorized directory/manual/remembered routes own slaves.
  [media addOption:@":sub-autodetect-file=0"];
  if (url.isFileURL) {
    [media addOption:@":file-caching=300"];
    [media addOption:@":clock-jitter=0"];
  } else {
    [media addOption:@":network-caching=1500"];
    [media addOption:@":http-reconnect=1"];
    if (_sourceHttpUserAgent.length > 0) {
      NSString *cleanUA = [[_sourceHttpUserAgent stringByReplacingOccurrencesOfString:@"\r" withString:@""]
          stringByReplacingOccurrencesOfString:@"\n" withString:@""];
      if (cleanUA.length > 0) {
        [media addOption:[NSString stringWithFormat:@":http-user-agent=%@", cleanUA]];
      }
    }
  }
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  media.delegate = self;
#endif
  _player.media = media;
#if ORVEX_CANONICAL_ASS_SEEK
  __weak RCTOrvexVLCPlayer *weakSeekHost = self;
  __weak VLCMediaPlayer *weakSeekPlayer = _player;
  NSUInteger seekGeneration = _viewGeneration;
  NSString *seekSession = [_sessionId copy];
  _canonicalASSSeek = [[OrvexCanonicalASSSeek alloc] initWithPlayer:_player media:media
      session:seekSession generation:seekGeneration exactMain:^BOOL{
    RCTOrvexVLCPlayer *host = weakSeekHost;
    return host && weakSeekPlayer && weakSeekPlayer == host->_player &&
        seekGeneration == host->_viewGeneration && [seekSession isEqualToString:host->_sessionId];
  }];
#if ORVEX_CANONICAL_ASS_DRAWABLE
  [(OrvexCanonicalASSDrawable *)_videoView bindSeek:_canonicalASSSeek
      session:seekSession generation:seekGeneration];
#if ORVEX_CANONICAL_ASS_BINDER
  id audioModes = [NSBundle.mainBundle objectForInfoDictionaryKey:@"UIBackgroundModes"];
  if (_canonicalASSSeek && media.url.isFileURL && [audioModes isKindOfClass:NSArray.class] &&
      [audioModes containsObject:@"audio"]) {
    // VLC owns the shared audio-session lease, category and deactivation.
    [(OrvexCanonicalASSDrawable *)_videoView qualifyWarmAudioForSeek:_canonicalASSSeek player:_player appRoute:^BOOL{
      RCTOrvexVLCPlayer *host = weakSeekHost;
      return host && !host->_naturalEndReached && !host->_playbackErrorObserved &&
          host->_documentPickerPurpose == OrvexDocumentPickerPurposeNone;
    } playback:^(BOOL play){
      RCTOrvexVLCPlayer *host = weakSeekHost;
      VLCMediaPlayer *player = weakSeekPlayer;
      if (host && player && player == host->_player && !host->_naturalEndReached &&
          player.isPlaying != play) [host togglePlaybackWithRequestedAction];
    }];
  }
#endif
#endif
#endif
  _titleLabel.text = _mediaName;
  _landscapeStatus.displayTitle = _displayTitle.length > 0 ? _displayTitle : _mediaName;
  _playButton.enabled = YES;
  [self updatePlaybackIcon];
  _timeline.value = 0;
  _skipIntroDismissedForSession = NO;
  _skipIntroTargetMs = 0;
  _skipIntroTriggersNext = NO;
  _skipIntroButton.hidden = YES;
  _cachedChapters = nil;
  _cachedChapterMedia = nil;
  _cachedChapterPlayer = nil;
  _lastChapterScanAt = 0;
  _detachedDrawableForBackground = NO;
  _pausedForBackground = NO;
  if (_castActive) {
    [self pushResolvedEpisodeWhileCastingWithURL:url scope:nextFolderScope startPositionMs:startPositionMs];
  } else {
    [_player play];
  }
  [self bindNowPlayingCommandsForCurrentMedia];
  [self updateNowPlayingInfo];
  [self requestSubtitleInventoryParseIfNeeded];
  [self loadDanmakuForCurrentMediaForceRefresh:NO];
  [self applySavedVideoAdjustToPlayer];
  [self updateStatsHUDVisibilityAndTimer];
  [self emitEvent:@"opened" error:@""];
  [self updateTouchGestureAvailability];
  if (_playerVisible) [self startSystemVolumeObservation];
  if (_isFullscreen) [self emitFullscreenChanged:YES];
  [self updateEpisodePickerButton];
}

- (void)emitEvent:(NSString *)type error:(NSString *)error
{
  // A terminal session cannot overwrite its completed record with cached progress.
  if (_naturalEndReached && ![type isEqualToString:@"ended"]) return;
  if (_eventEmitter == nullptr) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  BOOL isPlaying = _player.isPlaying;
  if (_castActive) {
    position = MAX(0, _castLastRemotePositionMs);
    duration = MAX(0, _castLastRemoteDurationMs);
    isPlaying = ([OrvexDLNACastManager sharedManager].state == OrvexDLNACastStatePlaying);
  }
  if ([type isEqualToString:@"paused"] &&
      [_lastEmittedPlaybackType isEqualToString:@"paused"] &&
      _lastEmittedPlaybackPositionMs == position &&
      _lastEmittedPlaybackDurationMs == duration) {
    return;
  }
  _lastEmittedPlaybackType = [type copy];
  _lastEmittedPlaybackPositionMs = position;
  _lastEmittedPlaybackDurationMs = duration;
  NSString *eventSessionId = _sessionId ?: @"";
  NSString *eventMediaId = _mediaId ?: @"";
  NSString *eventPath = _relativePath ?: @"";
  NSString *eventName = _mediaName ?: @"";
  emitter->onPlaybackEvent({
      type.UTF8String ?: "",
      eventSessionId.UTF8String ?: "",
      eventMediaId.UTF8String ?: "",
      eventPath.UTF8String ?: "",
      eventName.UTF8String ?: "",
      (int)position,
      (int)duration,
      isPlaying,
      error.UTF8String ?: "",
      "",
      "",
      "",
      "",
      "",
      _sessionId.length ? std::to_string(_viewGeneration) : "",
  });
}

- (void)emitControlEvent:(NSString *)type
              requestId:(NSString *)requestId
             value:(NSString *)value
             error:(NSString *)error
{
  if (_eventEmitter == nullptr) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  BOOL isPlaying = _player.isPlaying;
  if (_castActive) {
    position = MAX(0, _castLastRemotePositionMs);
    duration = MAX(0, _castLastRemoteDurationMs);
    isPlaying = ([OrvexDLNACastManager sharedManager].state == OrvexDLNACastStatePlaying);
  }
  NSString *eventSessionId = _sessionId ?: @"";
  NSString *eventMediaId = _mediaId ?: @"";
  NSString *eventPath = _relativePath ?: @"";
  NSString *eventName = _mediaName ?: @"";
  emitter->onPlaybackEvent({
      type.UTF8String ?: "",
      eventSessionId.UTF8String ?: "",
      eventMediaId.UTF8String ?: "",
      eventPath.UTF8String ?: "",
      eventName.UTF8String ?: "",
      (int)position,
      (int)duration,
      isPlaying,
      "",
      requestId.UTF8String ?: "",
      _activeControlType.UTF8String ?: "",
      value.UTF8String ?: "",
      error.UTF8String ?: "",
      "",
      std::to_string(_viewGeneration),
  });
}

- (void)refreshTrackReadinessWithParseComplete:(BOOL)parseComplete
{
  if (_player == nil || _player.media == nil) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  OrvexModernProductionTracks *owner = [self modernProductionTracks];
  NSNumber *audio = [owner observedSelectionForSubtitles:NO];
  NSArray<NSNumber *> *selectedSubtitles = [owner observedSelectedSubtitleTokens];
  NSNumber *subtitle = [owner observedSelectionForSubtitles:YES] ?: selectedSubtitles.firstObject;
  BOOL hasAudio = [owner rowsForSubtitles:NO].count != 0;
  BOOL hasSubtitle = [owner rowsForSubtitles:YES].count != 0;
  // A parse result can establish an empty list only once a real A/V input
  // exists. Parsed text membership additionally needs the complete join.
  NSArray<VLCMediaTrack *> *parsed = parseComplete ? _player.media.tracksInformation : @[];
  BOOL noParsedAudio = parsed.count != 0 && _player.videoTracks.count != 0 && _player.audioTracks.count == 0;
  for (VLCMediaTrack *track in parsed)
    if (track.type == VLCMediaTrackTypeAudio) noParsedAudio = NO;
  if (audio && (hasAudio || noParsedAudio)) {
    _audioTracksReady = YES;
    if (!_audioDefaultCaptured) { _defaultAudioTrackIndex = audio.intValue; _audioDefaultCaptured = YES; }
  }
  if (subtitle && (hasSubtitle || _subtitleInventoryResolved)) {
    _subtitleTracksReady = YES;
    if (!_subtitleDefaultCaptured) { _defaultSubtitleTrackIndex = subtitle.intValue; _subtitleDefaultCaptured = YES; }
  }
#else
  NSArray *audioIndexes = _player.audioTrackIndexes ?: @[];
  NSArray *audioNames = _player.audioTrackNames ?: @[];
  NSArray *subtitleIndexes = _player.videoSubTitlesIndexes ?: @[];
  NSArray *subtitleNames = _player.videoSubTitlesNames ?: @[];
  BOOL hasAudioIndex = NO;
  for (NSUInteger index = 0; index < MIN(audioIndexes.count, audioNames.count); index += 1) {
    id trackId = audioIndexes[index];
    NSString *name = [audioNames[index] isKindOfClass:NSString.class] ? audioNames[index] : @"";
    if ([trackId respondsToSelector:@selector(intValue)] && [trackId intValue] >= 0 &&
        ![name localizedCaseInsensitiveContainsString:@"disabled"]) hasAudioIndex = YES;
  }
  BOOL hasSubtitleIndex = NO;
  for (NSUInteger index = 0; index < MIN(subtitleIndexes.count, subtitleNames.count); index += 1) {
    id trackId = subtitleIndexes[index];
    NSString *name = [subtitleNames[index] isKindOfClass:NSString.class] ? subtitleNames[index] : @"";
    if ([trackId respondsToSelector:@selector(intValue)] && [trackId intValue] >= 0 &&
        ![name localizedCaseInsensitiveContainsString:@"disabled"]) hasSubtitleIndex = YES;
  }
  if (!_audioTracksReady && (hasAudioIndex || parseComplete)) {
    _audioTracksReady = YES;
    if (!_audioDefaultCaptured) {
      int current = _player.currentAudioTrackIndex;
      _defaultAudioTrackIndex = current >= 0 ? current : -1;
      _audioDefaultCaptured = YES;
    }
  }
  if (!_subtitleTracksReady && (hasSubtitleIndex || parseComplete)) {
    _subtitleTracksReady = YES;
    if (!_subtitleDefaultCaptured) {
      int current = _player.currentVideoSubTitleIndex;
      _defaultSubtitleTrackIndex = current >= 0 ? current : -1;
      _subtitleDefaultCaptured = YES;
    }
  }
#endif
}

#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (void)mediaDidFinishParsing:(VLCMedia *)media
{
  NSUInteger generation = _viewGeneration, parseAttempt = _subtitleParseAttempts;
  NSString *sessionId = [_sessionId copy];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (generation != self->_viewGeneration || ![sessionId isEqualToString:self->_sessionId] ||
        media != self->_player.media || parseAttempt != self->_subtitleParseAttempts) return;
    VLCMediaParsedStatus status = media.parsedStatus;
    if (status == VLCMediaParsedStatusInit) return;
    self->_subtitleParseRequested = NO;
    if (status == VLCMediaParsedStatusDone || self->_subtitleInventoryResolved) {
      [self clearTransientSubtitleParseStatus];
    } else {
      self->_subtitleParseRetryAfter = CACurrentMediaTime() + 1;
      self->_subtitleDirectoryStatus = self->_subtitleParseAttempts < 3
        ? @"字幕信息读取未完成，将自动重试…" : @"字幕信息仍不可读，请重开字幕菜单重试";
    }
    [self refreshTrackReadinessWithParseComplete:status == VLCMediaParsedStatusDone];
    [self emitTrackSnapshot];
    [self renderSubtitlePanel];
  });
}

#endif

- (void)emitTrackSnapshot
{
  if (_sessionId.length == 0 || _player.media == nil) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  [self refreshEmbeddedSubtitleInventory];
  [self refreshTrackReadinessWithParseComplete:[self subtitleInventoryParseCompleted]];
  [self reconcileActiveSubtitleSlots];
  OrvexModernProductionTracks *owner = [self modernProductionTracks];
  NSNumber *selectedAudio = [owner observedSelectionForSubtitles:NO];
  NSArray<NSNumber *> *selectedSubtitles = [owner observedSelectedSubtitleTokens];
  NSNumber *selectedSubtitle = [owner observedSelectionForSubtitles:YES]
      ?: (_primarySubtitleToken && [selectedSubtitles containsObject:_primarySubtitleToken]
          ? _primarySubtitleToken
          : (selectedSubtitles.firstObject ?: @(-1)));
  if (!selectedAudio || (!_audioTracksReady && !_subtitleTracksReady)) return;
  NSMutableArray *audioTracks = [NSMutableArray array], *subtitleTracks = [NSMutableArray array];
  for (NSDictionary *row in [owner rowsForSubtitles:NO])
    [audioTracks addObject:@{@"id": row[@"id"], @"name": [row[@"name"] length] ? row[@"name"] : @"音轨"}];
  for (NSDictionary *row in [owner rowsForSubtitles:YES]) {
    NSDictionary *trackedFile = _subtitleTrackFiles[row[@"id"]];
    NSString *customTitle = ([trackedFile[@"route"] isEqual:@"ai"] || [trackedFile[@"route"] isEqual:@"online"])
        ? trackedFile[@"name"] : nil;
    [subtitleTracks addObject:@{@"id": row[@"id"], @"name": customTitle.length ? customTitle : ([row[@"name"] length] ? row[@"name"] : @"字幕")}];
  }
  // A track can disappear during the separate backend inventory reads.
  if ((selectedAudio.intValue >= 0 && ![[audioTracks valueForKey:@"id"] containsObject:selectedAudio]) ||
      (selectedSubtitle.intValue >= 0 && ![[subtitleTracks valueForKey:@"id"] containsObject:selectedSubtitle])) return;
#else
  [self refreshTrackReadinessWithParseComplete:NO];
  [self refreshEmbeddedSubtitleInventory];
  if (!_audioTracksReady && !_subtitleTracksReady) return;
  NSMutableArray<NSDictionary<NSString *, id> *> *audioTracks = [NSMutableArray new];
  NSArray *audioNames = _player.audioTrackNames ?: @[];
  NSArray *audioIndexes = _player.audioTrackIndexes ?: @[];
  for (NSUInteger index = 0; index < MIN(audioNames.count, audioIndexes.count); index += 1) {
    NSNumber *trackId = [audioIndexes[index] respondsToSelector:@selector(intValue)]
        ? audioIndexes[index]
        : @(-1);
    NSString *name = [audioNames[index] isKindOfClass:NSString.class]
        ? audioNames[index]
        : [audioNames[index] description];
    if (trackId.intValue < 0 || [name localizedCaseInsensitiveContainsString:@"disabled"]) continue;
    [audioTracks addObject:@{@"id": trackId, @"name": name ?: @"音轨"}];
  }
  NSMutableArray<NSDictionary<NSString *, id> *> *subtitleTracks = [NSMutableArray new];
  NSArray *subtitleNames = _player.videoSubTitlesNames ?: @[];
  NSArray *subtitleIndexes = _player.videoSubTitlesIndexes ?: @[];
  for (NSUInteger index = 0; index < MIN(subtitleNames.count, subtitleIndexes.count); index += 1) {
    NSNumber *trackId = [subtitleIndexes[index] respondsToSelector:@selector(intValue)]
        ? subtitleIndexes[index]
        : @(-1);
    NSString *name = [subtitleNames[index] isKindOfClass:NSString.class]
        ? subtitleNames[index]
        : [subtitleNames[index] description];
    if (trackId.intValue < 0 || [name localizedCaseInsensitiveContainsString:@"disabled"]) continue;
    [subtitleTracks addObject:@{@"id": trackId, @"name": name ?: @"字幕"}];
  }
  NSNumber *selectedAudio = @(_player.currentAudioTrackIndex);
  NSNumber *selectedSubtitle = @(_player.currentVideoSubTitleIndex);
#endif
  NSDictionary *tracks = @{
    // Uses this event's existing sessionId/generation; never persist globally.
    @"pictureInPicture": OrvexSystemPiPCapabilities(),
    @"audio": audioTracks,
    @"subtitles": subtitleTracks,
    @"selectedAudio": selectedAudio,
    @"selectedSubtitle": selectedSubtitle,
    @"defaultAudio": @(_defaultAudioTrackIndex),
    @"defaultSubtitle": @(_defaultSubtitleTrackIndex),
    @"audioReady": @(_audioTracksReady),
    @"subtitleReady": @(_subtitleTracksReady),
    @"audioDefaultReady": @(_audioDefaultCaptured),
    @"subtitleDefaultReady": @(_subtitleDefaultCaptured),
  };
  NSError *jsonError = nil;
  NSData *data = [NSJSONSerialization dataWithJSONObject:tracks options:0 error:&jsonError];
  if (data == nil) return;
  NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  if (json == nil || [json isEqualToString:_lastTracksJSON]) return;
  _lastTracksJSON = [json copy];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) [self renderSubtitlePanel];
  if (_eventEmitter == nullptr) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  emitter->onPlaybackEvent({
      "tracks",
      _sessionId.UTF8String ?: "",
      _mediaId.UTF8String ?: "",
      _relativePath.UTF8String ?: "",
      _mediaName.UTF8String ?: "",
      (int)position,
      (int)duration,
      _player.isPlaying,
      "",
      "",
      "",
      "",
      json.UTF8String ?: "{}",
      std::to_string(_viewGeneration),
  });
}

- (void)emitFullscreenChanged:(BOOL)isFullscreen
{
  if (_eventEmitter == nullptr) return;
  auto emitter = std::dynamic_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter);
  if (!emitter) return;
  NSInteger position = MAX(0, _player.time.intValue);
  NSInteger duration = [self checkpointDuration];
  emitter->onPlaybackEvent({
      "fullscreenChanged",
      _sessionId.UTF8String ?: "",
      _mediaId.UTF8String ?: "",
      _relativePath.UTF8String ?: "",
      _mediaName.UTF8String ?: "",
      (int)position,
      (int)duration,
      _player.isPlaying,
      "",
      "",
      "fullscreen",
      isFullscreen ? "true" : "false",
      "",
      "",
      std::to_string(_viewGeneration),
  });
}

- (void)applyControlCommand:(NSString *)json
{
  if (json.length == 0) return;
  NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
  NSDictionary *command = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  if (![command isKindOfClass:NSDictionary.class]) return;
  NSString *sessionId = [command[@"sessionId"] isKindOfClass:NSString.class] ? command[@"sessionId"] : @"";
  NSString *requestId = [command[@"requestId"] isKindOfClass:NSString.class] ? command[@"requestId"] : @"";
  NSString *requestGeneration = [command[@"generation"] isKindOfClass:NSString.class] ? command[@"generation"] : @"";
  NSString *type = [command[@"type"] isKindOfClass:NSString.class] ? command[@"type"] : @"";
  id value = command[@"value"];
  NSInteger requestNumber = requestId.integerValue;
  if (sessionId.length == 0 || ![sessionId isEqualToString:_sessionId] ||
      requestGeneration.integerValue != _viewGeneration || requestNumber <= _lastControlRequestId) return;
  _lastControlRequestId = requestNumber;
  NSUInteger generation = _viewGeneration;
  NSString *capturedSession = [_sessionId copy];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (generation != self->_viewGeneration || ![capturedSession isEqualToString:self->_sessionId]) return;
    if ([type isEqualToString:@"pictureInPicture"]) {
      self->_activeControlType = type;
      // A stale request has already failed the session/generation checks above.
      // Do not pause, seek, duplicate the decoder, or claim a successful start.
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil
                       error:@"当前播放后端尚未接入系统画中画"];
      return;
    }
    if (self->_player == nil || self->_player.media == nil) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前播放会话不可用"];
      return;
    }
    self->_activeControlType = type;
    if ([type isEqualToString:@"subtitleDirectoryInvalidate"]) {
      [self invalidateSubtitleDirectoryContext:NO];
      self->_subtitleDirectoryStatus = @"目录或作品信息已变化，请重新扫描";
      [self renderSubtitlePanel];
      [self emitControlEvent:@"controlApplied" requestId:requestId value:@"invalidated" error:nil]; return;
    }
    if ([type isEqualToString:@"subtitleDirectoryResult"]) {
      [self acceptSubtitleDirectoryResult:[value isKindOfClass:NSString.class] ? value : @"{}"];
      self->_activeControlType = type;
      [self emitControlEvent:@"controlApplied" requestId:requestId value:@"received" error:nil]; return;
    }
    if ([type isEqualToString:@"addRemoteSubtitles"]) {
      id decoded = value;
      if ([value isKindOfClass:NSString.class]) {
        NSData *subData = [(NSString *)value dataUsingEncoding:NSUTF8StringEncoding];
        decoded = subData ? [NSJSONSerialization JSONObjectWithData:subData options:0 error:nil] : nil;
      }
      NSArray *entries = [decoded isKindOfClass:NSArray.class] ? (NSArray *)decoded : @[];
      NSInteger added = 0;
      for (id entry in entries) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSString *rawUrl = [entry[@"url"] isKindOfClass:NSString.class] ? entry[@"url"] : @"";
        NSString *lower = rawUrl.lowercaseString;
        if (![lower hasPrefix:@"http://"] && ![lower hasPrefix:@"https://"]) continue;
        NSURL *rawSubUrl = [NSURL URLWithString:rawUrl];
        if (rawSubUrl == nil || rawSubUrl.host.length == 0) continue;
        NSURL *subUrl = OrvexBuildAuthorizedRemoteURL(rawSubUrl, self->_sourceHttpAuthKey,
                                                      self->_sourceHttpAuthUser, self->_sourceHttpAuthHost);
        BOOL enforce = [entry[@"isDefault"] isKindOfClass:NSNumber.class] ? [entry[@"isDefault"] boolValue] : NO;
        if ([self->_player addPlaybackSlave:subUrl type:VLCMediaPlaybackSlaveTypeSubtitle enforce:enforce] == 0) {
          added += 1;
        }
      }
      [self emitControlEvent:@"controlApplied" requestId:requestId
                       value:[NSString stringWithFormat:@"%ld", (long)added] error:nil];
      return;
    }
    if ([self handleDanmakuControlCommand:type value:value requestId:requestId]) return;
    if ([self handleCastControlCommand:type value:value requestId:requestId]) return;
    if ([self handleDiagnosticsAndColorControlCommand:type value:value requestId:requestId]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    BOOL subtitleWrite = [type isEqualToString:@"subtitleTrack"] || [type isEqualToString:@"subtitleAuto"] ||
        [type isEqualToString:@"externalSubtitlePick"];
    BOOL trackWrite = [type isEqualToString:@"audioTrack"] || [type isEqualToString:@"audioAuto"] || subtitleWrite;
    if (trackWrite && (![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress] ||
                       (subtitleWrite && [self modernSubtitleMutationFenced]))) {
      NSString *msg = @"请等待轨道操作完成，或重新打开视频后重试";
      [self showGestureFeedback:msg persistent:NO];
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:msg];
      return;
    }
#endif
    if ([type isEqualToString:@"subtitleTrack"] || [type isEqualToString:@"subtitleAuto"] || [type isEqualToString:@"externalSubtitlePick"]) {
      self->_subtitleRestorePending = NO;
      [self invalidateSubtitleDirectoryContext:YES];
      self->_subtitleManualIntent = YES; self->_subtitleIntentRevision += 1; self->_subtitleDirectoryToken = nil;
      if (self->_pendingSubtitleRequestId.length) [self cancelPendingExternalSubtitlePicker];
      self->_subtitleDirectoryStatus = nil;
    }
    if ([type isEqualToString:@"playPause"]) {
      [self resetTapTransportFeedback];
      NSNumber *playing = [value isKindOfClass:NSNumber.class] ? value : nil;
      if (playing == nil) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"无效的播放状态"];
        return;
      }
      if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
        self->_phonePauseRequested = !playing.boolValue;
        if (!playing.boolValue) {
          [self cancelActiveGestureRestoringRate:YES];
          [self hideVolumeFeedback];
        }
      }
      if (playing.boolValue && self->_naturalEndReached) {
        // The completed input is terminal. Reuse the same new-session replay
        // request as native Play, preserving any explicitly staged position.
        [self togglePlaybackWithRequestedAction];
        return;
      }
      if (self->_castActive) {
        if (playing.boolValue) [[OrvexDLNACastManager sharedManager] play];
        else [[OrvexDLNACastManager sharedManager] pause];
        [self updatePlaybackIcon];
        [self emitControlEvent:@"controlApplied" requestId:requestId
                         value:playing.boolValue ? @"playing" : @"paused" error:nil];
        return;
      }
      if (playing.boolValue) {
        if (!self->_player.isPlaying) [self->_player play];
      } else if (self->_player.isPlaying) {
        [self->_player pause];
      }
      [self updatePlaybackIcon];
      [self emitControlEvent:@"controlApplied" requestId:requestId
                       value:playing.boolValue ? @"playing" : @"paused" error:nil];
      return;
    }
    if ([type isEqualToString:@"systemVolume"] || [type isEqualToString:@"playerVolume"]) {
      NSNumber *requestedPercent = [value isKindOfClass:NSNumber.class] ? value : nil;
      double percent = requestedPercent.doubleValue;
      if (requestedPercent == nil || !isfinite(percent) || percent < 0 || percent > 100) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"音量必须为 0 至 100%"];
        return;
      }
      BOOL system = [type isEqualToString:@"systemVolume"];
      BOOL applied = NO;
      if (system) {
        applied = [self setSystemVolumePercent:percent];
      } else {
        self->_player.audio.volume = (int)llround(percent);
        applied = abs(self->_player.audio.volume - (int)llround(percent)) <= 1;
      }
      if (!applied) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil
                         error:system ? @"系统音量调节不可用，请使用系统控制" : @"VLC 未应用所选音量"];
        return;
      }
      NSString *actualValue = [NSString stringWithFormat:@"%.0f", [self currentOutputVolumePercent]];
      [self emitControlEvent:@"controlApplied" requestId:requestId value:actualValue error:nil];
      [self emitDisplayLevelChanged:system ? @"systemVolume" : @"playerVolume" value:actualValue];
      [self showVolumeFeedback:[NSString stringWithFormat:@"%@ %@%%",
          system ? @"系统音量" : @"音量", actualValue]];
      return;
    }
    if ([type isEqualToString:@"brightness"]) {
      NSNumber *requestedPercent = [value isKindOfClass:NSNumber.class] ? value : nil;
      double percent = requestedPercent.doubleValue;
      if (requestedPercent == nil || !isfinite(percent) || percent < 5 || percent > 100) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"亮度必须为 5 至 100%"];
        return;
      }
      BOOL applied = [self setDisplayBrightnessPercent:percent];
      if (!applied) {
        self->_brightnessAvailable = NO;
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前设备不提供应用内屏幕亮度调节"];
        [self emitDisplayLevelChanged:@"brightness" value:@"unavailable"];
        return;
      }
      NSString *actualValue = [NSString stringWithFormat:@"%.0f", [self currentDisplayScreen].brightness * 100.0];
      [self emitControlEvent:@"controlApplied" requestId:requestId value:actualValue error:nil];
      [self emitDisplayLevelChanged:@"brightness" value:actualValue];
      return;
    }
    if ([type isEqualToString:@"rate"]) {
      NSNumber *rate = [value isKindOfClass:NSNumber.class] ? value : nil;
      double rateValue = rate ? rate.doubleValue : NAN;
      BOOL valid = (rate != nil && isfinite(rateValue) && rateValue >= 0.249 && rateValue <= 4.001);
      if (!valid) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"不支持此播放速度"];
        return;
      }
      float clampedRate = (float)MAX(0.25, MIN(4.0, rateValue));
      BOOL rateChanged = fabs(self->_player.rate - clampedRate) > 0.01f;
      if (rateChanged) {
        self->_player.rate = clampedRate;
      }
      float actualRate = self->_player.rate;
      if (fabs(actualRate - clampedRate) > 0.01) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:OrvexFormatRateValue(actualRate) error:@"VLC 未应用所选速度"];
      } else {
        [self emitControlEvent:@"controlApplied" requestId:requestId value:OrvexFormatRateValue(actualRate) error:nil];
        if (rateChanged && self->_player.isPlaying) {
          [self scheduleAudioVideoResyncIfNeeded];
        }
      }
      return;
    }
    if ([type isEqualToString:@"fit"]) {
      NSString *fit = [value isKindOfClass:NSString.class] ? value : @"";
      if (![fit isEqualToString:@"full"] && ![fit isEqualToString:@"stretch"] && ![fit isEqualToString:@"fill"]) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"不支持此画面适配"];
        return;
      }
      BOOL applied = [self applyFit:fit requestId:requestId];
      [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                   requestId:requestId value:fit error:applied ? nil : @"VLC 未应用画面适配"];
      return;
    }
    if ([type isEqualToString:@"subtitleDelay"]) {
      NSNumber *delaySeconds = [value isKindOfClass:NSNumber.class] ? value : nil;
      double requestedSeconds = delaySeconds.doubleValue;
      if (delaySeconds == nil || !isfinite(requestedSeconds) ||
          requestedSeconds < -10.0 || requestedSeconds > 10.0) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"字幕同步范围必须为 -10 至 10 秒"];
        return;
      }
      if (self->_player.media == nil) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前播放会话不可用"];
        return;
      }
      NSInteger requestedMicroseconds = (NSInteger)llround(requestedSeconds * 1000000.0);
      self->_player.currentVideoSubTitleDelay = requestedMicroseconds;
      NSInteger actualMicroseconds = self->_player.currentVideoSubTitleDelay;
      double actualSeconds = (double)actualMicroseconds / 1000000.0;
      BOOL applied = llabs(actualMicroseconds - requestedMicroseconds) <= 10000;
      NSString *actualValue = [NSString stringWithFormat:@"%.1f", actualSeconds];
      [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                   requestId:requestId value:actualValue
                       error:applied ? nil : @"VLC 未应用所选字幕同步延迟"];
      return;
    }
    if ([type isEqualToString:@"externalSubtitlePick"]) {
      [self pickExternalSubtitleForRequestId:requestId];
      return;
    }
    if ([type isEqualToString:@"aiGenerate"]) {
      [self startAISubtitleGenerationForRequestId:requestId];
      return;
    }
    if ([type isEqualToString:@"aiCancel"]) {
      [OrvexAISubtitleBridge cancelCurrentGeneration];
      [self emitControlEvent:@"controlApplied" requestId:requestId value:@"cancelled" error:nil];
      return;
    }
    if ([type isEqualToString:@"audioTrack"] || [type isEqualToString:@"subtitleTrack"] ||
        [type isEqualToString:@"audioAuto"] || [type isEqualToString:@"subtitleAuto"]) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      [self applyModernProductionTrackCommand:command type:type requestId:requestId];
#else
      BOOL audio = [type isEqualToString:@"audioTrack"] || [type isEqualToString:@"audioAuto"];
      BOOL automatic = [type isEqualToString:@"audioAuto"] || [type isEqualToString:@"subtitleAuto"];
      int defaultIndex = audio ? self->_defaultAudioTrackIndex : self->_defaultSubtitleTrackIndex;
      NSNumber *trackId = automatic
          ? ((audio ? self->_audioDefaultCaptured : self->_subtitleDefaultCaptured) && defaultIndex >= 0 ? @(defaultIndex) : nil)
          : ([value isKindOfClass:NSNumber.class] ? value : nil);
      if (trackId == nil || trackId.intValue < -1) {
        [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:automatic ? @"当前媒体没有 VLC 可恢复的默认轨道" : @"无效的轨道"];
        return;
      }
      int requested = trackId.intValue;
      if (audio) {
        BOOL knownTrack = requested == -1;
        for (id index in self->_player.audioTrackIndexes) {
          if ([index respondsToSelector:@selector(intValue)] && [index intValue] == requested) knownTrack = YES;
        }
        if (!knownTrack) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"音轨不属于当前媒体"];
          return;
        }
        self->_player.currentAudioTrackIndex = requested;
        if (self->_player.currentAudioTrackIndex != requested) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"VLC 未切换音轨"];
          return;
        }
      } else {
        BOOL embeddedTarget = NO;
        for (NSDictionary *row in self->_embeddedSubtitleTracks) if ([row[@"id"] intValue] == requested) embeddedTarget = YES;
        if (requested >= 0 && (!self->_subtitleInventoryResolved || (self->_embeddedSubtitleTracks.count && !embeddedTarget))) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"请等待内置字幕检测并选择有效轨道"]; return;
        }
        BOOL knownTrack = requested == -1;
        for (id index in self->_player.videoSubTitlesIndexes) {
          if ([index respondsToSelector:@selector(intValue)] && [index intValue] == requested) knownTrack = YES;
        }
        if (!knownTrack) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"字幕不属于当前媒体"];
          return;
        }
        self->_player.currentVideoSubTitleIndex = requested;
        if (self->_player.currentVideoSubTitleIndex != requested) {
          [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"VLC 未切换字幕"];
          return;
        }
      }
      if (!audio && automatic) {
        NSError *resetError = nil;
        if (self->_subtitleMemoryKey.length && !OrvexSubtitleMemoryWrite(self->_subtitleMemoryKey, @{@"kind":@"default"}, &resetError))
          self->_subtitleDirectoryStatus = @"默认字幕已应用，但无法清除上次记忆";
        else { self->_subtitleRestoreRecord = nil; self->_subtitleManualIntent = NO; }
      }
      if (!audio && !automatic) {
        [self rememberSubtitleTrack:requested];
        if (requested == -1 && !self->_subtitleInventoryResolved) {
          self->_subtitleRestoreRecord = @{@"kind":@"off"}; self->_subtitleRestorePending = YES;
        }
      }
      [self emitControlEvent:@"controlApplied" requestId:requestId value:[trackId stringValue] error:nil];
      self->_lastTracksJSON = nil;
      [self emitTrackSnapshot];
#endif
      return;
    }
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"未知的播放器控制"];
  });
}

- (BOOL)applyFit:(NSString *)fit requestId:(NSString *)requestId
{
  if (_player == nil || _player.media == nil) return NO;
  if ([fit isEqualToString:@"full"]) {
    _currentFit = @"full";
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    // Modern libVLC uses denominator zero to clear the configured crop.
    [_player setCropRatioWithNumerator:0 denominator:0];
    _player.videoAspectRatio = nil;
#else
    _player.videoCropGeometry = NULL;
    _player.videoAspectRatio = NULL;
#endif
    _player.scaleFactor = 0;
    return YES;
  }
  CGFloat width = CGRectGetWidth(_videoView.bounds);
  CGFloat height = CGRectGetHeight(_videoView.bounds);
  if (width <= 0 || height <= 0) return NO;
  if ([fit isEqualToString:@"stretch"]) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    [_player setCropRatioWithNumerator:0 denominator:0];
    unsigned numerator = 0, denominator = 0;
    if (!OrvexModernFillRatio(width, height, numerator, denominator)) return NO;
    _player.videoAspectRatio = [NSString stringWithFormat:@"%u:%u", numerator, denominator];
    _player.scaleFactor = 0;
    _currentFit = @"stretch";
    return YES;
#else
    _player.videoCropGeometry = NULL;
    NSInteger widthUnits = MAX(1, lround(width * 100));
    NSInteger heightUnits = MAX(1, lround(height * 100));
    NSInteger divisor = std::gcd(widthUnits, heightUnits);
    NSString *aspect = [NSString stringWithFormat:@"%ld:%ld", (long)(widthUnits / divisor), (long)(heightUnits / divisor)];
    char *aspectRatio = strdup(aspect.UTF8String);
    _player.videoAspectRatio = aspectRatio;
    free(aspectRatio);
    _player.scaleFactor = 0;
    _currentFit = @"stretch";
    return YES;
#endif
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  // The modern setter accepts an unsigned ratio and synchronously stores it
  // for current/future vouts. There is no display or getter acknowledgement.
  unsigned numerator = 0, denominator = 0;
  if (!OrvexModernFillRatio(width, height, numerator, denominator)) return NO;
  [_player setCropRatioWithNumerator:numerator denominator:denominator];
  _player.videoAspectRatio = nil;
  _player.scaleFactor = 0;
  _currentFit = @"fill";
  return YES;
#else
  NSInteger widthUnits = MAX(1, lround(width * 100));
  NSInteger heightUnits = MAX(1, lround(height * 100));
  NSInteger divisor = std::gcd(widthUnits, heightUnits);
  NSString *geometry = [NSString stringWithFormat:@"%ld:%ld", (long)(widthUnits / divisor), (long)(heightUnits / divisor)];
  char *cropGeometry = strdup(geometry.UTF8String);
  _player.videoCropGeometry = cropGeometry;
  free(cropGeometry);
  _player.videoAspectRatio = NULL;
  _player.scaleFactor = 0;
  char *actual = _player.videoCropGeometry;
  BOOL applied = actual != NULL && [geometry isEqualToString:[NSString stringWithUTF8String:actual]];
  if (actual) free(actual);
  if (applied) _currentFit = @"fill";
  return applied;
#endif
}

- (void)togglePlayback
{
  [self resetTapTransportFeedback];
  [self togglePlaybackWithRequestedAction];
}

- (NSString *)togglePlaybackWithRequestedAction
{
  if (_castActive) {
    OrvexDLNACastManager *mgr = [OrvexDLNACastManager sharedManager];
    BOOL wasPlaying = mgr.state == OrvexDLNACastStatePlaying;
    [mgr togglePlayPause];
    return wasPlaying ? @"暂停" : @"播放";
  }
  if (_naturalEndReached && _player.media != nil && _sessionId.length) {
    _activeControlType = @"replay";
    [self emitControlEvent:@"controlRequested" requestId:@""
                    value:_endedReplayPositionMs > 0 ? [NSString stringWithFormat:@"%ld", (long)_endedReplayPositionMs] : @""
                    error:nil];
    return @"播放"; // JS opens a new session; never revive the terminal input here.
  }
  // VLC updates isPlaying asynchronously. Use the same pre-command state for
  // both the command and its gesture feedback, never a post-command readback.
  BOOL requestedPause = _player.isPlaying;
  NSString *requestedAction = nil;
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) _phonePauseRequested = requestedPause;
  if (requestedPause) {
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
      [self cancelActiveGestureRestoringRate:YES];
      [self hideVolumeFeedback];
    }
    [_player pause];
    requestedAction = @"暂停";
    [self updatePlaybackIcon];
  } else if (_player.media != nil) {
    [_player play];
    requestedAction = @"播放";
    [self updatePlaybackIcon];
  }
  if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone || _tapFeedbackPolicy.stateCallbackMayRevealControls()) {
    if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
    else [self showInlineControlsAndScheduleHide];
  }
  return requestedAction;
}

// Resume intent is not confirmed playback. Until a post-seek VLC time event
// acknowledges it, publish real position with duration=0 (not checkpointable).
- (NSInteger)checkpointDuration
{
  if(_resumeManualAwaitingTime || (_startPositionMs>0 && !_startPositionApplied)) return 0;
  return MAX(0,_player.media.length.intValue);
}
- (void)cancelPendingResumeForManualSeek
{
  _resumeManualAwaitingTime=_resumeManualAwaitingTime || (_startPositionMs>0 && !_startPositionApplied);
  _resumeManualSubmittedAt=0;
  _startPositionApplied=YES;
  _resumeRestoreFailed=NO;
  _resumePausedAt=0;
}
- (void)advanceResumeRestoreObservedAt:(NSTimeInterval)observedAt position:(NSInteger)observedPosition
{
  if (_naturalEndReached) return;
  // A manual override ends automatic retries, but its immediate cached setter
  // readback is not a checkpoint. Accept a later real playing time event, even 0.
  if(_resumeManualAwaitingTime && _resumeManualSubmittedAt>0 &&
      observedAt>=_resumeManualSubmittedAt && observedAt>0 && _player.isPlaying) _resumeManualAwaitingTime=NO;
  if(_startPositionApplied||_resumeRestoreFailed||_startPositionMs<=0||_player.media==nil||_sessionId.length==0) return;
  NSTimeInterval now=CACurrentMediaTime();
  NSInteger duration=MAX(0,_player.media.length.intValue);
  NSInteger actual=MAX(0,_player.time.intValue);
  OrvexResumeObservation observation = OrvexResumeObservation::Pending;
  if (duration > 0 && _startPositionMs >= duration) {
    // A terminal bookmark is not a resumable location. New input is already at
    // its beginning; do not seek to duration-1 and immediately finish again.
    _startPositionMs=0; _resumeTargetMs=0; _startPositionApplied=YES;
    _resumeRestoreFailed=NO; _resumeManualAwaitingTime=NO; _resumePausedAt=0;
    return;
  }
  if (duration > 0) {
    _resumeTargetMs=MIN(_startPositionMs,MAX(0,(int)duration-1));
    NSInteger tolerance=MIN(1500,MAX(150,_resumeTargetMs/20));
    observation = OrvexResumeObservationDecision(_resumeTargetMs, (int)tolerance,
        _resumeSeekAttempts, observedAt, _resumeLastAttemptAt,
        (int)observedPosition, (int)actual);
    if (observation == OrvexResumeObservation::Confirmed) {
      _startPositionApplied=YES; _resumePausedAt=0;
      OrvexTestDiagnostic(@"resume_restore_readback_confirmed");
      return;
    }
  }
  // A user's pause suspends restoration; never force playback or seek while paused.
  if(_player.state==VLCMediaPlayerStatePaused) {
    if(_resumePausedAt==0) _resumePausedAt=now;
    return;
  }
  if(_resumePausedAt>0) { _resumeRestoreStartedAt+=now-_resumePausedAt; _resumePausedAt=0; }
  if(now-_resumeRestoreStartedAt>=8.0) {
    _resumeRestoreFailed=YES;
    OrvexTestDiagnostic(@"resume_restore_unconfirmed_checkpoint_preserved");
    return;
  }
  if (observation == OrvexResumeObservation::AwaitTime) return;
  if(_isSeeking||_gestureAxis==OrvexGestureAxisSeek||!_player.isPlaying||!_player.isSeekable||duration<=0) return;
  if(_resumeSeekAttempts>=3 || (_resumeSeekAttempts>0 && now-_resumeLastAttemptAt<1.0)) return;
  if(_resumeTargetMs<=0) { _resumeRestoreFailed=YES; return; }
  _resumeSeekAttempts++;
  _resumeLastAttemptAt=now;
  // The normalized path is already used by native manual seeking. Public VLC
  // docs say time/position silently fail before the input becomes seekable.
#if ORVEX_CANONICAL_ASS_SEEK
  if ([_canonicalASSSeek seekToMilliseconds:_resumeTargetMs allowOrdinaryFallback:YES] == OrvexCanonicalASSSeekRejected) return;
#else
  _player.position=(float)((double)_resumeTargetMs/(double)duration);
#endif
  OrvexTestDiagnostic(@"resume_restore_seek_requested");
}

- (void)beginSeeking
{
  [self resetTapTransportFeedback];
  // A new timeline gesture replaces the prior skip intent.
  _pausedSeekTargetMs = nil; _seekTargetLabel.hidden = YES;
  _isSeeking = YES;
  _skipIntroButton.hidden = YES;
  [self updateScrubPreviewForSlider:_timeline clearPrevious:YES];
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
}

- (void)seekToValue:(UISlider *)slider
{
  if (_castActive) {
    NSInteger durMs = _castLastRemoteDurationMs > 0 ? _castLastRemoteDurationMs : MAX(0, _player.media.length.intValue);
    if (durMs > 0) {
      double targetSec = ((double)durMs * (double)slider.value) / 1000.0;
      if (_isSeeking) {
        NSInteger previewSec = MAX(0, llround(targetSec));
        _timeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(previewSec / 60), (long)(previewSec % 60)];
      } else {
        [[OrvexDLNACastManager sharedManager] seekToSeconds:targetSec];
      }
    }
    return;
  }
  if (_naturalEndReached && _player.media.length.intValue > 0) {
    [self stageEndedReplayPosition:(NSInteger)(slider.value * _player.media.length.intValue)];
    return;
  }
  if (_isSeeking) {
    if (_player.media != nil && _player.media.length.intValue > 0) {
      NSInteger previewSec = MAX(0, llround(slider.value * (double)_player.media.length.intValue)) / 1000;
      _timeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(previewSec / 60), (long)(previewSec % 60)];
    }
    [self updateScrubPreviewForSlider:slider clearPrevious:NO];
    return;
  }
  if (_player.media != nil && _player.isSeekable && _player.media.length.intValue>0) {
    [self cancelPendingResumeForManualSeek];
#if ORVEX_CANONICAL_ASS_SEEK
    const double target = slider.value * (double)_player.media.length.intValue;
    if (!isfinite(target) || target < 0 || target > INT_MAX ||
        [_canonicalASSSeek seekToMilliseconds:llround(target) allowOrdinaryFallback:YES] == OrvexCanonicalASSSeekRejected) return;
#else
    _player.position = slider.value;
#endif
    _resumeManualSubmittedAt=CACurrentMediaTime();
    [self notifyPerfGuardDiscontinuity];
    [self syncDanmakuPlaybackForceSeek:YES];
    [self emitEvent:@"progress" error:@""];
  }
}

- (void)endSeeking
{
  BOOL wasSeeking = _isSeeking;
  _isSeeking = NO;
  [self hideScrubPreview];
  if (wasSeeking) {
    [self seekToValue:_timeline];
  }
  if (_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
}

- (void)refreshProgress
{
#if ORVEX_CANONICAL_ASS_MANUAL
  [self refreshCanonicalPictureInPictureButton];
#endif
  [self tickSleepTimerCountdown];
  if (_castActive || _naturalEndReached) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  [self tickPlaybackEnhancements];
#endif
  [self refreshEmbeddedSubtitleInventory];
  [self advanceResumeRestoreObservedAt:0 position:0];
  if (_player.media == nil || _isSeeking) {
    return;
  }
  _timeline.value = _pausedSeekTargetMs && _player.media.length.intValue > 0
      ? (float)(_pausedSeekTargetMs.doubleValue / _player.media.length.intValue) : _player.position;
  NSInteger current = MAX(0, _player.time.intValue) / 1000;
  NSInteger duration = MAX(0, _player.media.length.intValue) / 1000;
  _timeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(current / 60), (long)(current % 60)];
  _durationLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(duration / 60), (long)(duration % 60)];
  _timeLabel.accessibilityLabel = [NSString stringWithFormat:@"%@ / %@", _timeLabel.text, _durationLabel.text];
  [self layoutOverlayControls];
  [self syncDanmakuPlaybackForceSeek:NO];
  [self updateDanmakuVisibilityAndChrome];
  NSTimeInterval now = NSDate.date.timeIntervalSince1970;
  NSInteger rawPosMs = MAX(0, _player.time.intValue);
  NSInteger rawDurMs = [self checkpointDuration];
  BOOL idlePaused = !_player.isPlaying && _pausedSeekTargetMs == nil &&
      [_lastEmittedPlaybackType isEqualToString:@"paused"] &&
      _lastEmittedPlaybackPositionMs == rawPosMs &&
      _lastEmittedPlaybackDurationMs == rawDurMs;
  if (!idlePaused && now - _lastProgressEvent >= 1.0) {
    _lastProgressEvent = now;
    [self emitEvent:@"progress" error:@""];
  }
}

- (void)observeSubtitleTransportState:(VLCMediaPlayerState)observedState
{
  if (observedState == VLCMediaPlayerStatePaused) _subtitlePlaybackPaused = YES;
  else if (observedState == VLCMediaPlayerStatePlaying || observedState == VLCMediaPlayerStateStopped ||
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
           observedState == VLCMediaPlayerStateEnded ||
#endif
           observedState == VLCMediaPlayerStateError) _subtitlePlaybackPaused = NO;
}

- (void)completeNaturalPlaybackEnd
{
  self->_naturalEndReached=YES; self->_endedReplayPositionMs=0;
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
  [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
  // Definitive EOF completes even a still-unconfirmed startup seek or a
  // stream whose duration is unknown. No pending resume checkpoint gate.
  self->_startPositionApplied=YES; self->_startPositionMs=0;
  self->_resumeRestoreFailed=NO; self->_resumeManualAwaitingTime=NO;
  self->_resumeManualSubmittedAt=0; self->_resumePausedAt=0;
  self->_pausedSeekTargetMs = nil; self->_seekTargetLabel.hidden = YES;
  if (self->_isFullscreen) [self showFullscreenControlsAndScheduleHide];
  else [self showInlineControlsAndScheduleHide];
  self->_timeline.value = 0;
  self->_timeLabel.text = @"00:00";
  self->_durationLabel.text = [NSString stringWithFormat:@"%02ld:%02ld",
    (long)(MAX(0, self->_player.media.length.intValue) / 60000),
    (long)((MAX(0, self->_player.media.length.intValue) / 1000) % 60)];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  OrvexClearSkipPromptForMedia([self skipPromptMediaKey]);
  BOOL sleepTimerEnded = [self consumeSleepTimerAtNaturalEnd];
  [self emitEvent:@"ended" error:(sleepTimerEnded ? @"sleepTimerEnded" : @"")];
#else
  [self emitEvent:@"ended" error:@""];
#endif
}

- (void)processObservedPlaybackState:(VLCMediaPlayerState)observedState
{
  if (self->_naturalEndReached) return;
#if ORVEX_CANONICAL_ASS_BINDER
  [(OrvexCanonicalASSDrawable *)_videoView observedPlaybackStateDidChangeForSeek:_canonicalASSSeek];
#endif
  // VLC sends EndReached then Stopped. Its cached state may already reflect
  // Stopped here; the state captured at callback delivery is the event.
  if (observedState == VLCMediaPlayerStateError) {
    self->_playbackErrorObserved = YES;
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
    [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
  }
  else if (observedState == VLCMediaPlayerStatePlaying) self->_playbackErrorObserved = NO;
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (observedState == VLCMediaPlayerStateEnded && self->_playbackErrorObserved) return;
#endif
  [self observeSubtitleTransportState:observedState];
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    if ([self phoneVolumeObservationAllowed]) [self startSystemVolumeObservation];
    else {
      [self stopSystemVolumeObservation];
      [self hideVolumeFeedback];
      [self cancelActiveGestureRestoringRate:YES];
    }
  }
  switch (observedState) {
    case VLCMediaPlayerStatePlaying:
      [self advanceResumeRestoreObservedAt:0 position:0];
      if (!(UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone && self->_gestureTemporaryRateActive) &&
          fabs(self->_preferredRate - 1.0f) > 0.001f &&
          fabs(self->_player.rate - self->_preferredRate) > 0.01f) {
        self->_activeControlType = @"rate";
        self->_player.rate = self->_preferredRate;
        float actualRate = self->_player.rate;
        NSString *rateValue = [NSString stringWithFormat:@"%.3g", round((double)(actualRate > 0 ? actualRate : 1.0f) * 100.0) / 100.0];
        BOOL applied = fabs(actualRate - self->_preferredRate) <= 0.01;
        [self emitControlEvent:applied ? @"controlApplied" : @"controlFailed"
                     requestId:@"" value:rateValue
                         error:applied ? nil : @"VLC 未应用保存的播放速度"];
      }
      self->_currentFit = self->_preferredFit;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      [self updateNowPlayingInfo];
#endif
      [self applyFit:self->_preferredFit requestId:nil];
      [self updatePlaybackIcon];
      [self applySavedVideoAdjustToPlayer];
      [self syncDanmakuPlaybackForceSeek:NO];
      [self updateDanmakuVisibilityAndChrome];
      [self updateStatsHUDVisibilityAndTimer];
      if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone || self->_tapFeedbackPolicy.stateCallbackMayRevealControls()) {
        if (self->_isFullscreen) [self showFullscreenControlsAndScheduleHide];
        else [self showInlineControlsAndScheduleHide];
      }
      [self emitEvent:@"playing" error:@""];
      [self emitTrackSnapshot];
      break;
    case VLCMediaPlayerStatePaused:
      [self advanceResumeRestoreObservedAt:0 position:0];
      [self notifyPerfGuardDiscontinuity];
      [self updatePlaybackIcon];
      [self syncDanmakuPlaybackForceSeek:NO];
      [self updateStatsHUDVisibilityAndTimer];
      if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPhone || self->_tapFeedbackPolicy.stateCallbackMayRevealControls()) {
        if (self->_isFullscreen) [self showFullscreenControlsAndScheduleHide];
        else [self showInlineControlsAndScheduleHide];
      }
      [self emitEvent:@"paused" error:@""];
      [self emitTrackSnapshot];
      break;
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    case VLCMediaPlayerStateEnded:
      [self completeNaturalPlaybackEnd];
      break;
#endif
    case VLCMediaPlayerStateOpening:
      [self notifyPerfGuardDiscontinuity];
      break;
    case VLCMediaPlayerStateStopped:
      [self notifyPerfGuardDiscontinuity];
      break;
    case VLCMediaPlayerStateError:
      self->_resumeRestoreFailed=!self->_startPositionApplied;
      self->_pausedSeekTargetMs = nil; self->_seekTargetLabel.hidden = YES;
      OrvexTestDiagnostic(@"player_state_error");
      self->_titleLabel.text = @"无法播放此视频";
      if ([self usesPortraitChrome]) [self showInlineControlsAndScheduleHide];
      [self emitEvent:@"error" error:@"VLC 无法打开此视频"];
      break;
    default:
      break;
  }
}

#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (void)mediaPlayerStateChanged:(NSNotification *)notification
{
  VLCMediaPlayer *source = notification.object;
  if (source == nil) return;
  VLCMediaPlayer *activePlayer = nil;
  NSUInteger generation = 0;
  NSString *sessionId = nil;
  @synchronized(self) {
    activePlayer = _player;
    generation = _viewGeneration;
    sessionId = [_sessionId copy];
  }
  // Every open creates a new VLCMediaPlayer. Reject a retired subscription
  // before capturing the new session's token, as well as after dispatch below.
  if (source != activePlayer || sessionId.length == 0) return;
  VLCMediaPlayerState observedState = source.state;
  __weak __typeof__(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    __strong __typeof__(weakSelf) strongSelf = weakSelf;
    if (!strongSelf) return;
    if (source != strongSelf->_player || strongSelf->_sessionId.length == 0 ||
        generation != strongSelf->_viewGeneration || ![sessionId isEqualToString:strongSelf->_sessionId]) return;
    [strongSelf processObservedPlaybackState:observedState];
  });
}
#endif

- (void)processObservedTimeAt:(NSTimeInterval)observedAt position:(NSInteger)position playing:(BOOL)playing
{
  if (_naturalEndReached) return;
  [self advanceResumeRestoreObservedAt:observedAt position:position];
  // The first genuine resumed time is authoritative even when a keyframe
  // lands outside the requested tolerance window.
  if (_pausedSeekTargetMs && playing && _player.isPlaying) {
    _pausedSeekTargetMs = nil;
    _seekTargetLabel.hidden = YES;
  }
  [self refreshProgress];
}

#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (void)mediaPlayerTimeChanged:(NSNotification *)notification
{
  VLCMediaPlayer *source = notification.object;
  if (source == nil) return;
  VLCMediaPlayer *activePlayer = nil;
  NSUInteger generation = 0;
  NSString *sessionId = nil;
  @synchronized(self) {
    activePlayer = _player;
    generation = _viewGeneration;
    sessionId = [_sessionId copy];
  }
  if (source != activePlayer || sessionId.length == 0) return;
  BOOL playingAtCallback = source.isPlaying;
  NSTimeInterval observedAt = CACurrentMediaTime();
  NSInteger observedPosition=MAX(0,source.time.intValue);
  __weak __typeof__(self) weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    __strong __typeof__(weakSelf) strongSelf = weakSelf;
    if (!strongSelf) return;
    if (source == strongSelf->_player && strongSelf->_sessionId.length > 0 &&
        generation==strongSelf->_viewGeneration && [sessionId isEqual:strongSelf->_sessionId] && !strongSelf->_naturalEndReached) {
      [strongSelf processObservedTimeAt:observedAt position:observedPosition playing:playingAtCallback];
    }
  });
}

#endif

- (void)releaseCurrentMedia
{
#if ORVEX_CANONICAL_ASS_SEEK
#if ORVEX_CANONICAL_ASS_DRAWABLE
  [(OrvexCanonicalASSDrawable *)_videoView retireSeek:_canonicalASSSeek];
#endif
  [_canonicalASSSeek retire]; _canonicalASSSeek = nil;
#if ORVEX_CANONICAL_ASS_MANUAL
  [self refreshCanonicalPictureInPictureButton];
#endif
#endif
  [self discardPortraitReturnProjection];
  [self teardownDanmaku];
  [self teardownStatsHUD];
  [self invalidateSubtitleDirectoryContext:NO];
  _sourceOpenRequest += 1;
  _sourceOpeningPending = NO;
  _naturalEndReached = NO; _playbackErrorObserved = NO; _endedReplayPositionMs = 0;
  _startPositionApplied=YES; _startPositionMs=0; _resumeRestoreFailed=NO;
  _resumeManualAwaitingTime=NO; _resumeManualSubmittedAt=0;
  _resumeSeekAttempts=0; _resumeLastAttemptAt=0; _resumePausedAt=0;
  _pausedSeekTargetMs = nil; _seekTargetLabel.hidden = YES;
  // Teardown must not schedule a new hide timer (also called from dealloc).
  [_controlPopover removeFromSuperview];
  _controlPopover = nil; _controlPopoverGlass = nil; _subtitleChildGlass = nil; _subtitlePanelPage = nil; _controlPopoverKind = nil;
  _controlsLocked = NO;
  _subtitleDirectoryToken = nil; _subtitleDirectoryItems = nil; _subtitleDirectoryTracks = nil;
  _subtitleDirectoryStatus = nil; _subtitleDirectoryScanned = NO; _subtitleSmartMatching = NO;
  _subtitleManualIntent = NO; _subtitleIntentRevision += 1;
  [self cancelPendingExternalSubtitlePicker];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  [_modernSubtitleParse retire]; _modernSubtitleParse = nil;
  [_modernProductionTrackCommands invalidate]; _modernProductionTrackCommands = nil;
  [_modernProductionTracks invalidate]; _modernProductionTracks = nil;
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  _modernRememberedSubtitleRequest = nil;
#endif
  _subtitleDirectoryQuarantined = NO; _subtitleParseRequested = NO;
  _subtitleParseAttempts = 0; _subtitleParseRetryAfter = 0; _subtitleParseStartedAt = 0;
  _subtitlePlaybackPaused = NO;
  _subtitleMemoryWarning = nil;
  _aiSubtitleStatusNotice = nil;
  _subtitleMemoryKey = nil; _subtitleRestoreRecord = nil; _subtitleRestorePending = NO;
  _subtitleInventoryResolved = NO; _embeddedSubtitleTracks = nil; _subtitleTrackFiles = nil;
  _subtitleSlotIndex = 0; _pendingSubtitleSlotIndex = 0; _primarySubtitleToken = nil; _secondarySubtitleToken = nil; _lastSyncedObservedSubtitles = nil;
  _lastEnabledPrimaryToken = nil; _lastEnabledSecondaryToken = nil;
  _onlineSubtitleQuery = nil; _onlineSubtitleStatus = nil; _onlineSubtitleItems = nil;
  _onlineSubtitleTracks = nil; _pendingOnlineSubtitleId = nil;
  _onlineSubtitleSearched = NO; _onlineSubtitleSearching = NO; _onlineSubtitleDownloading = NO;
  _onlineSubtitleSearchGeneration += 1; _onlineSubtitleDownloadGeneration += 1;
  _subtitleStyleReloadGeneration += 1;
  VLCMediaPlayer *playerToStop = nil;
  _avResyncGeneration += 1;
  @synchronized(self) {
    playerToStop = _player;
    _player = nil;
    _sessionId = nil;
  }
  if (playerToStop != nil) {
    playerToStop.media.delegate = nil;
    playerToStop.delegate = nil;
#if ORVEX_NATIVE_PIP_DRAWABLE
    if ([_videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
      [(OrvexNativePiPDrawable *)_videoView retire];
    }
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    _modernTransportRelay = nil;
#endif
    [playerToStop stop];
    playerToStop.media = nil;
    playerToStop.drawable = nil;
  }
  _folderPlaybackScope = nil;
  if (_externalSubtitleDirectoryURL != nil) {
    [[NSFileManager defaultManager] removeItemAtURL:_externalSubtitleDirectoryURL error:nil];
  }
  _externalSubtitleDirectoryURL = nil;
  [_externalSubtitleURLs removeAllObjects];
  _externalSubtitleURLs = nil;
  _externalSubtitleSessionFolderName = nil;
  [OrvexNowPlayingCoordinator.shared clearForOwner:self];
  [_scrubPreviewEngine reset];
  _scrubPreviewView.hidden = YES;
  _skipIntroButton.hidden = YES;
  _skipIntroDismissedForSession = NO;
  _skipIntroStartedNearBeginning = NO;
  _skipIntroFallbackShown = NO;
  _skipIntroActiveIsFallback = NO;
  _skipIntroShownChapterIndex = NSNotFound;
  _skipIntroAutoHideDeadline = 0;
  _skipIntroBaseTitle = nil;
  _cachedChapters = nil; _cachedChapterMedia = nil; _cachedChapterPlayer = nil;
  _lastEmittedPlaybackType = nil;
  _lastEmittedPlaybackPositionMs = -1;
  _lastEmittedPlaybackDurationMs = -1;
  if (!_preservingSleepTimerForOpen) {
    _sleepTimerMode = OrvexSleepTimerModeOff; _sleepTimerMinutes = 0; _sleepTimerDeadline = 0;
  }
  _detachedDrawableForBackground = NO; _pausedForBackground = NO;
  _mediaId = nil;
  _relativePath = nil;
  _sourceHttpAuthHost = nil;
  _mediaName = nil;
}

- (void)prepareForRecycle
{
  [self discardPortraitReturnProjection];
  _landscapeStatus.enabled = NO;
  _landscapeStatus.displayTitle = nil;
  _displayTitle = nil;
  _sourceHttpAuthKey = nil;
  _sourceHttpAuthUser = nil;
  _sourceHttpAuthHost = nil;
  _sourceHttpUserAgent = nil;
  [self resetTapTransportFeedback];
  [super prepareForRecycle];
  static const auto defaultProps = std::make_shared<const OrvexVLCPlayerProps>();
  _props = defaultProps;
  _lastControlCommand = nil;
  _episodeQueueJSON = nil;
  _portraitChrome = NO;
  _portraitSettingsOpen = NO;
  _playerVisible = YES;
  _reduceTransparency = NO;
  _sourceOpeningPending = NO;
  [self restoreBrightness];
  [self teardownDanmaku];
  [self teardownStatsHUD];
  [self stopSystemVolumeObservation];
  [self hideVolumeFeedback];
  [self cancelActiveGestureRestoringRate:YES];
  [self exitFullscreenAnimated:NO notify:NO];
  // A deferred old modal must not own a drawable reused by the next generation.
  if(_portraitReturnAwaitingUIKit && _videoView.superview!=self) [self restoreContentToHost];
  @synchronized(self) {
    _viewGeneration += 1;
  }
  _isImporting = NO;
  [self stopCastingAndRestoreLocal:NO];
  _preservingSleepTimerForOpen = YES;
  [self releaseCurrentMedia];
  _preservingSleepTimerForOpen = NO;
  [_progressTimer invalidate];
  _progressTimer = nil;
  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  _fullscreenControlsAnimationGeneration += 1;
  [_gestureFeedbackTimer invalidate];
  _gestureFeedbackTimer = nil;
  _titleLabel.text = @"选择视频开始播放";
  _playButton.enabled = NO;
  _timeline.value = 0;
  _timeLabel.text = @"00:00"; _durationLabel.text = @"00:00";
}

- (void)dealloc
{
  [_volumeFeedbackTimer invalidate];
  [_gestureFeedbackTimer invalidate];
  [_fullscreenHideTimer invalidate];
  [_tapFeedbackTimer invalidate];
  [_progressTimer invalidate];
  [_statsHUDTimer invalidate];
  _statsHUDTimer = nil;
  _fullscreenControlsAnimationGeneration += 1;

  NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
  [center removeObserver:self name:UIApplicationWillResignActiveNotification object:nil];
  [center removeObserver:self name:UIApplicationDidBecomeActiveNotification object:nil];
  [center removeObserver:self name:UIApplicationDidEnterBackgroundNotification object:nil];
  [center removeObserver:self name:UIApplicationWillEnterForegroundNotification object:nil];
  [center removeObserver:self name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
  [center removeObserver:self name:AVAudioSessionInterruptionNotification object:_audioSession];
  [center removeObserver:self name:OrvexAISubtitleBridge.jobStateChangedNotification object:nil];
  [center removeObserver:self name:OrvexAISubtitleBridge.modelStateChangedNotification object:nil];
  [center removeObserver:self name:OrvexDanmakuPreferencesDidChangeNotification object:nil];
  [center removeObserver:self name:OrvexDLNACastStateDidChangeNotification object:nil];

  _volumeObservationEpoch += 1;
  if (_observingSystemVolume) {
    @try {
      [_audioSession removeObserver:self forKeyPath:@"outputVolume" context:OrvexOutputVolumeObservationContext];
    } @catch (__unused NSException *exception) {}
    _observingSystemVolume = NO;
  }
  if (_volumeRouteObserver != nil) {
    [center removeObserver:_volumeRouteObserver];
    _volumeRouteObserver = nil;
  }

  [OrvexNowPlayingCoordinator.shared clearForOwner:self];
  [_scrubPreviewEngine reset];
  _scrubPreviewEngine = nil;

  if (NSThread.isMainThread) {
    _landscapeStatus.enabled = NO;
    [_portraitReturnCover removeFromSuperview];
    [_portraitReturnProjection.snapshot removeFromSuperview];
    [self restoreBrightness];
  [self teardownDanmaku];
  [self teardownStatsHUD];
    if (_castActive) [[OrvexDLNACastManager sharedManager] stopCastingSendingRemoteStop:YES completion:nil];
    [_systemVolumeView removeFromSuperview];
    [_fullscreenConstraints enumerateObjectsUsingBlock:^(NSLayoutConstraint *constraint, NSUInteger index, BOOL *stop) {
      constraint.active = NO;
    }];
    [_videoView removeGestureRecognizer:_fullscreenTapRecognizer];
    [_videoView removeFromSuperview];
    [_controlsContainer removeFromSuperview];

    OrvexFullscreenViewController *fullscreenController = _fullscreenController;
    if (fullscreenController != nil && !_isExitingFullscreen && _fullscreenPresented) {
      UIWindowScene *scene = fullscreenController.view.window.windowScene;
      UIInterfaceOrientation orientation = _orientationBeforeFullscreen;
      [fullscreenController dismissViewControllerAnimated:NO completion:^{
        OrvexRequestSceneOrientation(scene, orientation);
      }];
    }
    _fullscreenController = nil;
    [_tapFeedbackLabel removeFromSuperview];
    _preservingSleepTimerForOpen = YES;
  [self releaseCurrentMedia];
  _preservingSleepTimerForOpen = NO;
    return;
  }

  OrvexLandscapeStatus *landscapeStatus = _landscapeStatus;
  UIView *portraitCover = _portraitReturnCover;
  UIView *portraitSnap = _portraitReturnProjection.snapshot;
  BOOL restoreBright = (_hasOriginalBrightness && _brightnessScreen != nil);
  UIScreen *brightScreen = _brightnessScreen;
  CGFloat origBright = _originalBrightness;
  _brightnessScreen = nil; _hasOriginalBrightness = NO; _brightnessAvailable = NO;
  UIView *volumeView = _systemVolumeView;
  NSArray<NSLayoutConstraint *> *constraints = _fullscreenConstraints;
  UIView *videoView = _videoView;
  UIGestureRecognizer *tapRec = _fullscreenTapRecognizer;
  UIView *controls = _controlsContainer;
  OrvexFullscreenViewController *fullscreenController = _fullscreenController;
  BOOL shouldDismissFullscreen = (fullscreenController != nil && !_isExitingFullscreen && _fullscreenPresented);
  UIInterfaceOrientation orientation = _orientationBeforeFullscreen;
  _fullscreenController = nil;
  UIView *tapFeedback = _tapFeedbackLabel;
  UIView *controlPopover = _controlPopover;
  _controlPopover = nil; _controlPopoverGlass = nil; _subtitleChildGlass = nil;
  id<NSObject> folderScope = _folderPlaybackScope; _folderPlaybackScope = nil;
  NSURL *extSubDir = _externalSubtitleDirectoryURL; _externalSubtitleDirectoryURL = nil;
#if ORVEX_CANONICAL_ASS_SEEK
  id canonicalSeek = _canonicalASSSeek; _canonicalASSSeek = nil;
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  id modernParse = _modernSubtitleParse; _modernSubtitleParse = nil;
  OrvexModernProductionTrackCommands *modernCommands = _modernProductionTrackCommands; _modernProductionTrackCommands = nil;
  OrvexModernProductionTracks *modernTracks = _modernProductionTracks; _modernProductionTracks = nil;
  id transportRelay = _modernTransportRelay; _modernTransportRelay = nil;
#endif
  VLCMediaPlayer *playerToStop = nil;
  @synchronized(self) {
    playerToStop = _player;
    _player = nil;
    _sessionId = nil;
  }
  dispatch_async(dispatch_get_main_queue(), ^{
    landscapeStatus.enabled = NO;
    [portraitCover removeFromSuperview];
    [portraitSnap removeFromSuperview];
    if (restoreBright) brightScreen.brightness = origBright;
    [volumeView removeFromSuperview];
    [constraints enumerateObjectsUsingBlock:^(NSLayoutConstraint *constraint, NSUInteger index, BOOL *stop) {
      constraint.active = NO;
    }];
    if (tapRec) [videoView removeGestureRecognizer:tapRec];
    [controlPopover removeFromSuperview];
    [videoView removeFromSuperview];
    [controls removeFromSuperview];
    if (shouldDismissFullscreen) {
      UIWindowScene *scene = fullscreenController.view.window.windowScene;
      [fullscreenController dismissViewControllerAnimated:NO completion:^{
        OrvexRequestSceneOrientation(scene, orientation);
      }];
    }
    [tapFeedback removeFromSuperview];
#if ORVEX_CANONICAL_ASS_SEEK && ORVEX_CANONICAL_ASS_DRAWABLE
    if ([videoView isKindOfClass:OrvexCanonicalASSDrawable.class]) {
      [(OrvexCanonicalASSDrawable *)videoView retireSeek:canonicalSeek];
    }
#endif
#if ORVEX_CANONICAL_ASS_SEEK
    [canonicalSeek retire];
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    [modernParse retire];
    [modernCommands invalidate];
    [modernTracks invalidate];
    (void)transportRelay;
#endif
    if (playerToStop != nil) {
      playerToStop.media.delegate = nil;
      playerToStop.delegate = nil;
#if ORVEX_NATIVE_PIP_DRAWABLE
      if ([videoView isKindOfClass:OrvexNativePiPDrawable.class]) {
        [(OrvexNativePiPDrawable *)videoView retire];
      }
#endif
      [playerToStop stop];
      playerToStop.media = nil;
      playerToStop.drawable = nil;
    }
    (void)folderScope;
    if (extSubDir != nil) {
      [NSFileManager.defaultManager removeItemAtURL:extSubDir error:nil];
    }
  });
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexVLCPlayerComponentDescriptor>();
}

@end

