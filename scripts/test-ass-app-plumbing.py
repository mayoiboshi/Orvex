#!/usr/bin/env python3
import json,pathlib,plistlib,subprocess
r=pathlib.Path(__file__).resolve().parents[1]
s=(r/'prototypes/modern-rn-dev/ass-fixture/SceneAppDelegate.mm').read_text()
info=plistlib.loads((r/'prototypes/modern-rn-dev/ass-fixture/Info.plist').read_bytes())
scene=info['UIApplicationSceneManifest']['UISceneConfigurations']['UIWindowSceneSessionRoleApplication'][0]
assert scene=={'UISceneConfigurationName':'ASS Fixture Scene','UISceneDelegateClassName':'ASSSceneDelegate'}
assert info['UIApplicationSceneManifest']['UIApplicationSupportsMultipleScenes'] is False
assert info['CFBundleVersion']=='$(ORVEX_ASS_DEV_BUILD)' and info['CFBundleDisplayName']=='Orvex ASS Dev'
assert not any('UsageDescription' in k for k in info)
g=(r/'prototypes/modern-rn-dev/generate-project.rb').read_text();b=(r/'scripts/bundle-modern-dev-offline.py').read_text();w=(r/'prototypes/modern-rn-dev/wire-controlled-pip.rb').read_text()
for text in [g,b,w]: assert all(x in text for x in ['modern-rn-ass-dev','ass-fixture','ORVEX_ASS_DEV_BUILD','-b'])
assert 'dev.orvex.orvex.rn.modern-ass-dev' in g and 'ass-fixture/SceneAppDelegate.mm' in g
assert 'ass-fixture/Info.plist' in g and "variant=='ass-fixture' && ENV['ORVEX_ASS_FIXTURE_RESOURCE']" in g
assert 'index-ass.js' in b and 'ORVEX_ASS_FIXTURE_RESOURCE' in w
# Execute the actual project-generator settings block on stand-in configs.
# A source text check alone let Build 5 ship with both macros missing.
settings=g.split('# ORVEX_ASS_BUILD_SETTINGS_BEGIN')[1].split('# ORVEX_ASS_BUILD_SETTINGS_END')[0]
harness='''require 'json'
variant,ass_build=ARGV
c=Struct.new(:build_settings).new({'GCC_PREPROCESSOR_DEFINITIONS'=>['$(inherited)']})
'''+settings+'''\nputs JSON.generate(c.build_settings)'''
for variant,version,want in [('ass-fixture','1',[]),('ass-fixture','2',[]),
    ('ass-fixture','3',['FIRST_FAILURE']),('ass-fixture','4',['FIRST_FAILURE','LIVE_CAUSES']),
    ('ass-fixture','5',['FIRST_FAILURE','LIVE_CAUSES']),('ass-fixture','6',['FIRST_FAILURE','LIVE_CAUSES']),
    ('ass-fixture','7',['FIRST_FAILURE','LIVE_CAUSES']),
    ('ass-fixture','8',['FIRST_FAILURE','LIVE_CAUSES','PIPELINE_TRACE']),
    ('ass-fixture','9',['FIRST_FAILURE','LIVE_CAUSES','PIPELINE_TRACE','CONFIG_BEFORE_MEDIA']),
    ('ass-fixture','10',['FIRST_FAILURE','LIVE_CAUSES','PIPELINE_TRACE','CONFIG_BEFORE_MEDIA','POOL_PRESSURE']),
    ('sample','1',[]),('stock-no-sub','1',[])]:
    configured=json.loads(subprocess.check_output(['ruby','-e',harness,variant,version],text=True))
    assert configured['GCC_PREPROCESSOR_DEFINITIONS']==['$(inherited)']+['ORVEX_ASS_'+key+'=1' for key in want]
    assert configured.get('ORVEX_ASS_DEV_BUILD')==(version if variant=='ass-fixture' else None)
assert '%w[1 2 3 4 5 6 7 8 9 10].include?(ass_build)' in g and '%w[1 2 3 4 5 6 7 8 9 10].include?(ass_build)' in w
assert "('1','2','3','4','5','6','7','8','9','10')" in b
ui=(r/'prototypes/modern-rn-dev/index-ass.js').read_text()
assert "'assFixture'" in ui and 'pickSource' not in ui and 'pickSubtitle' not in ui
# Compile/run the actual UIWindowScene construction/disconnect methods, fake UIKit.
a=s.index('@interface ASSSceneDelegate:');z=s.index('@interface ASSAppDelegate:')
actual=s[a:z]
head='''#import <Foundation/Foundation.h>
@protocol UIWindowSceneDelegate @end
@interface UIScene:NSObject @end
@implementation UIScene @end
@interface UIWindowScene:UIScene @end
@implementation UIWindowScene @end
@interface UISceneSession:NSObject @end
@implementation UISceneSession @end
@interface UISceneConnectionOptions:NSObject @end
@implementation UISceneConnectionOptions @end
@interface UIWindow:NSObject
@property(strong) UIWindowScene *windowScene;
@property(strong) id rootViewController;
@property BOOL hidden;
-(instancetype)initWithWindowScene:(UIWindowScene*)scene;
@end
@implementation UIWindow
-(instancetype)initWithWindowScene:(UIWindowScene*)scene{if((self=[super init]))self.windowScene=scene;return self;}
@end
@interface OrvexModernDependencyProvider:NSObject @end
@implementation OrvexModernDependencyProvider @end
@interface ASSReactDelegate:NSObject
@property(strong) id dependencyProvider;
@end
@implementation ASSReactDelegate @end
static int starts;
@interface RCTReactNativeFactory:NSObject
-(instancetype)initWithDelegate:(id)d;
-(void)startReactNativeWithModuleName:(NSString*)name inWindow:(UIWindow*)window launchOptions:(NSDictionary*)options;
@end
@implementation RCTReactNativeFactory
-(instancetype)initWithDelegate:(id)d{return [super init];}
-(void)startReactNativeWithModuleName:(NSString*)name inWindow:(UIWindow*)window launchOptions:(NSDictionary*)options{assert(window.windowScene);assert([name isEqual:@"OrvexModernDev"]);starts++;}
@end
'''
tail='''int main(){@autoreleasepool{
 ASSSceneDelegate *d=[ASSSceneDelegate new];UIWindowScene *scene=[UIWindowScene new];
 [d scene:[UIScene new] willConnectToSession:nil options:nil];assert(!d.window&&starts==0);
 [d scene:scene willConnectToSession:nil options:nil];assert(d.window.windowScene==scene&&starts==1);
 [d scene:scene willConnectToSession:nil options:nil];assert(starts==1);
 [d sceneDidDisconnect:[UIWindowScene new]];assert(d.window);
 [d sceneDidDisconnect:scene];assert(!d.window&&!d.factory&&!d.reactDelegate);
 [d sceneDidDisconnect:scene];assert(starts==1);
 NSLog(@"PASS actual scene lifecycle host: scene-attached window before RN start, duplicate/wrong/disconnect");
}}
'''
out=r/'build/ass-app-plumbing-host';out.mkdir(parents=True,exist_ok=True)
(out/'scene-host.mm').write_text(head+actual+tail)
subprocess.run(['xcrun','clang++','-fobjc-arc','-Wall','-Wextra','-Werror','-framework','Foundation',str(out/'scene-host.mm'),'-o',str(out/'scene-host')],check=True)
subprocess.run([str(out/'scene-host')],check=True)
print('PASS ASS plist/build-mode/resource/JS source configuration checks; no Xcode project generated')
