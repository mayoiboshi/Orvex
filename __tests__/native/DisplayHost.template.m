// UIKit is mocked using Foundation objects. These tests exercise the extracted
// host-selection/write/restoration logic, NOT hardware brightness or UIKit layout.
#import <Foundation/Foundation.h>
#include <math.h>
#define TARGET_OS_SIMULATOR 0
static NSInteger testIdiom=0;
static const NSInteger UIUserInterfaceIdiomPhone=0, UIUserInterfaceIdiomPad=1;
#define UI_USER_INTERFACE_IDIOM() testIdiom

typedef NS_ENUM(NSInteger, UISceneActivationState) {
 UISceneActivationStateUnattached=-1, UISceneActivationStateForegroundActive=0,
 UISceneActivationStateForegroundInactive=1, UISceneActivationStateBackground=2
};
typedef NS_ENUM(NSInteger, UIApplicationState) {
 UIApplicationStateActive=0, UIApplicationStateInactive=1, UIApplicationStateBackground=2
};
@interface UIScreen:NSObject
@property(nonatomic) CGFloat brightness;
@property(nonatomic) NSUInteger writes;
+ (UIScreen *)mainScreen;
@end
@implementation UIScreen
@synthesize brightness=_brightness;
+ (UIScreen *)mainScreen {static UIScreen *screen; static dispatch_once_t once; dispatch_once(&once,^{screen=[UIScreen new];});return screen;}
- (void)setBrightness:(CGFloat)value {_brightness=value;self.writes++;}
@end
@interface UIWindowScene:NSObject
@property UISceneActivationState activationState;
@property UIScreen *screen;
@end
@implementation UIWindowScene @end
@interface UIWindow:NSObject
@property BOOL hidden;
@property UIWindowScene *windowScene;
@end
@implementation UIWindow @end
@interface UIView:NSObject
@property BOOL hidden;
@property UIWindow *window;
@end
@implementation UIView @end
@interface OrvexFullscreenViewController:NSObject
@property UIView *view;
@end
@implementation OrvexFullscreenViewController @end
@interface UIApplication:NSObject
@property UIApplicationState applicationState;
+ (UIApplication *)sharedApplication;
@end
@implementation UIApplication
+ (UIApplication *)sharedApplication {static UIApplication *app;static dispatch_once_t once;dispatch_once(&once,^{app=[UIApplication new];});return app;}
@end
@interface DisplayHostProbe:UIView {
@public
 BOOL _playerVisible, _isFullscreen, _isExitingFullscreen, _hasOriginalBrightness, _brightnessAvailable;
 UIScreen *_brightnessScreen;
 CGFloat _originalBrightness;
 OrvexFullscreenViewController *_fullscreenController;
}
- (UIView *)activePlaybackDisplayHost;
- (UIScreen *)currentDisplayScreen;
- (BOOL)setDisplayBrightnessPercent:(double)percent;
- (void)restoreBrightness;
@end
@implementation DisplayHostProbe
/* PRODUCTION_METHODS */
@end
static NSUInteger assertions=0;
static void check(BOOL ok,NSString *why) {assertions++;if(!ok){NSLog(@"FAIL %@",why);exit(1);}}
static UIWindow *activeWindow(UIScreen *screen) {
 UIWindow *window=[UIWindow new];window.windowScene=[UIWindowScene new];window.windowScene.screen=screen;
 window.windowScene.activationState=UISceneActivationStateForegroundActive;return window;
}
static DisplayHostProbe *fixture(void) {
 testIdiom=UIUserInterfaceIdiomPhone;UIApplication.sharedApplication.applicationState=UIApplicationStateActive;
 UIScreen.mainScreen.brightness=0.42;UIScreen.mainScreen.writes=0;
 DisplayHostProbe *probe=[DisplayHostProbe new];probe->_playerVisible=YES;probe.window=activeWindow(UIScreen.mainScreen);
 probe->_fullscreenController=[OrvexFullscreenViewController new];probe->_fullscreenController.view=[UIView new];
 return probe;
}
static void rejects(DisplayHostProbe *probe,NSString *why) {
 NSUInteger writes=UIScreen.mainScreen.writes;
 check([probe currentDisplayScreen]==nil,why);
 check(![probe setDisplayBrightnessPercent:70],@"invalid host refuses write");
 check(UIScreen.mainScreen.writes==writes,@"refusal does not write screen");
 check(!probe->_hasOriginalBrightness,@"refusal does not capture original");
}
int main(void){@autoreleasepool{
 DisplayHostProbe *p=fixture();
 check([p activePlaybackDisplayHost]==p,@"attached inline host");
 check([p currentDisplayScreen]==UIScreen.mainScreen,@"inline main screen supported");
 check([p setDisplayBrightnessPercent:65] && fabs(UIScreen.mainScreen.brightness-0.65)<0.00001,@"inline brightness readback");
 check(p->_hasOriginalBrightness && p->_brightnessScreen==UIScreen.mainScreen && fabs(p->_originalBrightness-0.42)<0.00001,@"capture original");
 [p setDisplayBrightnessPercent:80];check(fabs(p->_originalBrightness-0.42)<0.00001,@"repeated writes preserve first capture");
 [p restoreBrightness];check(fabs(UIScreen.mainScreen.brightness-0.42)<0.00001 && !p->_hasOriginalBrightness && !p->_brightnessAvailable && !p->_brightnessScreen,@"restore original and clear flags");
 NSUInteger writes=UIScreen.mainScreen.writes;[p restoreBrightness];check(UIScreen.mainScreen.writes==writes,@"restore idempotent");
 p=fixture();p.window=nil;p->_isFullscreen=YES;p->_fullscreenController.view.window=activeWindow(UIScreen.mainScreen);
 check([p activePlaybackDisplayHost]==p->_fullscreenController.view,@"detached inline selects attached fullscreen");
 check([p currentDisplayScreen]==UIScreen.mainScreen,@"fullscreen resolves main screen without inline window");
 check([p setDisplayBrightnessPercent:75] && fabs(UIScreen.mainScreen.brightness-0.75)<0.00001,@"fullscreen writes/readback");
 // Session restoration targets its captured screen even after detach/background.
 p->_fullscreenController.view.window=nil;UIApplication.sharedApplication.applicationState=UIApplicationStateBackground;
 NSUInteger beforeRejected=UIScreen.mainScreen.writes;
 check(![p setDisplayBrightnessPercent:30] && UIScreen.mainScreen.writes==beforeRejected && p->_hasOriginalBrightness,@"background refusal preserves original capture without writing");
 [p restoreBrightness];check(fabs(UIScreen.mainScreen.brightness-0.42)<0.00001,@"restore captured screen after detach");
 p=fixture();p->_playerVisible=NO;rejects(p,@"player not visible");
 p=fixture();p.hidden=YES;rejects(p,@"inline view hidden");
 p=fixture();p.window.hidden=YES;rejects(p,@"inline window hidden");
 p=fixture();p->_isFullscreen=YES;p->_fullscreenController.view.window=activeWindow(UIScreen.mainScreen);p->_fullscreenController.view.hidden=YES;rejects(p,@"fullscreen view hidden");
 p=fixture();p.window=nil;rejects(p,@"detached inline");
 p=fixture();p.window.windowScene=nil;rejects(p,@"window without scene");
 for(NSNumber *state in @[@(UISceneActivationStateForegroundInactive),@(UISceneActivationStateBackground),@(UISceneActivationStateUnattached)]) {
   p=fixture();p.window.windowScene.activationState=state.integerValue;rejects(p,@"scene not foreground active");
 }
 for(NSNumber *state in @[@(UIApplicationStateInactive),@(UIApplicationStateBackground)]) {
   p=fixture();UIApplication.sharedApplication.applicationState=state.integerValue;rejects(p,@"application not active");
 }
 p=fixture();UIScreen *external=[UIScreen new];external.brightness=0.25;NSUInteger externalWrites=external.writes;
 p.window=activeWindow(external);rejects(p,@"external screen never substituted by main screen");check(external.writes==externalWrites,@"external screen unchanged");
 p=fixture();p->_isFullscreen=YES;p->_fullscreenController.view.window=activeWindow(external);rejects(p,@"external fullscreen cannot fall back to inline main screen");
 p=fixture();p->_isFullscreen=YES;p->_fullscreenController.view.window=[UIWindow new];rejects(p,@"fullscreen window missing scene");
 p=fixture();p->_isFullscreen=YES;rejects(p,@"missing fullscreen window must not fall back to attached inline");
 p=fixture();p->_isFullscreen=YES;p->_fullscreenController.view.window=activeWindow(UIScreen.mainScreen);
 p->_fullscreenController.view.window.windowScene.activationState=UISceneActivationStateBackground;rejects(p,@"background fullscreen cannot use inline");
 p=fixture();p->_isFullscreen=YES;p->_isExitingFullscreen=YES;p->_fullscreenController.view.window=activeWindow(external);
 check([p activePlaybackDisplayHost]==p && [p currentDisplayScreen]==UIScreen.mainScreen,@"exit transition selects inline, not obsolete fullscreen");
 p.window=nil;rejects(p,@"exit transition detached inline fails closed");
 p=fixture();writes=UIScreen.mainScreen.writes;check(![p setDisplayBrightnessPercent:NAN] && ![p setDisplayBrightnessPercent:INFINITY],@"nonfinite brightness rejected");
 check(UIScreen.mainScreen.writes==writes && !p->_hasOriginalBrightness,@"nonfinite input no writes/capture");
 [p setDisplayBrightnessPercent:-1];check(fabs(UIScreen.mainScreen.brightness-0.05)<0.00001,@"lower clamp preserved");
 [p setDisplayBrightnessPercent:110];check(fabs(UIScreen.mainScreen.brightness-1)<0.00001,@"upper clamp preserved");
 [p restoreBrightness];check(fabs(UIScreen.mainScreen.brightness-0.42)<0.00001,@"clamped writes restore original");
 p=fixture();testIdiom=UIUserInterfaceIdiomPad;p->_isFullscreen=YES;
 p->_fullscreenController.view.window=activeWindow(external);
 rejects(p,@"iPad external fullscreen cannot fall back to inline main screen");
 p->_fullscreenController.view.window=activeWindow(UIScreen.mainScreen);p.window=nil;
 check([p currentDisplayScreen]==UIScreen.mainScreen,@"iPad fullscreen resolves active fullscreen display host");
 NSLog(@"PASS %lu display-host/brightness assertions; UIKit/screen mocked, production methods verbatim",(unsigned long)assertions);
 return 0;
}}
