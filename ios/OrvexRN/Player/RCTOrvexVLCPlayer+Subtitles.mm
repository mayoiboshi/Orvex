#import "RCTOrvexVLCPlayer+Private.h"
#import <CoreText/CoreText.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#include <algorithm>
#include <cmath>

using namespace facebook::react;

@implementation RCTOrvexVLCPlayer (Subtitles)

- (void)invalidateSubtitleDirectoryContext:(BOOL)notifyJS
{
  BOOL hadContext = _subtitleDirectoryToken.length;
  if (!hadContext && !_pendingSubtitleCandidate.length) return;
  _subtitleDirectoryToken = nil;
  _subtitleIntentRevision += 1;
  if (_pendingSubtitleCandidate.length) [self cancelPendingExternalSubtitlePicker];
  if (notifyJS && hadContext) {
    NSString *previousType = _activeControlType;
    _activeControlType = @"subtitleDirectoryInvalidate";
    [self emitControlEvent:@"controlRequested" requestId:@"" value:@"" error:nil];
    _activeControlType = previousType;
  }
}
- (NSString *)subtitleDirectoryRequestJSON:(NSString *)token
{
  NSMutableDictionary *payload = [@{@"token":token, @"smartEnabled":@(_subtitleSmartMatching),
    @"explicitIntent":_subtitleManualIntent ? @"manual" : @"none"} mutableCopy];
  NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
}

- (void)scanSubtitleDirectory
{
  if (![self subtitleExternalActionsAllowed]) return;
  [self invalidateSubtitleDirectoryContext:YES];
  _subtitleDirectoryToken = NSUUID.UUID.UUIDString; _subtitleDirectoryScanned = YES;
  _subtitleDirectoryItems = @[]; _subtitleDirectoryStatus = @"正在扫描…";
  [self renderSubtitlePanel];
  _activeControlType = @"subtitleDirectoryScan";
  [self emitControlEvent:@"controlRequested" requestId:@"" value:[self subtitleDirectoryRequestJSON:_subtitleDirectoryToken] error:nil];
}

- (void)acceptSubtitleDirectoryResult:(NSString *)json
{
  NSDictionary *result = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
  if (![result isKindOfClass:NSDictionary.class] || ![result[@"token"] isEqual:_subtitleDirectoryToken] ||
      ![_controlPopoverKind isEqualToString:@"subtitlePanel"] || ![_subtitlePanelPage isEqual:@"local"]) return;
  _subtitleDirectoryStatus = [result[@"error"] isKindOfClass:NSString.class] ? result[@"error"] : nil;
  NSMutableArray *items = [NSMutableArray new];
  for (id item in [result[@"items"] isKindOfClass:NSArray.class] ? result[@"items"] : @[]) {
    if (![item isKindOfClass:NSDictionary.class]) continue;
    NSString *name = item[@"name"];
    if (![name isKindOfClass:NSString.class] || ![item[@"id"] isEqual:name] || ![name isEqual:name.lastPathComponent] ||
        [name containsString:@"\\"] || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound ||
        ![@[@"srt", @"ass", @"ssa", @"vtt"] containsObject:name.pathExtension.lowercaseString]) continue;
    NSString *reason = [item[@"reason"] isKindOfClass:NSString.class] ? item[@"reason"] : @"请手动核对";
    NSInteger rank = [item[@"rank"] isKindOfClass:NSNumber.class] ? [item[@"rank"] integerValue] : 0;
    BOOL recommended = [item[@"recommended"] isKindOfClass:NSNumber.class] && [item[@"recommended"] boolValue] && rank > 0;
    [items addObject:@{@"id":name, @"name":name, @"rank":@(MAX(0, MIN(3, rank))), @"reason":reason, @"recommended":@(recommended)}];
    if (items.count >= 1000) break;
  }
  _subtitleDirectoryItems = items;
  if (!_subtitleDirectoryStatus.length) _subtitleDirectoryStatus = items.count ? @"选择字幕，或开启智能匹配" : @"当前目录没有支持的字幕";
  NSString *automatic = [result[@"automaticId"] isKindOfClass:NSString.class] ? result[@"automaticId"] : nil;
  [self renderSubtitlePanel];
  if ([result[@"error"] isKindOfClass:NSString.class] && [result[@"error"] length] > 0) return;
  if (_subtitleSmartMatching && !_subtitleManualIntent && automatic.length) [self loadDirectorySubtitle:automatic automatic:YES];
  else if (_subtitleSmartMatching && _subtitleManualIntent) { _subtitleDirectoryStatus = @"保留手动选择，不自动替换"; [self renderSubtitlePanel]; }
  else if (_subtitleSmartMatching && !automatic.length && items.count) {
    BOOL recommended = NO; for (NSDictionary *item in items) if ([item[@"recommended"] boolValue]) recommended = YES;
    _subtitleDirectoryStatus = recommended ? @"已推荐候选，请查看原因并手动选择" : @"未找到可自动应用的候选，请手动核对";
    [self renderSubtitlePanel];
  }
}

- (void)loadDirectorySubtitle:(NSString *)candidate automatic:(BOOL)automatic
{
  if (![self subtitleExternalActionsAllowed]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) return;
#endif
  NSDictionary *item = nil;
  for (NSDictionary *row in _subtitleDirectoryItems) if ([row[@"id"] isEqual:candidate]) { item = row; break; }
  if (!item || _pendingSubtitleRequestId.length || !_isFullscreen || (automatic && (!_subtitleSmartMatching || _subtitleManualIntent))) return;
  if (!automatic) { _subtitleRestorePending = NO; [self invalidateSubtitleDirectoryContext:YES]; _subtitleManualIntent = YES; _subtitleIntentRevision += 1; }
  _subtitleDirectoryToken = nil;
  NSNumber *loaded = _subtitleDirectoryTracks[candidate];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSURL *loadedCopy = _subtitleTrackFiles[loaded ?: @0][@"url"];
  if (loaded && loadedCopy && [loaded isEqual:[[self modernProductionTracks] verifiedSubtitleTokenForCopiedURL:loadedCopy]]) {
    if (automatic) {
      [self modernSelectBackgroundSubtitle:loaded unavailable:NO];
      return;
    }
    [self selectSubtitleTokenForCurrentSlot:loaded];
    return;
  }
#else
  if (loaded && [_player.videoSubTitlesIndexes containsObject:loaded]) {
    if (automatic) { _player.currentVideoSubTitleIndex = loaded.intValue; [self emitTrackSnapshot]; return; }
    _activeControlType = @"subtitleTrack";
    [self emitControlEvent:@"controlRequested" requestId:@"" value:loaded.stringValue error:nil]; return;
  }
#endif
  // No filename provenance API exists for generic VLC subtitle names. Only a clean,
  // serial addition after intrinsic tracks are enumerated may use the new-track ID.
  if (_subtitleDirectoryQuarantined) {
    _subtitleDirectoryStatus = @"先前字幕轨道尚未确认，请重新打开本视频后选择，或手动导入";
    [self renderSubtitlePanel]; return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  BOOL intrinsicTracksReady = [self subtitleInventoryParseCompleted] && _subtitleInventoryResolved;
#else
  BOOL intrinsicTracksReady = [self subtitleInventoryParseCompleted];
  for (NSDictionary *track in _player.media.tracksInformation) {
    if ([track[VLCMediaTracksInformationType] isEqual:VLCMediaTracksInformationTypeText] &&
        ![_player.videoSubTitlesIndexes containsObject:track[VLCMediaTracksInformationId]]) intrinsicTracksReady = NO;
  }
#endif
  if (!intrinsicTracksReady) {
    _subtitleDirectoryStatus = @"正在确认媒体轨道，请稍后重试；也可手动导入";
    [self renderSubtitlePanel]; return;
  }
  const auto &props = *std::static_pointer_cast<const OrvexVLCPlayerProps>(_props);
  NSString *grant = [NSString stringWithUTF8String:props.sourceFolderGrant.c_str()];
  NSString *videoPath = [NSString stringWithUTF8String:props.sourceFolderPath.c_str()];
  NSString *expectedIdentity = [NSString stringWithUTF8String:props.sourceFileIdentity.c_str()];
  if (!grant.length || !videoPath.length) { _subtitleDirectoryStatus = @"没有所在文件夹权限，请手动导入"; [self renderSubtitlePanel]; return; }
  NSString *parent = [videoPath stringByDeletingLastPathComponent];
  NSString *path = parent.length ? [parent stringByAppendingPathComponent:candidate] : candidate;
  NSString *session = [_sessionId copy]; NSUInteger generation = _viewGeneration, intent = _subtitleIntentRevision;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  __weak VLCMediaPlayer *requestPlayer = _player;
  __weak VLCMedia *requestMedia = _player.media;
  NSString *expectedVideoPath = _player.media.url.URLByStandardizingPath.path;
#endif
  NSString *requestId = [@"directory-" stringByAppendingString:NSUUID.UUID.UUIDString];
  _subtitleMemoryWarning = nil;
  _pendingSubtitleRequestId = requestId; _pendingSubtitleSessionId = session; _pendingSubtitleGeneration = generation;
  _pendingSubtitleCandidate = candidate; _pendingSubtitleIntent = intent;
  _pendingSubtitleSlotIndex = _subtitleSlotIndex;
  _pendingSubtitleRemember = !automatic; _pendingSubtitleRestore = NO; _pendingSubtitleRoute = @"directory";
  _subtitleDirectoryStatus = @"正在加载字幕…"; [self renderSubtitlePanel];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    OrvexFolderScope *scope = nil; NSError *error = nil;
    NSURL *videoURL = OrvexURLForFolderPath(grant, videoPath, &scope, &error);
    BOOL sameVideo = videoURL && (!expectedIdentity.length || [OrvexCanonicalFileIdentity(videoURL) isEqual:expectedIdentity]);
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    sameVideo = sameVideo && expectedVideoPath.length && [videoURL.URLByStandardizingPath.path isEqual:expectedVideoPath];
#endif
    NSURL *url = sameVideo ? OrvexURLForFolderPath(grant, path, &scope, &error) : nil;
    NSNumber *regular = nil; [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:&error];
    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
          owner->_subtitleIntentRevision != intent || ![owner->_pendingSubtitleRequestId isEqual:requestId]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      if (!requestPlayer || !requestMedia || owner->_player != requestPlayer || owner->_player.media != requestMedia) return;
#endif
      if (!url || !regular.boolValue || error) { [owner finishExternalSubtitleRequest:requestId error:@"字幕无法访问，请重新扫描或手动导入" value:nil]; return; }
      [owner importExternalSubtitleAtURL:url directoryScope:scope];
    });
  });
}

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (BOOL)modernSubtitleMutationInProgress
{
  return _pendingSubtitleRequestId.length > 0 || _modernRememberedSubtitleRequest.length > 0;
}

- (BOOL)modernSubtitleMutationFenced
{
  return _subtitleDirectoryQuarantined;
}

- (void)modernSelectBackgroundSubtitle:(NSNumber *)target unavailable:(BOOL)unavailable
{
  if (!target || [self modernSubtitleMutationInProgress] || _subtitleDirectoryQuarantined ||
      ![self modernTrackWritesAvailable]) return;
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  NSNumber *actual = [tracks observedSelectionForSubtitles:YES];
  if (!actual) return;
  if (unavailable) _subtitleDirectoryStatus = @"上次内置字幕已变化或不唯一，请重新选择";
  if ([actual isEqual:target]) return;
  NSString *request = NSUUID.UUID.UUIDString;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  NSUInteger intent = _subtitleIntentRevision;
  __weak VLCMediaPlayer *player = _player;
  __weak VLCMedia *media = _player.media;
  _modernRememberedSubtitleRequest = request;
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
  [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
  if (![tracks submitToken:target.integerValue subtitles:YES session:session generation:generation]) {
    _modernRememberedSubtitleRequest = nil;
    _subtitleDirectoryStatus = @"VLC 无法恢复字幕，请重新选择";
    return;
  }
  [self modernObserveBackgroundSubtitle:target request:request player:player media:media
                                session:session generation:generation intent:intent attempts:20];
}

- (void)modernObserveBackgroundSubtitle:(NSNumber *)target request:(NSString *)request
                                  player:(VLCMediaPlayer *)player media:(VLCMedia *)media
                                 session:(NSString *)session generation:(NSUInteger)generation
                                  intent:(NSUInteger)intent attempts:(NSUInteger)attempts
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak VLCMediaPlayer *weakPlayer = player;
  __weak VLCMedia *weakMedia = media;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *owner = weakSelf;
    VLCMediaPlayer *p = weakPlayer; VLCMedia *m = weakMedia;
    if (!owner || ![request isEqual:owner->_modernRememberedSubtitleRequest] ||
        !p || !m || p != owner->_player || m != p.media ||
        generation != owner->_viewGeneration || ![session isEqual:owner->_sessionId]) return;
    if (intent != owner->_subtitleIntentRevision || ![owner modernTrackWritesAvailable]) {
      owner->_modernRememberedSubtitleRequest = nil;
      owner->_subtitleDirectoryQuarantined = YES;
      return;
    }
    NSNumber *actual = [[owner modernProductionTracks] observedSelectionForSubtitles:YES];
    if ([actual isEqual:target]) {
      owner->_modernRememberedSubtitleRequest = nil;
      if (target.integerValue > 0) owner->_primarySubtitleToken = target;
      else owner->_primarySubtitleToken = nil;
      owner->_secondarySubtitleToken = nil;
      owner->_lastSyncedObservedSubtitles = target.integerValue > 0 ? @[target] : @[];
      owner->_lastTracksJSON = nil;
      [owner emitTrackSnapshot];
      [owner renderSubtitlePanel];
    } else if (attempts <= 1) {
      owner->_modernRememberedSubtitleRequest = nil;
      owner->_subtitleDirectoryQuarantined = YES;
      owner->_subtitleDirectoryStatus = @"VLC 未确认字幕恢复，请重新打开视频后再选择";
      [owner renderSubtitlePanel];
    } else {
      [owner modernObserveBackgroundSubtitle:target request:request player:p media:m
                                      session:session generation:generation intent:intent attempts:attempts - 1];
    }
  });
}
#endif

