#import <AVFoundation/AVFoundation.h>
#import <CoreText/CoreText.h>
#import <MediaPlayer/MediaPlayer.h>
#include <atomic>
#import <React/RCTViewComponentView.h>
#import <react/renderer/components/OrvexNativeSpec/RCTComponentViewHelpers.h>
#import "../Native/OrvexNativeCommon.h"
#import "../Native/OrvexFolderAccess.h"
#import "../Native/OrvexThumbnailCache.h"
#import "OrvexPlayerSupportingViews.h"
#import "OrvexPlayerDiagnosticsAndColor.h"
#if ORVEX_CANONICAL_ASS_SEEK
#import "../OrvexCanonicalASSSeek.h"
#endif
#if ORVEX_CANONICAL_ASS_DRAWABLE
#import "../OrvexCanonicalASSDrawable.h"
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
#import "../OrvexNativePiPDrawable.h"
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#import "../OrvexModernProductionTracks.h"
#import "../OrvexModernProductionTrackCommands.h"
#endif
#import "../OrvexLandscapeStatus.h"
#import "../OrvexPlaybackEnhancements.h"
#import "../OrvexSubtitleStyle.h"
#import "../OrvexSubtitleMemory.h"
#import "../OrvexOnlineSubtitleService.h"
#import "../OrvexSubtitleSelectionPolicy.h"
#import "../OrvexSubtitleMediaIdentity.h"
#import "../AISubtitles/OrvexAISubtitleTypes.h"
#import "../AISubtitles/OrvexAISubtitleBridge.h"
#import "../Danmaku/OrvexDanmakuTypes.h"
#import "../Danmaku/OrvexDanmakuService.h"
#import "../Danmaku/OrvexDanmakuOverlayView.h"
#import "../Danmaku/OrvexDanmakuHeatmapView.h"
#import "../Cast/OrvexCastTypes.h"
#import "../Cast/OrvexDLNACastManager.h"

