// Candidate-private local parse bridge; never built by the stable target.
#import <Foundation/Foundation.h>
#import <VLCKit/VLCKit.h>

typedef void (^OrvexModernParsedResult)(VLCMedia *, VLCMediaParsedStatus);
@interface OrvexModernProductionMediaParse : NSObject
- (BOOL)startLocalParse:(VLCMedia *)media scope:(id)scope result:(OrvexModernParsedResult)result;
- (BOOL)hasCompletedParseForMedia:(VLCMedia *)media;
- (void)cancelPendingParse; // No replacement on the same media until the callback drains.
- (void)retire; // No further result is forwarded to the host.
@end