// A normal dismiss is itself a later UI event. Preserve an already-applied
// explicit directory choice before cancelling unselected background work.
- (void)settleAppliedManualSubtitleBeforeDismiss
{
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  // A programmatic dismiss can run in the same turn as submit. A real later
  // readback still comes through the 150 ms polling path.
  if (_pendingSubtitleApplied && CACurrentMediaTime() < _modernPendingSubtitleReadbackNotBefore) return;
#endif
  if (_pendingSubtitleCandidate.length && _pendingSubtitleRemember && _pendingSubtitleApplied && _pendingSubtitleBaseline)
    [self confirmDirectorySubtitle:_pendingSubtitleRequestId candidate:_pendingSubtitleCandidate
                          previous:_pendingSubtitlePreviousTrack baseline:_pendingSubtitleBaseline attempts:0];
}

- (void)confirmDirectorySubtitle:(NSString *)requestId candidate:(NSString *)candidate previous:(int)previous
                       baseline:(NSArray *)baseline attempts:(NSInteger)attempts
{
  if (![_pendingSubtitleRequestId isEqual:requestId] || _pendingSubtitleIntent != _subtitleIntentRevision ||
      _pendingSubtitleGeneration != _viewGeneration || ![_pendingSubtitleSessionId isEqual:_sessionId]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (!_modernPendingSubtitlePlayer || _modernPendingSubtitlePlayer != _player ||
      !_modernPendingSubtitleMedia || _modernPendingSubtitleMedia != _player.media ||
      ![self modernTrackWritesAvailable]) return;
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  NSNumber *identified = [tracks verifiedSubtitleTokenForCopiedURL:_pendingSubtitleFileURL];
  if (identified && [baseline containsObject:identified]) identified = nil;
  NSMutableArray<NSNumber *> *newTracks = [NSMutableArray new];
  if (identified) [newTracks addObject:identified];
#else
  NSMutableArray<NSNumber *> *newTracks = [NSMutableArray new];
  for (NSNumber *track in _player.videoSubTitlesIndexes) {
    if (track.intValue >= 0 && ![baseline containsObject:track]) [newTracks addObject:track];
  }
#endif
  // Register without forced activation. Only the still-current user intent may select it.
  if (newTracks.count == 1 && !_pendingSubtitleApplied) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
    [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
    _modernPendingSubtitleTarget = identified;
    _pendingSubtitleApplied = [self applySubtitleToken:identified toSecondarySlot:(_pendingSubtitleSlotIndex == 1)
                                         preauthorized:YES session:_pendingSubtitleSessionId generation:_pendingSubtitleGeneration];
    if (!_pendingSubtitleApplied) {
      [self finishExternalSubtitleRequest:requestId error:@"字幕身份变化，VLC 未提交选择" value:nil];
      return;
    }
    _modernPendingSubtitleReadbackNotBefore = CACurrentMediaTime() + 0.10;
#else
    _pendingSubtitleApplied = YES;
    _player.currentVideoSubTitleIndex = newTracks.firstObject.intValue;
#endif
    // VLCKit queues the SPU setter. Never accept the same-turn variable readback
    // as completion; independently observe it on a later guarded event-loop turn.
    __weak RCTOrvexVLCPlayer *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      [weakSelf confirmDirectorySubtitle:requestId candidate:candidate previous:previous baseline:baseline attempts:attempts - 1];
    });
    return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSArray<NSNumber *> *observedTokens = [tracks observedSelectedSubtitleTokens];
  int actual = identified ? identified.intValue : -1;
  if (_pendingSubtitleApplied && identified && [identified isEqual:_modernPendingSubtitleTarget] &&
      [observedTokens containsObject:identified]) {
#else
  int actual = _player.currentVideoSubTitleIndex;
  if (newTracks.count == 1 && actual == newTracks.firstObject.intValue) {
#endif
    if (!_subtitleDirectoryTracks) _subtitleDirectoryTracks = [NSMutableDictionary new];
    if (candidate.length) _subtitleDirectoryTracks[candidate] = @(actual);
    if (!_subtitleTrackFiles) _subtitleTrackFiles = [NSMutableDictionary new];
    if (_pendingSubtitleFileURL) _subtitleTrackFiles[@(actual)] = @{@"url":_pendingSubtitleFileURL,
      @"name":_pendingSubtitleFileName ?: @"字幕", @"route":_pendingSubtitleRoute ?: @"import"};
    if ([_pendingSubtitleRoute isEqualToString:@"online"] && _pendingOnlineSubtitleId.length) {
      if (!_onlineSubtitleTracks) _onlineSubtitleTracks = [NSMutableDictionary new];
      _onlineSubtitleTracks[_pendingOnlineSubtitleId] = @(actual);
    }
    if (_pendingSubtitleRemember && !_pendingSubtitleRestore && _pendingSubtitleSlotIndex == 0) [self rememberSubtitleTrack:actual];
    [self finishExternalSubtitleRequest:requestId error:nil value:candidate]; return;
  }
  if (attempts <= 0) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    if (_pendingSubtitleApplied)
      [self applySubtitleToken:(previous > 0 ? @(previous) : nil) toSecondarySlot:(_pendingSubtitleSlotIndex == 1)
                       session:_pendingSubtitleSessionId generation:_pendingSubtitleGeneration];
    [self finishExternalSubtitleRequest:requestId error:@"VLC 未确认字幕选中，请重新打开本视频后再选择" value:nil]; return;
#else
    _player.currentVideoSubTitleIndex = previous;
    [self finishExternalSubtitleRequest:requestId error:@"VLC 未确认字幕选中，保留原字幕；请重新打开本视频或手动导入" value:nil]; return;
#endif
  }
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    [weakSelf confirmDirectorySubtitle:requestId candidate:candidate previous:previous baseline:baseline attempts:attempts - 1];
  });
}

- (BOOL)subtitleExternalActionsAllowed
{
  return _subtitleInventoryResolved;
}

- (BOOL)rememberSubtitleTrack:(int)track
{
  _subtitleMemoryWarning = nil;
  if (!_subtitleMemoryKey.length) {
    _subtitleMemoryWarning = @"当前来源缺少稳定身份，字幕选择仅本次有效";
    _subtitleDirectoryStatus = _subtitleMemoryWarning; return NO;
  }
  NSError *error = nil; BOOL saved = NO;
  if (track < 0) {
    saved = OrvexSubtitleMemoryWrite(_subtitleMemoryKey, @{@"kind":@"off"}, &error);
  } else if (_subtitleTrackFiles[@(track)]) {
    NSDictionary *file = _subtitleTrackFiles[@(track)];
    saved = OrvexSubtitleMemoryStoreFile(_subtitleMemoryKey, file[@"url"], file[@"name"], file[@"route"], &error) != nil;
  } else {
    NSDictionary *match = nil; NSUInteger count = 0;
    for (NSDictionary *row in _embeddedSubtitleTracks) if ([row[@"id"] intValue] == track) match = row;
    for (NSDictionary *row in _embeddedSubtitleTracks) if (match && [row[@"descriptor"] isEqual:match[@"descriptor"]]) count++;
    if (match && count == 1) {
      saved = OrvexSubtitleMemoryWrite(_subtitleMemoryKey, @{@"kind":@"embedded", @"descriptor":match[@"descriptor"]}, &error);
    } else {
      _subtitleMemoryWarning = @"字幕已选中，但轨道标识不唯一，无法记住此选择";
    }
  }
  if (!saved && !_subtitleMemoryWarning) _subtitleMemoryWarning = @"字幕已选中，但保存失败；下次打开需重新选择";
  if (_subtitleMemoryWarning) _subtitleDirectoryStatus = _subtitleMemoryWarning;
  return saved;
}

- (void)clearTransientSubtitleParseStatus
{
  if ([_subtitleDirectoryStatus isEqualToString:@"正在重新读取内置字幕信息…"] ||
      [_subtitleDirectoryStatus isEqualToString:@"字幕信息读取未完成，将自动重试…"] ||
      [_subtitleDirectoryStatus isEqualToString:@"字幕信息仍不可读，请重开字幕菜单重试"] ||
      [_subtitleDirectoryStatus isEqualToString:@"字幕信息暂不可读，将有限重试；也可重开字幕菜单"]) {
    _subtitleDirectoryStatus = nil;
  }
}

- (BOOL)subtitleInventoryParseCompleted
{
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  return [_modernSubtitleParse hasCompletedParseForMedia:_player.media];
#else
  return _player.media.parsedStatus == VLCMediaParsedStatusDone;
#endif
}

- (void)requestSubtitleInventoryParseIfNeeded
{
  if (!_player.media || _subtitleInventoryResolved || [self subtitleInventoryParseCompleted]) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (!_sessionId.length || !_mediaId.length) return;
  NSTimeInterval now = CACurrentMediaTime();
  if (_subtitleParseRequested) {
    if (now - _subtitleParseStartedAt > 12) [_modernSubtitleParse cancelPendingParse];
    return;
  }
  if (_subtitleParseAttempts >= 3 || now < _subtitleParseRetryAfter) return;
  if (!_modernSubtitleParse) _modernSubtitleParse = [OrvexModernProductionMediaParse new];
  NSUInteger generation = _viewGeneration, attempt = ++_subtitleParseAttempts;
  VLCMediaPlayer *player = _player;
  NSString *session = [_sessionId copy];
  NSString *mediaId = [_mediaId copy];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak VLCMediaPlayer *weakPlayer = player;
  _subtitleParseRequested = YES;
  _subtitleParseStartedAt = now;
  if (!_subtitleInventoryResolved) {
    _subtitleDirectoryStatus = attempt > 1 ? @"正在重新读取内置字幕信息…" : nil;
  }
  BOOL accepted = [_modernSubtitleParse startLocalParse:player.media scope:_folderPlaybackScope
      result:^(VLCMedia *media, VLCMediaParsedStatus status) {
    RCTOrvexVLCPlayer *host = weakSelf;
    VLCMediaPlayer *currentPlayer = weakPlayer;
    if (!host || !currentPlayer || currentPlayer != host->_player || media != currentPlayer.media ||
        generation != host->_viewGeneration || attempt != host->_subtitleParseAttempts ||
        ![session isEqualToString:host->_sessionId] || ![mediaId isEqualToString:host->_mediaId]) return;
    host->_subtitleParseRequested = NO;
    BOOL done = status == VLCMediaParsedStatusDone;
    if (done || host->_subtitleInventoryResolved) {
      [host clearTransientSubtitleParseStatus];
    } else {
      host->_subtitleParseRetryAfter = CACurrentMediaTime() + 1;
      host->_subtitleDirectoryStatus = attempt < 3 ? @"字幕信息读取未完成，将自动重试…" : @"字幕信息仍不可读，请重开字幕菜单重试";
    }
    [host refreshTrackReadinessWithParseComplete:done];
    [host emitTrackSnapshot];
    [host renderSubtitlePanel];
  }];
  if (!accepted) {
    _subtitleParseRequested = NO;
    _subtitleParseRetryAfter = now + 1;
    if (!_subtitleInventoryResolved) {
      _subtitleDirectoryStatus = @"字幕信息暂不可读，将有限重试；也可重开字幕菜单";
    }
  }
#else
  NSTimeInterval now = CACurrentMediaTime();
  if (_subtitleParseRequested) {
    // Failure is observable even if the delegate callback is delayed. A watchdog
    // stops a stuck request; it never classifies a parse error as an empty inventory.
    if (_player.media.parsedStatus == VLCMediaParsedStatusFailed ||
        _player.media.parsedStatus == VLCMediaParsedStatusTimeout ||
        _player.media.parsedStatus == VLCMediaParsedStatusSkipped) {
      _subtitleParseRequested = NO; _subtitleParseRetryAfter = now + 1;
    } else if (now - _subtitleParseStartedAt > 12) {
      [_player.media parseStop]; _subtitleParseRequested = NO; _subtitleParseRetryAfter = now + 1;
    }
    return;
  }
  if (_subtitleParseAttempts >= 3 || now < _subtitleParseRetryAfter) return;
  _subtitleParseAttempts += 1; _subtitleParseRequested = YES; _subtitleParseStartedAt = now;
  if (!_subtitleInventoryResolved) {
    _subtitleDirectoryStatus = _subtitleParseAttempts > 1 ? @"正在重新读取内置字幕信息…" : nil;
  }
  if ([_player.media parseWithOptions:VLCMediaParseLocal timeout:10000] != 0) {
    _subtitleParseRequested = NO; _subtitleParseRetryAfter = now + 1;
    if (!_subtitleInventoryResolved) {
      _subtitleDirectoryStatus = @"字幕信息暂不可读，将有限重试；也可重开字幕菜单";
    }
  }
#endif
}

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
- (OrvexModernProductionTracks *)modernProductionTracks
{
  if (!_modernProductionTracks)
    _modernProductionTracks = [[OrvexModernProductionTracks alloc] initWithPlayer:_player
        media:_player.media session:_sessionId generation:_viewGeneration];
  return _modernProductionTracks;
}

