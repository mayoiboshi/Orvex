#import "OrvexCanonicalASSSeek.h"
#if ORVEX_ASS_RENDERER_SEEK_MATCH
#import <VLCKit/VLCKit.h>
#include <algorithm>
#include <climits>

@interface VLCMediaPlayer (OrvexCanonicalASSReceipt)
- (nullable id)orvexPendingTrackedSeekToMilliseconds:(int64_t)target expectedMedia:(VLCMedia *)media;
@end

@interface OrvexCanonicalASSSeek ()
@property(atomic,readwrite,getter=isRetired) BOOL retired;
@property(atomic,readwrite,getter=isCommandRevoked) BOOL commandRevoked;
@property(atomic,strong,nullable) id<OrvexPendingASSSeekReceipt> receipt;
@end

@implementation OrvexCanonicalASSSeek {
  __weak VLCMediaPlayer *_player;
  __weak VLCMedia *_media;
  NSString *_session;
  NSUInteger _generation, _command;
  BOOL (^_exactMain)(void);
  dispatch_block_t _clear;
#if ORVEX_CANONICAL_ASS_COLD_STAGING
  dispatch_block_t _coldWithdrawalNotification;
  BOOL (^_coldActiveBindingOnMain)(void);
#endif
  BOOL (^_activeBindingOnMain)(void);
}
- (instancetype)initWithPlayer:(VLCMediaPlayer *)player media:(VLCMedia *)media
                       session:(NSString *)session generation:(NSUInteger)generation
                     exactMain:(BOOL (^)(void))exactMain
{
  if (!NSThread.isMainThread || !player || !media || player.media != media ||
      !session.length || !generation || !exactMain || !exactMain()) return nil;
  if ((self = [super init])) {
    _player = player; _media = media; _session = [session copy];
    _generation = generation; _exactMain = [exactMain copy];
  }
  return self;
}
- (BOOL)ownsOnMain
{
  VLCMediaPlayer *player = _player;
  VLCMedia *media = _media;
  return NSThread.isMainThread && !self.isRetired && player && media &&
      player.media == media && _exactMain && _exactMain();
}
- (BOOL)ownsPlayerOnMain:(VLCMediaPlayer *)player
{
  return [self ownsOnMain] && player == _player;
}
#if ORVEX_CANONICAL_ASS_COLD_STAGING
- (BOOL)installColdWithdrawalNotification:(dispatch_block_t)withdraw
                     activeBindingOnMain:(BOOL (^)(void))activeBinding
{
  if (!withdraw || !activeBinding || _coldWithdrawalNotification || ![self ownsOnMain]) return NO;
  _coldWithdrawalNotification = [withdraw copy];
  _coldActiveBindingOnMain = [activeBinding copy];
  return YES;
}
#endif
- (BOOL)installDiscontinuity:(dispatch_block_t)clear activeBindingOnMain:(BOOL (^)(void))activeBinding
{
  if (self.isCommandRevoked || !clear || !activeBinding || ![self ownsOnMain] || _clear) return NO;
  _clear = [clear copy];
  _activeBindingOnMain = [activeBinding copy];
  return YES;
}
- (OrvexCanonicalASSSeekResult)seekToMilliseconds:(int64_t)target
                                    allowOrdinaryFallback:(BOOL)allowOrdinaryFallback
{
  if (![self ownsOnMain]) return OrvexCanonicalASSSeekRejected;
  VLCMediaPlayer *player = _player;
  VLCMedia *media = _media;
  if (!player.isSeekable || target < 0 || target > INT_MAX) return OrvexCanonicalASSSeekRejected;
  const int64_t duration = media.length.value.longLongValue;
  if (duration > 0) target = std::min(target, duration);
  const NSUInteger command = ++_command;
  BOOL wasPiPActive = _activeBindingOnMain && _activeBindingOnMain();
#if ORVEX_CANONICAL_ASS_COLD_STAGING
  wasPiPActive = wasPiPActive || (_coldActiveBindingOnMain && _coldActiveBindingOnMain());
#endif
  self.receipt = nil;
  self.commandRevoked = YES;
#if ORVEX_CANONICAL_ASS_COLD_STAGING
  if (_coldWithdrawalNotification) _coldWithdrawalNotification();
  if (command != _command || ![self ownsOnMain]) return OrvexCanonicalASSSeekRejected;
#endif
  if (_clear) _clear();
  if (command != _command || ![self ownsOnMain]) return OrvexCanonicalASSSeekRejected;

  id raw = [player respondsToSelector:@selector(orvexPendingTrackedSeekToMilliseconds:expectedMedia:)]
      ? [player orvexPendingTrackedSeekToMilliseconds:target expectedMedia:media] : nil;
  if (command != _command || ![self ownsOnMain]) return OrvexCanonicalASSSeekRejected;
  if ([raw conformsToProtocol:@protocol(OrvexPendingASSSeekReceipt)]) {
    self.receipt = raw;
    return OrvexCanonicalASSSeekTracked;
  }
  // A wrong non-null object could still mean the command was queued. Never
  // double-submit. With nil only, the canonical ordinary route may stay usable;
  // it still grants no frame, and an active-PiP caller never opts into it.
  if (raw || !allowOrdinaryFallback || wasPiPActive || (_activeBindingOnMain && _activeBindingOnMain())) return OrvexCanonicalASSSeekRejected;
#if ORVEX_CANONICAL_ASS_COLD_STAGING
  if (_coldActiveBindingOnMain && _coldActiveBindingOnMain()) return OrvexCanonicalASSSeekRejected;
#endif
  if (command != _command || ![self ownsOnMain]) return OrvexCanonicalASSSeekRejected;
  player.time = [VLCTime timeWithNumber:@(target)];
  return OrvexCanonicalASSSeekOrdinaryOnly;
}
- (OrvexPendingASSSeekSupplier)supplierForSession:(NSString *)session
                                       generation:(NSUInteger)generation
{
  if (!generation || generation != _generation || ![_session isEqualToString:session] ||
      self.isRetired) return nil;
  __weak OrvexCanonicalASSSeek *weakOwner = self;
  return ^id<OrvexPendingASSSeekReceipt>{
    OrvexCanonicalASSSeek *owner = weakOwner;
    if (!owner || owner.isRetired || !owner.isCommandRevoked) return nil;
    id<OrvexPendingASSSeekReceipt> receipt = owner.receipt;
    return !owner.isRetired && receipt == owner.receipt ? receipt : nil;
  };
}
- (void)retire
{
  if (!NSThread.isMainThread || self.isRetired) return;
  self.retired = YES;
  ++_command;
  self.commandRevoked = YES;
  self.receipt = nil;
#if ORVEX_CANONICAL_ASS_COLD_STAGING
  dispatch_block_t withdraw = _coldWithdrawalNotification;
  _coldWithdrawalNotification = nil;
  _coldActiveBindingOnMain = nil;
  if (withdraw) withdraw();
#endif
  dispatch_block_t clear = _clear;
  _clear = nil;
  _activeBindingOnMain = nil;
  if (clear) clear();
  _exactMain = nil;
}
@end
#endif
