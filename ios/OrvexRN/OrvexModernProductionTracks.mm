#import "OrvexModernProductionTracks.h"
#ifndef ORVEX_PRODUCTION_TRACKS_HOST
#import <VLCKit/VLCKit.h>
#endif
#include <climits>
#include <cstring>
#import <CommonCrypto/CommonDigest.h>

@implementation OrvexModernProductionTracks {
  __weak VLCMediaPlayer *_player;
  __weak VLCMedia *_media;
  NSString *_session;
  NSUInteger _generation;
  NSUInteger _nextToken;
  BOOL _invalidated;
  NSMutableDictionary<NSString *, NSNumber *> *_audioTokens;
  NSMutableDictionary<NSString *, NSNumber *> *_subtitleTokens;
}
- (instancetype)initWithPlayer:(VLCMediaPlayer *)player media:(VLCMedia *)media
                        session:(NSString *)session generation:(NSUInteger)generation
{
  if (!NSThread.isMainThread || !player || !media || player.media != media || !session.length || !generation)
    return nil;
  if ((self = [super init])) {
    _player = player;
    _media = media;
    _session = [session copy];
    _generation = generation;
    _nextToken = 1;
    _audioTokens = [NSMutableDictionary dictionary];
    _subtitleTokens = [NSMutableDictionary dictionary];
  }
  return self;
}
- (VLCMediaPlayer *)currentPlayer
{
  if (!NSThread.isMainThread || _invalidated) return nil;
  VLCMediaPlayer *player = _player;
  VLCMedia *media = _media;
  if (player && media && player.media == media) return player;
  [self invalidate];
  return nil;
}
- (BOOL)isOwnedByPlayer:(VLCMediaPlayer *)player media:(VLCMedia *)media
                session:(NSString *)session generation:(NSUInteger)generation
{
  return player && media && [self currentPlayer] == player && _media == media &&
      _generation == generation && [_session isEqualToString:session];
}
// Snapshot one actual VLC list. Ambiguous IDs lose their tokens; they are not
// selectable and a later unambiguous occurrence receives a new token.
- (NSDictionary<NSNumber *, VLCMediaPlayerTrack *> *)currentRows:(BOOL)subtitles
                    player:(VLCMediaPlayer *)player order:(NSMutableArray<NSNumber *> *)order
                     tracks:(NSArray<VLCMediaPlayerTrack *> **)observed
{
  NSArray<VLCMediaPlayerTrack *> *tracks = subtitles ? player.textTracks : player.audioTracks;
  if (observed) *observed = tracks;
  VLCMediaTrackType type = subtitles ? VLCMediaTrackTypeText : VLCMediaTrackTypeAudio;
  NSCountedSet<NSString *> *ids = [NSCountedSet new];
  for (VLCMediaPlayerTrack *track in tracks)
    if (track.trackId.length) [ids addObject:track.trackId]; // Wrong-type duplicates are also ambiguous.
  NSMutableDictionary<NSString *, NSNumber *> *tokens = subtitles ? _subtitleTokens : _audioTokens;
  NSMutableSet<NSString *> *valid = [NSMutableSet set];
  NSMutableDictionary<NSNumber *, VLCMediaPlayerTrack *> *rows = [NSMutableDictionary dictionary];
  for (VLCMediaPlayerTrack *track in tracks) {
    NSString *identity = track.trackId;
    if (track.type != type || !identity.length || [ids countForObject:identity] != 1) continue;
    [valid addObject:identity];
    NSNumber *token = tokens[identity];
    if (!token && _nextToken <= INT_MAX) {
      token = @(_nextToken++);
      tokens[identity] = token;
    }
    if (!token) continue;
    rows[token] = track;
    [order addObject:token];
  }
  for (NSString *identity in tokens.allKeys)
    if (![valid containsObject:identity]) [tokens removeObjectForKey:identity];
  return rows;
}
- (NSArray<NSDictionary *> *)rowsForSubtitles:(BOOL)subtitles
{
  VLCMediaPlayer *player = [self currentPlayer];
  if (!player) return @[];
  NSMutableArray<NSNumber *> *order = [NSMutableArray array];
  NSDictionary *rows = [self currentRows:subtitles player:player order:order tracks:NULL];
  NSMutableArray *result = [NSMutableArray array];
  for (NSNumber *token in order) {
    VLCMediaPlayerTrack *track = rows[token];
    [result addObject:@{@"id":token, @"name":track.trackName ?: @"", @"selected":@(track.isSelected)}];
  }
  return [self currentPlayer] == player ? [result copy] : @[];
}
// Caller guarantees the exact media parse finished and no sidecar admission
// before this read. Never assume live list order or use names as identity.
static NSDictionary *OrvexModernSubtitleDescriptor(VLCMediaTrack *track)
{
  return @{@"codec": @(track.codec), @"language": track.language ?: @"",
           @"description": track.trackDescription ?: @"", @"encoding": track.text.encoding ?: @""};
}