- (OrvexModernProductionTrackCommands *)modernProductionTrackCommands
{
  if (_modernProductionTrackCommands) return _modernProductionTrackCommands;
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  if (!tracks) return nil;
  NSString *session = [_sessionId copy], *mediaID = [_mediaId copy];
  NSUInteger generation = _viewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak VLCMediaPlayer *weakPlayer = _player;
  __weak VLCMedia *weakMedia = _player.media;
  _modernProductionTrackCommands = [[OrvexModernProductionTrackCommands alloc] initWithPlayer:_player
      media:_player.media session:session mediaID:mediaID generation:generation tracks:tracks isCurrent:^BOOL {
    RCTOrvexVLCPlayer *host = weakSelf;
    VLCMediaPlayer *player = weakPlayer;
    VLCMedia *media = weakMedia;
    return host && player && media && host->_player == player && player.media == media &&
        generation == host->_viewGeneration && [session isEqualToString:host->_sessionId] &&
        [mediaID isEqualToString:host->_mediaId];
  }];
  return _modernProductionTrackCommands;
}

- (BOOL)modernTrackWritesAvailable
{
  return [[self modernProductionTrackCommands] writesAvailable];
}

- (BOOL)modernSubtitleTokenAuthorized:(NSNumber *)token
{
  if (!token) return NO;
  if ([token isEqual:@(-1)]) return YES;
  if (!_subtitleInventoryResolved) return NO;
  NSDictionary *trackedFile = _subtitleTrackFiles[token];
  if (trackedFile) {
    NSURL *copied = trackedFile[@"url"];
    return copied && [token isEqual:[[self modernProductionTracks] verifiedSubtitleTokenForCopiedURL:copied]];
  }
  for (NSDictionary *row in _embeddedSubtitleTracks)
    if ([row[@"id"] isEqual:token]) return YES;
  return NO;
}

- (NSArray<NSNumber *> *)liveSubtitleTokenList
{
  NSMutableArray<NSNumber *> *tokens = [NSMutableArray new];
  for (NSDictionary *row in [[self modernProductionTracks] rowsForSubtitles:YES]) {
    if (row[@"id"]) [tokens addObject:row[@"id"]];
  }
  return tokens;
}

- (void)reconcileActiveSubtitleSlots
{
  if (!_player.media) return;
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  NSArray<NSNumber *> *liveTokens = [self liveSubtitleTokenList];
  NSArray<NSNumber *> *selected = [tracks observedSelectedSubtitleTokens];
  if (_primarySubtitleToken && ![liveTokens containsObject:_primarySubtitleToken]) _primarySubtitleToken = nil;
  if (_secondarySubtitleToken &&
      (![liveTokens containsObject:_secondarySubtitleToken] || [_secondarySubtitleToken isEqual:_primarySubtitleToken])) {
    _secondarySubtitleToken = nil;
  }
  NSArray<NSNumber *> *previous = _lastSyncedObservedSubtitles ?: @[];
  for (NSNumber *token in previous) {
    if (![selected containsObject:token]) {
      if ([_primarySubtitleToken isEqual:token]) _primarySubtitleToken = nil;
      if ([_secondarySubtitleToken isEqual:token]) _secondarySubtitleToken = nil;
    }
  }
  for (NSNumber *token in selected) {
    if ([token isEqual:_primarySubtitleToken] || [token isEqual:_secondarySubtitleToken]) continue;
    if (![previous containsObject:token]) {
      if (!_primarySubtitleToken) _primarySubtitleToken = token;
      else if (!_secondarySubtitleToken) _secondarySubtitleToken = token;
    }
  }
  _lastSyncedObservedSubtitles = selected;
}

- (nullable NSNumber *)activeObservedSubtitleTokenForSlot:(NSInteger)slot
{
  [self reconcileActiveSubtitleSlots];
  NSArray<NSNumber *> *selected = [[self modernProductionTracks] observedSelectedSubtitleTokens];
  NSNumber *candidate = (slot == 1) ? _secondarySubtitleToken : _primarySubtitleToken;
  if (candidate && [selected containsObject:candidate]) return candidate;
  if (slot == 0 && !_primarySubtitleToken && !_secondarySubtitleToken && selected.count > 0) {
    return selected.firstObject;
  }
  return nil;
}

- (BOOL)applySubtitleToken:(nullable NSNumber *)token toSecondarySlot:(BOOL)secondary
                   session:(NSString *)session generation:(NSUInteger)generation
{
  return [self applySubtitleToken:token toSecondarySlot:secondary preauthorized:NO
                          session:session generation:generation];
}

- (BOOL)applySubtitleToken:(nullable NSNumber *)token toSecondarySlot:(BOOL)secondary
             preauthorized:(BOOL)preauthorized session:(NSString *)session generation:(NSUInteger)generation
{
  if (!_player.media || ![self modernTrackWritesAvailable]) return NO;
  [self reconcileActiveSubtitleSlots];
  NSNumber *normalized = (token && token.integerValue > 0) ? token : nil;
  if (normalized && !preauthorized && ![self modernSubtitleTokenAuthorized:normalized]) return NO;
  NSNumber *nextPrimary = _primarySubtitleToken;
  NSNumber *nextSecondary = _secondarySubtitleToken;
  if (secondary) {
    nextSecondary = normalized;
    if (normalized && [nextPrimary isEqual:normalized]) nextPrimary = nil;
  } else {
    nextPrimary = normalized;
    if (normalized && [nextSecondary isEqual:normalized]) nextSecondary = nil;
  }
  NSMutableArray<NSNumber *> *desired = [NSMutableArray new];
  if (nextPrimary) [desired addObject:nextPrimary];
  if (nextSecondary && ![nextSecondary isEqual:nextPrimary]) {
    [desired addObject:nextSecondary];
  }
  BOOL submitted = [[self modernProductionTracks] submitSubtitleTokens:desired session:session generation:generation];
  if (submitted) {
    _primarySubtitleToken = nextPrimary;
    _secondarySubtitleToken = nextSecondary;
  }
  return submitted;
}

- (void)selectSubtitleTokenForCurrentSlot:(nullable NSNumber *)token
{
  if (!_player.media || ![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) return;
  BOOL secondary = (_subtitleSlotIndex == 1);
  _subtitleRestorePending = NO;
  [self invalidateSubtitleDirectoryContext:YES];
  _subtitleManualIntent = YES;
  _subtitleIntentRevision += 1;
  _subtitleDirectoryToken = nil;
  if (_pendingSubtitleRequestId.length) [self cancelPendingExternalSubtitlePicker];
  _subtitleDirectoryStatus = nil;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  if (![self applySubtitleToken:token toSecondarySlot:secondary session:session generation:generation]) return;
  if (token && token.integerValue > 0) {
    if (secondary) _lastEnabledSecondaryToken = token;
    else _lastEnabledPrimaryToken = token;
  }
  if (!secondary) {
    [self rememberSubtitleTrack:(token && token.integerValue > 0) ? token.intValue : -1];
  }
  _lastTracksJSON = nil;
  [self emitTrackSnapshot];
  [self renderSubtitlePanel];
  [self refreshActiveCastSubtitleIfNeeded];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  for (NSNumber *delay in @[@0.15, @0.35]) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
      owner->_lastTracksJSON = nil;
      [owner emitTrackSnapshot];
      if ([owner->_controlPopoverKind isEqualToString:@"subtitlePanel"]) [owner renderSubtitlePanel];
    });
  }
}

- (void)applySubtitleFontScale:(float)scale
{
  float clamped = MAX(0.5f, MIN(2.0f, scale));
  _subtitleFontScale = clamped;
  if (_player) _player.currentSubTitleFontScale = clamped;
}

- (void)toggleCurrentSlotSubtitleEnabled:(BOOL)enabled
{
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) return;
  [self reconcileActiveSubtitleSlots];
  BOOL secondary = (_subtitleSlotIndex == 1);
  if (!enabled) {
    NSNumber *active = [self activeObservedSubtitleTokenForSlot:_subtitleSlotIndex];
    if (active) {
      if (secondary) _lastEnabledSecondaryToken = active;
      else _lastEnabledPrimaryToken = active;
    }
    [self selectSubtitleTokenForCurrentSlot:nil];
    return;
  }
  NSNumber *candidate = secondary ? _lastEnabledSecondaryToken : _lastEnabledPrimaryToken;
  NSArray<NSNumber *> *live = [self liveSubtitleTokenList];
  if (candidate && [live containsObject:candidate] && [self modernSubtitleTokenAuthorized:candidate]) {
    [self selectSubtitleTokenForCurrentSlot:candidate];
    return;
  }
  NSNumber *other = [self activeObservedSubtitleTokenForSlot:(secondary ? 0 : 1)];
  for (NSDictionary *row in _embeddedSubtitleTracks ?: @[]) {
    NSNumber *t = row[@"id"];
    if (t && ![t isEqual:other] && [live containsObject:t]) {
      [self selectSubtitleTokenForCurrentSlot:t];
      return;
    }
  }
  NSArray<NSNumber *> *fileTokens = [_subtitleTrackFiles.allKeys sortedArrayUsingSelector:@selector(compare:)];
  for (NSNumber *t in fileTokens) {
    if (![t isEqual:other] && [live containsObject:t] && [self modernSubtitleTokenAuthorized:t]) {
      [self selectSubtitleTokenForCurrentSlot:t];
      return;
    }
  }
  BOOL shouldOpenOnline = ![self subtitleExternalActionsAllowed];
  (void)shouldOpenOnline;
  [self showSubtitlePanelPage:[self subtitleExternalActionsAllowed] ? @"local" : @"root"];
#else
  if (!enabled) {
    if (_player.currentVideoSubTitleIndex >= 0) _lastEnabledPrimaryToken = @(_player.currentVideoSubTitleIndex);
    [self invalidateSubtitleDirectoryContext:YES];
    _subtitleManualIntent = YES; _subtitleIntentRevision += 1; _subtitleDirectoryToken = nil;
    _subtitleDirectoryStatus = nil; _activeControlType = @"subtitleTrack";
    [self emitControlEvent:@"controlRequested" requestId:@"" value:@"-1" error:nil];
  } else if (_lastEnabledPrimaryToken) {
    [self requestOverlayControl:@"subtitleTrack" value:_lastEnabledPrimaryToken.stringValue];
  }
#endif
}

- (void)applyLiveStyleOptionsToCurrentMedia
{
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  OrvexPushLiveSubtitleStyle(style);
  [self applySubtitleFontScale:style.fontScale];
  if (_player.media) OrvexApplySubtitleStyleOptions(_player.media);
}

- (void)presentSubtitleColorPickerForOutline:(BOOL)outline
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  _pickingOutlineColor = outline;
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  UIColorPickerViewController *picker = [UIColorPickerViewController new];
  picker.delegate = self;
  picker.supportsAlpha = NO;
  picker.selectedColor = OrvexUIColorFromRGBHex(outline ? style.outlineColorHex : style.textColorHex);
  picker.title = outline ? @"描边颜色" : @"文字颜色";
  [presenter presentViewController:picker animated:YES completion:nil];
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController
{
  OrvexSubtitleStyle style = OrvexSubtitleStyleLoad();
  uint32_t hex = OrvexRGBHexFromUIColor(viewController.selectedColor);
  if (_pickingOutlineColor) style.outlineColorHex = hex;
  else style.textColorHex = hex;
  OrvexSubtitleStyleSave(style);
  [self applySubtitleFontScale:style.fontScale];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) [self renderSubtitlePanel];
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController
{
  [self colorPickerViewControllerDidSelectColor:viewController];
  [self applyLiveStyleOptionsToCurrentMedia];
}