@interface RCTOrvexVLCPlayer : RCTViewComponentView <RCTOrvexVLCPlayerViewProtocol, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate,
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  VLCMediaPlayerDelegate,
#endif
  VLCMediaDelegate, UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout, UIGestureRecognizerDelegate, UIColorPickerViewControllerDelegate> {
@package
#if ORVEX_CANONICAL_ASS_SEEK
  OrvexCanonicalASSSeek *_canonicalASSSeek;
#endif
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  OrvexModernProductionTransportRelay *_modernTransportRelay;
  NSNumber *_modernPendingSubtitleTarget;
  CFTimeInterval _modernPendingSubtitleReadbackNotBefore;
  NSString *_modernRememberedSubtitleRequest;
  __weak VLCMediaPlayer *_modernPendingSubtitlePlayer;
  __weak VLCMedia *_modernPendingSubtitleMedia;
#endif
  UIView *_videoView;
#if ORVEX_CANONICAL_ASS_MANUAL
  UIVisualEffectView *_canonicalPiPGlass;
  UIButton *_canonicalPiPButton;
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
  UIVisualEffectView *_pipGlass;
  UIButton *_pipButton;
  BOOL _pipLastObservedPlaying;
  BOOL _nativePiPWasActive;
#endif
  UILabel *_titleLabel;
  OrvexLandscapeStatus *_landscapeStatus;
  NSString *_displayTitle;
  UIButton *_pickButton;
  UIButton *_playButton;
  UISlider *_timeline;
  UILabel *_timeLabel;
  VLCMediaPlayer *_player;
  NSString *_mediaId;
  NSString *_relativePath;
  NSString *_sourceHttpAuthKey;
  NSString *_sourceHttpAuthUser;
  NSString *_sourceHttpAuthHost;
  NSString *_sourceHttpUserAgent;
  OrvexFolderScope *_folderPlaybackScope;
  NSUInteger _sourceOpenRequest;
  NSString *_sessionId;
  NSString *_mediaName;
  NSTimer *_progressTimer;
  BOOL _isSeeking;
  BOOL _isImporting;
  BOOL _startPositionApplied;
  BOOL _resumeRestoreFailed;
  BOOL _naturalEndReached;
  BOOL _playbackErrorObserved;
  NSInteger _endedReplayPositionMs;
  BOOL _resumeManualAwaitingTime;
  NSTimeInterval _resumeManualSubmittedAt;
  NSUInteger _resumeSeekAttempts;
  int _resumeTargetMs;
  NSTimeInterval _resumeRestoreStartedAt;
  NSTimeInterval _resumeLastAttemptAt;
  NSTimeInterval _resumePausedAt;
  NSUInteger _viewGeneration;
  int _startPositionMs;
  NSTimeInterval _lastProgressEvent;
  BOOL _reduceTransparency;
  UIColor *_opaqueControlColor;
  BOOL _touchGesturesEnabled;
  BOOL _playerVisible;
  BOOL _portraitChrome;
  BOOL _portraitSettingsOpen;
  UIVisualEffectView *_portraitReturnGlass;
  UIVisualEffectView *_portraitMoreGlass;
  UIButton *_portraitMoreButton;
  UIView *_portraitProgressTrack;
  UIView *_portraitProgressFill;
  AVAudioSession *_audioSession;
  MPVolumeView *_systemVolumeView;
  UILabel *_volumeFeedbackLabel;
  NSTimer *_volumeFeedbackTimer;
  NSTimeInterval _ignoreVolumeFeedbackUntil;
  BOOL _observingSystemVolume;
  id _volumeRouteObserver;
  BOOL _brightnessAvailable;
  UIScreen *_brightnessScreen;
  CGFloat _originalBrightness;
  BOOL _hasOriginalBrightness;
  UIPanGestureRecognizer *_gesturePanRecognizer;
  UITapGestureRecognizer *_gestureDoubleTapRecognizer;
  UILongPressGestureRecognizer *_gestureLongPressRecognizer;
  OrvexTransportFeedbackPolicy _tapFeedbackPolicy;
  UILabel *_tapFeedbackLabel;
  NSTimer *_tapFeedbackTimer;
  BOOL _phonePauseRequested;
  BOOL _phoneAudioInterrupted;
  NSTimeInterval _volumeRouteFeedbackUntil;
  std::atomic<NSUInteger> _volumeObservationEpoch;
  NSUInteger _volumeHUDGeneration;
  CGSize _gestureLayoutSize;
  BOOL _gestureLongPressActive;
  BOOL _gestureTemporaryRateActive;
  float _gestureRestoreRate;
  OrvexSpeedBoostHUD *_speedBoostHUD;
  CGPoint _gestureLongPressStartPoint;
  NSInteger _gestureSpeedBaseIndex;
  NSInteger _gestureSpeedCurrentIndex;
  BOOL _gestureSpeedLockArmed;
  CGFloat _speedBoostHUDHostWidth;
  UISelectionFeedbackGenerator *_speedSelectionFeedback;
  UIImpactFeedbackGenerator *_speedImpactFeedback;
  NSInteger _gestureAxis;
  CGPoint _gestureStartPoint;
  NSString *_gestureSessionId;
  NSUInteger _gestureViewGeneration;
  NSInteger _gestureStartTimeMs;
  NSInteger _gesturePendingTimeMs;
  float _gestureStartVolume;
  double _gestureCurrentLevel;
  CGFloat _gestureStartBrightness;
  UILabel *_gestureFeedbackLabel;
  NSTimer *_gestureFeedbackTimer;
  NSString *_gestureVolumeType;
  UIVisualEffectView *_pickGlass;
  UIVisualEffectView *_playGlass;
  UIButton *_fullscreenButton;
  UIVisualEffectView *_fullscreenGlass;
  UIButton *_episodesButton;
  UIVisualEffectView *_episodesGlass;
  UIView *_controlsContainer;
  UIView *_topScrimView;
  UIView *_bottomScrimView;
  UILabel *_durationLabel;
  UILabel *_seekTargetLabel;
  NSNumber *_pausedSeekTargetMs;
  UIVisualEffectView *_previousGlass;
  UIVisualEffectView *_nextGlass;
  UIVisualEffectView *_backGlass;
  UIVisualEffectView *_forwardGlass;
  UIVisualEffectView *_speedGlass;
  UIVisualEffectView *_subtitleGlass;
  UIVisualEffectView *_audioGlass;
  UIVisualEffectView *_settingsGlass;
  UIVisualEffectView *_fitGlass;
  UIButton *_previousButton;
  UIButton *_nextButton;
  UIButton *_speedButton;
  UIVisualEffectView *_lockGlass;
  UIButton *_lockButton;
  BOOL _controlsLocked;
  UIView *_controlPopover;
  UIVisualEffectView *_controlPopoverGlass;
  UIVisualEffectView *_subtitleChildGlass;
  NSString *_controlPopoverKind;
  CGSize _controlPopoverHostSize;
  NSArray<UIVisualEffectView *> *_overlayGlasses;
  BOOL _flatFullscreenControls;
  OrvexFullscreenViewController *_fullscreenController;
  NSArray<NSLayoutConstraint *> *_fullscreenConstraints;
  UITapGestureRecognizer *_fullscreenTapRecognizer;
  UITapGestureRecognizer *_inlineTapRecognizer;
  NSTimer *_fullscreenHideTimer;
  UIInterfaceOrientation _orientationBeforeFullscreen;
  BOOL _isFullscreen;
  BOOL _isExitingFullscreen;
  BOOL _fullscreenExitPending;
  BOOL _fullscreenPresented;
  BOOL _fullscreenAnnounced;
  BOOL _portraitFullscreenTransition;
  OrvexPortraitReturnProjection *_portraitReturnProjection;
  NSString *_portraitReturnSession;
  NSUInteger _portraitReturnGeneration;
  NSUInteger _portraitReturnAttempt;
  UIView *_portraitReturnCover;
  dispatch_block_t _portraitReturnAbort;
  BOOL _portraitReturnAwaitingUIKit;
  CGSize _lastFullscreenVideoSize;
  NSUInteger _fullscreenControlsAnimationGeneration;
  NSString *_episodeQueueJSON;
  NSString *_episodeQueueSessionId;
  NSArray<NSDictionary<NSString *, id> *> *_episodeQueueItems;
  NSInteger _episodeQueueCurrentIndex;
  UIColor *_episodeAccentColor;
  UIView *_episodePickerOverlay;
  UICollectionView *_episodePickerCollectionView;
  UIButton *_episodePickerCloseButton;
  NSUInteger _episodePickerRevision;
  NSMutableSet<NSString *> *_episodeThumbnailRequests;
  NSString *_episodePickerSessionId;
  NSUInteger _episodePickerViewGeneration;
  float _preferredRate;
  NSString *_preferredFit;
  NSString *_currentFit;
  NSString *_lastControlCommand;
  NSInteger _lastControlRequestId;
  NSString *_lastTracksJSON;
  NSString *_activeControlType;
  int _defaultAudioTrackIndex;
  int _defaultSubtitleTrackIndex;
  BOOL _audioTracksReady;
  BOOL _subtitleTracksReady;
  BOOL _audioDefaultCaptured;
  BOOL _subtitleDefaultCaptured;
  OrvexDocumentPickerPurpose _documentPickerPurpose;
  UIDocumentPickerViewController *_subtitleDocumentPicker;
  NSHashTable<UIDocumentPickerViewController *> *_cancelledSubtitlePickers;
  NSString *_pendingSubtitleRequestId;
  NSString *_pendingSubtitleSessionId;
  NSUInteger _pendingSubtitleGeneration;
  NSURL *_externalSubtitleDirectoryURL;
  NSString *_externalSubtitleSessionFolderName;
  NSMutableArray<NSURL *> *_externalSubtitleURLs;
  NSString *_subtitlePanelPage;
  NSString *_subtitleDirectoryToken;
  NSString *_subtitleDirectoryStatus;
  NSArray<NSDictionary *> *_subtitleDirectoryItems;
  NSMutableDictionary<NSString *, NSNumber *> *_subtitleDirectoryTracks;
  BOOL _subtitleDirectoryScanned;
  BOOL _subtitleSmartMatching;
  BOOL _subtitleManualIntent;
  NSUInteger _subtitleIntentRevision;
  NSUInteger _pendingSubtitleIntent;
  NSString *_pendingSubtitleCandidate;
  int _pendingSubtitlePreviousTrack;
  BOOL _pendingSubtitleApplied;
  BOOL _pendingSubtitleRegistered;
  BOOL _subtitleDirectoryQuarantined;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  OrvexModernProductionMediaParse *_modernSubtitleParse;
  OrvexModernProductionTracks *_modernProductionTracks;
  OrvexModernProductionTrackCommands *_modernProductionTrackCommands;
#endif
  BOOL _subtitleParseRequested;
  NSUInteger _subtitleParseAttempts;
  NSTimeInterval _subtitleParseRetryAfter;
  NSTimeInterval _subtitleParseStartedAt;
  BOOL _subtitlePlaybackPaused;
  NSString *_subtitleMemoryKey;
  NSString *_subtitleMemoryWarning;
  NSDictionary *_subtitleRestoreRecord;
  BOOL _subtitleRestorePending;
  BOOL _subtitleInventoryResolved;
  NSArray<NSDictionary *> *_embeddedSubtitleTracks;
  NSMutableDictionary<NSNumber *, NSDictionary *> *_subtitleTrackFiles;
  BOOL _pendingSubtitleRemember;
  BOOL _pendingSubtitleRestore;
  BOOL _pendingSubtitleOwnsSourceURL;
  NSURL *_pendingSubtitleFileURL;
  NSArray *_pendingSubtitleBaseline;
  NSString *_pendingSubtitleFileName;
  NSString *_pendingSubtitleRoute;
  NSString *_aiSubtitleStatusNotice;
  NSInteger _subtitleSlotIndex;
  NSInteger _pendingSubtitleSlotIndex;
  NSNumber *_primarySubtitleToken;
  NSNumber *_secondarySubtitleToken;
  NSArray<NSNumber *> *_lastSyncedObservedSubtitles;
  float _subtitleFontScale;
  NSString *_onlineSubtitleQuery;
  NSString *_onlineSubtitleStatus;
  NSArray<NSDictionary *> *_onlineSubtitleItems;
  NSMutableDictionary<NSString *, NSNumber *> *_onlineSubtitleTracks;
  NSString *_pendingOnlineSubtitleId;
  BOOL _onlineSubtitleSearched;
  BOOL _onlineSubtitleSearching;
  BOOL _onlineSubtitleDownloading;
  NSUInteger _onlineSubtitleSearchGeneration;
  NSUInteger _onlineSubtitleDownloadGeneration;
  NSNumber *_lastEnabledPrimaryToken;
  NSNumber *_lastEnabledSecondaryToken;
  BOOL _pickingOutlineColor;
  NSDictionary *_lastOpenMemoryScope;
  NSUInteger _subtitleStyleReloadGeneration;
  UIButton *_skipIntroButton;
  NSInteger _skipIntroTargetMs;
  BOOL _skipIntroTriggersNext;
  BOOL _skipIntroDismissedForSession;
  BOOL _skipIntroStartedNearBeginning;
  BOOL _skipIntroFallbackShown;
  BOOL _skipIntroActiveIsFallback;
  NSInteger _skipIntroShownChapterIndex;
  NSTimeInterval _skipIntroAutoHideDeadline;
  NSString *_skipIntroBaseTitle;
  OrvexScrubPreviewView *_scrubPreviewView;
  OrvexScrubPreviewEngine *_scrubPreviewEngine;
  OrvexSleepTimerMode _sleepTimerMode;
  NSInteger _sleepTimerMinutes;
  NSTimeInterval _sleepTimerDeadline;
  BOOL _detachedDrawableForBackground;
  BOOL _pausedForBackground;
  NSTimeInterval _lastNowPlayingUpdateAt;
  __weak VLCMediaPlayer *_cachedChapterPlayer;
  __weak VLCMedia *_cachedChapterMedia;
  NSArray<OrvexChapterInfo *> *_cachedChapters;
  NSTimeInterval _lastChapterScanAt;
  OrvexDanmakuOverlayView *_danmakuOverlayView;
  OrvexDanmakuHeatmapView *_danmakuHeatmapView;
  UIVisualEffectView *_danmakuGlass;
  UIButton *_danmakuButton;
  double _danmakuTimeOffsetSec;
  std::atomic<NSUInteger> _danmakuLoadToken;
  NSString *_danmakuEpisodeTitle;
  NSString *_danmakuSourceSummary;
  NSArray<OrvexDanmakuEpisodeCandidate *> *_danmakuCandidates;
  NSString *_danmakuPanelPage;
  NSInteger _danmakuTotalCount;
  BOOL _danmakuLoading;
  UIVisualEffectView *_castGlass;
  UIButton *_castButton;
  UIView *_castRemoteOverlayView;
  UILabel *_castRemoteTitleLabel;
  UILabel *_castRemoteStatusLabel;
  UILabel *_castRemoteVolumeLabel;
  UISlider *_castRemoteVolumeSlider;
  UIButton *_castRemotePlayButton;
  BOOL _castActive;
  NSInteger _castLastRemotePositionMs;
  NSInteger _castLastRemoteDurationMs;
  NSInteger _castLastEmittedState;
  NSTimeInterval _castLastEventEmitAt;
  NSURL *_castCurrentMediaURL;
  NSURL *_castActiveSubtitleURL;
  NSArray<OrvexDanmakuComment *> *_danmakuRawComments;
  NSString *_lastEmittedPlaybackType;
  NSInteger _lastEmittedPlaybackPositionMs;
  NSInteger _lastEmittedPlaybackDurationMs;
  BOOL _preservingSleepTimerForOpen;
  OrvexPlaybackStatsHUDView *_statsHUDView;
  NSTimer *_statsHUDTimer;
  OrvexPlaybackPerfGuard *_perfGuard;
  uint64_t _statsPrevDisplayed;
  uint64_t _statsPrevDecoded;
  uint64_t _statsPrevLate;
  uint64_t _statsPrevLost;
  uint64_t _statsPrevDemuxBytes;
  uint64_t _statsPrevReadBytes;
  NSTimeInterval _statsPrevSampleAt;
  double _statsLastMeasuredFps;
  double _statsLastBitrateBps;
  BOOL _statsHasMeasuredFps;
  BOOL _videoAdjustComparingOriginal;
  BOOL _sourceOpeningPending;
}