- (NSArray<NSDictionary *> *)intrinsicSubtitleRowsAfterLocalParse
{
  VLCMediaPlayer *player = [self currentPlayer];
  VLCMedia *media = _media;
  if (!player || !media) return nil;
  NSArray<VLCMediaTrack *> *parsed = media.tracksInformation;
  if (!parsed.count) return nil;
  NSMutableArray<VLCMediaTrack *> *intrinsic = [NSMutableArray array];
  NSMutableSet<NSNumber *> *parsedIDs = [NSMutableSet set];
  for (VLCMediaTrack *track in parsed) {
    if (track.type != VLCMediaTrackTypeText) continue;
    NSNumber *identifier = @(track.identifier);
    if (track.identifier < 0 || [parsedIDs containsObject:identifier]) return nil;
    [parsedIDs addObject:identifier];
    [intrinsic addObject:track];
  }

  NSArray *allLive = nil;
  NSDictionary<NSNumber *, VLCMediaPlayerTrack *> *live =
      [self currentRows:YES player:player order:nil tracks:&allLive];
  if ([self currentPlayer] != player || !allLive || allLive.count != intrinsic.count ||
      live.count != allLive.count) return nil;

  // The modern wrapper returns an empty array even before elementary streams
  // exist. Do not unlock external actions on that answer without live A/V.
  if (!intrinsic.count && !player.audioTracks.count && !player.videoTracks.count) return nil;

  NSMutableDictionary<NSNumber *, NSNumber *> *tokensByID = [NSMutableDictionary dictionary];
  for (NSNumber *token in live) {
    VLCMediaPlayerTrack *track = live[token];
    NSNumber *identifier = @(track.identifier);
    if (track.identifier < 0 || tokensByID[identifier]) return nil;
    tokensByID[identifier] = token;
  }

  NSMutableArray *rows = [NSMutableArray array];
  for (VLCMediaTrack *track in intrinsic) {
    NSNumber *token = tokensByID[@(track.identifier)];
    VLCMediaPlayerTrack *candidate = token ? live[token] : nil;
    NSDictionary *descriptor = OrvexModernSubtitleDescriptor(track);
    // The wrapper's parsed and live typed objects take identifier and codec
    // metadata from their real ES format. Both must agree; the numeric format
    // identifier is not a Fabric token and is never selected or persisted.
    if (!candidate || ![descriptor isEqual:OrvexModernSubtitleDescriptor(candidate)]) return nil;
    [rows addObject:@{@"id": token, @"name": candidate.trackName.length ? candidate.trackName : @"内置字幕",
                      @"descriptor": descriptor}];
  }
  return [self currentPlayer] == player ? [rows copy] : nil;
}

- (NSNumber *)observedSelectionForSubtitles:(BOOL)subtitles
{
  VLCMediaPlayer *player = [self currentPlayer];
  if (!player) return nil;
  NSArray *tracks = nil;
  NSDictionary *rows = [self currentRows:subtitles player:player order:nil tracks:&tracks];
  if (!tracks || [self currentPlayer] != player) return nil;
  VLCMediaPlayerTrack *selected = nil;
  for (VLCMediaPlayerTrack *track in tracks) {
    if (!track.isSelected) continue;
    if (selected) return nil;
    selected = track;
  }
  if (!selected) return @(-1);
  for (NSNumber *token in rows)
    if (rows[token] == selected) return token;
  return nil;
}
// Private pinned VLC contract, not a user/file authorization identifier. The
// wrapper forwards absoluteString verbatim; input.c hashes the full slave URI
// and es_out.c appends the typed SPU path. No filename or new-row guessing.
static NSString *OrvexPrivateSlaveSubtitlePrefix(NSURL *url)
{
  const char *uri = url.isFileURL ? url.absoluteString.UTF8String : NULL;
  const size_t length = uri != NULL ? strlen(uri) : 0;
  if (!length || length > UINT_MAX) return nil;
  unsigned char digest[CC_MD5_DIGEST_LENGTH];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  CC_MD5(uri, (CC_LONG)length, digest);
#pragma clang diagnostic pop
  NSMutableString *prefix = [NSMutableString new];
  for (unsigned char byte : digest) [prefix appendFormat:@"%02x", (unsigned int)byte];
  [prefix appendString:@"/spu/"];
  return prefix;
}