- (void)applyNativeSubtitleDelaySeconds:(double)seconds
{
  double clamped = MIN(10.0, MAX(-10.0, seconds));
  _player.currentVideoSubTitleDelay = (NSInteger)llround(clamped * 1000000.0);
  _activeControlType = @"subtitleDelay";
  [self emitControlEvent:@"controlRequested"
                 requestId:@""
                     value:[NSString stringWithFormat:@"%.1f", clamped]
                     error:nil];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self renderSubtitlePanel];
  }
}

- (void)resetAllSubtitleStyleSettings
{
  OrvexSubtitleStyle defaults = OrvexSubtitleStyleReset();
  OrvexPushLiveSubtitleStyle(defaults);
  [self applySubtitleFontScale:defaults.fontScale];
  if (_player.media) OrvexApplySubtitleStyleOptions(_player.media);
  [self applyNativeSubtitleDelaySeconds:0.0];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self renderSubtitlePanel];
  }
}

- (void)applyModernProductionTrackCommand:(NSDictionary *)command type:(NSString *)type requestId:(NSString *)requestId
{
  BOOL audio = [type isEqualToString:@"audioTrack"] || [type isEqualToString:@"audioAuto"];
  BOOL automatic = [type isEqualToString:@"audioAuto"] || [type isEqualToString:@"subtitleAuto"];
  BOOL captured = audio ? _audioDefaultCaptured : _subtitleDefaultCaptured;
  int defaultIndex = audio ? _defaultAudioTrackIndex : _defaultSubtitleTrackIndex;
  NSNumber *defaultToken = captured && defaultIndex >= 0 ? @(defaultIndex) : nil;
  id value = automatic ? defaultToken : command[@"value"];
  if (automatic && !defaultToken) {
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"当前媒体没有 VLC 可恢复的默认轨道"];
    return;
  }
  if (!audio && ![self modernSubtitleTokenAuthorized:[value isKindOfClass:NSNumber.class] ? value : nil]) {
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"请等待内置字幕检测并选择有效轨道"];
    return;
  }
  OrvexModernProductionTrackCommands *lane = [self modernProductionTrackCommands];
  NSUInteger subtitleIntent = _subtitleIntentRevision;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak OrvexModernProductionTrackCommands *weakLane = lane;
#if ORVEX_CANONICAL_ASS_MANUAL || ORVEX_CANONICAL_ASS_COLD_STAGING
  if (!audio) [self revokeCanonicalPictureInPictureForSubtitleMutation];
#endif
  BOOL accepted = [lane consumeCommand:command defaultToken:defaultToken completion:^(NSDictionary *receipt) {
    RCTOrvexVLCPlayer *host = weakSelf;
    OrvexModernProductionTrackCommands *sameLane = weakLane;
    if (!host || !sameLane || host->_modernProductionTrackCommands != sameLane) return;
    host->_activeControlType = type;
    BOOL applied = [receipt[@"type"] isEqualToString:@"controlApplied"];
    NSString *error = receipt[@"controlError"];
    NSString *actualValue = receipt[@"controlValue"];
    if (applied && !audio) {
      // Preference changes require the lane's subsequent real readback and the
      // original intent. A newer directory/picker action supersedes this one.
      if (subtitleIntent != host->_subtitleIntentRevision) {
        applied = NO;
        error = @"字幕操作已被更新";
      } else if (automatic) {
        NSInteger defTrack = host->_defaultSubtitleTrackIndex;
        host->_primarySubtitleToken = defTrack > 0 ? @(defTrack) : nil;
        host->_secondarySubtitleToken = nil;
        host->_lastSyncedObservedSubtitles = defTrack > 0 ? @[@(defTrack)] : @[];
        NSError *writeError = nil;
        if (host->_subtitleMemoryKey.length && !OrvexSubtitleMemoryWrite(host->_subtitleMemoryKey, @{@"kind":@"default"}, &writeError))
          host->_subtitleDirectoryStatus = @"默认字幕已应用，但无法清除上次记忆";
        else { host->_subtitleRestoreRecord = nil; host->_subtitleManualIntent = NO; }
      } else {
        int track = actualValue.intValue;
        host->_primarySubtitleToken = track > 0 ? @(track) : nil;
        host->_secondarySubtitleToken = nil;
        host->_lastSyncedObservedSubtitles = track > 0 ? @[@(track)] : @[];
        [host rememberSubtitleTrack:track];
        if (track == -1 && !host->_subtitleInventoryResolved) {
          host->_subtitleRestoreRecord = @{@"kind":@"off"}; host->_subtitleRestorePending = YES;
        }
      }
    }
    [host emitControlEvent:applied ? @"controlApplied" : @"controlFailed" requestId:requestId
                     value:applied ? actualValue : nil error:applied ? nil : error];
    host->_lastTracksJSON = nil;
    [host emitTrackSnapshot];
    if (applied && !audio) {
      [host refreshActiveCastSubtitleIfNeeded];
    }
  }];
  if (!accepted) [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"轨道请求不属于当前播放会话"];
}
#endif

- (nullable NSArray<NSDictionary *> *)liveEmbeddedSubtitleRowsFromPlayer
{
  if (_player == nil || _player.media == nil) return nil;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (_player.audioTracks.count == 0 && _player.videoTracks.count == 0 && _player.textTracks.count == 0) {
    return nil;
  }
  NSArray<NSDictionary *> *liveRows = [[self modernProductionTracks] rowsForSubtitles:YES];
  NSMutableArray<NSDictionary *> *rows = [NSMutableArray new];
  for (NSDictionary *liveRow in liveRows) {
    NSNumber *token = liveRow[@"id"];
    if (![token isKindOfClass:NSNumber.class] || token.intValue < 0) continue;
    if (_subtitleTrackFiles[token] != nil) continue;
    NSString *rawName = [liveRow[@"name"] isKindOfClass:NSString.class] ? liveRow[@"name"] : nil;
    NSString *name = rawName.length > 0 ? rawName : [NSString stringWithFormat:@"内嵌字幕 %lu", (unsigned long)(rows.count + 1)];
    NSDictionary *descriptor = @{
      @"codec": @0,
      @"language": @"",
      @"description": name,
      @"encoding": @"",
    };
    [rows addObject:@{ @"id": token, @"name": name, @"descriptor": descriptor }];
  }
  return rows;
#else
  NSArray *indexes = _player.videoSubTitlesIndexes;
  NSArray *names = _player.videoSubTitlesNames;
  if (indexes.count == 0 || names.count != indexes.count) return nil;
  NSMutableDictionary<NSNumber *, NSDictionary *> *tracksById = [NSMutableDictionary new];
  for (NSDictionary *track in _player.media.tracksInformation ?: @[]) {
    if (![track[VLCMediaTracksInformationType] isEqual:VLCMediaTracksInformationTypeText]) continue;
    NSNumber *tid = track[VLCMediaTracksInformationId];
    if ([tid isKindOfClass:NSNumber.class]) tracksById[tid] = track;
  }
  NSMutableArray<NSDictionary *> *rows = [NSMutableArray new];
  for (NSUInteger i = 0; i < indexes.count; i++) {
    id rawToken = indexes[i];
    if (![rawToken isKindOfClass:NSNumber.class]) continue;
    NSNumber *token = (NSNumber *)rawToken;
    if (token.intValue < 0) continue;
    if (_subtitleTrackFiles[token] != nil) continue;
    NSString *rawName = [names[i] isKindOfClass:NSString.class] ? names[i] : nil;
    NSString *name = rawName.length > 0 ? rawName : [NSString stringWithFormat:@"内嵌字幕 %lu", (unsigned long)(rows.count + 1)];
    NSDictionary *track = tracksById[token];
    NSDictionary *descriptor = @{
      @"codec": track[VLCMediaTracksInformationCodec] ?: @0,
      @"language": track[VLCMediaTracksInformationLanguage] ?: @"",
      @"description": track[VLCMediaTracksInformationDescription] ?: name,
      @"encoding": track[VLCMediaTracksInformationTextEncoding] ?: @"",
    };
    [rows addObject:@{ @"id": token, @"name": name, @"descriptor": descriptor }];
  }
  return rows;
#endif
}

- (void)refreshEmbeddedSubtitleInventory
{
  [self requestSubtitleInventoryParseIfNeeded];
  if (_subtitleInventoryResolved) { [self restoreRememberedSubtitleIfReady]; return; }
  if (!_player.media) return;
  // Freeze genuine demux metadata before any external slave can be registered.
  // Active SPU lists alone include injected sidecars and are never source evidence.
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSArray *rows = [self subtitleInventoryParseCompleted]
      ? [[self modernProductionTracks] intrinsicSubtitleRowsAfterLocalParse]
      : nil;
  if (!rows) {
    rows = [self liveEmbeddedSubtitleRowsFromPlayer];
  }
  if (!rows) return; // Pending or ambiguous: never advertise an empty inventory.
#else
  if (![self subtitleInventoryParseCompleted]) return;
  NSMutableArray *rows = [NSMutableArray new];
  NSArray *indexes = _player.videoSubTitlesIndexes ?: @[], *names = _player.videoSubTitlesNames ?: @[];
  for (NSDictionary *track in _player.media.tracksInformation) {
    if (![track[VLCMediaTracksInformationType] isEqual:VLCMediaTracksInformationTypeText]) continue;
    NSNumber *trackID = track[VLCMediaTracksInformationId];
    if (![trackID isKindOfClass:NSNumber.class] || trackID.intValue < 0) continue;
    NSUInteger index = [indexes indexOfObject:trackID];
    if (index == NSNotFound) return; // Parsed metadata is known, live track not selectable yet.
    NSDictionary *descriptor = @{@"codec":track[VLCMediaTracksInformationCodec] ?: @0,
      @"language":track[VLCMediaTracksInformationLanguage] ?: @"",
      @"description":track[VLCMediaTracksInformationDescription] ?: @"",
      @"encoding":track[VLCMediaTracksInformationTextEncoding] ?: @""};
    NSString *name = index < names.count ? [names[index] description] : @"内置字幕";
    [rows addObject:@{@"id":trackID, @"name":name, @"descriptor":descriptor}];
  }
#endif
  _embeddedSubtitleTracks = rows; _subtitleInventoryResolved = YES;
  [self clearTransientSubtitleParseStatus];
  [self restoreRememberedSubtitleIfReady];
  [self renderSubtitlePanel];
}

