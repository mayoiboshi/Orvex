#import <Foundation/Foundation.h>
// CAPABILITY
@interface StablePlayer : NSObject
@property NSObject *media;
@end
@implementation StablePlayer @end
@interface Probe : NSObject {
@public
  NSString *_sessionId;
  NSUInteger _viewGeneration;
  NSInteger _lastControlRequestId;
  NSString *_activeControlType;
  StablePlayer *_player;
}
@property NSMutableArray *events;
- (void)applyControlCommand:(NSString *)json;
@end
@implementation Probe
- (void)emitControlEvent:(NSString *)type requestId:(NSString *)request value:(NSString *)value error:(NSString *)error {
  [self.events addObject:@{@"type":type, @"request":request, @"control":_activeControlType ?: @"",
                          @"value":value ?: @"", @"error":error ?: @""}];
}
// COMMAND
@end
static int assertions;
static void check(BOOL ok, NSString *message) {
  ++assertions;
  if (!ok) { NSLog(@"FAIL %@", message); exit(1); }
}
static Probe *fixture(void) {
  Probe *p = [Probe new];
  p->_sessionId = @"session-A"; p->_viewGeneration = 7;
  p->_player = [StablePlayer new]; p->_player.media = [NSObject new];
  p.events = [NSMutableArray new]; return p;
}
static NSString *command(NSString *session, NSString *generation, NSString *request) {
  NSData *data = [NSJSONSerialization dataWithJSONObject:
    @{@"sessionId":session, @"generation":generation, @"requestId":request,
      @"type":@"pictureInPicture", @"value":@"start"} options:0 error:nil];
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}
int main(void) { @autoreleasepool {
  NSDictionary *caps = OrvexSystemPiPCapabilities();
  check([caps[@"schemaVersion"] intValue] == 1, @"versioned additive snapshot");
  check([caps[@"available"] isEqual:@NO], @"stable renderer cannot advertise PiP");
  check([caps[@"backend"] isEqual:@"mobilevlckit-3.7.5"], @"report actual stable backend");
  check([caps[@"reason"] isEqual:@"renderer-not-integrated"], @"not unsupported device or permission");
  check([NSJSONSerialization isValidJSONObject:caps], @"existing tracks JSON can carry snapshot");
  dispatch_async(dispatch_get_main_queue(), ^{
    Probe *current = fixture(), *stale = fixture(), *retired = fixture(), *missing = fixture();
    StablePlayer *owner = current->_player; NSObject *media = owner.media;
    [current applyControlCommand:command(@"session-A", @"7", @"1")];
    [current applyControlCommand:command(@"session-A", @"7", @"1")];
    [stale applyControlCommand:command(@"session-B", @"7", @"1")];
    [stale applyControlCommand:command(@"session-A", @"6", @"2")];
    [retired applyControlCommand:command(@"session-A", @"7", @"1")];
    retired->_sessionId = @"session-B"; retired->_viewGeneration = 8;
    missing->_activeControlType = @"seek";
    missing->_player = nil;
    [missing applyControlCommand:command(@"session-A", @"7", @"1")];
    dispatch_async(dispatch_get_main_queue(), ^{
      check(current.events.count == 1, @"exactly one rejection; repeated request ignored");
      NSDictionary *event = current.events.lastObject;
      check([event[@"type"] isEqual:@"controlFailed"], @"never fake controlApplied");
      check([event[@"control"] isEqual:@"pictureInPicture"], @"rejection is correctly attributed");
      check([event[@"error"] isEqual:@"当前播放后端尚未接入系统画中画"], @"use concrete backend reason");
      check(current->_player == owner && owner.media == media, @"same decoder and media preserved");
      check(stale.events.count == 0, @"old session/generation cannot enter boundary");
      check(retired.events.count == 0, @"generation rechecked inside queued command");
      check(missing.events.count == 1 && [missing.events.lastObject[@"type"] isEqual:@"controlFailed"],
            @"missing player cannot advertise success");
      check([missing.events.lastObject[@"control"] isEqual:@"pictureInPicture"],
            @"missing-player rejection never inherits previous control type");
      NSLog(@"PASS %d production-extracted PiP boundary assertions (no decoder/device)", assertions);
      exit(0);
    });
  });
  dispatch_main();
} }
