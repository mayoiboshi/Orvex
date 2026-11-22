// Dedicated isolated ASS target. The sample/stock application delegate is unchanged.
#import <UIKit/UIKit.h>
#import <React_RCTAppDelegate/RCTReactNativeFactory.h>
#import <React_RCTAppDelegate/RCTDefaultReactNativeFactoryDelegate.h>
#import <ReactAppDependencyProvider/RCTAppDependencyProvider.h>
@interface OrvexModernDependencyProvider:RCTAppDependencyProvider @end
@interface ASSReactDelegate:RCTDefaultReactNativeFactoryDelegate @end
@implementation ASSReactDelegate
- (NSURL *)bundleURL{return [NSBundle.mainBundle URLForResource:@"main" withExtension:@"jsbundle"];}
- (NSURL *)sourceURLForBridge:(RCTBridge *)bridge{return [self bundleURL];}
@end
@interface ASSSceneDelegate:NSObject<UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) ASSReactDelegate *reactDelegate;
@property(nonatomic,strong) RCTReactNativeFactory *factory;
@end
@implementation ASSSceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
 if(![scene isKindOfClass:UIWindowScene.class] || self.window)return;
 self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene *)scene];
 self.reactDelegate=[ASSReactDelegate new];
 self.reactDelegate.dependencyProvider=[OrvexModernDependencyProvider new];
 self.factory=[[RCTReactNativeFactory alloc]initWithDelegate:self.reactDelegate];
 // The window is attached to its actual UIWindowScene before RN creates views.
 [self.factory startReactNativeWithModuleName:@"OrvexModernDev" inWindow:self.window launchOptions:@{}];
}
- (void)sceneDidDisconnect:(UIScene *)scene {
 if(self.window.windowScene!=scene)return;
 self.window.hidden=YES;self.window.rootViewController=nil;
 self.window=nil;self.factory=nil;self.reactDelegate=nil;
}
@end
@interface ASSAppDelegate:NSObject<UIApplicationDelegate> @end
@implementation ASSAppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options{return YES;}
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
 UISceneConfiguration *configuration=[[UISceneConfiguration alloc]initWithName:@"ASS Fixture Scene" sessionRole:session.role];
 configuration.delegateClass=ASSSceneDelegate.class;return configuration;
}
@end
int main(int argc,char *argv[]){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(ASSAppDelegate.class));}}
