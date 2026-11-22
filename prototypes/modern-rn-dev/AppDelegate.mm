#import <UIKit/UIKit.h>
#import <React_RCTAppDelegate/RCTReactNativeFactory.h>
#import <React_RCTAppDelegate/RCTDefaultReactNativeFactoryDelegate.h>
#import <ReactAppDependencyProvider/RCTAppDependencyProvider.h>
@interface OrvexModernDependencyProvider:RCTAppDependencyProvider @end
@interface ModernDelegate:RCTDefaultReactNativeFactoryDelegate @end
@implementation ModernDelegate
- (NSURL *)bundleURL { return [NSBundle.mainBundle URLForResource:@"main" withExtension:@"jsbundle"]; }
- (NSURL *)sourceURLForBridge:(RCTBridge *)bridge { return [self bundleURL]; }
@end
@interface AppDelegate:NSObject<UIApplicationDelegate>
@property(strong) UIWindow *window;
@property(strong) ModernDelegate *delegate;
@property(strong) RCTReactNativeFactory *factory;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
 self.delegate=[ModernDelegate new];self.delegate.dependencyProvider=[OrvexModernDependencyProvider new];
 self.factory=[[RCTReactNativeFactory alloc]initWithDelegate:self.delegate];
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];
 [self.factory startReactNativeWithModuleName:@"OrvexModernDev" inWindow:self.window launchOptions:options];
 return YES;
}
@end
int main(int argc,char *argv[]){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
