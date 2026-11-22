#import "OrvexModernProductionTrackCommands.h"
#if ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS
#import "OrvexModernProductionTracks.h"
#ifndef ORVEX_PRODUCTION_TRACKS_HOST
#import <VLCKit/VLCKit.h>
#endif
#import <CoreFoundation/CoreFoundation.h>
#include <climits>

static BOOL OrvexReadTrackCommandNumber(id input, NSUInteger *output)
{
  if (![input isKindOfClass:NSString.class]) return NO;
  NSString *string = input;
  if (!string.length || string.length > 20 || [string characterAtIndex:0] == '0') return NO;
  NSUInteger value = 0;
  for (NSUInteger i = 0; i < string.length; i++) {
    unichar c = [string characterAtIndex:i];
    if (c < '0' || c > '9' || value > (NSUIntegerMax - (c - '0')) / 10) return NO;
    value = value * 10 + c - '0';
  }
  *output = value;
  return YES;
}

static BOOL OrvexReadTrackCommandToken(id input, NSInteger *output)
{
  if (![input isKindOfClass:NSNumber.class] ||
      CFGetTypeID((__bridge CFTypeRef)input) == CFBooleanGetTypeID()) return NO;
  double value = [input doubleValue];
  if (!(value >= -1 && value <= INT_MAX)) return NO;
  NSInteger integer = [input integerValue];
  if (value != integer || !integer) return NO;
  *output = integer;
  return YES;
}

@interface OrvexModernProductionTrackPending : NSObject
@property(copy) NSString *requestID;
@property(copy) NSString *type;
@property BOOL subtitles;
@property NSInteger token;
@property NSTimeInterval deadline;
@property(copy) void (^completion)(NSDictionary<NSString *, NSString *> *);
@end
@implementation OrvexModernProductionTrackPending
@end

@implementation OrvexModernProductionTrackCommands {
  __weak VLCMediaPlayer *_player;
  __weak VLCMedia *_media;
  OrvexModernProductionTracks *_tracks;
  NSString *_session;
  NSString *_mediaID;
  NSUInteger _generation;
  NSUInteger _lastRequest;
  BOOL (^_isCurrent)(void);
  BOOL _invalid;
  BOOL _uncertain;
  OrvexModernProductionTrackPending *_pending;
}

- (instancetype)initWithPlayer:(VLCMediaPlayer *)player media:(VLCMedia *)media
                        session:(NSString *)session mediaID:(NSString *)mediaID generation:(NSUInteger)generation
                          tracks:(OrvexModernProductionTracks *)tracks isCurrent:(BOOL (^)(void))isCurrent
{
  if (!NSThread.isMainThread || !isCurrent || !mediaID.length ||
      ![tracks isOwnedByPlayer:player media:media session:session generation:generation]) return nil;
  if ((self = [super init])) {
    _player = player;
    _media = media;
    _session = [session copy];
    _mediaID = [mediaID copy];
    _generation = generation;
    _isCurrent = [isCurrent copy];
    _tracks = tracks;
  }
  return self;
}

- (BOOL)current
{
  if (!NSThread.isMainThread || _invalid) return NO;
  VLCMediaPlayer *player = _player;
  VLCMedia *media = _media;
  BOOL (^verifyOwner)(void) = _isCurrent;
  if (player && media && player.media == media && verifyOwner && verifyOwner() &&
      !_invalid && player == _player && media == _media && player.media == media &&
      [_tracks isOwnedByPlayer:player media:media session:_session generation:_generation]) return YES;
  [self invalidate];
  return NO;
}

- (BOOL)writesAvailable
{
  return [self current] && !_pending && !_uncertain;
}

- (NSArray<NSDictionary *> *)rowsForSubtitles:(BOOL)subtitles
{
  return [self current] ? [_tracks rowsForSubtitles:subtitles] : @[];
}

- (void)forgetTrackID:(NSString *)trackID subtitles:(BOOL)subtitles
{
  if ([self current]) [_tracks forgetTrackID:trackID subtitles:subtitles];
}

- (NSDictionary<NSString *, NSString *> *)receipt:(NSString *)requestID type:(NSString *)type
                                         applied:(BOOL)applied token:(NSInteger)token error:(NSString *)error
{
  return @{@"type":applied ? @"controlApplied" : @"controlFailed",
           @"sessionId":_session, @"mediaId":_mediaID, @"controlType":type, @"generation":@(_generation).stringValue,
           @"controlRequestId":requestID, @"controlValue":applied ? @(token).stringValue : @"",
           @"controlError":error ?: @""};
}

