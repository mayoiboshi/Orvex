#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreGraphics/CoreGraphics.h>
enum { AVQueuedSampleBufferRenderingStatusFailed=2 };
@interface UIColor:NSObject
+ (instancetype)blackColor;
@end
@interface UIView:NSObject
@property BOOL hidden,opaque;
@property CGRect frame;
@property(strong)id backgroundColor;
@property NSUInteger draws,removals,addCalls,throwOnAddNumber;
@property(copy)void(^duringAdd)(void);
@property(strong)id lastCue;
@property(strong)NSMutableArray *children;
@property(weak)UIView *parent;
- (void)drawSubpicture:(id)cue;
- (void)addSubview:(UIView *)view;
- (void)removeFromSuperview;
- (void)didAddSubview:(UIView *)view;
- (void)willRemoveSubview:(UIView *)view;
- (void)addGestureRecognizer:(id)gesture;
- (void)removeGestureRecognizer:(id)gesture;
@end
@interface UITapGestureRecognizer:NSObject
@property BOOL cancelsTouchesInView;
@property(weak)UIView*view;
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
static NSString * const AVSampleBufferDisplayLayerRequiresFlushToResumeDecodingDidChangeNotification=@"fake-layer-flush";
