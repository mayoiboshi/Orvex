#if ORVEX_TEST_DIAGNOSTICS
#import "OrvexGlassTrace.h"

static NSMutableArray<NSDictionary *> *OrvexGlassTraceRecords;
static unsigned long long OrvexGlassTraceSequence;

void OrvexGlassTraceAppend(NSDictionary *state, OrvexGlassTraceRole role, OrvexGlassTraceEvent event)
{
  if (!NSThread.isMainThread || role < OrvexGlassTraceReturn || role > OrvexGlassTraceFilter) return;
  if (OrvexGlassTraceRecords == nil) OrvexGlassTraceRecords = [NSMutableArray new];
  NSMutableDictionary *record = [state mutableCopy];
  record[@"sequence"] = @(++OrvexGlassTraceSequence);
  record[@"role"] = @(role);
  record[@"event"] = @(event);
  if (OrvexGlassTraceRecords.count >= 128) [OrvexGlassTraceRecords removeObjectAtIndex:0];
  [OrvexGlassTraceRecords addObject:[record copy]];
}

// One worker drains only the latest immutable snapshot. The queue cannot build
// an unbounded backlog of full snapshots; no timer, polling, telemetry or logs.
void OrvexGlassTraceFlush(void)
{
  if (!NSThread.isMainThread || OrvexGlassTraceRecords.count == 0) return;
  static dispatch_queue_t queue;
  static NSLock *lock;
  static NSArray *pending;
  static BOOL writing;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    queue = dispatch_queue_create("dev.orvex.glass-trace", DISPATCH_QUEUE_SERIAL);
    lock = [NSLock new];
  });
  [lock lock];
  pending = [OrvexGlassTraceRecords copy];
  BOOL start = !writing;
  writing = YES;
  [lock unlock];
  if (!start) return;
  dispatch_async(queue, ^{
    for (;;) {
      [lock lock];
      NSArray *snapshot = pending;
      pending = nil;
      if (snapshot == nil) writing = NO;
      [lock unlock];
      if (snapshot == nil) break;
      @autoreleasepool {
        NSData *data = [NSJSONSerialization dataWithJSONObject:@{@"schema": @1, @"build": @49, @"records": snapshot} options:0 error:nil];
        NSURL *cache = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
        if (data != nil && cache != nil) {
          [NSFileManager.defaultManager createDirectoryAtURL:cache withIntermediateDirectories:YES attributes:nil error:nil];
          [data writeToURL:[cache URLByAppendingPathComponent:@"OrvexGlassTrace.json"] options:NSDataWritingAtomic error:nil];
        }
      }
    }
  });
}
#endif
