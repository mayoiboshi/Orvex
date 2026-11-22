#import "OrvexPiPPresentation.h"
#if ORVEX_ASS_POOL_PRESSURE
#import "../modern-compositor/pool-pressure/OrvexASSPoolPressureEvidence.h"
#endif
@implementation OrvexPiPPresentation {
  AVPictureInPictureController *_controller;
  AVSampleBufferDisplayLayer *_layer;
  NSString *_session, *_phase, *_lastOutcome;
  NSUInteger _generation;
  id<OrvexStockFrameEvidence> _evidence;
  id<OrvexPiPDrainGate> _drainGate;
  BOOL (^_appEligibility)(void);
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
  void (^_restoreCompletion)(BOOL);
  NSObject *_restoreRequest;
#endif
#if ORVEX_ASS_WARM_MANUAL_START
  BOOL _manualStartSpent;
#endif
  BOOL _requested, _retired, _confirmedActive, _eligible, _revoked, _stopAcknowledged;
}
- (instancetype)initWithController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer session:(NSString *)session generation:(NSUInteger)generation
{
  return [self initWithController:controller layer:layer session:session generation:generation initiallyEligible:NO];
}
- (instancetype)initWithController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer session:(NSString *)session generation:(NSUInteger)generation initiallyEligible:(BOOL)eligible
{
  if ((self=[super init])) {
    _controller=controller; _layer=layer; _session=[session copy]; _generation=generation; _phase=@"idle"; _lastOutcome=@"none"; _eligible=eligible;
  }
  return self;
}
- (instancetype)initWithController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer session:(NSString *)session generation:(NSUInteger)generation evidence:(id<OrvexStockFrameEvidence>)evidence appEligibility:(BOOL (^)(void))appEligibility
{
  if (!evidence || !appEligibility) return nil;
  if ((self=[self initWithController:controller layer:layer session:session generation:generation])) {
    _evidence=evidence; _appEligibility=[appEligibility copy];
  }
  return self;
}
- (BOOL)installDrainGate:(id<OrvexPiPDrainGate>)gate {
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (!gate || _drainGate || _requested || _retired || _confirmedActive || ![gate matchesController:_controller layer:_layer]) return NO;
  _drainGate=gate;return YES;
}
#if ORVEX_ASS_POOL_PRESSURE
- (BOOL)poolPressurePending {
  id evidence=_evidence;
  return [evidence conformsToProtocol:@protocol(OrvexASSPoolPressureEvidence)] &&
    [(id<OrvexASSPoolPressureEvidence>)evidence orvexPoolPressurePending];
}
#endif
- (BOOL)currentEvidenceAllowsStart {
  return !_evidence || ([_evidence isValid] && ![_evidence isRevoked] && _appEligibility && _appEligibility());
}
- (void)stockFrameEvidenceDidChange:(id<OrvexStockFrameEvidence>)evidence controller:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer {
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (!_evidence || evidence!=_evidence || layer!=_layer || ![self matches:controller] || _retired || _revoked) return;
  if ([evidence isRevoked] || !_appEligibility || !_appEligibility()) {
    [self setEligible:NO forSession:_session generation:_generation controller:controller layer:layer];
  } else if ([self currentEvidenceAllowsStart]) {
    [self setEligible:YES forSession:_session generation:_generation controller:controller layer:layer];
  } else [self notify]; // Initially dormant, not a positive grant.
}
- (BOOL)matches:(AVPictureInPictureController *)controller
{ return controller==_controller && _controller.contentSource.sampleBufferDisplayLayer==_layer; }
- (NSDictionary *)snapshot
{
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  // Read AVKit's current official getter, not a previously cached ready/KVO bit.
  BOOL eligible=_eligible && !_revoked && !_retired && [self currentEvidenceAllowsStart];
  BOOL possible=eligible && [self matches:_controller] && _controller.isPictureInPicturePossible;
#if ORVEX_ASS_POOL_PRESSURE
  possible=possible && ![self poolPressurePending];
#endif
  return @{@"sessionId":_session,@"generation":@(_generation),@"phase":_phase,@"available":@(possible),@"lastOutcome":_lastOutcome, @"eligible":@(eligible), @"confirmedActive":@(_confirmedActive), @"stopAcknowledged":@(_stopAcknowledged)};
}
- (BOOL)setEligible:(BOOL)eligible forSession:(NSString *)session generation:(NSUInteger)generation controller:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer
{
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (_retired || _revoked || generation!=_generation || ![session isEqual:_session] || layer!=_layer || ![self matches:controller]) return NO;
  if (eligible && ![self currentEvidenceAllowsStart]) return NO;
  _eligible=eligible;
  if (!eligible) {
    _revoked=YES;
    if (_requested || _confirmedActive || [_phase isEqual:@"stopping"]) { [self requestStop]; return YES; }
  }
  [self notify]; return YES;
}
- (void)playbackDidChange {
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (!_retired && [self matches:_controller]) [_controller invalidatePlaybackState];
}
- (void)possibleDidChange {
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (!_retired) [self notify];
}
- (void)notify { if(self.changed) self.changed([self snapshot]); }
#if ORVEX_ASS_WARM_MANUAL_START
- (BOOL)canOfferManualStartForSession:(NSString *)session generation:(NSUInteger)generation {
  if (!NSThread.isMainThread || !_drainGate || !_evidence || _retired || _revoked || _requested || _manualStartSpent ||
      ![_phase isEqual:@"idle"] || generation!=_generation || ![session isEqual:_session] ||
      ![self currentEvidenceAllowsStart]) return NO;
  return [self matches:_controller] && [_drainGate matchesController:_controller layer:_layer] &&
      _controller.isPictureInPicturePossible && !_retired && !_revoked && [self currentEvidenceAllowsStart];
}
- (BOOL)requestManualStartForSession:(NSString *)session generation:(NSUInteger)generation {
  if (![self canOfferManualStartForSession:session generation:generation]) return NO;
  // Real typed drain binding accepts one submission; even didStop does not
  // re-open it. Mark before entering AVKit, which may synchronously call back.
  _manualStartSpent=YES;
  _eligible=YES;
  if ([self requestStartForSession:session generation:generation]) return YES;
  _eligible=NO;
  return NO;
}
#endif
- (BOOL)requestStartForSession:(NSString *)session generation:(NSUInteger)generation
{
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (_evidence && _eligible && ![self currentEvidenceAllowsStart]) {
    [self setEligible:NO forSession:_session generation:_generation controller:_controller layer:_layer];
    return NO;
  }
  if (_retired || _requested || ![_phase isEqual:@"idle"] || generation!=_generation || ![session isEqual:_session] || ![[self snapshot][@"available"] boolValue]) return NO;
#if ORVEX_ASS_POOL_PRESSURE
  if ([self poolPressurePending]) return NO;
#endif
  if (_drainGate && ![_drainGate registerStartForController:_controller layer:_layer]) return NO;
  _requested=YES; _stopAcknowledged=NO; _phase=@"starting";
  [_controller startPictureInPicture];
  [self notify]; return YES; // request submitted; NOT active
}
- (void)requestStop
{
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (_retired || [_phase isEqual:@"stopping"] || (!_requested && [_phase isEqual:@"idle"]) || ![self matches:_controller]) return;
  // Only an owning binding can send this command. A genuine late didStart
  // may independently reissue stop for that binding, to complete cancellation.
  _requested=NO; _stopAcknowledged=NO; _phase=@"stopping"; [_controller stopPictureInPicture]; [self notify];
}
- (void)didStart:(AVPictureInPictureController *)controller
{
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (![self matches:controller]) return;
  _confirmedActive=YES;
  _stopAcknowledged=NO;
#if ORVEX_ASS_POOL_PRESSURE
  // A real late start while parked must stop; do not mark this as successful
  // or permanently revoke solely for a temporary allocator shortage.
  if (!_retired && !_revoked && _eligible && _requested && [_phase isEqual:@"starting"] && [self poolPressurePending] &&
      [self currentEvidenceAllowsStart]) {
    [self requestStop];return;
  }
#endif
  if (_retired || _revoked || !_eligible || !_requested || ![self currentEvidenceAllowsStart]) {
    if (_evidence) { _revoked=YES; _eligible=NO; _requested=NO; }
    if (!_retired) _phase=@"stopping";
    [controller stopPictureInPicture];
    if (!_retired) [self notify];
    return;
  }
  _phase=@"active"; _lastOutcome=@"started"; [self notify];
}
- (BOOL)canConfirmInlineRouteForController:(AVPictureInPictureController *)controller {
  return !_retired && !_revoked && _confirmedActive && [self matches:controller] &&
    ([_phase isEqual:@"active"] || [_phase isEqual:@"stopping"]);
}
- (BOOL)restoreInlineForController:(AVPictureInPictureController *)controller {
  if (!NSThread.isMainThread || ![self canConfirmInlineRouteForController:controller]) return NO;
  BOOL (^route)(void)=self.inlineRouteIsRestored;
  // Route checks may synchronously reenter or replace the binding.
  return route && route() && [self canConfirmInlineRouteForController:controller];
}
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
- (void)completeInlineRestore:(BOOL)restored request:(NSObject *)request {
  if (!request || _restoreRequest != request) return;
  void (^completion)(BOOL)=_restoreCompletion;
  _restoreRequest=nil; _restoreCompletion=nil;
  if (completion) completion(restored);
}
- (void)restoreInlineForController:(AVPictureInPictureController *)controller completion:(void (^)(BOOL))completion {
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (_restoreRequest || ![self canConfirmInlineRouteForController:controller]) { completion(NO); return; }
  if ([self restoreInlineForController:controller]) { completion(YES); return; }
  if (_restoreRequest || ![self canConfirmInlineRouteForController:controller] || !self.activateInlineRoute) { completion(NO); return; }
  NSObject *request=[NSObject new];
  _restoreRequest=request; _restoreCompletion=[completion copy];
  __weak OrvexPiPPresentation *weakSelf=self;
  self.activateInlineRoute(^(BOOL activated) {
    void (^finish)(void)=^{
      OrvexPiPPresentation *owner=weakSelf;
      if (!owner || owner->_restoreRequest!=request) return;
      [owner completeInlineRestore:activated && [owner restoreInlineForController:controller] request:request];
    };
    if (NSThread.isMainThread) finish(); else dispatch_async(dispatch_get_main_queue(),finish);
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(), ^{
    [self completeInlineRestore:NO request:request];
  });
}
#endif
- (void)didStop:(AVPictureInPictureController *)controller
{
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (![self matches:controller]) return;
  // Only the genuine matching callback acknowledges stop, including after retire.
  _requested=NO; _confirmedActive=NO; _stopAcknowledged=YES;
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
  [self completeInlineRestore:NO request:_restoreRequest];
#endif
  if (_retired) return;
  _phase=@"idle"; _lastOutcome=@"stopped"; [self notify];
}
- (void)didFail:(AVPictureInPictureController *)controller
{
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if (![self matches:controller] || _retired || _confirmedActive ||
      (![_phase isEqual:@"starting"] && ![_phase isEqual:@"stopping"])) return;
  _requested=NO; _lastOutcome=@"failed";
  // A failed-start callback is not proof of stop after cancellation/revocation.
  if (![_phase isEqual:@"stopping"]) _phase=@"idle";
  [self notify];
  // No playback/decoder/route operation: inline remains exactly as it was.
}
- (void)retire
{
  NSAssert(NSThread.isMainThread,@"PiP owner queue");
  if(_retired) return;
  [_drainGate revoke];
  _retired=YES; _eligible=NO; _revoked=YES; _requested=NO; _phase=@"retired";
  if ([self matches:_controller]) [_controller stopPictureInPicture];
  [self notify]; self.changed=nil; self.inlineRouteIsRestored=nil;
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
  self.activateInlineRoute=nil;
  [self completeInlineRestore:NO request:_restoreRequest];
#endif
}
@end
