#import "OrvexModernProductionMediaParse.h"
#include <cstdio>
#include <cstdlib>

static unsigned assertions;
#define CHECK(v) do { ++assertions; if (!(v)) { std::fprintf(stderr, "line %d: %s\n", __LINE__, #v); std::abort(); } } while (0)
static VLCMediaParser *latest;
static VLCMedia *queued;
static BOOL reject;
static unsigned cancellations;
@implementation VLCMedia
@end
@implementation VLCLibrary
+ (instancetype)sharedLibrary { return [self new]; }
@end
@implementation VLCMediaParser
- (instancetype)initWithLibrary:(VLCLibrary *)library timeout:(int)timeout {
    CHECK(library && timeout == 10000);
    self = [super init];
    latest = self;
    return self;
}
- (int)queueMedia:(VLCMedia *)media options:(VLCMediaParsingOptions)options {
    CHECK(options == VLCMediaParse);
    queued = media;
    return reject ? -1 : 0;
}
- (void)cancelParsingForMedia:(VLCMedia *)media {
    CHECK(media == queued);
    ++cancellations;
}
@end

static void drain()
{
    __block BOOL done = NO;
    dispatch_async(dispatch_get_main_queue(), ^{ done = YES; });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2];
    do { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.005]]; }
    while (!done && [deadline timeIntervalSinceNow] > 0);
    CHECK(done);
}

int main()
{
    @autoreleasepool {
        OrvexModernProductionMediaParse *lane = [OrvexModernProductionMediaParse new];
        VLCMedia *a = [VLCMedia new];
        a.url = [NSURL fileURLWithPath:@"/not-opened-A"];
        VLCMedia *b = [VLCMedia new];
        b.url = [NSURL fileURLWithPath:@"/not-opened-B"];
        VLCMedia *network = [VLCMedia new];
        network.url = [NSURL URLWithString:@"https://example.invalid/no"];
        __block unsigned completions = 0;
        __block VLCMediaParsedStatus last = VLCMediaParsedStatusNone;
        OrvexModernParsedResult result = ^(VLCMedia *media, VLCMediaParsedStatus status) {
            CHECK(media == a);
            ++completions;
            last = status;
        };
        CHECK(![lane startLocalParse:network scope:nil result:result]);
        reject = YES;
        CHECK(![lane startLocalParse:a scope:nil result:result]);
        CHECK(completions == 0 && ![lane hasCompletedParseForMedia:a]);
        reject = NO;
        __weak NSObject *weakScope;
        @autoreleasepool {
            NSObject *scope = [NSObject new];
            weakScope = scope;
            CHECK([lane startLocalParse:a scope:scope result:result]);
        }
        id<VLCMediaParserDelegate> oldRelay = latest.delegate;
        CHECK(weakScope != nil);
        CHECK(![lane startLocalParse:a scope:nil result:result]);
        [oldRelay mediaFinishedParsing:b withStatus:VLCMediaParsedStatusDone];
        [oldRelay mediaFinishedParsing:a withStatus:VLCMediaParsedStatusPending];
        drain();
        CHECK(completions == 0 && ![lane hasCompletedParseForMedia:a]);
        [lane cancelPendingParse];
        [lane cancelPendingParse];
        CHECK(cancellations == 1 && ![lane startLocalParse:a scope:nil result:result]);
        [oldRelay mediaFinishedParsing:a withStatus:VLCMediaParsedStatusDone];
        drain();
        CHECK(completions == 1 && last == VLCMediaParsedStatusCancelled && ![lane hasCompletedParseForMedia:a]);
        CHECK(weakScope != nil); // Wrapper can own the parser independently of the lane.
        CHECK([lane startLocalParse:a scope:nil result:result]);
        [oldRelay mediaFinishedParsing:a withStatus:VLCMediaParsedStatusDone];
        [latest.delegate mediaFinishedParsing:a withStatus:VLCMediaParsedStatusFailed];
        drain();
        CHECK(completions == 2 && last == VLCMediaParsedStatusFailed && ![lane hasCompletedParseForMedia:a]);
        CHECK([lane startLocalParse:a scope:nil result:result]);
        [latest.delegate mediaFinishedParsing:a withStatus:VLCMediaParsedStatusDone];
        drain();
        CHECK(completions == 3 && last == VLCMediaParsedStatusDone);
        CHECK([lane hasCompletedParseForMedia:a] && ![lane hasCompletedParseForMedia:b]);
        CHECK(![lane startLocalParse:a scope:nil result:result]);
        CHECK([lane startLocalParse:b scope:nil result:result]);
        [latest.delegate mediaFinishedParsing:b withStatus:VLCMediaParsedStatusDone];
        [lane retire];
        drain();
        CHECK(cancellations == 2 && completions == 3);
        CHECK(![lane hasCompletedParseForMedia:a] && ![lane startLocalParse:a scope:nil result:result]);
        latest = nil;
        queued = nil;
        std::printf("%u modern production parser host checks passed\n", assertions);
    }
}