@property (nonatomic, assign) BOOL portraitEdgeTransitionActive;

- (void)openRelativePath:(NSString *)relativePath
                 mediaId:(NSString *)mediaId
               sessionId:(NSString *)sessionId
          startPositionMs:(int)startPositionMs
             folderGrant:(NSString *)folderGrant
              folderPath:(NSString *)folderPath
               fileGrant:(NSString *)fileGrant
            fileIdentity:(NSString *)fileIdentity
            folderRootId:(NSString *)folderRootId
           folderEntryId:(NSString *)folderEntryId;
- (void)openResolvedURL:(NSURL *)url
                  scope:(OrvexFolderScope *)nextFolderScope
            sourceError:(NSError *)folderSourceError
           relativePath:(NSString *)relativePath
                mediaId:(NSString *)mediaId
              sessionId:(NSString *)sessionId
        startPositionMs:(int)startPositionMs
         externalSource:(BOOL)externalSource
            memoryScope:(NSDictionary *)memoryScope;
- (NSURL *)URLForRelativePath:(NSString *)relativePath;
- (NSString *)safeFileNameFromURL:(NSURL *)url;
- (void)createPlayerForCurrentSession;
- (void)startProgressTimerIfNeeded;
- (void)emitEvent:(NSString *)type error:(NSString *)error;
- (void)emitControlEvent:(NSString *)type
               requestId:(NSString *)requestId
                   value:(NSString *)value
                   error:(NSString *)error;
