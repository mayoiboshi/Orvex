#import <Foundation/Foundation.h>
#import <CoreImage/CoreImage.h>
#import <CoreVideo/CoreVideo.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, OrvexComposeStatus) {
 OrvexComposeOK, OrvexComposeUnsupported, OrvexComposePoolBusy, OrvexComposeRenderFailed
};
// Prototype: one fixed-size serial owner; inputs/cues borrowed only during render.
// No VLC, player, AVKit, endpoint, track selection, or presentation side effects.
@interface OrvexFixedCompositor:NSObject
@property(nonatomic,readonly) NSUInteger contextCreations;
@property(nonatomic,readonly) BOOL software;
- (nullable instancetype)initWithWidth:(size_t)width height:(size_t)height software:(BOOL)software;
// +1 output; caller must release. Pool limits outstanding output buffers to 3.
// Currently only explicit sRGB BGRA inputs. Wider formats fail, never guessed.
- (nullable CVPixelBufferRef)copyOutputForInput:(CVPixelBufferRef)input
    regions:(NSArray<CIImage *> *)regions status:(OrvexComposeStatus *)status CF_RETURNS_RETAINED;
@end
// Owned, bounded, premultiplied copy from VLC-style straight ARGB. Rect is top-left
// canvas geometry already validated/mapped by the eventual vout adapter.
FOUNDATION_EXPORT CIImage * _Nullable OrvexOwnedARGBRegion(const uint8_t *bytes,
 size_t byteCount,size_t pitch,size_t rows,size_t xOffset,size_t yOffset,
 size_t width,size_t height,unsigned opacity,CGRect topLeftRect,size_t canvasHeight);
NS_ASSUME_NONNULL_END