- (void)restoreRememberedSubtitleIfReady
{
  if (!_subtitleInventoryResolved || !_subtitleRestorePending || !_player.media ||
      (!_player.isPlaying && !_subtitlePlaybackPaused)) return;
  NSDictionary *record = _subtitleRestoreRecord;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (_subtitleDirectoryQuarantined || ![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) return;
  NSNumber *selected = [[self modernProductionTracks] observedSelectionForSubtitles:YES];
  if (!selected) return;
  NSDictionary *choice = OrvexSubtitleRestoreChoice(record, _embeddedSubtitleTracks, selected.intValue);
#else
  NSDictionary *choice = OrvexSubtitleRestoreChoice(record, _embeddedSubtitleTracks, _player.currentVideoSubTitleIndex);
#endif
  _subtitleRestorePending = NO;
  NSString *kind = choice[@"kind"];
  if ([kind isEqual:@"none"] || (record == nil && ![kind isEqual:@"off"])) {
    NSDictionary *cachedAI = _player.media.url ? [OrvexAISubtitleBridge cachedSubtitleForMediaURL:_player.media.url] : nil;
    NSURL *cachedURL = [cachedAI[@"url"] isKindOfClass:NSURL.class] ? cachedAI[@"url"] : nil;
    if (cachedURL) {
      [self attachGeneratedAISubtitleAtURL:cachedURL
                               displayName:cachedAI[@"displayName"] ?: @"AI 字幕"
                                  remember:YES
                           toSecondarySlot:NO];
      return;
    }
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if ([kind isEqual:@"off"] || [kind isEqual:@"unavailable"]) {
    [self modernSelectBackgroundSubtitle:@(-1) unavailable:[kind isEqual:@"unavailable"]];
    return;
  }
  if ([kind isEqual:@"embedded"]) {
    [self modernSelectBackgroundSubtitle:choice[@"id"] unavailable:NO];
    return;
  }
#else
  if ([kind isEqual:@"off"] || [kind isEqual:@"unavailable"]) {
    _player.currentVideoSubTitleIndex = -1;
    if ([kind isEqual:@"unavailable"]) _subtitleDirectoryStatus = @"上次内置字幕已变化或不唯一，请重新选择";
    else if (_player.currentVideoSubTitleIndex != -1) _subtitleDirectoryStatus = @"未能恢复关闭字幕，请重新选择";
    return;
  }
  if ([kind isEqual:@"embedded"]) {
    _player.currentVideoSubTitleIndex = [choice[@"id"] intValue];
    if (_player.currentVideoSubTitleIndex != [choice[@"id"] intValue]) _subtitleDirectoryStatus = @"内置字幕尚未启用，请重新选择";
    return; // Never persist incidental/default selection.
  }
#endif
  if (![kind isEqual:@"file"]) return;
  NSURL *url = OrvexSubtitleMemoryFileURL(record);
  BOOL fellBackToAICache = NO;
  NSString *fallbackDisplayName = nil;
  if (!url && [record[@"route"] isEqual:@"ai"] && _player.media.url) {
    NSDictionary *cachedAI = [OrvexAISubtitleBridge cachedSubtitleForMediaURL:_player.media.url];
    if ([cachedAI[@"url"] isKindOfClass:NSURL.class]) {
      url = cachedAI[@"url"];
      fallbackDisplayName = cachedAI[@"displayName"];
      fellBackToAICache = YES;
    }
  }
  if (!url) {
    if (_embeddedSubtitleTracks.count > 0) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      NSDictionary *fallback = OrvexSubtitleFallbackEmbeddedChoice(_embeddedSubtitleTracks, selected.intValue);
      if ([fallback[@"kind"] isEqual:@"embedded"]) {
        _subtitleDirectoryStatus = @"上次外置字幕副本不可用，已回退内嵌字幕";
        [self modernSelectBackgroundSubtitle:fallback[@"id"] unavailable:NO];
        return;
      }
#else
      NSDictionary *fallback = OrvexSubtitleFallbackEmbeddedChoice(_embeddedSubtitleTracks, _player.currentVideoSubTitleIndex);
      if ([fallback[@"kind"] isEqual:@"embedded"]) {
        _player.currentVideoSubTitleIndex = [fallback[@"id"] intValue];
        _subtitleDirectoryStatus = @"上次外置字幕副本不可用，已回退内嵌字幕";
        return;
      }
#endif
    }
    _subtitleDirectoryStatus = @"上次字幕副本不可用，请重新选择";
    return;
  }
  if ([record[@"route"] isEqual:@"ai"]) {
    NSDictionary *cachedAI = _player.media.url.isFileURL
        ? [OrvexAISubtitleBridge cachedSubtitleForMediaURL:_player.media.url]
        : nil;
    NSURL *cachedURL = [cachedAI[@"url"] isKindOfClass:NSURL.class] ? cachedAI[@"url"] : nil;
    if (_player.media.url.isFileURL && !cachedURL) return;
    [self attachGeneratedAISubtitleAtURL:(cachedURL ?: url)
                             displayName:cachedAI[@"displayName"] ?: record[@"name"] ?: fallbackDisplayName ?: @"AI 字幕"
                                remember:fellBackToAICache
                         toSecondarySlot:NO];
    return;
  }
  _pendingSubtitleRequestId = [@"restore-" stringByAppendingString:NSUUID.UUID.UUIDString];
  _pendingSubtitleSessionId = [_sessionId copy]; _pendingSubtitleGeneration = _viewGeneration;
  _pendingSubtitleIntent = _subtitleIntentRevision; _pendingSubtitleSlotIndex = 0; _pendingSubtitleRestore = YES;
  _pendingSubtitleRemember = NO; _pendingSubtitleRoute = record[@"route"] ?: @"import";
  _pendingSubtitleFileName = record[@"name"] ?: @"上次字幕";
  [self importExternalSubtitleAtURL:url directoryScope:nil];
}

- (void)aiSubtitleStateDidChange:(NSNotification *)notification
{
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner) return;
    if ([owner->_controlPopoverKind isEqualToString:@"subtitlePanel"] &&
        (owner->_subtitlePanelPage == nil ||
         [owner->_subtitlePanelPage isEqualToString:@"root"] ||
         [owner->_subtitlePanelPage isEqualToString:@"ai"])) {
      [owner renderSubtitlePanel];
    }
  });
}

- (void)startAISubtitleGenerationForRequestId:(nullable NSString *)requestId forceRegenerate:(BOOL)forceRegenerate
{
  NSURL *mediaURL = _player.media.url;
  if (_player == nil || _player.media == nil || mediaURL == nil) {
    _aiSubtitleStatusNotice = @"当前播放会话不可用";
    if (requestId.length) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:_aiSubtitleStatusNotice];
    }
    [self renderSubtitlePanel];
    return;
  }
  if (!mediaURL.isFileURL) {
    _aiSubtitleStatusNotice = @"仅支持本地视频文件生成 AI 字幕";
    if (requestId.length) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:_aiSubtitleStatusNotice];
    }
    [self renderSubtitlePanel];
    return;
  }
  if ([OrvexAISubtitleBridge isGenerating]) {
    _aiSubtitleStatusNotice = @"已有 AI 字幕生成任务正在运行";
    if (requestId.length) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:_aiSubtitleStatusNotice];
    }
    [self renderSubtitlePanel];
    return;
  }

  BOOL generateSecondary = (_subtitleSlotIndex == 1);
  if (!forceRegenerate) {
    NSDictionary *cachedAI = [OrvexAISubtitleBridge cachedSubtitleForMediaURL:mediaURL];
    NSURL *cachedURL = [cachedAI[@"url"] isKindOfClass:NSURL.class] ? cachedAI[@"url"] : nil;
    NSString *reqModel = [OrvexAISubtitleBridge selectedModelId];
    NSString *reqTrans = [OrvexAISubtitleBridge selectedTranslationModelId];
    NSString *reqLang = [OrvexAISubtitleBridge sourceLanguage];
    NSString *reqMode = [OrvexAISubtitleBridge outputMode];
    BOOL cacheMatches = cachedURL != nil &&
        [cachedAI[@"modelId"] isEqual:reqModel] &&
        [cachedAI[@"translationModelId"] isEqual:reqTrans] &&
        [cachedAI[@"outputMode"] isEqual:reqMode] &&
        ([cachedAI[@"sourceLanguage"] isEqual:reqLang] ||
         ([reqLang isEqualToString:@"auto"] && [cachedAI[@"sourceLanguage"] length] > 0));
    if (cacheMatches) {
      _aiSubtitleStatusNotice = @"已直接启用本地匹配的 AI 字幕";
      [self attachGeneratedAISubtitleAtURL:cachedURL
                                 displayName:cachedAI[@"displayName"] ?: @"AI 字幕"
                                    remember:!generateSecondary
                             toSecondarySlot:generateSecondary];
      if (requestId.length) {
        [self emitControlEvent:@"controlApplied" requestId:requestId value:@"cached" error:nil];
      }
      return;
    }
  }

  __block NSString *audioTrackId = nil;
  NSArray<VLCMediaPlayerTrack *> *audioTracks = _player.audioTracks;
  if (audioTracks.count > 1) {
    [audioTracks enumerateObjectsUsingBlock:^(VLCMediaPlayerTrack *track, NSUInteger idx, BOOL *stop) {
      if (track.isSelected) {
        audioTrackId = [NSString stringWithFormat:@"idx:%lu", (unsigned long)idx];
        *stop = YES;
      }
    }];
  }

  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
  NSUInteger aiIntentRevision = _subtitleIntentRevision;
  VLCMediaPlayer *player = _player;
  VLCMedia *media = _player.media;
  _aiSubtitleStatusNotice = nil;
  [self renderSubtitlePanel];

  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak VLCMediaPlayer *weakPlayer = player;
  __weak VLCMedia *weakMedia = media;
  NSString *jobId = [OrvexAISubtitleBridge startGenerationForMediaURL:mediaURL
                                                         audioTrackId:audioTrackId
                                                       sourceLanguage:nil
                                                           outputMode:nil
                                                           completion:^(NSURL * _Nullable srtURL,
                                                                               NSString * _Nullable displayName,
                                                                               NSString * _Nullable warning,
                                                                               NSString * _Nullable errorMessage) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner) return;
    VLCMediaPlayer *currentPlayer = weakPlayer;
    VLCMedia *currentMedia = weakMedia;
    if (!currentPlayer || !currentMedia || owner->_player != currentPlayer ||
        currentPlayer.media != currentMedia || owner->_viewGeneration != generation ||
        ![session isEqualToString:owner->_sessionId]) {
      return;
    }
    if (errorMessage.length > 0 || srtURL == nil) {
      owner->_aiSubtitleStatusNotice = errorMessage ?: @"AI 字幕生成失败";
      [owner renderSubtitlePanel];
      return;
    }
    if (owner->_subtitleIntentRevision != aiIntentRevision) {
      owner->_aiSubtitleStatusNotice = @"AI 字幕已生成并保存（保留当前手动选择）";
      [owner renderSubtitlePanel];
      return;
    }
    owner->_aiSubtitleStatusNotice = warning.length > 0 ? warning : @"AI 字幕已生成并启用";
    [owner attachGeneratedAISubtitleAtURL:srtURL
                               displayName:displayName.length > 0 ? displayName : @"AI 字幕"
                                  remember:!generateSecondary
                           toSecondarySlot:generateSecondary];
  }];

  if (jobId.length > 0) {
    if (requestId.length) {
      [self emitControlEvent:@"controlApplied" requestId:requestId value:@"started" error:nil];
    }
  } else {
    if (requestId.length) {
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"无法启动 AI 字幕任务"];
    }
  }
}

- (void)startAISubtitleGenerationForRequestId:(nullable NSString *)requestId
{
  [self startAISubtitleGenerationForRequestId:requestId forceRegenerate:NO];
}

- (void)attachGeneratedAISubtitleAtURL:(NSURL *)srtURL
                             displayName:(NSString *)displayName
                                remember:(BOOL)remember
                         toSecondarySlot:(BOOL)secondary
{
  if (!_player || !_player.media || !srtURL) return;
  VLCMediaPlayer *player = _player;
  VLCMedia *media = _player.media;
  NSString *session = [_sessionId copy];
  NSUInteger generation = _viewGeneration;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSNumber *existingToken = [[self modernProductionTracks] verifiedSubtitleTokenForCopiedURL:srtURL];
  if (existingToken == nil) {
    int result = [_player addPlaybackSlave:srtURL type:VLCMediaPlaybackSlaveTypeSubtitle enforce:NO];
    if (result != 0) {
      _aiSubtitleStatusNotice = @"VLC 未能挂载生成的 AI 字幕";
      [self renderSubtitlePanel];
      return;
    }
  }
#else
  NSArray *baselineTracks = [_player.videoSubTitlesIndexes copy] ?: @[];
  int result = [_player addPlaybackSlave:srtURL type:VLCMediaPlaybackSlaveTypeSubtitle enforce:NO];
  if (result != 0) {
    _aiSubtitleStatusNotice = @"VLC 未能挂载生成的 AI 字幕";
    [self renderSubtitlePanel];
    return;
  }
#endif
  [self observeAISubtitleAttachmentForURL:srtURL
                              displayName:displayName ?: @"AI 字幕"
                                 remember:remember
                          toSecondarySlot:secondary
                                   player:player
                                    media:media
                                  session:session
                               generation:generation
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
                                 baseline:baselineTracks
#endif
                                  applied:NO
                                   target:nil
                                 attempts:40];
}

- (void)observeAISubtitleAttachmentForURL:(NSURL *)srtURL
                              displayName:(NSString *)displayName
                                 remember:(BOOL)remember
                          toSecondarySlot:(BOOL)secondary
                                   player:(VLCMediaPlayer *)player
                                    media:(VLCMedia *)media
                                  session:(NSString *)session
                               generation:(NSUInteger)generation
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
                                 baseline:(NSArray *)baseline
#endif
                                  applied:(BOOL)applied
                                   target:(nullable NSNumber *)target
                                 attempts:(NSInteger)attempts
{
  if (!player || !media || _player != player || player.media != media ||
      _viewGeneration != generation || ![_sessionId isEqualToString:session]) {
    return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable]) {
    if (attempts > 0) {
      __weak RCTOrvexVLCPlayer *weakSelf = self;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf observeAISubtitleAttachmentForURL:srtURL displayName:displayName remember:remember
                                  toSecondarySlot:secondary player:player media:media session:session
                                      generation:generation applied:applied target:target attempts:attempts - 1];
      });
    }
    return;
  }
  OrvexModernProductionTracks *tracks = [self modernProductionTracks];
  NSNumber *identified = [tracks verifiedSubtitleTokenForCopiedURL:srtURL];
  if (identified && !applied) {
    if (!_subtitleTrackFiles) _subtitleTrackFiles = [NSMutableDictionary new];
    _subtitleTrackFiles[identified] = @{@"url":srtURL, @"name":displayName ?: @"AI 字幕", @"route":@"ai"};
    BOOL submitted = [self applySubtitleToken:identified toSecondarySlot:secondary
                                      session:session generation:generation];
    if (!submitted) {
      _aiSubtitleStatusNotice = @"VLC 未能切换到生成的 AI 字幕";
      [self renderSubtitlePanel];
      return;
    }
    __weak RCTOrvexVLCPlayer *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      [weakSelf observeAISubtitleAttachmentForURL:srtURL displayName:displayName remember:remember
                                toSecondarySlot:secondary player:player media:media session:session
                                    generation:generation applied:YES target:identified attempts:attempts - 1];
    });
    return;
  }
  NSArray<NSNumber *> *observedTokens = [tracks observedSelectedSubtitleTokens];
  if (applied && target && identified && [identified isEqual:target] && [observedTokens containsObject:target]) {
    if (remember && !secondary) {
      [self rememberSubtitleTrack:target.intValue];
      int curMs = _player.time.intValue;
      if (_player.isSeekable && curMs > 0) {
        _player.time = [VLCTime timeWithInt:curMs];
      }
    }
    if ([_aiSubtitleStatusNotice isEqualToString:@"正在启用本地已保存的 AI 字幕…"]) {
      _aiSubtitleStatusNotice = nil;
    }
    _lastTracksJSON = nil;
    [self emitTrackSnapshot];
    [self renderSubtitlePanel];
    return;
  }