- (void)refreshTrackReadinessWithParseComplete:(BOOL)parseComplete;
- (void)emitTrackSnapshot;
- (void)emitFullscreenChanged:(BOOL)isFullscreen;
- (void)applyControlCommand:(NSString *)json;
- (BOOL)applyFit:(NSString *)fit requestId:(NSString *)requestId;
- (void)togglePlayback;
- (NSString *)togglePlaybackWithRequestedAction;
- (NSInteger)checkpointDuration;
- (void)cancelPendingResumeForManualSeek;
- (void)advanceResumeRestoreObservedAt:(NSTimeInterval)observedAt position:(NSInteger)observedPosition;
- (void)beginSeeking;
- (void)seekToValue:(UISlider *)slider;
- (void)endSeeking;
- (void)refreshProgress;
- (void)observeSubtitleTransportState:(VLCMediaPlayerState)observedState;
- (void)completeNaturalPlaybackEnd;
- (void)processObservedPlaybackState:(VLCMediaPlayerState)observedState;
- (void)processObservedTimeAt:(NSTimeInterval)observedAt position:(NSInteger)position playing:(BOOL)playing;
- (void)releaseCurrentMedia;
- (void)stageEndedReplayPosition:(NSInteger)milliseconds;
- (void)skipBy:(NSInteger)milliseconds;
- (void)skipBack;
- (void)skipForward;
- (void)selectAdjacentEpisode:(NSInteger)offset;
- (void)previousEpisode;
- (void)nextEpisode;
- (void)requestOverlayControl:(NSString *)type value:(NSString *)value;
- (void)toggleVideoFit;
- (void)showSpeedPopover;
- (void)showSubtitlePopover;
- (void)showAudioPopover;
- (void)showSettingsPopover;
@end

