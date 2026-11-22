#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>
#import "OrvexFixedCompositor.h"
// LOCAL SHADOW ONLY. CV/vout tags can have been defaulted by VLC; no claim that
// the stream explicitly declared Rec.709. No NV12 admission in FixedCompositor.
@interface OrvexEffective709Bridge:NSObject
- (instancetype)initWithWidth:(size_t)width height:(size_t)height software:(BOOL)software;
- (CVPixelBufferRef)copySRGBFor420v:(CVPixelBufferRef)input status:(OrvexComposeStatus *)status CF_RETURNS_RETAINED;
@end
