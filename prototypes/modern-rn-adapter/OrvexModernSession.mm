#import "OrvexModernSession.h"
#include <algorithm>
#include <climits>
#if ORVEX_LIVE_ASS_PUBLICATION && ORVEX_ASS_TRACKED_SEEK
@interface VLCMediaPlayer (OrvexIsolatedTrackedSeek)
- (uint64_t)orvexQueueTrackedSeekToMilliseconds:(int64_t)target
                                  expectedMedia:(VLCMedia *)expectedMedia;
#if ORVEX_ASS_RETAINED_SEEK
- (id)orvexPendingTrackedSeekToMilliseconds:(int64_t)target
                                      expectedMedia:(VLCMedia *)expectedMedia;
#endif
@end
#endif
#if ORVEX_LIVE_ASS_PUBLICATION
@interface OrvexModernSession ()
@property(atomic, readwrite, getter=isLiveASSCommandRevoked) BOOL liveASSCommandRevoked;
#if ORVEX_ASS_RENDERER_SEEK_MATCH
@property(atomic, strong, readwrite, nullable) id<OrvexPendingASSSeekReceipt> pendingASSSeekSnapshot;
#endif
@end
#endif
@implementation OrvexModernSession {
  VLCMediaPlayer *_player;
  VLCMedia *_media;
  NSString *_session;
  NSUInteger _generation;
  dispatch_block_t _releaseLease;
  OrvexModernSession *_retirementHold;
  BOOL _playPending, _started, _retiring, _stopIssued, _finished;
  BOOL _hasReason, _error, _desiredPlaying, _pauseQueued;
  dispatch_block_t _seekCompletion;
  NSUInteger _seekEpoch;
#if ORVEX_LIVE_ASS_PUBLICATION && ORVEX_ASS_TRACKED_SEEK && ORVEX_ASS_RETAINED_SEEK
#if !ORVEX_ASS_RENDERER_SEEK_MATCH
  id _pendingTrackedSeekReceipt; // Main-owned when the renderer snapshot is disabled.
#endif
#endif
  VLCMediaPlayerStoppingReason _reason;
}
- (instancetype)initWithPlayer:(VLCMediaPlayer *)player session:(NSString *)session
                    generation:(NSUInteger)generation releaseLease:(dispatch_block_t)releaseLease
{
  NSAssert(NSThread.isMainThread, @"Session owner queue");
  // Never steal an existing delegate, active player, or media-less instance.
  if (!player || !player.media || player.delegate || player.state != VLCMediaPlayerStateStopped || !session.length) return nil;
  if ((self = [super init])) {
    _player = player; _media = player.media; _session = [session copy]; _generation = generation;
    _releaseLease = [releaseLease copy];
    _tracks = [[OrvexModernTrackAdapter alloc] initWithPlayer:player session:session generation:generation];
    player.delegate = self;
  }
  return self;
}
- (void)dealloc
{
  // A never-started configured owner has no queued decode work.
  // Started owners retain themselves until the real Stopped path releases.
  if (!_started && !_finished) {
    if (_player.delegate == self) _player.delegate = nil;
    if (_releaseLease) _releaseLease();
  }
}
#if ORVEX_ASS_RENDERER_SEEK_MATCH
- (BOOL)ownsASSRendererSession:(NSString *)session generation:(NSUInteger)generation
{
  return generation && generation == _generation && [_session isEqualToString:session];
}
#endif
- (void)start { [self play]; }
- (void)play
{
  NSAssert(NSThread.isMainThread, @"Session owner queue");
  if (_finished || _retiring) return;
  _desiredPlaying = YES;
  if (_playPending || (_player.isPlaying && !_pauseQueued)) return;
  _pauseQueued = NO;
  _started = YES; _playPending = YES; _retirementHold = self;
  __weak OrvexModernSession *weakSelf = self;
  VLCMediaPlayer *source = _player; VLCMedia *media = _media;
  [source playWithCompletion:^(BOOL accepted) {
    OrvexModernSession *owner = weakSelf;
    if (!owner || owner->_finished || owner->_player != source || ![owner->_media isEqual:media]) return;
    if (!accepted) {
      // The actual queued call has returned failure. No timer/state guess.
      owner->_playPending = NO; owner->_error = YES;
      if (source.state == VLCMediaPlayerStateStopped) [owner finishStopped];
      else [owner stopWhenSettled];
    }
    // Success alone does not prove Opening: retain the pending guard until
    // an actual Opening/Playing/Error event observes the queued transition.
  }];
}
- (void)pause
{
  NSAssert(NSThread.isMainThread, @"Session owner queue");
  if (_finished || _retiring) return;
  _desiredPlaying = NO;
  if (_started) { _pauseQueued = YES; [_player pause]; } // Queued behind play on the same wrapper queue.
}
- (int64_t)mediaTime { return _finished ? 0 : MAX(0, _player.time.value.longLongValue); }
- (int64_t)mediaLength { return _finished ? 0 : MAX(0, _media.length.value.longLongValue); }
- (BOOL)isMediaSeekable { return !_finished && !_retiring && ![_tracks isASSFixtureLaunch] && _player.isSeekable; }
- (BOOL)isMediaPlaying { return !_finished && !_retiring && _desiredPlaying && _player.isPlaying; }
- (void)completeSeek
{
  dispatch_block_t done = _seekCompletion; _seekCompletion = nil;
  if (done) done();
}
- (void)seekBy:(int64_t)offset completion:(dispatch_block_t)completion
{
  [_tracks revokeEmbeddedTextControl];[self notifyFixtureControlChanged];
  NSAssert(NSThread.isMainThread, @"Session owner queue");
  int64_t current = [self mediaTime];
  if (![self isMediaSeekable] || _seekCompletion || current > INT_MAX) { if (completion) completion(); return; }
  int64_t upper = (int64_t)INT_MAX-current;
  int64_t length = [self mediaLength];
  if (length > 0) upper = std::min(upper, std::max((int64_t)0,length-current));
  int bounded = (int)std::clamp(offset,-current,upper);
  // Non-nil sentinel also excludes a concurrent seek with a nil completion.
  if (completion) _seekCompletion = [completion copy];
  else _seekCompletion = ^{};
  NSUInteger epoch = ++_seekEpoch;
#if ORVEX_LIVE_ASS_PUBLICATION && ORVEX_ASS_TRACKED_SEEK && ORVEX_ASS_RETAINED_SEEK
#if ORVEX_ASS_RENDERER_SEEK_MATCH
  self.pendingASSSeekSnapshot = nil;
#else
  _pendingTrackedSeekReceipt = nil;
#endif
#endif
  __weak OrvexModernSession *weakSelf = self;
#if ORVEX_LIVE_ASS_PUBLICATION
  // The wrapper dispatches asynchronously: stop old ASS proof now, not on
  // wrapper acknowledgement or on a later core flush. A rejected jump remains
  // revoked; no same-session re-arm is safe without a correlated fresh epoch.
#if ORVEX_ASS_TRACKED_SEEK && ORVEX_ASS_RETAINED_SEEK && ORVEX_ASS_RENDERER_SEEK_MATCH && ORVEX_ASS_SEEK_RESERVATION
  self.liveASSCommandRevoked = YES;
  // Keep the exact weak binding callback so that a later admitted seek
  // supersedes the single reservation rather than tagging its old clear.
  dispatch_block_t clear = self.liveASSSeekDiscontinuity;
  if (clear) clear();
#else
  const BOOL firstLiveDiscontinuity = !self.isLiveASSCommandRevoked;
  self.liveASSCommandRevoked = YES;
  dispatch_block_t clear = self.liveASSSeekDiscontinuity;
  self.liveASSSeekDiscontinuity = nil;
  if (firstLiveDiscontinuity && clear) clear();
#endif
#endif
#if ORVEX_LIVE_ASS_PUBLICATION && ORVEX_ASS_TRACKED_SEEK
  VLCMediaPlayer *source = _player;
#if ORVEX_ASS_RETAINED_SEEK
  // Discontinuity clearing may synchronously retire this owner.
  if (_finished || _retiring || _seekEpoch != epoch) return;
  id receipt = [source respondsToSelector:@selector(orvexPendingTrackedSeekToMilliseconds:expectedMedia:)]
      && source.media == _media
      ? [source orvexPendingTrackedSeekToMilliseconds:current + bounded expectedMedia:_media] : nil;
  // Do not retain an answer after a reentrant owner/media change. No
  // fallback to legacy numeric admission when the receipt path is enabled.
  if (_finished || _retiring || _seekEpoch != epoch || _player != source) return;
#if ORVEX_ASS_RENDERER_SEEK_MATCH
  id<OrvexPendingASSSeekReceipt> snapshot = source.media == _media &&
      [receipt conformsToProtocol:@protocol(OrvexPendingASSSeekReceipt)] ? receipt : nil;
  self.pendingASSSeekSnapshot = snapshot;
  const BOOL queued = snapshot != nil;
#else
  _pendingTrackedSeekReceipt = source.media == _media ? receipt : nil;
  const BOOL queued = _pendingTrackedSeekReceipt != nil;
#endif
#else
  const uint64_t queued = [source respondsToSelector:@selector(orvexQueueTrackedSeekToMilliseconds:expectedMedia:)]
      && source.media == _media
      ? [source orvexQueueTrackedSeekToMilliseconds:current + bounded expectedMedia:_media] : 0;
#endif
  // Neither a legacy jump nor a wrapper time event can substitute for this
  // request. Keep the publication fence closed regardless of FIFO result.
  // Resolve the AVKit callback exactly once without claiming new frames.
  if (queued) {
    dispatch_async(dispatch_get_main_queue(), ^{
      OrvexModernSession *owner = weakSelf;
      if (owner && !owner->_finished && !owner->_retiring &&
          owner->_player == source && owner->_seekEpoch == epoch)
        [owner completeSeek];
    });
  } else {
    ++_seekEpoch;
    [self completeSeek];
  }
#else
  BOOL accepted = [_player jumpWithOffset:bounded completion:^{
    dispatch_async(dispatch_get_main_queue(), ^{
      OrvexModernSession *owner = weakSelf;
      if (!owner || owner->_finished || owner->_retiring || owner->_seekEpoch != epoch) return;
      [owner completeSeek];
    });
  }];
  if (!accepted) { ++_seekEpoch; [self completeSeek]; }
#endif
}
- (void)finishStopped
{
  if (_finished || _playPending || _player.state != VLCMediaPlayerStateStopped) return;
#if ORVEX_LIVE_ASS_PUBLICATION
  self.liveASSCommandRevoked = YES;
#endif
  _finished = YES;
  NSString *cause = _retiring ? @"user" : (_error ? @"error" :
    (_hasReason && _reason == VLCMediaPlayerStoppingReasonEndOfStream ? @"eos" :
     (_hasReason && _reason == VLCMediaPlayerStoppingReasonUser ? @"user" : @"unknown")));
  // No next-episode event for Stopped alone, errors or explicit replacement.
  NSDictionary *event = @{@"sessionId": _session, @"generation": @(_generation),
                           @"cause": cause, @"naturalEOF": @([cause isEqualToString:@"eos"] && _started)};
  ++_seekEpoch;
#if ORVEX_LIVE_ASS_PUBLICATION && ORVEX_ASS_TRACKED_SEEK && ORVEX_ASS_RETAINED_SEEK
#if ORVEX_ASS_RENDERER_SEEK_MATCH
  self.pendingASSSeekSnapshot = nil;
#else
  _pendingTrackedSeekReceipt = nil;
#endif
#endif
  [self completeSeek];
  [_tracks invalidate];[self notifyFixtureControlChanged];
  _player.delegate = nil; _player.drawable = nil; _player.media = nil;
  _player = nil; _media = nil;
  dispatch_block_t release = _releaseLease; _releaseLease = nil;
  if (release) release();
  if (self.terminal) self.terminal(event);
  self.terminal = nil; self.changed = nil;
  _retirementHold = nil;
}
- (void)stopWhenSettled
{
  if (_finished || !_retiring || _playPending) return;
  if (_player.state == VLCMediaPlayerStateStopped) [self finishStopped];
  else if (!_stopIssued) { _stopIssued = YES; [_player stop]; }
}
- (void)retire
{
  NSAssert(NSThread.isMainThread, @"Session owner queue");
  if (_finished || _retiring) return;
#if ORVEX_LIVE_ASS_PUBLICATION
  self.liveASSCommandRevoked = YES;
#endif
  _retiring = YES; _retirementHold = self;
  ++_seekEpoch;
#if ORVEX_LIVE_ASS_PUBLICATION && ORVEX_ASS_TRACKED_SEEK && ORVEX_ASS_RETAINED_SEEK
#if ORVEX_ASS_RENDERER_SEEK_MATCH
  self.pendingASSSeekSnapshot = nil;
#else
  _pendingTrackedSeekReceipt = nil;
#endif
#endif
  [self completeSeek];
  [_tracks invalidate];[self notifyFixtureControlChanged];
  [self stopWhenSettled];
}
- (void)mediaPlayer:(VLCMediaPlayer *)player stoppingMedia:(VLCMedia *)media reason:(VLCMediaPlayerStoppingReason)reason
{
  // Capture exact callback source/media/cause before any queue handoff.
  __weak OrvexModernSession *weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    OrvexModernSession *owner = weakSelf;
    if (!owner || owner->_finished || player != owner->_player || ![media isEqual:owner->_media]) return;
    if (reason != VLCMediaPlayerStoppingReasonError && reason != VLCMediaPlayerStoppingReasonEndOfStream && reason != VLCMediaPlayerStoppingReasonUser) return;
    owner->_hasReason = YES; owner->_reason = reason;
    if (reason == VLCMediaPlayerStoppingReasonError) owner->_error = YES;
  });
}
- (void)mediaPlayerStateChanged:(VLCMediaPlayerState)state
{
  __weak OrvexModernSession *weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    OrvexModernSession *owner = weakSelf;
    if (!owner || owner->_finished) return;
    if (state == VLCMediaPlayerStateOpening || state == VLCMediaPlayerStatePlaying || state == VLCMediaPlayerStateError) owner->_playPending = NO;
    if (state == VLCMediaPlayerStateError) owner->_error = YES;
    if (state == VLCMediaPlayerStatePlaying && !owner->_desiredPlaying && !owner->_retiring) { owner->_pauseQueued = YES; [owner->_player pause]; }
    // Only reconcile a known user pause queued before the newer play intent.
    // A decoder/seek's unrelated transient pause must not manufacture a resume.
    if (state == VLCMediaPlayerStatePaused && owner->_desiredPlaying && owner->_pauseQueued && !owner->_playPending && !owner->_retiring) [owner play];
    if (state == VLCMediaPlayerStateStopped) [owner finishStopped];
    else [owner stopWhenSettled];
    if (!owner->_finished && owner.changed) owner.changed();
  });
}
- (void)notifyFixtureControlChanged
{
  if ([_tracks isASSFixtureLaunch] && self.fixtureControlChanged) self.fixtureControlChanged();
}
- (void)notifyTracksChanged
{
  __weak OrvexModernSession *weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    OrvexModernSession *owner = weakSelf;
    if (owner && !owner->_finished && !owner->_retiring && owner.changed) owner.changed();
  });
}
- (void)mediaPlayerTimeChanged:(NSNotification *)notification
{ if (notification.object == _player) [self notifyTracksChanged]; }
- (void)mediaPlayerTrackAdded:(NSString *)trackId withType:(VLCMediaTrackType)type { if(type==VLCMediaTrackTypeText)[_tracks observeTextTrackMutation:nil]; [self notifyFixtureControlChanged]; [self notifyTracksChanged]; }
- (void)mediaPlayerTrackUpdated:(NSString *)trackId withType:(VLCMediaTrackType)type { if(type==VLCMediaTrackTypeText)[_tracks observeTextTrackMutation:nil]; [self notifyFixtureControlChanged]; [self notifyTracksChanged]; }
- (void)mediaPlayerTrackRemoved:(NSString *)trackId withType:(VLCMediaTrackType)type { if(type==VLCMediaTrackTypeText)[_tracks observeTextTrackMutation:trackId]; [self notifyFixtureControlChanged]; [self notifyTracksChanged]; }
- (void)mediaPlayerTrackSelected:(VLCMediaTrackType)type selectedId:(NSString *)selectedId unselectedId:(NSString *)unselectedId {
  // Configured engine callbacks run on serial main; preserve ACK at receipt,
  // never turn a later list refresh into a synthetic selection ACK.
  if (!_finished && !_retiring && type==VLCMediaTrackTypeText) [_tracks observeTextSelectionACK:selectedId];
  [self notifyFixtureControlChanged];
  [self notifyTracksChanged];
}
@end