@interface RCTOrvexVLCPlayer (GesturesAndHUD)
- (void)updateTouchGestureAvailability;
- (void)restoreBrightness;
- (void)cancelActiveGestureRestoringRate:(BOOL)restoreRate;
- (BOOL)gestureSessionIsCurrent;
- (void)startSystemVolumeObservation;
- (void)stopSystemVolumeObservation;
- (BOOL)systemVolumeAvailable;
- (BOOL)phoneVolumeObservationAllowed;
- (BOOL)phoneGestureBlocked;
- (void)phoneAudioInterrupted:(NSNotification *)notification;
- (UIView *)activePlaybackDisplayHost;
- (UIScreen *)currentDisplayScreen;
- (void)ensureSystemVolumeViewAttached;
- (float)currentOutputVolumePercent;
- (BOOL)setSystemVolumePercent:(double)percent;
- (BOOL)setDisplayBrightnessPercent:(double)percent;
- (void)emitDisplayLevels;
- (void)emitDisplayLevelChanged:(NSString *)controlType value:(NSString *)value;
- (void)handleGesturePan:(UIPanGestureRecognizer *)recognizer;
- (void)handleGestureDoubleTap:(UITapGestureRecognizer *)recognizer;
- (void)handleGestureLongPress:(UILongPressGestureRecognizer *)recognizer;
- (void)handleInlineVideoTap:(UITapGestureRecognizer *)recognizer;
- (NSArray<NSNumber *> *)dynamicSpeedPresets;
- (void)showSpeedBoostHUDWithIndex:(NSInteger)index lockArmed:(BOOL)lockArmed;
- (void)layoutSpeedBoostHUD;
- (void)hideSpeedBoostHUD;
- (void)resetTapTransportFeedback;
- (CGRect)centeredFeedbackFrameInHost:(UIView *)host width:(CGFloat)width height:(CGFloat)height;
- (void)layoutTapTransportFeedback;
- (void)showTapTransportFeedback:(NSString *)text;
- (void)showGestureFeedback:(NSString *)text persistent:(BOOL)persistent;
- (void)layoutGestureFeedback;
- (void)hideGestureFeedback;
- (void)showVolumeFeedback:(NSString *)text;
- (void)fadeVolumeFeedback;
- (void)hideVolumeFeedback;
- (void)layoutVolumeFeedback;
@end