#else
  if (!applied) {
    NSMutableArray<NSNumber *> *added = [NSMutableArray new];
    for (NSNumber *track in _player.videoSubTitlesIndexes) {
      if (track.intValue >= 0 && ![baseline containsObject:track]) [added addObject:track];
    }
    if (added.count == 1) {
      NSNumber *picked = added.firstObject;
      if (!_subtitleTrackFiles) _subtitleTrackFiles = [NSMutableDictionary new];
      _subtitleTrackFiles[picked] = @{@"url":srtURL, @"name":displayName ?: @"AI 字幕", @"route":@"ai"};
      _player.currentVideoSubTitleIndex = picked.intValue;
      __weak RCTOrvexVLCPlayer *weakSelf = self;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf observeAISubtitleAttachmentForURL:srtURL displayName:displayName remember:remember
                                  toSecondarySlot:secondary player:player media:media session:session
                                      generation:generation baseline:baseline applied:YES target:picked attempts:attempts - 1];
      });
      return;
    }
  } else if (target && _player.currentVideoSubTitleIndex == target.intValue) {
    if (remember && !secondary) {
      [self rememberSubtitleTrack:target.intValue];
      int curMs = _player.time.intValue;
      if (_player.isSeekable && curMs > 0) {
        _player.time = [VLCTime timeWithInt:curMs];
      }
    }
    if ([_aiSubtitleStatusNotice isEqualToString:@"正在启用本地已保存的 AI 字幕…"]) {
      _aiSubtitleStatusNotice = nil;
    }
    _lastTracksJSON = nil;
    [self emitTrackSnapshot];
    [self renderSubtitlePanel];
    return;
  }
#endif
  if (attempts <= 0) {
    _aiSubtitleStatusNotice = @"VLC 未确认 AI 字幕轨道，请在字幕设置中手动选择";
    _lastTracksJSON = nil;
    [self emitTrackSnapshot];
    [self renderSubtitlePanel];
    return;
  }
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    [weakSelf observeAISubtitleAttachmentForURL:srtURL displayName:displayName remember:remember
                              toSecondarySlot:secondary player:player media:media session:session
                                  generation:generation
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
                                    baseline:baseline
#endif
                                     applied:applied target:target attempts:attempts - 1];
  });
}

- (void)pickExternalSubtitleForRequestId:(NSString *)requestId
{
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (_subtitleDirectoryQuarantined || ![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) {
    NSString *msg = @"已有字幕操作尚未确认，请稍后重试或重新打开视频";
    [self showGestureFeedback:msg persistent:NO];
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:msg];
    return;
  }
#endif
  if (![self subtitleExternalActionsAllowed]) {
    NSString *msg = _subtitleInventoryResolved ? @"本视频使用内置字幕" : @"正在确认内置字幕，请稍后重试";
    [self showGestureFeedback:msg persistent:NO];
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:msg]; return;
  }
  if (_pendingSubtitleRequestId.length > 0) {
    _activeControlType = @"externalSubtitlePick";
    NSString *msg = @"已有外置字幕导入正在处理";
    [self showGestureFeedback:msg persistent:NO];
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:msg];
    return;
  }
  UIViewController *presenter = [self topViewController];
  BOOL presenterBusy = presenter.presentedViewController != nil &&
      !presenter.presentedViewController.isBeingDismissed;
  if (presenter == nil || presenterBusy || _player == nil || _player.media == nil) {
    NSString *msg = @"当前播放会话无法选择外置字幕";
    [self showGestureFeedback:msg persistent:NO];
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:msg];
    return;
  }
  NSMutableArray<UTType *> *contentTypes = [NSMutableArray new];
  for (NSString *extension in @[@"srt", @"ass", @"ssa", @"vtt"]) {
    UTType *type = [UTType typeWithFilenameExtension:extension];
    if (type != nil && ![contentTypes containsObject:type]) [contentTypes addObject:type];
  }
  for (UTType *fallbackType in @[UTTypePlainText, UTTypeText, UTTypeData]) {
    if (fallbackType != nil && ![contentTypes containsObject:fallbackType]) {
      [contentTypes addObject:fallbackType];
    }
  }
  if (contentTypes.count == 0) {
    NSString *msg = @"系统不支持选择字幕文件";
    [self showGestureFeedback:msg persistent:NO];
    [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:msg];
    return;
  }
  UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
      initForOpeningContentTypes:contentTypes asCopy:YES];
  picker.delegate = self;
  picker.allowsMultipleSelection = NO;
  picker.presentationController.delegate = self;
  _documentPickerPurpose = OrvexDocumentPickerPurposeExternalSubtitle;
  _subtitleDocumentPicker = picker;
  _subtitleMemoryWarning = nil;
  _pendingSubtitleRequestId = [requestId copy];
  _pendingSubtitleSessionId = [_sessionId copy];
  _pendingSubtitleGeneration = _viewGeneration;
  _pendingSubtitleIntent = _subtitleIntentRevision;
  _pendingSubtitleSlotIndex = _subtitleSlotIndex;
  _pendingSubtitleRemember = YES; _pendingSubtitleRestore = NO; _pendingSubtitleRoute = @"import";
  if (presenter.presentedViewController != nil && presenter.presentedViewController.isBeingDismissed) {
    NSString *capturedRequestId = [requestId copy];
    NSString *capturedSessionId = [_sessionId copy];
    NSUInteger capturedGeneration = _viewGeneration;
    NSUInteger capturedIntent = _subtitleIntentRevision;
    __weak RCTOrvexVLCPlayer *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (!owner || owner->_subtitleDocumentPicker != picker ||
          owner->_documentPickerPurpose != OrvexDocumentPickerPurposeExternalSubtitle ||
          owner->_viewGeneration != capturedGeneration ||
          ![owner->_sessionId isEqualToString:capturedSessionId] ||
          owner->_subtitleIntentRevision != capturedIntent) {
        return;
      }
      UIViewController *retryPresenter = [owner topViewController];
      if (retryPresenter == nil || retryPresenter.presentedViewController != nil ||
          owner->_player == nil || owner->_player.media == nil) {
        owner->_documentPickerPurpose = OrvexDocumentPickerPurposeNone;
        owner->_subtitleDocumentPicker = nil;
        owner->_pendingSubtitleRequestId = nil;
        owner->_pendingSubtitleSessionId = nil;
        owner->_pendingSubtitleGeneration = 0;
        owner->_activeControlType = @"externalSubtitlePick";
        NSString *msg = @"当前播放会话无法选择外置字幕";
        [owner showGestureFeedback:msg persistent:NO];
        [owner emitControlEvent:@"controlFailed" requestId:capturedRequestId value:nil error:msg];
        return;
      }
      [retryPresenter presentViewController:picker animated:YES completion:nil];
    });
    return;
  }
  [presenter presentViewController:picker animated:YES completion:nil];
}

- (void)cancelPendingExternalSubtitlePicker
{
  if (_pendingSubtitleRegistered) _subtitleDirectoryQuarantined = YES;
  _pendingSubtitleRegistered = NO;
  if (_pendingSubtitleApplied && _player.media != nil) {
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    if (_player == _modernPendingSubtitlePlayer && _player.media == _modernPendingSubtitleMedia &&
        [self modernTrackWritesAvailable])
      [self applySubtitleToken:(_pendingSubtitlePreviousTrack > 0 ? @(_pendingSubtitlePreviousTrack) : nil)
               toSecondarySlot:(_pendingSubtitleSlotIndex == 1)
                       session:_pendingSubtitleSessionId generation:_pendingSubtitleGeneration];
#else
    _player.currentVideoSubTitleIndex = _pendingSubtitlePreviousTrack;
#endif
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  _modernPendingSubtitleTarget = nil;
  _modernPendingSubtitlePlayer = nil;
  _modernPendingSubtitleMedia = nil;
#endif
  _pendingSubtitleApplied = NO;
  _pendingSubtitleBaseline = nil;
  _pendingSubtitleFileURL = nil; _pendingSubtitleFileName = nil; _pendingSubtitleRoute = nil; _pendingOnlineSubtitleId = nil;
  _pendingSubtitleRemember = NO; _pendingSubtitleRestore = NO;
  _pendingSubtitleOwnsSourceURL = NO;
  _pendingSubtitleSlotIndex = 0;
  UIDocumentPickerViewController *picker = _subtitleDocumentPicker;
  _subtitleDocumentPicker = nil;
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeExternalSubtitle) {
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
  }
  _pendingSubtitleCandidate = nil;
  _pendingSubtitleRequestId = nil;
  _pendingSubtitleSessionId = nil;
  _pendingSubtitleGeneration = 0;
  _pendingSubtitleSlotIndex = 0;
  if (picker != nil) {
    [_cancelledSubtitlePickers addObject:picker];
    picker.delegate = nil;
  }
  if (picker.presentingViewController != nil) {
    [picker dismissViewControllerAnimated:NO completion:nil];
  }
}

- (BOOL)isCancelledSubtitlePicker:(UIDocumentPickerViewController *)picker
{
  return picker != nil && [_cancelledSubtitlePickers containsObject:picker];
}

- (void)finishExternalSubtitleRequest:(NSString *)requestId
                               error:(NSString *)error
                               value:(NSString *)value
{
  if (requestId.length == 0 || ![requestId isEqualToString:_pendingSubtitleRequestId] ||
      _pendingSubtitleGeneration != _viewGeneration ||
      ![_pendingSubtitleSessionId isEqualToString:_sessionId]) return;
  if (_pendingSubtitleRegistered && error.length) _subtitleDirectoryQuarantined = YES;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  _modernPendingSubtitleTarget = nil;
  _modernPendingSubtitlePlayer = nil;
  _modernPendingSubtitleMedia = nil;
#endif
  _pendingSubtitleRegistered = NO;
  _pendingSubtitleApplied = NO;
  _pendingSubtitleRemember = NO; _pendingSubtitleRestore = NO;
  NSString *finishedRoute = _pendingSubtitleRoute;
  _pendingSubtitleBaseline = nil;
  _pendingSubtitleFileURL = nil; _pendingSubtitleFileName = nil; _pendingSubtitleRoute = nil;
  _pendingOnlineSubtitleId = nil;
  _pendingSubtitleCandidate = nil;
  _pendingSubtitleRequestId = nil;
  _pendingSubtitleSessionId = nil;
  _pendingSubtitleGeneration = 0;
  _pendingSubtitleSlotIndex = 0;
  if ([finishedRoute isEqualToString:@"online"]) {
    _onlineSubtitleStatus = error.length ? error : (_subtitleMemoryWarning ?: @"已加载并启用网络字幕");
  } else {
    _subtitleDirectoryStatus = error.length ? error : (_subtitleMemoryWarning ?: @"已应用所选字幕");
  }
  [self renderSubtitlePanel];
  _activeControlType = @"externalSubtitlePick";
  [self emitControlEvent:error.length ? @"controlFailed" : @"controlApplied"
               requestId:requestId value:value error:error];
  if (error.length == 0) {
    _lastTracksJSON = nil;
    [self emitTrackSnapshot];
    [self refreshActiveCastSubtitleIfNeeded];
    NSUInteger generation = _viewGeneration;
    NSString *sessionId = [_sessionId copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      if (generation != self->_viewGeneration || ![sessionId isEqualToString:self->_sessionId] ||
          self->_player == nil || self->_player.media == nil) return;
      self->_lastTracksJSON = nil;
      [self emitTrackSnapshot];
    });
  }
}

- (NSString *)effectiveOnlineSubtitleQuery
{
  if (_onlineSubtitleQuery.length > 0) return _onlineSubtitleQuery;
  return OrvexOnlineSubtitleDefaultQuery(_displayTitle, _mediaName);
}

