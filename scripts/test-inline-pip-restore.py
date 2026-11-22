#!/usr/bin/env python3
"""Verify actual optional restore callback, controller gates and presentation.
Uses existing frozen 0013 output and temporary host fixtures, never an App build.
"""
import hashlib
import json
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
adapter = root / 'prototypes/modern-rn-adapter'
renderer = adapter / 'renderer'
receipt = json.loads((renderer / 'inline-restore-manifest.json').read_text())
base = root / receipt['base']
patch = renderer / '0019-inline-restore.patch'
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(base) == receipt['baseSHA256'] and sha(patch) == receipt['patchSHA256']
out = root / 'build/inline-pip-restore'
source = out / 'modules/video_output/apple/VLCPictureInPictureController.m'
source.parent.mkdir(parents=True, exist_ok=True)
source.write_bytes(base.read_bytes())
subprocess.run(['patch', '--batch', '-p1', '-i', str(patch)], cwd=out, check=True)
assert sha(source) == receipt['patchedSHA256']
scene_mode = '--scene' in sys.argv
if scene_mode:
    scene_receipt = json.loads((renderer / 'scene-inline-restore-manifest.json').read_text())
    scene_patch = renderer / '0019b-scene-inline-restore.patch'
    assert sha(source) == scene_receipt['baseSHA256'] and sha(scene_patch) == scene_receipt['patchSHA256']
    subprocess.run(['patch', '--batch', '-p1', '-i', str(scene_patch)], cwd=out, check=True)
    assert sha(source) == scene_receipt['patchedSHA256']
text = source.read_text()

def extract(anchor):
    start = text.index(anchor)
    body = text.index('{', start)
    depth = 1
    end = body + 1
    while depth:
        depth += (text[end] == '{') - (text[end] == '}')
        end += 1
    return text[start:end]

renderer_code = """
@interface VLCPictureInPictureController:NSObject
@property(strong) AVPictureInPictureController *avPipController;
@property(strong) AVSampleBufferDisplayLayer *formalLayer;
@property(strong) id<OrvexPiPAVKitEvents> formalObserver;
@property BOOL formalClosed;
@end
@implementation VLCPictureInPictureController
""" + extract('- (BOOL)formalAccepts:') + '\n' + extract('- (void)pictureInPictureController:(AVPictureInPictureController *)controller\n restoreUserInterfaceForPictureInPictureStop') + '\n@end\n'
cases = """
 OrvexPiPPresentation *restore=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"restore" generation:36 initiallyEligible:YES];
 VLCPictureInPictureController *r=[VLCPictureInPictureController new];r.avPipController=c;r.formalLayer=layer;r.formalObserver=restore;
 __block int callbacks=0,calls=0;
 __block BOOL restored=NO,visible=NO;
 void (^done)(BOOL)=^(BOOL ok){callbacks++;restored=ok;};
 restore.inlineRouteIsRestored=^BOOL{calls++;return visible;};
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==1 && calls==0);
 check([restore requestStartForSession:@"restore" generation:36]);
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==2 && calls==0); // no actual didStart yet
 [restore didStart:c];
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==3 && calls==1); // missing inline route
 visible=YES;
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(restored && callbacks==4 && calls==2);
 check([[restore snapshot][@"phase"]isEqual:@"active"] && ![[restore snapshot][@"stopAcknowledged"]boolValue]);
 [r pictureInPictureController:[AVPictureInPictureController new] restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==5 && calls==2);
 __weak VLCPictureInPictureController *weakRenderer=r;
 restore.inlineRouteIsRestored=^BOOL{
   weakRenderer.formalLayer=[AVSampleBufferDisplayLayer new];
   return YES;
 };
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==6); // reentrant renderer replacement
 r.formalLayer=layer;
 restore.inlineRouteIsRestored=^BOOL{
   c.contentSource.sampleBufferDisplayLayer=[AVSampleBufferDisplayLayer new];
   return YES;
 };
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==7); // reentrant broker binding replacement
 c.contentSource.sampleBufferDisplayLayer=layer;
 restore.inlineRouteIsRestored=^BOOL{return YES;};
 [restore requestStop];
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(restored && callbacks==8 && [[restore snapshot][@"phase"]isEqual:@"stopping"]);
 [restore didStop:c];
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==9);
 [restore retire];
 check(restore.inlineRouteIsRestored==nil);
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==10);
 // Off-main callback must not consult or restore a potentially newer route.
 r.formalObserver=restore;
 dispatch_semaphore_t queued=dispatch_semaphore_create(0);
 [NSThread detachNewThreadWithBlock:^{
   [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
   dispatch_semaphore_signal(queued);
 }];
 check(dispatch_semaphore_wait(queued,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC))==0 && callbacks==10);
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.03,false);
 check(!restored && callbacks==11);
 r.formalClosed=YES;
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(!restored && callbacks==12);
"""
if scene_mode:
    cases += """
 r.formalClosed=NO;
 OrvexPiPPresentation *asyncRestore=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"async" generation:37 initiallyEligible:YES];
 r.formalObserver=asyncRestore;
 [asyncRestore requestStartForSession:@"async" generation:37];[asyncRestore didStart:c];
 asyncRestore.inlineRouteIsRestored=^BOOL{return visible;};
 __block void (^activation)(BOOL)=nil;
 asyncRestore.activateInlineRoute=^(void (^reply)(BOOL)){activation=[reply copy];};
 visible=NO;
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(callbacks==12 && activation!=nil);
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 check(callbacks==13 && !restored);
 visible=YES;activation(YES);activation(YES);
 check(callbacks==14 && restored);
 visible=NO;
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 activation(YES);check(callbacks==15 && !restored);
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 [asyncRestore didStop:c];
 visible=YES;activation(YES);check(callbacks==16 && !restored);
 [asyncRestore requestStartForSession:@"async" generation:37];[asyncRestore didStart:c];
 visible=NO;
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 r.formalLayer=[AVSampleBufferDisplayLayer new];
 visible=YES;activation(YES);check(callbacks==17 && !restored);
 r.formalLayer=layer;visible=NO;
 [r pictureInPictureController:c restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:done];
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,2.1,false);
 visible=YES;activation(YES);check(callbacks==18 && !restored);
 activation=nil;
"""
harness = (adapter / 'PiPPresentationHost.mm').read_text().replace('// RENDERER', renderer_code).replace('// FORWARDING_TESTS', cases)
probe = out / 'inline-restore-host.mm'
probe.write_text(harness)
subprocess.run(['xcrun','clang++',f'-DORVEX_FORMAL_PIP_SCENE_RESTORE={int(scene_mode)}','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror',
                '-I',str(adapter),'-framework','Foundation','-framework','CoreFoundation',str(probe),'-o',str(out/'host')], check=True, timeout=60)
subprocess.run([str(out/'host')],check=True,timeout=10)

commands = json.loads((root / 'build/pip-drain-typed/compile-commands.json').read_text())
command = next(x for x in commands if '-c' in x)
prefix = command[:command.index('-c')]
for gate in [0, 1]:
    subprocess.run(prefix + [f'-DORVEX_FORMAL_PIP_INLINE_RESTORE={gate}',f'-DORVEX_FORMAL_PIP_SCENE_RESTORE={gate if scene_mode else 0}', '-fsyntax-only', str(source)], check=True, timeout=60)
print('PASS real renderer restore callback with presentation broker and iOS arm64 gates 0/1; no app or device')
