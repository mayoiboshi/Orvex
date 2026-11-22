#import <Foundation/Foundation.h>
#define CALayer OrvexSeekMockLayer
@interface CALayer : NSObject
@property(nonatomic,weak) CALayer *superlayer;
@property(nonatomic) BOOL hidden;
@property(nonatomic) float opacity;
@end
@class UIWindow;
@interface UIView : NSObject
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,weak) UIView *superview;
@property(nonatomic,strong) CALayer *layer;
@property(nonatomic) CGRect bounds;
@property(nonatomic,copy) NSArray<UIView *> *subviews;
@property(nonatomic) BOOL hidden;
@property(nonatomic) double alpha;
@end
typedef NS_ENUM(NSInteger, UISceneActivationState) {
  UISceneActivationStateUnattached=-1, UISceneActivationStateForegroundActive=0, UISceneActivationStateBackground=2,
};
@interface UIWindowScene : NSObject
@property(nonatomic) UISceneActivationState activationState;
@end
@interface UIWindow : UIView
@property(nonatomic,strong) UIWindowScene *windowScene;
@property(nonatomic,getter=isKeyWindow) BOOL keyWindow;
@end
#if ORVEX_CANONICAL_ASS_BINDER
#define AVAudioSession OrvexSeekMockAudioSession
#define AVSampleBufferDisplayLayer OrvexSeekMockSampleLayer
#define AVPictureInPictureController OrvexSeekMockPiPController
@interface AVAudioSession : NSObject
@property(nonatomic,copy) NSString *category;
+ (instancetype)sharedInstance;
@end
static NSString *const AVAudioSessionCategoryPlayback = @"Playback";
typedef NS_ENUM(NSInteger, AVQueuedSampleBufferRenderingStatus) {
  AVQueuedSampleBufferRenderingStatusUnknown=0,
  AVQueuedSampleBufferRenderingStatusRendering=1,
};
@interface OrvexSeekMockBufferRenderer : NSObject
@property(nonatomic) AVQueuedSampleBufferRenderingStatus status;
@end
@interface AVSampleBufferDisplayLayer : CALayer
@property(nonatomic,strong) OrvexSeekMockBufferRenderer *sampleBufferRenderer;
@end
#if ORVEX_CANONICAL_ASS_MANUAL
extern NSUInteger OrvexSeekMockAnnouncementCalls;
static const int UIAccessibilityAnnouncementNotification = 1;
static inline void UIAccessibilityPostNotification(int notification, id message) {
  (void)notification; (void)message; OrvexSeekMockAnnouncementCalls++;
}
static inline CFTimeInterval CACurrentMediaTime(void) { return NSDate.timeIntervalSinceReferenceDate; }
#endif
@interface OrvexSeekMockContentSource : NSObject
@property(nonatomic,strong) AVSampleBufferDisplayLayer *sampleBufferDisplayLayer;
@end
@interface AVPictureInPictureController : NSObject
@property(nonatomic,strong) OrvexSeekMockContentSource *contentSource;
@property(nonatomic,getter=isPictureInPictureActive) BOOL pictureInPictureActive;
@property(nonatomic,getter=isPictureInPicturePossible) BOOL pictureInPicturePossible;
@end
#endif