- (void)searchOnlineSubtitlesWithQuery:(nullable NSString *)customQuery
{
  if (_player == nil || _player.media == nil) return;
  if (customQuery != nil) {
    _onlineSubtitleQuery = [customQuery stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  }
  NSString *query = [self effectiveOnlineSubtitleQuery];
  _onlineSubtitleSearched = YES;
  if (!query.length) {
    _onlineSubtitleSearching = NO;
    _onlineSubtitleItems = @[];
    _onlineSubtitleStatus = @"无法识别剧集名，请点击关键词手动输入";
    [self renderSubtitlePanel];
    return;
  }
  _onlineSubtitleQuery = query;
  _onlineSubtitleSearching = YES;
  _onlineSubtitleSearchGeneration += 1;
  _onlineSubtitleStatus = [NSString stringWithFormat:@"正在搜索「%@」…", query];
  [self renderSubtitlePanel];

  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  NSUInteger searchGen = _onlineSubtitleSearchGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  OrvexOnlineSubtitleSearch(query, ^(NSArray<NSDictionary *> *items, NSString * _Nullable error) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
        owner->_onlineSubtitleSearchGeneration != searchGen || !owner->_player.media) return;
    owner->_onlineSubtitleSearching = NO;
    owner->_onlineSubtitleItems = items ?: @[];
    if (owner->_onlineSubtitleItems.count > 0) {
      owner->_onlineSubtitleStatus = nil;
    } else {
      owner->_onlineSubtitleStatus = error.length
          ? error
          : [NSString stringWithFormat:@"未找到「%@」相关字幕，可点击关键词修改重试", query];
    }
    if ([owner->_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
      [owner renderSubtitlePanel];
    }
  });
}

- (void)selectOnlineSubtitleItem:(NSDictionary *)item
{
  if (![item isKindOfClass:NSDictionary.class] || _player == nil || _player.media == nil) return;
  NSString *itemId = [item[@"id"] isKindOfClass:NSString.class] ? item[@"id"] : @"";
  NSNumber *loaded = itemId.length ? _onlineSubtitleTracks[itemId] : nil;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  NSURL *loadedCopy = _subtitleTrackFiles[loaded ?: @0][@"url"];
  if (loaded && loadedCopy && [loaded isEqual:[[self modernProductionTracks] verifiedSubtitleTokenForCopiedURL:loadedCopy]]) {
    [self selectSubtitleTokenForCurrentSlot:loaded];
    _onlineSubtitleStatus = @"已应用所选网络字幕";
    [self renderSubtitlePanel];
    return;
  }
#endif
  if (_onlineSubtitleDownloading) return;
  if (_subtitleDirectoryQuarantined) {
    _onlineSubtitleStatus = @"先前字幕轨道尚未确认，请重新打开本视频后再试";
    [self renderSubtitlePanel];
    return;
  }
  if (![self subtitleExternalActionsAllowed]) {
    _onlineSubtitleStatus = _subtitleInventoryResolved ? @"当前无法加载外挂字幕" : @"正在确认内置字幕，请稍后重试";
    [self renderSubtitlePanel];
    return;
  }
  if (_pendingSubtitleRequestId.length > 0) {
    _onlineSubtitleStatus = @"已有字幕正在加载，请稍候";
    [self renderSubtitlePanel];
    return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable] || [self modernSubtitleMutationInProgress]) {
    _onlineSubtitleStatus = @"请等待上一项轨道操作完成";
    [self renderSubtitlePanel];
    return;
  }
#endif
  _onlineSubtitleDownloading = YES;
  _onlineSubtitleDownloadGeneration += 1;
  _onlineSubtitleStatus = [NSString stringWithFormat:@"正在下载「%@」…", item[@"name"] ?: @"字幕"];
  [self renderSubtitlePanel];

  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  NSUInteger downloadGen = _onlineSubtitleDownloadGeneration;
  NSInteger targetSlot = _subtitleSlotIndex;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  OrvexOnlineSubtitleDownload(item, ^(NSURL * _Nullable fileURL, NSString * _Nullable error) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session] ||
        owner->_onlineSubtitleDownloadGeneration != downloadGen || !owner->_player.media) {
      if (fileURL) [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
      return;
    }
    owner->_onlineSubtitleDownloading = NO;
    if (error.length || !fileURL) {
      owner->_onlineSubtitleStatus = error.length ? error : @"字幕下载失败";
      [owner renderSubtitlePanel];
      return;
    }
    if (owner->_pendingSubtitleRequestId.length > 0 || owner->_subtitleDirectoryQuarantined ||
        ![owner subtitleExternalActionsAllowed]) {
      [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
      owner->_onlineSubtitleStatus = @"字幕加载状态已变化，请重试";
      [owner renderSubtitlePanel];
      return;
    }
    owner->_subtitleRestorePending = NO;
    [owner invalidateSubtitleDirectoryContext:YES];
    owner->_subtitleManualIntent = YES;
    owner->_subtitleIntentRevision += 1;
    owner->_subtitleDirectoryToken = nil;
    owner->_pendingSubtitleRequestId = [@"online-" stringByAppendingString:NSUUID.UUID.UUIDString];
    owner->_pendingSubtitleSessionId = [session copy];
    owner->_pendingSubtitleGeneration = generation;
    owner->_pendingSubtitleIntent = owner->_subtitleIntentRevision;
    owner->_pendingSubtitleSlotIndex = targetSlot;
    owner->_pendingSubtitleRemember = (targetSlot == 0);
    owner->_pendingSubtitleRestore = NO;
    owner->_pendingSubtitleRoute = @"online";
    owner->_pendingSubtitleFileName = [item[@"name"] isKindOfClass:NSString.class] && [item[@"name"] length]
        ? item[@"name"] : @"网络字幕";
    owner->_pendingOnlineSubtitleId = itemId;
    owner->_onlineSubtitleStatus = @"正在挂载字幕…";
    [owner renderSubtitlePanel];
    owner->_pendingSubtitleOwnsSourceURL = YES;
    [owner importExternalSubtitleAtURL:fileURL directoryScope:nil];
  });
}

- (void)promptOnlineSubtitleQuery
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"搜索网络字幕"
                                                                 message:@"输入剧集名、英文名或集数关键词"
                                                          preferredStyle:UIAlertControllerStyleAlert];
  NSString *currentQuery = [self effectiveOnlineSubtitleQuery];
  [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
    textField.text = currentQuery;
    textField.placeholder = @"例如：名侦探柯南 723";
    textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    textField.returnKeyType = UIReturnKeySearch;
  }];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak UIAlertController *weakAlert = alert;
  NSUInteger generation = _viewGeneration;
  NSString *session = [_sessionId copy];
  [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:@"搜索" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
    RCTOrvexVLCPlayer *owner = weakSelf;
    UIAlertController *a = weakAlert;
    if (!owner || !a || owner->_viewGeneration != generation || ![owner->_sessionId isEqualToString:session]) return;
    NSString *text = a.textFields.firstObject.text ?: @"";
    [owner searchOnlineSubtitlesWithQuery:text];
  }]];
  [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)promptOnlineSubtitleAssrtToken
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"配置 ASSRT Token（可选）"
                                                                 message:@"已内置免配置迅雷字幕源；填入 assrt.net Token 可额外扩充日漫/冷门番外挂字幕搜索结果"
                                                          preferredStyle:UIAlertControllerStyleAlert];
  NSString *existing = OrvexOnlineSubtitleReadAssrtToken();
  [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
    textField.text = @"";
    textField.secureTextEntry = YES;
    textField.placeholder = existing.length > 0
        ? @"已配置（输入新 Token 替换或点清除）"
        : @"留空则仅使用迅雷公开字幕源";
    textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    textField.autocorrectionType = UITextAutocorrectionTypeNo;
    textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
  }];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak UIAlertController *weakAlert = alert;
  [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
  if (existing.length > 0) {
    [alert addAction:[UIAlertAction actionWithTitle:@"清除" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
      OrvexOnlineSubtitleWriteAssrtToken(nil);
      RCTOrvexVLCPlayer *owner = weakSelf;
      if (owner) {
        owner->_onlineSubtitleStatus = @"已清除 ASSRT Token";
        [owner renderSubtitlePanel];
      }
    }]];
  }
  [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
    UIAlertController *a = weakAlert;
    RCTOrvexVLCPlayer *owner = weakSelf;
    if (!owner || !a) return;
    NSString *token = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    if (token.length == 0 && existing.length > 0) {
      owner->_onlineSubtitleStatus = @"已保留当前 ASSRT Token（如需移除请点击清除）";
      [owner renderSubtitlePanel];
      return;
    }
    OrvexOnlineSubtitleWriteAssrtToken(token);
    owner->_onlineSubtitleStatus = token.length ? @"ASSRT Token 已保存，点击重新搜索生效" : @"已清除 ASSRT Token";
    [owner renderSubtitlePanel];
  }]];
  [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)importExternalSubtitleAtURL:(NSURL *)url
{
  [self importExternalSubtitleAtURL:url directoryScope:nil];
}