@interface RCTOrvexVLCPlayer (ControlsAndPresentation)
- (UIVisualEffectView *)overlayButton:(NSString *)label symbol:(NSString *)symbol action:(SEL)action button:(UIButton *__strong *)outButton;
- (void)buildControls;
- (void)layoutOverlayControls;
- (void)showInlineControlsAndScheduleHide;
- (void)hideInlineControlsIfPlaying;
- (void)setPortraitControlsVisible:(BOOL)visible;
- (BOOL)usesPortraitChrome;
- (void)updatePortraitPersistentChrome;
- (void)requestPortraitClose;
- (void)requestPortraitSettings;
- (NSString *)portraitEdgeCloseIdentity;
- (void)requestPortraitEdgeCloseWithIdentity:(NSString *)identity;
- (BOOL)portraitEdgeShouldPrecedeGesture:(UIGestureRecognizer *)gesture;
- (void)toggleControlLock;
- (void)updatePlaybackIcon;
- (UIVisualEffectView *)glassButtonWithTitle:(NSString *)title button:(UIButton **)buttonOut;
- (void)subtitleTransparencyChanged:(NSNotification *)notification;
- (void)updateControlGlassEffects;
- (void)updateControlGlass:(UIVisualEffectView *)glass;
- (void)toggleFullscreen;
- (void)enterFullscreen;
- (void)attachFullscreenContent;
- (void)restoreContentToHost;
- (void)discardPortraitReturnProjection;
- (BOOL)beginProjectedPortraitReturn:(OrvexFullscreenViewController *)controller
                               scene:(UIWindowScene *)scene
                              finish:(dispatch_block_t)finishExit;
- (void)exitFullscreenAnimated:(BOOL)animated notify:(BOOL)notify;
- (void)requestLandscapeForScene:(UIWindowScene *)scene;
- (void)requestOrientation:(UIInterfaceOrientation)orientation inScene:(UIWindowScene *)scene;
- (void)requestOrientationMask:(UIInterfaceOrientationMask)mask inScene:(UIWindowScene *)scene;
- (void)handleFullscreenVideoTap:(UITapGestureRecognizer *)recognizer;
- (void)showFullscreenControlsAndScheduleHide;
- (void)hideFullscreenControlsIfPlaying;
- (void)fullscreenWillResignActive;
- (void)fullscreenDidBecomeActive;
- (void)fullscreenLayoutDidChange;
- (UIViewController *)topViewController;
- (void)pickVideo;
#if ORVEX_CANONICAL_ASS_MANUAL
- (BOOL)canonicalPictureInPictureControlsAllowed;
- (void)refreshCanonicalPictureInPictureButton;
- (void)requestCanonicalPictureInPicture;
#endif
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
- (void)revokeCanonicalPictureInPictureForSubtitleMutation;
#endif
#if ORVEX_NATIVE_PIP_DRAWABLE
- (void)refreshNativePiPButton;
- (void)handleNativePiPStateChangedReady:(BOOL)ready active:(BOOL)active;
- (void)requestNativePictureInPicture;
#endif
@end

@interface RCTOrvexVLCPlayer (EpisodePicker)
- (void)updateEpisodeQueueFromJSON:(NSString *)json;
- (void)updateEpisodePickerButton;
- (void)showEpisodePicker;
- (void)closeEpisodePickerOverlay;
- (void)episodePickerItemSelectedAtIndex:(NSInteger)index;
@end

