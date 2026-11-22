#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
enum { AVQueuedSampleBufferRenderingStatusFailed=2 };
@interface UIView:NSObject
@property BOOL hidden;
@property NSUInteger draws;
@property(strong)id lastCue;
- (void)drawSubpicture:(id)cue;
@end
@interface AVSampleBufferDisplayLayer:NSObject
@property NSInteger status;
@property NSUInteger enqueues;
@property(nonatomic)CMSampleBufferRef lastSample;
@property(copy)void(^duringEnqueue)(void);
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample;
@end
@interface AVPictureInPictureControllerContentSource:NSObject
@property(strong)AVSampleBufferDisplayLayer*sampleBufferDisplayLayer;
@end
@interface AVPictureInPictureController:NSObject
@property(strong)AVPictureInPictureControllerContentSource*contentSource;
@end
