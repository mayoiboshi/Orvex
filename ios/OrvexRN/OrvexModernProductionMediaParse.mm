#import "OrvexModernProductionMediaParse.h"
#import <objc/runtime.h>

@class OrvexModernParseRelay;
@interface OrvexModernProductionMediaParse ()
- (void)handleParseRelay:(OrvexModernParseRelay *)relay media:(VLCMedia *)media status:(VLCMediaParsedStatus)status;
@end

@interface OrvexModernParseRelay : NSObject <VLCMediaParserDelegate>
@property(nonatomic, weak) OrvexModernProductionMediaParse *owner;
@end

@implementation OrvexModernParseRelay
- (void)mediaFinishedParsing:(VLCMedia *)media withStatus:(VLCMediaParsedStatus)status
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.owner handleParseRelay:self media:media status:status];
    });
}
@end

static char OrvexParseFileScopeKey;

@implementation OrvexModernProductionMediaParse {
    VLCMediaParser *_parser;
    VLCMedia *_pending;
    __weak VLCMedia *_completed;
    OrvexModernParseRelay *_relay;
    OrvexModernParsedResult _result;
    BOOL _cancelling;
    BOOL _retired;
}

- (BOOL)startLocalParse:(VLCMedia *)media scope:(id)scope result:(OrvexModernParsedResult)result
{
    if (!NSThread.isMainThread || _retired || _parser || !media || !result ||
        !media.url.isFileURL || _completed == media) return NO;
    VLCMediaParser *parser = [[VLCMediaParser alloc] initWithLibrary:VLCLibrary.sharedLibrary timeout:10000];
    if (!parser) return NO;
    _completed = nil;
    _parser = parser;
    _pending = media;
    _relay = [OrvexModernParseRelay new];
    _relay.owner = self;
    // The wrapper's event handler can retain a parser past cancellation.
    // Use its actual lifetime, not our request or completion-block lifetime.
    objc_setAssociatedObject(parser, &OrvexParseFileScopeKey, scope, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    _result = [result copy];
    _cancelling = NO;
    parser.delegate = _relay;
    // No interaction, network metadata fetch, playback, or extra on-disk file.
    int error = [parser queueMedia:media options:VLCMediaParse];
    if (error == 0) return YES;
    [self detachParser];
    return NO;
}

- (BOOL)hasCompletedParseForMedia:(VLCMedia *)media
{
    return NSThread.isMainThread && !_retired && media && _completed == media;
}

- (void)detachParser
{
    VLCMediaParser * __block parser = _parser;
    _relay.owner = nil;
    parser.delegate = nil;
    _parser = nil;
    _relay = nil;
    _pending = nil;
    _result = nil;
    _cancelling = NO;
    // Retain security-scoped access through parser cancellation/destruction.
    if (parser) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        parser = nil;
    });
}

- (void)cancelPendingParse
{
    if (!NSThread.isMainThread || _retired || !_parser || _cancelling) return;
    _cancelling = YES;
    [_parser cancelParsingForMedia:_pending];
}

- (void)retire
{
    if (!NSThread.isMainThread || _retired) return;
    [self cancelPendingParse];
    _retired = YES;
    _completed = nil;
    [self detachParser];
}

- (void)handleParseRelay:(OrvexModernParseRelay *)relay media:(VLCMedia *)media status:(VLCMediaParsedStatus)status
{
    if (!NSThread.isMainThread || _retired || !_parser || relay != _relay || !media || media != _pending) return;
    if (status == VLCMediaParsedStatusNone || status == VLCMediaParsedStatusPending) return;
    if (_cancelling) status = VLCMediaParsedStatusCancelled;
    if (status == VLCMediaParsedStatusDone) _completed = media;
    OrvexModernParsedResult result = _result;
    [self detachParser];
    result(media, status);
}
@end
