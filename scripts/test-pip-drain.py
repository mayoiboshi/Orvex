#!/usr/bin/env python3
"""Actual patched callbacks/close + actual lease/broker. Fake AVKit only."""
import pathlib,subprocess
r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/pip-drain';s=(out/'modules/video_output/apple/VLCPictureInPictureController.m').read_text()
def method(anchor):
 a=s.index(anchor);b=s.index('{',a);depth=1;e=b+1
 while depth:
  if s[e]=='{':depth+=1
  if s[e]=='}':depth-=1
  e+=1
 return s[a:e]
names=['- (void)formalClose','- (BOOL)formalAccepts:', '- (void)pictureInPictureControllerWillStartPictureInPicture:', '- (void)pictureInPictureControllerDidStartPictureInPicture:', '- (void)pictureInPictureControllerDidStopPictureInPicture:', '- (void)pictureInPictureController:(AVPictureInPictureController *)controller\n failedToStartPictureInPictureWithError:']
renderer='''
#define ORVEX_FORMAL_PIP_OBSERVER 1
#define ORVEX_FORMAL_PIP_DRAIN 1
#define ORVEX_CONTINUOUS_SYNTHETIC_FIXTURE 0
#define ORVEX_STOCK_FRAME_EVIDENCE 0
#import "OrvexPiPDrainLease.inc"
@interface VLCPictureInPictureController:NSObject
@property(strong) AVPictureInPictureController *avPipController;
@property(strong) AVSampleBufferDisplayLayer *formalLayer;
@property(strong) id<OrvexPiPAVKitEvents> formalObserver;
@property(strong) OrvexPiPDrainLease *formalDrain;
@property BOOL formalClosed,formalObserving;
@property(strong) id formalMedia;
@property(copy) void (^stateChangeEventHandler)(BOOL);
- (void)invalidatePlaybackState;
@end
@implementation VLCPictureInPictureController
- (void)invalidatePlaybackState {}
'''+ '\n'.join(method(n) for n in names)+'\n@end\n'
tests='''
 AVPictureInPictureController *dc=[AVPictureInPictureController new];dc.pictureInPicturePossible=YES;dc.contentSource=[ContentSource new];dc.contentSource.sampleBufferDisplayLayer=layer;
 VLCPictureInPictureController *owner=[VLCPictureInPictureController new];owner.avPipController=dc;owner.formalLayer=layer;dc.delegate=owner;
 OrvexPiPPresentation *db=[[OrvexPiPPresentation alloc]initWithController:dc layer:layer session:@"drain" generation:20 initiallyEligible:YES];owner.formalObserver=db;
 OrvexPiPDrainLease *lease=[OrvexPiPDrainLease reserveController:dc layer:layer owner:owner];owner.formalDrain=lease;
 check(lease!=nil && [db installDrainGate:lease]);
 check([OrvexPiPDrainLease reserveController:dc layer:layer owner:owner]==nil);
 check([db requestStartForSession:@"drain" generation:20]);
 check(![lease registerStartForController:dc layer:layer]);
 [owner pictureInPictureControllerDidStartPictureInPicture:dc];check([[db snapshot][@"confirmedActive"]boolValue]);
 [owner formalClose];check(owner.formalClosed && ![lease registerStartForController:dc layer:layer]);
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.01,false);
 check(dc.delegate==owner && dc.contentSource!=nil && OrvexReservedDrain==lease);
 check(![[db snapshot][@"stopAcknowledged"]boolValue]);
 [owner pictureInPictureController:[AVPictureInPictureController new] failedToStartPictureInPictureWithError:nil];
 [owner pictureInPictureControllerDidStopPictureInPicture:[AVPictureInPictureController new]];check(OrvexReservedDrain==lease);
 int lateStops=dc.stops;[owner pictureInPictureControllerDidStartPictureInPicture:dc];check(dc.stops>lateStops);
 [owner pictureInPictureControllerDidStopPictureInPicture:dc];
 check(!OrvexReservedDrain && !dc.contentSource && !dc.delegate && !owner.formalDrain);
 check([[db snapshot][@"stopAcknowledged"]boolValue]);
 [owner formalClose];[owner pictureInPictureControllerDidStopPictureInPicture:dc];check(!OrvexReservedDrain);
 // Actual stop synchronously reenters actual owner didStop before outer didStart returns.
 for(int untracked=0;untracked<2;untracked++){
  dc.contentSource=[ContentSource new];dc.contentSource.sampleBufferDisplayLayer=layer;
  VLCPictureInPictureController *syncOwner=[VLCPictureInPictureController new];syncOwner.avPipController=dc;syncOwner.formalLayer=layer;dc.delegate=syncOwner;
  OrvexPiPPresentation *syncBroker=[[OrvexPiPPresentation alloc]initWithController:dc layer:layer session:@"sync" generation:21 initiallyEligible:YES];syncOwner.formalObserver=syncBroker;
  OrvexPiPDrainLease *syncLease=[OrvexPiPDrainLease reserveController:dc layer:layer owner:syncOwner];syncOwner.formalDrain=syncLease;check([syncBroker installDrainGate:syncLease]);
  if(!untracked){check([syncBroker requestStartForSession:@"sync" generation:21]);[syncLease revoke];}
  __weak VLCPictureInPictureController *weakSync=syncOwner;__weak AVPictureInPictureController *weakDC=dc;
  dc.stopHook=^{[weakSync pictureInPictureControllerDidStopPictureInPicture:weakDC];};
  [syncOwner pictureInPictureControllerDidStartPictureInPicture:dc];
  check(![[syncBroker snapshot][@"confirmedActive"]boolValue] && [[syncBroker snapshot][@"stopAcknowledged"]boolValue]);
  check([[syncBroker snapshot][@"phase"]isEqual:@"idle"]);
  dc.stopHook=nil;[syncOwner formalClose];CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.01,false);check(!OrvexReservedDrain);
 }
 // Never-started is explicitly different, does not invoke stop as evidence.
 dc.contentSource=[ContentSource new];dc.contentSource.sampleBufferDisplayLayer=layer;
 __block NSString *outcome=nil;
 lease=[OrvexPiPDrainLease reserveController:dc layer:layer owner:owner];lateStops=dc.stops;
 [lease beginDrain:^(NSString *value){outcome=value;}];
 check([outcome isEqual:@"never-started"] && !OrvexReservedDrain && dc.stops==lateStops);
 // Failed/cancelled start without DidStop stays bounded and reserved indefinitely.
 lease=[OrvexPiPDrainLease reserveController:dc layer:layer owner:owner];check([lease registerStartForController:dc layer:layer]);
 outcome=nil;[lease beginDrain:^(NSString *value){outcome=value;}];check(!outcome && OrvexReservedDrain==lease);
 for(int i=0;i<100;i++)check([OrvexPiPDrainLease reserveController:dc layer:layer owner:owner]==nil);
 [lease didStop:dc];check([outcome isEqual:@"did-stop"] && !OrvexReservedDrain);
 // A real completed stop before close can drain; no second start on same lease.
 lease=[OrvexPiPDrainLease reserveController:dc layer:layer owner:owner];check([lease registerStartForController:dc layer:layer]);[lease didStart:dc];[lease didStop:dc];
 check(![lease registerStartForController:dc layer:layer]);outcome=nil;[lease beginDrain:^(NSString *value){outcome=value;}];check([outcome isEqual:@"did-stop"]);
 // Untracked willStart is rejected and cannot be classified never-started.
 lease=[OrvexPiPDrainLease reserveController:dc layer:layer owner:owner];lateStops=dc.stops;[lease willStart:dc];check(dc.stops==lateStops+1);
 outcome=nil;[lease beginDrain:^(NSString *value){outcome=value;}];check(!outcome);[lease didStop:dc];check([outcome isEqual:@"did-stop"]);
'''
t=(r/'prototypes/modern-rn-adapter/PiPPresentationHost.mm').read_text();t=t.replace('@property int starts,stops;', '@property int starts,stops;\n@property(copy) void (^stopHook)(void);').replace('- (void)stopPictureInPicture { self.stops++; }','- (void)stopPictureInPicture { self.stops++; if(self.stopHook)self.stopHook(); }');(out/'host.mm').write_text(t.replace('// RENDERER',renderer).replace('// FORWARDING_TESTS',tests))
cmd=['xcrun','clang++','-fobjc-arc','-Wall','-Wextra','-Werror','-I',str(r/'prototypes/modern-rn-adapter'),'-I',str(r/'prototypes/modern-rn-adapter/renderer'),'-framework','Foundation','-framework','CoreFoundation',str(out/'host.mm'),'-o',str(out/'host')]
subprocess.run(cmd,check=True);subprocess.run([str(out/'host')],check=True,timeout=10)