@interface RCTOrvexVLCPlayer (Popovers)
- (void)closeControlPopover;
- (void)refreshActiveControlPopover;
- (void)applyNativePlaybackRate:(float)rate refreshPopover:(BOOL)refresh;
- (void)applyNativeAudioDelaySeconds:(double)seconds;
- (NSString *)fitModeDisplayName:(NSString *)mode;
- (void)applyNativeFitMode:(NSString *)mode;
- (void)showControlPopover:(NSString *)kind;
- (void)showControlPopover:(NSString *)kind animated:(BOOL)animated toggleIfSame:(BOOL)toggleIfSame;
@end

@interface RCTOrvexVLCPlayer (Enhancements)
- (void)playerDidEnterBackground;
- (void)ensureForegroundDrawableIfNeeded;
- (void)playerWillEnterForeground;
- (void)bindNowPlayingCommandsForCurrentMedia;
- (void)updateNowPlayingInfo;
- (void)seekPlaybackToMilliseconds:(NSInteger)targetMs;
- (void)jumpToChapterIndex:(NSInteger)chapterIndex fallbackMs:(NSInteger)startMs label:(NSString *)label;
- (void)applySleepTimerOption:(NSString *)option;
- (BOOL)consumeSleepTimerAtNaturalEnd;
- (void)tickSleepTimerCountdown;
- (NSString *)skipPromptMediaKey;
- (void)layoutSkipIntroButton;
- (void)updateSkipIntroButtonState;
- (void)skipIntroPressed;
- (void)tickPlaybackEnhancements;
- (void)hideScrubPreview;
- (void)updateScrubPreviewForSlider:(UISlider *)slider clearPrevious:(BOOL)clearPrevious;
@end

@interface RCTOrvexVLCPlayer (SubtitlePanel)
- (void)showSubtitlePanelPage:(NSString *)page;
- (void)renderSubtitlePanel;
@end

@interface RCTOrvexVLCPlayer (Danmaku)
- (void)setupDanmakuViews;
- (void)teardownDanmaku;
- (void)loadDanmakuForCurrentMediaForceRefresh:(BOOL)forceRefresh;
- (void)syncDanmakuPlaybackForceSeek:(BOOL)forceSeek;
- (void)updateDanmakuVisibilityAndChrome;
- (void)showDanmakuPopover;
- (void)showDanmakuPanelPage:(NSString *)page;
- (void)renderDanmakuPanel;
- (void)toggleDanmakuQuick:(UILongPressGestureRecognizer *)recognizer;
- (void)pickLocalDanmakuFile;
- (void)importLocalDanmakuAtURL:(NSURL *)url;
- (void)handleDanmakuPreferencesChanged:(NSNotification *)notification;
- (BOOL)handleDanmakuControlCommand:(NSString *)type
                              value:(id)value
                          requestId:(NSString *)requestId;
@end

@interface RCTOrvexVLCPlayer (Cast)
- (void)setupCastViews;
- (void)showCastPopover;
- (void)renderCastPanel;
- (void)startCastingToDevice:(OrvexDLNADevice *)device;
- (void)stopCastingAndRestoreLocal:(BOOL)resumeLocal;
- (void)pushResolvedEpisodeWhileCastingWithURL:(NSURL *)url
                                         scope:(OrvexFolderScope *)scope
                               startPositionMs:(int)startPositionMs;
- (void)refreshActiveCastSubtitleIfNeeded;
- (void)updateCastUIState;
- (void)handleCastStateNotification:(NSNotification *)notification;
- (void)emitCastPlaybackEvent:(NSString *)type positionMs:(NSInteger)posMs durationMs:(NSInteger)durMs;
- (BOOL)handleCastControlCommand:(NSString *)type
                           value:(id)value
                       requestId:(NSString *)requestId;
@end

@interface RCTOrvexVLCPlayer (Subtitles)
- (BOOL)subtitleExternalActionsAllowed;
- (BOOL)rememberSubtitleTrack:(int)track;
- (void)clearTransientSubtitleParseStatus;
- (BOOL)subtitleInventoryParseCompleted;
- (void)requestSubtitleInventoryParseIfNeeded;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (OrvexModernProductionTracks *)modernProductionTracks;
- (OrvexModernProductionTrackCommands *)modernProductionTrackCommands;
- (BOOL)modernTrackWritesAvailable;
- (BOOL)modernSubtitleTokenAuthorized:(NSNumber *)token;
- (NSArray<NSNumber *> *)liveSubtitleTokenList;
- (void)reconcileActiveSubtitleSlots;
- (NSNumber *)activeObservedSubtitleTokenForSlot:(NSInteger)slot;
- (BOOL)applySubtitleToken:(NSNumber *)token toSecondarySlot:(BOOL)secondary
                   session:(NSString *)session generation:(NSUInteger)generation;
