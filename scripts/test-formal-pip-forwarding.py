#!/usr/bin/env python3
"""Execute actual patched renderer forwarding methods + presentation broker.
Run check-formal-pip-controller.py first. AVKit fake; not a system-PiP test.
"""
import pathlib,subprocess
root=pathlib.Path(__file__).resolve().parents[1]
out=root/'build/formal-pip-controller'
s=(out/'modules/video_output/apple/VLCPictureInPictureController.m').read_text()
def method(anchor):
    start=s.index(anchor); opening=s.index('{',start); depth=1; end=opening+1
    while depth:
        if s[end]=='{': depth+=1
        elif s[end]=='}': depth-=1
        end+=1
    return s[start:end]
methods=[method('- (void)formalClose'),method('- (BOOL)formalAccepts:'),method('- (void)pictureInPictureControllerDidStartPictureInPicture:'),method('- (void)pictureInPictureControllerDidStopPictureInPicture:'),method('- (void)pictureInPictureController:(AVPictureInPictureController *)controller\n failedToStartPictureInPictureWithError:')]
renderer='''
#define ORVEX_FORMAL_PIP_OBSERVER 1
#define ORVEX_CONTINUOUS_SYNTHETIC_FIXTURE 0
@interface Renderer:NSObject
@property(strong) AVPictureInPictureController *avPipController;
@property(strong) AVSampleBufferDisplayLayer *formalLayer;
@property(strong) id<OrvexPiPAVKitEvents> formalObserver;
@property BOOL formalClosed;
@property BOOL formalObserving;
@property(strong) id formalMedia;
@property(copy) void (^stateChangeEventHandler)(BOOL);
@end
@implementation Renderer
'''+ '\n'.join(methods)+'\n@end\n'
tests='''
 OrvexPiPPresentation *forward=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"forward" generation:4 initiallyEligible:YES];
 Renderer *r=[Renderer new];r.avPipController=c;r.formalLayer=layer;r.formalObserver=forward;
 check([forward requestStartForSession:@"forward" generation:4]);
 [r pictureInPictureController:c failedToStartPictureInPictureWithError:nil];
 check([[forward snapshot][@"lastOutcome"]isEqual:@"failed"]);
 check([forward requestStartForSession:@"forward" generation:4]);
 [r pictureInPictureControllerDidStartPictureInPicture:c];
 check([[forward snapshot][@"phase"]isEqual:@"active"]);
 [r pictureInPictureControllerDidStopPictureInPicture:c];
 check([[forward snapshot][@"phase"]isEqual:@"idle"]);
 [r formalClose];
 check(r.formalClosed);
 [r pictureInPictureControllerDidStartPictureInPicture:c];
 check([[forward snapshot][@"phase"]isEqual:@"idle"]);
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.02,false);
 check([[forward snapshot][@"phase"]isEqual:@"retired"] && c.contentSource==nil && r.avPipController==nil);
'''
template=(root/'prototypes/modern-rn-adapter/PiPPresentationHost.mm').read_text()
probe=out/'forwarding-host.mm'
probe.write_text(template.replace('// RENDERER',renderer).replace('// FORWARDING_TESTS',tests))
subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror','-I',str(root/'prototypes/modern-rn-adapter'),'-framework','Foundation','-framework','CoreFoundation',str(probe),'-o',str(out/'forwarding-host')],check=True)
subprocess.run([str(out/'forwarding-host')],check=True,timeout=10)