- (void)finish:(OrvexModernProductionTrackPending *)pending applied:(BOOL)applied
         error:(NSString *)error
{
  if (![self current] || _pending != pending) return;
  _pending = nil;
  pending.completion([self receipt:pending.requestID type:pending.type applied:applied token:pending.token error:error]);
}

- (void)checkLater:(OrvexModernProductionTrackPending *)pending
{
  __weak OrvexModernProductionTrackCommands *weakSelf = self;
  __weak OrvexModernProductionTrackPending *weakPending = pending;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
    OrvexModernProductionTrackPending *expected = weakPending;
    if (expected) [weakSelf check:expected];
  });
}

- (void)check:(OrvexModernProductionTrackPending *)pending
{
  if (![self current] || _pending != pending) return;
  if (NSProcessInfo.processInfo.systemUptime >= pending.deadline) {
    // VLC may still execute the queued mutation after our UI timeout. Do not
    // let a second command accept this uncorrelated late result on this lane.
    _uncertain = YES;
    [self finish:pending applied:NO error:@"VLC 未确认切换轨道，重新打开此视频后可重试"];
    return;
  }
  NSNumber *selection = [_tracks observedSelectionForSubtitles:pending.subtitles];
  if (selection && selection.integerValue == pending.token) {
    [self finish:pending applied:YES error:nil];
    return;
  }
  if (_pending == pending) [self checkLater:pending];
}

- (BOOL)consumeCommand:(NSDictionary *)command defaultToken:(NSNumber *)defaultToken
            completion:(void (^)(NSDictionary<NSString *, NSString *> *))completion
{
  if (![self current] || !completion || ![command isKindOfClass:NSDictionary.class]) return NO;
  NSString *type = command[@"type"];
  BOOL automatic = [@"audioAuto" isEqual:type] || [@"subtitleAuto" isEqual:type];
  BOOL subtitles = [@"subtitleTrack" isEqual:type] || [@"subtitleAuto" isEqual:type];
  if (!automatic && !subtitles && ![@"audioTrack" isEqual:type]) return NO;

  NSUInteger request = 0, generation = 0;
  if (![_session isEqual:command[@"sessionId"]] ||
      !OrvexReadTrackCommandNumber(command[@"generation"], &generation) || _generation != generation ||
      !OrvexReadTrackCommandNumber(command[@"requestId"], &request) || request <= _lastRequest) return NO;
  _lastRequest = request;
  NSString *requestID = [command[@"requestId"] copy];
  NSInteger token = 0;
  if (_pending || _uncertain ||
      !OrvexReadTrackCommandToken(automatic ? defaultToken : command[@"value"], &token) ||
      (automatic && token < 0)) {
    completion([self receipt:requestID type:type applied:NO token:0
                     error:_pending ? @"请等待上一次轨道切换完成" :
                          (_uncertain ? @"请重新打开此视频后重试" : @"无效的轨道")]);
    return YES;
  }

  // Keep one exact pending identity installed across potential synchronous
  // backend re-entrancy. Even an idempotent request is read back later.
  OrvexModernProductionTrackPending *pending = [OrvexModernProductionTrackPending new];
  pending.requestID = requestID;
  pending.type = type;
  pending.subtitles = subtitles;
  pending.token = token;
  pending.deadline = NSProcessInfo.processInfo.systemUptime + 1.2;
  pending.completion = completion;
  _pending = pending;
  NSNumber *before = [_tracks observedSelectionForSubtitles:subtitles];
  if (![self current] || _pending != pending) return YES;
  if ((!before || before.integerValue != token) &&
      ![_tracks submitToken:token subtitles:subtitles session:_session generation:_generation]) {
    [self finish:pending applied:NO error:@"轨道不属于当前媒体"];
    return YES;
  }
  if ([self current] && _pending == pending) [self checkLater:pending];
  return YES;
}

- (void)invalidate
{
  NSAssert(NSThread.isMainThread, @"Production track command ownership is main-thread scoped");
  _invalid = YES;
  _pending = nil;
  _isCurrent = nil;
  _tracks = nil;
  _player = nil;
  _media = nil;
}
@end
#endif