- (BOOL)applySubtitleToken:(NSNumber *)token toSecondarySlot:(BOOL)secondary
                   session:(NSString *)session generation:(NSUInteger)generation updateDesired:(BOOL)updateDesired;
- (void)selectSubtitleTokenForCurrentSlot:(NSNumber *)token;
- (BOOL)modernSubtitleMutationInProgress;
- (BOOL)modernSubtitleMutationFenced;
- (void)modernSelectBackgroundSubtitle:(NSNumber *)target unavailable:(BOOL)unavailable;
- (void)modernObserveBackgroundSubtitle:(NSNumber *)target request:(NSString *)request;
#endif
- (void)applySubtitleFontScale:(float)scale;
- (void)toggleCurrentSlotSubtitleEnabled:(BOOL)enabled;
- (void)applyLiveStyleOptionsToCurrentMedia;
- (void)presentSubtitleColorPickerForOutline:(BOOL)outline;
- (void)applyNativeSubtitleDelaySeconds:(double)seconds;
- (void)resetAllSubtitleStyleSettings;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (void)applyModernProductionTrackCommand:(NSDictionary *)command type:(NSString *)type requestId:(NSString *)requestId;
#endif
- (NSArray<NSDictionary *> *)liveEmbeddedSubtitleRowsFromPlayer;
- (void)refreshEmbeddedSubtitleInventory;
- (void)restoreRememberedSubtitleIfReady;
- (void)aiSubtitleStateDidChange:(NSNotification *)notification;
- (void)startAISubtitleGenerationForRequestId:(NSString *)requestId;
- (void)startAISubtitleGenerationForRequestId:(NSString *)requestId forceRegenerate:(BOOL)forceRegenerate;
- (void)attachGeneratedAISubtitleAtURL:(NSURL *)srtURL
                             displayName:(NSString *)displayName
                                remember:(BOOL)remember
                         toSecondarySlot:(BOOL)secondary;
- (void)pickExternalSubtitleForRequestId:(NSString *)requestId;
- (void)cancelPendingExternalSubtitlePicker;
- (BOOL)isCancelledSubtitlePicker:(UIDocumentPickerViewController *)picker;
- (void)finishExternalSubtitleRequest:(NSString *)requestId error:(NSString *)error value:(NSString *)value;
- (NSString *)effectiveOnlineSubtitleQuery;
- (void)searchOnlineSubtitlesWithQuery:(NSString *)customQuery;
- (void)selectOnlineSubtitleItem:(NSDictionary *)item;
- (void)promptOnlineSubtitleQuery;
- (void)promptOnlineSubtitleAssrtToken;
- (void)importExternalSubtitleAtURL:(NSURL *)url;
- (void)importExternalSubtitleAtURL:(NSURL *)url directoryScope:(OrvexFolderScope *)directoryScope;
- (void)pickCustomSubtitleFont;
- (void)importCustomSubtitleFontAtURL:(NSURL *)url;
- (void)deleteCustomSubtitleFontAtPath:(NSString *)path;
- (void)invalidateSubtitleDirectoryContext:(BOOL)notifyJS;
- (NSString *)subtitleDirectoryRequestJSON:(NSString *)token;
- (void)scanSubtitleDirectory;
- (void)acceptSubtitleDirectoryResult:(NSString *)json;
- (void)loadDirectorySubtitle:(NSString *)candidate automatic:(BOOL)automatic;
- (void)settleAppliedManualSubtitleBeforeDismiss;
- (void)confirmDirectorySubtitle:(NSString *)requestId candidate:(NSString *)candidate previous:(int)previous baseline:(NSArray *)baseline attempts:(NSInteger)attempts;
@end

@interface RCTOrvexVLCPlayer (DiagnosticsAndColor)
- (void)setupStatsHUDView;
- (void)teardownStatsHUD;
- (void)notifyPerfGuardDiscontinuity;
- (void)applySavedVideoAdjustToPlayer;
- (void)beginCompareOriginalVideo;
- (void)endCompareOriginalVideo;
- (void)updateStatsHUDVisibilityAndTimer;
- (void)refreshStatsHUDTick;
- (void)renderVideoAdjustPopoverInScroll:(UIScrollView *)scroll innerWidth:(CGFloat)innerW;
- (BOOL)handleDiagnosticsAndColorControlCommand:(NSString *)type
                                          value:(id)value
                                      requestId:(NSString *)requestId;
@end
