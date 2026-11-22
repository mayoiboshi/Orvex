#import "OrvexModernTrackAdapter.h"
#ifndef ORVEX_TRACK_HOST_TEST
#import <VLCKit/VLCKit.h>
#endif

@implementation OrvexModernTrackAdapter {
  __weak VLCMediaPlayer *_player;
  NSString *_session;
  NSUInteger _generation;
  NSInteger _nextToken;
  NSMutableDictionary<NSString *, NSNumber *> *_tokens;
  BOOL _invalidated;
  BOOL _textOptIn, _textRevoked, _textACK, _textLaunch, _textSeen;
  NSUInteger _textRevision;
  NSString *_textID;
  uint32_t _textCodec;
}
- (instancetype)initWithPlayer:(VLCMediaPlayer *)player session:(NSString *)session generation:(NSUInteger)generation
{
  if ((self = [super init])) {
    _player = player; _session = [session copy]; _generation = generation;
    _tokens = [NSMutableDictionary dictionary]; _nextToken = 1;
  }
  return self;
}
- (NSString *)key:(NSString *)trackId subtitle:(BOOL)subtitle
{ return [NSString stringWithFormat:@"%c:%@", subtitle ? 's' : 'a', trackId]; }
- (NSArray *)rows:(NSArray<VLCMediaPlayerTrack *> *)tracks subtitle:(BOOL)subtitle
{
  NSMutableArray *rows = [NSMutableArray array];
  NSCountedSet *identities = [NSCountedSet new];
  for (VLCMediaPlayerTrack *track in tracks) if (track.trackId.length) [identities addObject:track.trackId];
  for (VLCMediaPlayerTrack *track in tracks) {
    if (track.trackId.length == 0 || [identities countForObject:track.trackId] != 1) continue;
    NSString *key = [self key:track.trackId subtitle:subtitle];
    NSNumber *token = _tokens[key];
    if (!token) { token = @(_nextToken++); _tokens[key] = token; }
    [rows addObject:@{@"id": token, @"name": track.trackName ?: @"", @"selected": @(track.isSelected)}];
  }
  return rows;
}
- (NSDictionary *)snapshot
{
  NSAssert(NSThread.isMainThread, @"Track bridge must run on owner queue");
  VLCMediaPlayer *player = _player;
  return @{@"sessionId": _session, @"generation": @(_generation),
           @"audio": (!_invalidated && player) ? [self rows:player.audioTracks subtitle:NO] : @[],
           @"subtitles": (!_invalidated && player) ? [self rows:player.textTracks subtitle:YES] : @[]};
}
- (BOOL)requestToken:(NSInteger)token subtitle:(BOOL)subtitle session:(NSString *)session generation:(NSUInteger)generation
{
  NSAssert(NSThread.isMainThread, @"Track bridge must run on owner queue");
  VLCMediaPlayer *player = _player;
  if (_invalidated || !player || generation != _generation || ![_session isEqualToString:session]) return NO;
  if (subtitle) [self revokeEmbeddedTextControl];
  if (subtitle && _textLaunch) return NO;
  if (subtitle && token == -1) { [player deselectAllTextTracks]; return YES; }
  if (token <= 0) return NO;
  // Resolve against the CURRENT list, never a retained track or array index.
  NSArray<VLCMediaPlayerTrack *> *tracks = subtitle ? player.textTracks : player.audioTracks;
  VLCMediaPlayerTrack *match = nil;
  for (VLCMediaPlayerTrack *track in tracks) {
    if (!track.trackId.length) continue;
    NSNumber *known = _tokens[[self key:track.trackId subtitle:subtitle]];
    if (known && known.integerValue == token) {
      if (match) return NO; // Ambiguous live identity: mutate neither track.
      match = track;
    }
  }
  if (!match) return NO;
  match.selectedExclusively = YES;
  return YES;
}
// Exact f7 text codec set, not bitmap/unknown subtitle formats.
static BOOL controlTextCodec(uint32_t c)
{
  return c == 0x20617373 || c == 0x74627573 || c == 0x54584554 || c == 0x67337874 || c == 0x74747677;
}
- (void)revokeEmbeddedTextControl
{
  NSAssert(NSThread.isMainThread, @"Track control owner queue");
  if (_textOptIn && !_textRevoked) { _textRevoked=YES; _textRevision++; }
}
- (BOOL)validateTextControl
{
  if (!_textOptIn || _textRevoked || _invalidated || !_player) return NO;
  NSUInteger matches=0, selected=0; BOOL valid=NO, selectedTarget=NO;
  for (VLCMediaPlayerTrack *t in _player.textTracks) {
    if ([t.trackId isEqual:_textID]) { matches++; valid=t.type==VLCMediaTrackTypeText && t.codec==_textCodec; }
    if (t.isSelected) { selected++; selectedTarget=[t.trackId isEqual:_textID] && t.codec==_textCodec; }
  }
  if (_textLaunch && _player.textTracks.count && (_player.textTracks.count!=1 || matches!=1)) { [self revokeEmbeddedTextControl]; return NO; }
  if (_textLaunch && matches==0 && !_textSeen && !_textACK && selected==0) return NO;
  if (matches==1) _textSeen=YES;
  if (matches!=1 || !valid || selected>1 || (selected==1 && !selectedTarget) || (_textACK && selected!=1)) {
    [self revokeEmbeddedTextControl]; return NO;
  }
  return _textACK && selected==1 && selectedTarget;
}
#if ORVEX_ASS_PIPELINE_TRACE
- (NSDictionary *)assFixtureTraceTrackSnapshot {
 NSAssert(NSThread.isMainThread,@"Track diagnostics owner");
 if(!_textLaunch || _invalidated || !_player)return @{};
 NSUInteger listed=0, matching=0, selected=0;
 for(VLCMediaPlayerTrack *t in _player.textTracks){
  listed=MIN(listed+1,255u);
  if(t.type!=VLCMediaTrackTypeText || t.codec!=0x20617373 || ![t.trackId isEqual:_textID])continue;
  matching=MIN(matching+1,255u);
  if(t.isSelected)selected=MIN(selected+1,255u);
 }
 return @{@"listed":@(listed),@"matching":@(matching),@"selected":@(selected),@"ack":@(_textACK)};
}
#endif
- (BOOL)isASSFixtureLaunch { return _textLaunch; }
- (BOOL)armASSFixtureLaunch
{
  NSAssert(NSThread.isMainThread,@"Track control owner queue");
  if (_invalidated || !_player || _textOptIn || _player.textTracks.count) return NO;
  _textOptIn=YES;_textLaunch=YES;_textRevision=1;_textID=@"spu/3";_textCodec=0x20617373;
  return YES;
}
- (BOOL)requestEmbeddedTextOnce:(NSInteger)token session:(NSString *)session generation:(NSUInteger)generation
{
  NSAssert(NSThread.isMainThread, @"Track control owner queue");
  if (_textOptIn || _invalidated || !_player || ![_session isEqual:session] || generation!=_generation || token<=0) return NO;
  VLCMediaPlayerTrack *target=nil;
  for (VLCMediaPlayerTrack *t in _player.textTracks) {
    if (t.isSelected) return NO;
    NSNumber *known=_tokens[[self key:t.trackId ?: @"" subtitle:YES]];
    if (known && known.integerValue==token) { if(target)return NO; target=t; }
  }
  if (!target || target.type!=VLCMediaTrackTypeText || !controlTextCodec(target.codec)) return NO;
  _textOptIn=YES; _textRevision=1; _textID=[target.trackId copy]; _textCodec=target.codec;
  // Install identity BEFORE the potentially reentrant engine request.
  target.selectedExclusively=YES;
  return YES;
}
- (void)observeTextSelectionACK:(NSString *)selectedId
{
  NSAssert(NSThread.isMainThread, @"Track control owner queue");
  if (!_textOptIn || _textRevoked) return;
  if (![selectedId isEqual:_textID]) { [self revokeEmbeddedTextControl]; return; }
  _textACK=YES;
  [self validateTextControl];
}
- (void)observeTextTrackMutation:(NSString *)removedId
{
  NSAssert(NSThread.isMainThread, @"Track control owner queue");
  if (_textOptIn && [removedId isEqual:_textID]) [self revokeEmbeddedTextControl];
  [self validateTextControl];
}
- (NSDictionary *)embeddedTextControlSnapshot
{
  NSAssert(NSThread.isMainThread, @"Track control owner queue");
  BOOL applied=[self validateTextControl];
  return @{@"optedIn":@(_textOptIn), @"revision":@(_textRevision), @"revoked":@(_textRevoked),
    @"acknowledged":@(applied), @"rendererReady":@NO, @"trackID":_textID ?: @"", @"codec":@(_textCodec)};
}
- (void)invalidate
{
  NSAssert(NSThread.isMainThread, @"Track bridge must run on owner queue");
  [self revokeEmbeddedTextControl];
  _invalidated = YES; _player = nil; [_tokens removeAllObjects];
}
@end