- (void)importExternalSubtitleAtURL:(NSURL *)url directoryScope:(OrvexFolderScope *)directoryScope
{
  BOOL ownsTemporaryFile = _pendingSubtitleOwnsSourceURL;
  _pendingSubtitleOwnsSourceURL = NO;
  if (![self subtitleExternalActionsAllowed] || _subtitleDirectoryQuarantined) {
    if (ownsTemporaryFile && url.isFileURL) {
      [NSFileManager.defaultManager removeItemAtURL:url error:nil];
    }
    [self finishExternalSubtitleRequest:_pendingSubtitleRequestId error:@"字幕轨道未就绪或先前请求未确认，请重新打开视频后选择" value:nil]; return;
  }
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
  if (![self modernTrackWritesAvailable]) {
    if (ownsTemporaryFile && url.isFileURL) {
      [NSFileManager.defaultManager removeItemAtURL:url error:nil];
    }
    [self finishExternalSubtitleRequest:_pendingSubtitleRequestId error:@"播放器正在处理其他轨道请求" value:nil];
    return;
  }
  __weak VLCMediaPlayer *ownerPlayer = _player;
  __weak VLCMedia *ownerMedia = _player.media;
#endif
  NSString *candidate = [_pendingSubtitleCandidate copy];
  NSUInteger intent = _subtitleIntentRevision;
  NSString *requestId = [_pendingSubtitleRequestId copy];
  NSString *sessionId = [_pendingSubtitleSessionId copy];
  NSUInteger generation = _pendingSubtitleGeneration;
  NSString *extension = url.pathExtension.lowercaseString;
  NSSet<NSString *> *supportedExtensions = [NSSet setWithArray:@[@"srt", @"ass", @"ssa", @"vtt"]];
  if (url == nil || !url.isFileURL || ![supportedExtensions containsObject:extension]) {
    if (ownsTemporaryFile && url.isFileURL) {
      [NSFileManager.defaultManager removeItemAtURL:url error:nil];
    }
    [self finishExternalSubtitleRequest:requestId error:@"请选择 SRT、ASS、SSA 或 WebVTT 字幕文件" value:nil];
    return;
  }

  BOOL accessGranted = [url startAccessingSecurityScopedResource];
  NSString *folderName = _externalSubtitleSessionFolderName ?: NSUUID.UUID.UUIDString.lowercaseString;
  NSString *fileName = [NSString stringWithFormat:@"%@.%@", NSUUID.UUID.UUIDString.lowercaseString, extension];
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    __attribute__((objc_precise_lifetime)) OrvexFolderScope *retainedScope = directoryScope;
    (void)retainedScope;
    NSFileManager *fileManager = NSFileManager.defaultManager;
    NSError *error = nil;
    NSURL *support = [fileManager URLForDirectory:NSApplicationSupportDirectory
                                         inDomain:NSUserDomainMask
                                appropriateForURL:nil
                                           create:YES
                                            error:&error];
    if (support == nil && error == nil) {
      error = [NSError errorWithDomain:@"OrvexExternalSubtitle" code:1
                              userInfo:@{NSLocalizedDescriptionKey: @"Application Support directory unavailable"}];
    }
    NSURL *root = [support URLByAppendingPathComponent:@"Orvex/ExternalSubtitles" isDirectory:YES];
    NSURL *sessionDirectory = [root URLByAppendingPathComponent:folderName isDirectory:YES];
    if (error == nil && ![fileManager createDirectoryAtURL:sessionDirectory
                               withIntermediateDirectories:YES attributes:nil error:&error]) {
      // Report below; never replace existing subtitle files.
    }
    NSString *partialName = [NSString stringWithFormat:@".%@.partial", NSUUID.UUID.UUIDString.lowercaseString];
    NSURL *temporary = [sessionDirectory URLByAppendingPathComponent:partialName isDirectory:NO];
    NSURL *destination = [sessionDirectory URLByAppendingPathComponent:fileName isDirectory:NO];
    if (error == nil) {
      NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
      __block NSError *copyError = nil;
      [coordinator coordinateReadingItemAtURL:url options:0 error:&error byAccessor:^(NSURL *coordinatedURL) {
        [fileManager copyItemAtURL:coordinatedURL toURL:temporary error:&copyError];
      }];
      if (error == nil) error = copyError;
    }
    if (error == nil && ![fileManager moveItemAtURL:temporary toURL:destination error:&error]) {
      // Atomic same-volume rename publishes only a complete subtitle copy.
    }
    if (accessGranted) [url stopAccessingSecurityScopedResource];
    if (ownsTemporaryFile) {
      [fileManager removeItemAtURL:url error:nil];
    }

    dispatch_async(dispatch_get_main_queue(), ^{
      RCTOrvexVLCPlayer *strongSelf = weakSelf;
      if (strongSelf == nil) {
        [fileManager removeItemAtURL:temporary error:nil];
        [fileManager removeItemAtURL:destination error:nil];
        OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        return;
      }
      BOOL current = intent == strongSelf->_subtitleIntentRevision && generation == strongSelf->_viewGeneration &&
          [sessionId isEqualToString:strongSelf->_sessionId] &&
          [requestId isEqualToString:strongSelf->_pendingSubtitleRequestId] &&
          generation == strongSelf->_pendingSubtitleGeneration &&
          [sessionId isEqualToString:strongSelf->_pendingSubtitleSessionId] &&
          strongSelf->_player != nil && strongSelf->_player.media != nil;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      current = current && ownerPlayer != nil && ownerPlayer == strongSelf->_player &&
          ownerMedia != nil && ownerMedia == strongSelf->_player.media;
#endif
      if (!current) {
        [fileManager removeItemAtURL:temporary error:nil];
        [fileManager removeItemAtURL:destination error:nil];
        OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        return;
      }
      if (error != nil) {
        [fileManager removeItemAtURL:temporary error:nil];
        [fileManager removeItemAtURL:destination error:nil];
        if (![strongSelf->_externalSubtitleDirectoryURL isEqual:sessionDirectory]) {
          OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        }
        [strongSelf finishExternalSubtitleRequest:requestId
                                            error:@"字幕文件无法安全复制到应用目录"
                                            value:nil];
        return;
      }

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
      OrvexModernProductionTracks *tracks = [strongSelf modernProductionTracks];
      [strongSelf reconcileActiveSubtitleSlots];
      NSNumber *selected = [strongSelf activeObservedSubtitleTokenForSlot:strongSelf->_pendingSubtitleSlotIndex];
      if (![strongSelf modernTrackWritesAvailable] ||
          [tracks verifiedSubtitleTokenForCopiedURL:destination] != nil) {
        [fileManager removeItemAtURL:destination error:nil];
        if (![strongSelf->_externalSubtitleDirectoryURL isEqual:sessionDirectory])
          OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        [strongSelf finishExternalSubtitleRequest:requestId error:@"无法确认当前字幕轨道，请稍后重试" value:nil];
        return;
      }
      NSArray *baselineTracks = [[tracks rowsForSubtitles:YES] valueForKey:@"id"];
      int previousSubtitleIndex = selected ? selected.intValue : -1;
      strongSelf->_modernPendingSubtitlePlayer = ownerPlayer;
      strongSelf->_modernPendingSubtitleMedia = ownerMedia;
#else
      NSArray *baselineTracks = [strongSelf->_player.videoSubTitlesIndexes copy] ?: @[];
      int previousSubtitleIndex = strongSelf->_player.currentVideoSubTitleIndex;
#endif
      strongSelf->_pendingSubtitlePreviousTrack = previousSubtitleIndex;
      strongSelf->_pendingSubtitleBaseline = baselineTracks;
      int result = [strongSelf->_player addPlaybackSlave:destination
                                                    type:VLCMediaPlaybackSlaveTypeSubtitle
                                                 enforce:NO];
      if (result != 0) {
#if !ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
        strongSelf->_player.currentVideoSubTitleIndex = previousSubtitleIndex;
#endif
        [fileManager removeItemAtURL:temporary error:nil];
        [fileManager removeItemAtURL:destination error:nil];
        if (![strongSelf->_externalSubtitleDirectoryURL isEqual:sessionDirectory]) {
          OrvexRemoveDirectoryIfEmpty(sessionDirectory);
        }
        [strongSelf finishExternalSubtitleRequest:requestId
                                            error:@"VLC 未能加载外置字幕，当前字幕保持不变"
                                            value:nil];
        return;
      }
      strongSelf->_pendingSubtitleRegistered = YES;
      strongSelf->_pendingSubtitleFileURL = destination;
      if (!strongSelf->_pendingSubtitleRestore && ![strongSelf->_pendingSubtitleRoute isEqualToString:@"online"]) {
        strongSelf->_pendingSubtitleFileName = url.lastPathComponent;
      }
      strongSelf->_externalSubtitleDirectoryURL = sessionDirectory;
      if (strongSelf->_externalSubtitleURLs == nil) strongSelf->_externalSubtitleURLs = [NSMutableArray new];
      [strongSelf->_externalSubtitleURLs addObject:destination];
      [strongSelf confirmDirectorySubtitle:requestId candidate:candidate previous:previousSubtitleIndex baseline:baselineTracks attempts:20];
    });
  });
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls
{
  if ([self isCancelledSubtitlePicker:controller]) return;
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeExternalSubtitle) {
    if (controller != _subtitleDocumentPicker) return;
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    if (!_pendingSubtitleRequestId.length || _pendingSubtitleGeneration != _viewGeneration ||
        ![_pendingSubtitleSessionId isEqualToString:_sessionId] ||
        _pendingSubtitleIntent != _subtitleIntentRevision) {
      _subtitleDocumentPicker = nil;
      [self cancelPendingExternalSubtitlePicker];
      return;
    }
#endif
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    [self importExternalSubtitleAtURL:urls.firstObject];
    return;
  }
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeSubtitleFont &&
      controller == _subtitleDocumentPicker) {
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    [self importCustomSubtitleFontAtURL:urls.firstObject];
    return;
  }
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeDanmakuFile &&
      controller == _subtitleDocumentPicker) {
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    [self importLocalDanmakuAtURL:urls.firstObject];
    return;
  }
  // Video selection lives in OrvexFolderAccess.pickFileReference now.
  // This delegate remains solely for the existing external-subtitle flow.
  _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller
{
  if ([self isCancelledSubtitlePicker:controller]) return;
  if (_documentPickerPurpose == OrvexDocumentPickerPurposeExternalSubtitle &&
      controller == _subtitleDocumentPicker) {
    NSString *requestId = _pendingSubtitleRequestId;
    BOOL currentRequest = _pendingSubtitleGeneration == _viewGeneration &&
        [_pendingSubtitleSessionId isEqualToString:_sessionId];
#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
    currentRequest = currentRequest && requestId.length && _pendingSubtitleIntent == _subtitleIntentRevision;
    _subtitleDocumentPicker = nil;
    [self cancelPendingExternalSubtitlePicker];
#else
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    _pendingSubtitleRequestId = nil;
    _pendingSubtitleSessionId = nil;
    _pendingSubtitleGeneration = 0;
#endif
    if (currentRequest) {
      _activeControlType = @"externalSubtitlePick";
      [self emitControlEvent:@"controlFailed" requestId:requestId value:nil error:@"已取消选择字幕文件"];
    }
    return;
  }
  if ((_documentPickerPurpose == OrvexDocumentPickerPurposeSubtitleFont ||
       _documentPickerPurpose == OrvexDocumentPickerPurposeDanmakuFile) &&
      controller == _subtitleDocumentPicker) {
    _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
    _subtitleDocumentPicker = nil;
    return;
  }
  _documentPickerPurpose = OrvexDocumentPickerPurposeNone;
  _isImporting = NO;
  OrvexTestDiagnostic(@"video_picker_cancelled");
  // Cancelling the picker leaves the current playback session unchanged.
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController
{
  if (_subtitleDocumentPicker != nil &&
      presentationController.presentedViewController == _subtitleDocumentPicker) {
    [self documentPickerWasCancelled:_subtitleDocumentPicker];
  }
}

- (void)pickCustomSubtitleFont
{
  UIViewController *presenter = [self topViewController];
  if (!presenter || presenter.presentedViewController != nil) return;
  NSMutableArray<UTType *> *types = [NSMutableArray new];
  for (NSString *ext in @[@"ttf", @"otf", @"ttc"]) {
    UTType *t = [UTType typeWithFilenameExtension:ext];
    if (t) [types addObject:t];
  }
  if (types.count == 0) [types addObject:UTTypeFont];
  UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
  picker.delegate = self;
  picker.allowsMultipleSelection = NO;
  _documentPickerPurpose = OrvexDocumentPickerPurposeSubtitleFont;
  _subtitleDocumentPicker = picker;
  [presenter presentViewController:picker animated:YES completion:nil];
}

- (void)importCustomSubtitleFontAtURL:(NSURL *)url
{
  if (!url || !url.isFileURL) return;
  NSURL *dir = OrvexSubtitleCustomFontsDirectory();
  if (!dir) return;
  NSString *safeName = [self safeFileNameFromURL:url];
  NSString *ext = url.pathExtension.lowercaseString;
  NSString *sanitized = OrvexSubtitleSanitizedFontFileName(safeName);
  if (sanitized.length == 0) {
    NSString *safeExt = [@[@"ttf", @"otf", @"ttc"] containsObject:ext] ? ext : @"ttf";
    sanitized = [NSString stringWithFormat:@"font.%@", safeExt];
  }
  NSURL *dest = [dir URLByAppendingPathComponent:sanitized isDirectory:NO];
  NSFileManager *fm = NSFileManager.defaultManager;
  BOOL access = [url startAccessingSecurityScopedResource];
  NSNumber *isRegular = nil;
  NSNumber *fileSize = nil;
  [url getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:nil];
  [url getResourceValue:&fileSize forKey:NSURLFileSizeKey error:nil];
  long long sizeBytes = fileSize ? fileSize.longLongValue : 0;
  if (!isRegular.boolValue || sizeBytes <= 0 || sizeBytes > 64LL * 1024LL * 1024LL) {
    if (access) [url stopAccessingSecurityScopedResource];
    return;
  }
  NSString *safeExt = [@[@"ttf", @"otf", @"ttc"] containsObject:ext] ? ext : @"ttf";
  NSURL *stagingURL = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@".font-stage-%@.%@", NSUUID.UUID.UUIDString.lowercaseString, safeExt]
                                           isDirectory:NO];
  NSError *copyErr = nil;
  [fm copyItemAtURL:url toURL:stagingURL error:&copyErr];
  if (access) [url stopAccessingSecurityScopedResource];
  if (copyErr != nil) {
    [fm removeItemAtURL:stagingURL error:nil];
    return;
  }
  CFErrorRef validateError = NULL;
  BOOL validated = CTFontManagerRegisterFontsForURL((__bridge CFURLRef)stagingURL, kCTFontManagerScopeProcess, &validateError);
  if (validateError != NULL) CFRelease(validateError);
  if (!validated) {
    [fm removeItemAtURL:stagingURL error:nil];
    return;
  }
  CTFontManagerUnregisterFontsForURL((__bridge CFURLRef)stagingURL, kCTFontManagerScopeProcess, NULL);
  CTFontManagerUnregisterFontsForURL((__bridge CFURLRef)dest, kCTFontManagerScopeProcess, NULL);
  NSError *replaceErr = nil;
  [fm replaceItemAtURL:dest
         withItemAtURL:stagingURL
        backupItemName:nil
               options:NSFileManagerItemReplacementUsingNewMetadataOnly
      resultingItemURL:nil
                 error:&replaceErr];
  if (replaceErr != nil) {
    [fm removeItemAtURL:stagingURL error:nil];
    CTFontManagerRegisterFontsForURL((__bridge CFURLRef)dest, kCTFontManagerScopeProcess, NULL);
    return;
  }
  [dest setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
  CFErrorRef regError = NULL;
  BOOL registered = CTFontManagerRegisterFontsForURL((__bridge CFURLRef)dest, kCTFontManagerScopeProcess, &regError);
  if (regError != NULL) CFRelease(regError);
  if (!registered) {
    return;
  }
  NSString *family = OrvexSubtitleFontFamilyForFileURL(dest);
  OrvexSubtitleStyleSaveFont(family, dest.path);
  [self applyLiveStyleOptionsToCurrentMedia];
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self renderSubtitlePanel];
  }
}

- (void)deleteCustomSubtitleFontAtPath:(NSString *)path
{
  NSString *resolved = OrvexSubtitleResolveFontPath(path);
  if (resolved.length == 0) return;
  NSURL *targetURL = [NSURL fileURLWithPath:resolved];
  CTFontManagerUnregisterFontsForURL((__bridge CFURLRef)targetURL, kCTFontManagerScopeProcess, NULL);
  [NSFileManager.defaultManager removeItemAtPath:resolved error:nil];
  if ([OrvexSubtitleStyleLoadFontPath() isEqualToString:resolved]) {
    OrvexSubtitleStyleSaveFont(nil, nil);
    [self applyLiveStyleOptionsToCurrentMedia];
  }
  if ([_controlPopoverKind isEqualToString:@"subtitlePanel"]) {
    [self renderSubtitlePanel];
  }
}

@end