- (NSNumber *)verifiedSubtitleTokenForCopiedURL:(NSURL *)url
{
  VLCMediaPlayer *player = [self currentPlayer];
  NSString *prefix = OrvexPrivateSlaveSubtitlePrefix(url);
  if (!player || !prefix) return nil;
  NSArray<VLCMediaPlayerTrack *> *raw = nil;
  NSDictionary<NSNumber *, VLCMediaPlayerTrack *> *rows =
      [self currentRows:YES player:player order:nil tracks:&raw];
  VLCMediaPlayerTrack *one = nil;
  for (VLCMediaPlayerTrack *track in raw) {
    if (![track.trackId hasPrefix:prefix]) continue;
    if (one || track.type != VLCMediaTrackTypeText) return nil;
    NSString *tail = [track.trackId substringFromIndex:prefix.length];
    if ([tail hasPrefix:@"auto/"]) tail = [tail substringFromIndex:5];
    if (tail.length == 0 || tail.length > 10) return nil;
    for (NSUInteger i = 0; i < tail.length; i++) {
      unichar digit = [tail characterAtIndex:i];
      if (digit < '0' || digit > '9') return nil;
    }
    one = track;
  }
  if (!one || [self currentPlayer] != player) return nil;
  for (NSNumber *token in rows) if (rows[token] == one) return token;
  return nil;
}
- (void)forgetTrackID:(NSString *)trackID subtitles:(BOOL)subtitles
{
  if (![self currentPlayer] || !trackID.length) return;
  [(subtitles ? _subtitleTokens : _audioTokens) removeObjectForKey:trackID];
}
- (BOOL)submitToken:(NSInteger)token subtitles:(BOOL)subtitles
            session:(NSString *)session generation:(NSUInteger)generation
{
  VLCMediaPlayer *player = [self currentPlayer];
  if (!player || generation != _generation || ![_session isEqualToString:session]) return NO;
  if (token == -1) {
    if (subtitles) [player deselectAllTextTracks]; else [player deselectAllAudioTracks];
    return YES;
  }
  if (token <= 0 || token > INT_MAX) return NO;
  // Capture whether this token existed before refreshing the live list.
  // A caller cannot target a new numeric ID by guessing the next token.
  NSDictionary *tokens = subtitles ? _subtitleTokens : _audioTokens;
  if (![tokens.allValues containsObject:@(token)]) return NO;
  VLCMediaPlayerTrack *track = [self currentRows:subtitles player:player order:nil tracks:NULL][@(token)];
  if (!track || [self currentPlayer] != player) return NO;
  track.selectedExclusively = YES;
  return YES;
}
- (NSArray<NSNumber *> *)observedSelectedSubtitleTokens
{
  VLCMediaPlayer *player = [self currentPlayer];
  if (!player) return @[];
  NSDictionary<NSNumber *, VLCMediaPlayerTrack *> *rows =
      [self currentRows:YES player:player order:nil tracks:NULL];
  NSMutableArray<NSNumber *> *selected = [NSMutableArray new];
  NSArray<NSNumber *> *keys = [rows.allKeys sortedArrayUsingSelector:@selector(compare:)];
  for (NSNumber *token in keys) {
    if (rows[token].selected) [selected addObject:token];
  }
  return selected;
}
- (BOOL)submitSubtitleTokens:(NSArray<NSNumber *> *)tokens
                     session:(NSString *)session generation:(NSUInteger)generation
{
  VLCMediaPlayer *player = [self currentPlayer];
  if (!player || generation != _generation || ![_session isEqualToString:session]) return NO;
  NSMutableArray<NSNumber *> *targets = [NSMutableArray new];
  for (NSNumber *item in tokens) {
    NSInteger val = item.integerValue;
    if (val == -1) continue;
    if (val <= 0 || val > INT_MAX) return NO;
    if (![targets containsObject:item]) [targets addObject:item];
  }
  if (targets.count == 0) {
    if ([player respondsToSelector:@selector(deselectAllTextTracks)]) {
      [player deselectAllTextTracks];
      return YES;
    }
    return NO;
  }
  // Capture whether every token existed before refreshing the live list.
  // A caller cannot target a new numeric ID by guessing the next token.
  for (NSNumber *item in targets) {
    if (![_subtitleTokens.allValues containsObject:item]) return NO;
  }
  NSDictionary<NSNumber *, VLCMediaPlayerTrack *> *rows =
      [self currentRows:YES player:player order:nil tracks:NULL];
  if ([self currentPlayer] != player) return NO;
  NSMutableArray<VLCMediaPlayerTrack *> *tracks = [NSMutableArray new];
  for (NSNumber *item in targets) {
    VLCMediaPlayerTrack *track = rows[item];
    if (!track) return NO;
    [tracks addObject:track];
  }
  if (tracks.count == 1) {
    tracks.firstObject.selectedExclusively = YES;
  } else if ([player respondsToSelector:@selector(selectTextTracks:)]) {
    [player selectTextTracks:tracks];
  } else {
    return NO;
  }
  return YES;
}
- (void)invalidate
{
  NSAssert(NSThread.isMainThread, @"Production track ownership is main-thread scoped");
  _invalidated = YES;
  [_audioTokens removeAllObjects];
  [_subtitleTokens removeAllObjects];
  _media = nil;
  _player = nil;
}
@end
