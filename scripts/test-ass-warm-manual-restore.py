#!/usr/bin/env python3
"""Exercise actual warm-route ownership/visibility and bounded passive return."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'prototypes/modern-rn-dev/ModernNativePlayer.mm').read_text()
start = source.index('static void OrvexWaitForWarmManualInlineRoute(')
helpers = source[start:source.index('\n#endif\n- (void)refreshWarmManualButton', start)]
function_end = helpers.index('\n- (UIView *)')
methods = helpers[function_end:]
fixture = r'''
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
typedef NS_ENUM(NSInteger, UISceneActivationState) {
 UISceneActivationStateUnattached=-1, UISceneActivationStateForegroundActive,
 UISceneActivationStateForegroundInactive, UISceneActivationStateBackground,
};
@interface UIWindowScene:NSObject
@property(nonatomic) UISceneActivationState activationState;
@property(nonatomic,strong) UIWindowScene *session;
@property(nonatomic,weak) UIWindowScene *scene;
@end
@implementation UIWindowScene @end
@interface UIView:NSObject
@property(nonatomic,strong) CALayer *layer;
@property(nonatomic,weak) UIView *superview;
@property(nonatomic,strong) NSArray<UIView *> *subviews;
@property(nonatomic,weak) id window;
@property(nonatomic) CGRect bounds;
@property(nonatomic) BOOL hidden;
@property(nonatomic) CGFloat alpha;
@end
@implementation UIView @end
@interface UIWindow:UIView
@property(nonatomic,strong) UIWindowScene *windowScene;
@property(nonatomic) BOOL isKeyWindow;
@end
@implementation UIWindow @end
typedef NS_ENUM(NSInteger, AVQueuedSampleBufferRenderingStatus) {
 AVQueuedSampleBufferRenderingStatusUnknown, AVQueuedSampleBufferRenderingStatusRendering,
 AVQueuedSampleBufferRenderingStatusFailed
};
@interface AVSampleBufferDisplayLayer:CALayer
@property(nonatomic) AVQueuedSampleBufferRenderingStatus status;
@end
@implementation AVSampleBufferDisplayLayer @end
@interface AVPictureInPictureController:NSObject
@property(nonatomic,strong) AVPictureInPictureController *contentSource;
@property(nonatomic,strong) AVSampleBufferDisplayLayer *sampleBufferDisplayLayer;
@end
@implementation AVPictureInPictureController @end
@interface OrvexPiPPresentation:NSObject @end
@implementation OrvexPiPPresentation @end
@interface OrvexPreparedASSOwner:NSObject
@property(nonatomic,strong) NSObject *owner;
@property(nonatomic) BOOL isCurrent;
@property(nonatomic,strong) CALayer *structuralHost;
- (CALayer *)orvexWarmSeekStructuralHost;
@property(nonatomic) NSUInteger generation;
@property(nonatomic,copy) NSString *session;
@end
@implementation OrvexPreparedASSOwner
- (CALayer *)orvexWarmSeekStructuralHost { return self.structuralHost; }
@end
@interface Drawable:UIView
@property(nonatomic,strong) OrvexPreparedASSOwner *preparedASSOwner;
@end
@implementation Drawable @end
@interface Host:UIView @end
// FUNCTION
@implementation Host {
 Drawable *_video;
 OrvexPiPPresentation *_pip;
 NSObject *_owner;
 NSString *_session;
 NSUInteger _generation;
 BOOL _closed,_switching,_activePicker,_stockMode,_assMode,_sampleEligible;
 __weak AVPictureInPictureController *_warmManualController;
 __weak AVSampleBufferDisplayLayer *_warmManualLayer;
 __weak UIWindow *_warmManualStartWindow;
 __weak UIWindowScene *_warmManualStartScene;
 __weak UIView *_warmManualStartInlineVideo;
}
// METHODS
- (void)verify {
 UIWindow *window=[UIWindow new];
 window.isKeyWindow=YES;window.alpha=1;window.layer=[CALayer new];
 UIWindowScene *scene=[UIWindowScene new],*session=[UIWindowScene new];
 scene.session=session;session.scene=scene;window.windowScene=scene;
 scene.activationState=UISceneActivationStateForegroundActive;
 self.alpha=1;self.layer=[CALayer new];self.superview=window;self.window=window;
 _video=[Drawable new];_video.alpha=1;_video.layer=[CALayer new];_video.bounds=CGRectMake(0,0,640,480);
 _video.window=window;_video.superview=self;
 UIView *inlineVideo=[UIView new];inlineVideo.alpha=1;inlineVideo.bounds=_video.bounds;
 AVSampleBufferDisplayLayer *ordinary=[AVSampleBufferDisplayLayer new];ordinary.status=AVQueuedSampleBufferRenderingStatusRendering;
 inlineVideo.layer=ordinary;inlineVideo.superview=_video;[_video.layer addSublayer:ordinary];
 _video.subviews=@[inlineVideo];
 AVPictureInPictureController *controller=[AVPictureInPictureController new];
 AVPictureInPictureController *source=[AVPictureInPictureController new];
 controller.contentSource=source;
 AVSampleBufferDisplayLayer *output=[AVSampleBufferDisplayLayer new];
 output.hidden=YES;[_video.layer addSublayer:output];source.sampleBufferDisplayLayer=output;
 _warmManualController=controller;_warmManualLayer=output;_warmManualStartWindow=window;_warmManualStartScene=scene;
 _warmManualStartInlineVideo=[self warmManualOriginalInlineVideo];
 assert(_warmManualStartInlineVideo==inlineVideo);
 UIView *ambiguous=[UIView new];ambiguous.layer=[AVSampleBufferDisplayLayer new];
 _video.subviews=@[inlineVideo,ambiguous];
 assert(![self warmManualOriginalInlineVideo]);
 _video.subviews=@[inlineVideo];
 _pip=[OrvexPiPPresentation new];_owner=[NSObject new];_session=@"session";_generation=3;
 OrvexPreparedASSOwner *context=[OrvexPreparedASSOwner new];
 context.owner=_owner;context.session=_session;context.generation=_generation;context.isCurrent=YES;
 _video.preparedASSOwner=context;context.structuralHost=_video.layer;
 BOOL (^owns)(void)=^{return [self ownsWarmManualRestoreRoute:self->_pip controller:controller layer:output context:context];};
 assert(owns() && [self warmManualInlineRouteVisible]);
#if ORVEX_ASS_WARM_ACTIVE_SEEK
 context.isCurrent=NO;assert(owns()); // Structural route survives exact command revocation.
 context.structuralHost=nil;assert(!owns());
 context.structuralHost=_video.layer;context.isCurrent=YES;
#else
 context.isCurrent=NO;assert(!owns());context.isCurrent=YES;
#endif
 _activePicker=YES; assert(!owns()); _activePicker=NO;
 context.generation=4;assert(!owns());context.generation=3;
 UIWindow *other=[UIWindow new]; _video.window=other; assert(!owns()); _video.window=window;
 UIWindowScene *otherScene=[UIWindowScene new];window.windowScene=otherScene; assert(!owns());window.windowScene=scene;
 output.hidden=NO;assert(!owns());output.hidden=YES;
 source.sampleBufferDisplayLayer=[AVSampleBufferDisplayLayer new];assert(!owns());source.sampleBufferDisplayLayer=output;
 ordinary.status=AVQueuedSampleBufferRenderingStatusFailed;assert(![self warmManualInlineRouteVisible]);
 ordinary.status=AVQueuedSampleBufferRenderingStatusRendering;
 [ordinary removeFromSuperlayer];assert(!owns());[_video.layer addSublayer:ordinary];
 self.hidden=YES;assert(![self warmManualInlineRouteVisible]);self.hidden=NO;
 scene.activationState=UISceneActivationStateUnattached;assert(!owns());
 scene.activationState=UISceneActivationStateBackground; window.isKeyWindow=NO;
 assert(owns() && ![self warmManualInlineRouteVisible]);
 __block int replies=0;__block BOOL ok=NO;
 void (^done)(BOOL)=^(BOOL result){replies++;ok=result;};
 OrvexWaitForWarmManualInlineRoute(owns, ^BOOL{return [self warmManualInlineRouteVisible];}, CACurrentMediaTime()+0.5, done);
 assert(replies==0);
 scene.activationState=UISceneActivationStateForegroundActive; window.isKeyWindow=YES;
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.1,false);
 assert(replies==1 && ok);
 OrvexWaitForWarmManualInlineRoute(owns, ^BOOL{self->_switching=YES;return YES;}, CACurrentMediaTime()+0.05, done);
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.1,false);
 assert(replies==2 && !ok);self->_switching=NO;
 OrvexWaitForWarmManualInlineRoute(owns, ^BOOL{return NO;}, CACurrentMediaTime()+0.01, done);
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.1,false);
 assert(replies==3 && !ok);
}
@end
int main() { @autoreleasepool { [[Host new] verify]; } }
'''
with tempfile.TemporaryDirectory(prefix='orvex-warm-restore.') as directory:
    directory = Path(directory)
    p = directory / 'host.mm'
    p.write_text(fixture.replace('// FUNCTION', helpers[:function_end]).replace('// METHODS', methods))
    for gate in (0, 1):
        subprocess.run(['xcrun', 'clang++', '-std=c++17', '-fobjc-arc', f'-DORVEX_ASS_WARM_ACTIVE_SEEK={gate}', '-framework', 'Foundation', '-framework',
                        'QuartzCore', '-framework', 'CoreGraphics', '-framework', 'CoreFoundation', str(p), '-o', str(directory / 'host')],
                       check=True, timeout=50)
        subprocess.run([str(directory / 'host')], check=True, timeout=10)
print('PASS actual warm manual route ownership, visibility and passive wait; fake UIKit/AVKit')
