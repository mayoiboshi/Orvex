#!/usr/bin/env python3
"""Actual prepare/close/completion/delegates with fake AVKit; no devices."""
import pathlib,subprocess
r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/pip-drain-typed';s=(out/'modules/video_output/apple/VLCPictureInPictureController.m').read_text()
def method(anchor):
 a=s.index(anchor);b=s.index('{',a);depth=1;e=b+1
 while depth:
  depth+=(s[e]=='{')-(s[e]=='}');e+=1
 return s[a:e]
names=['- (void)formalPrepare:(AVSampleBufferDisplayLayer *)layer drainSession:', '- (void)completeDrainBinding:', '- (void)formalPrepare:(AVSampleBufferDisplayLayer *)layer {', '- (void)formalClose', '- (BOOL)formalAccepts:', '- (void)pictureInPictureControllerWillStartPictureInPicture:', '- (void)pictureInPictureControllerDidStartPictureInPicture:', '- (void)pictureInPictureControllerDidStopPictureInPicture:']
extra='''
#import <objc/objc-sync.h>
static void assertUnlocked(id owner){
 dispatch_semaphore_t sem=dispatch_semaphore_create(0);
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{objc_sync_enter(owner);objc_sync_exit(owner);dispatch_semaphore_signal(sem);});
 if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC)))abort();
}
#define ORVEX_FORMAL_PIP_OBSERVER 1
#define ORVEX_FORMAL_PIP_DRAIN 1
#define ORVEX_FORMAL_PIP_TYPED_DRAIN 1
#define ORVEX_STOCK_FRAME_EVIDENCE 0
#define ORVEX_CONTINUOUS_SYNTHETIC_FIXTURE 0
#import "OrvexPiPDrainCompletion.h"
#import "OrvexPiPDrainBinding.inc"
#import "OrvexPiPDrainLease.inc"
@protocol VLCPictureInPictureMediaControlling <NSObject>
@property(readonly) BOOL isMediaSeekable;
@end
@interface TestDrawable:NSObject<OrvexPiPObservedDrawable,VLCPictureInPictureMediaControlling>
@property(strong) id<VLCPictureInPictureMediaControlling> mediaController;
@property(strong) OrvexPiPPresentation *broker;
@end
@implementation TestDrawable
- (BOOL)isMediaSeekable{return NO;}
- (id<OrvexPiPAVKitEvents>)orvexObserverForController:(AVPictureInPictureController*)c layer:(AVSampleBufferDisplayLayer*)l {self.broker=[[OrvexPiPPresentation alloc]initWithController:c layer:l session:@"typed" generation:7 initiallyEligible:YES];return self.broker;}
@end
@interface VLCPictureInPictureController:NSObject
@property(strong) TestDrawable *drawable;
@property(strong) AVPictureInPictureController *avPipController;
@property(strong) AVSampleBufferDisplayLayer *formalLayer;
@property(strong) id<OrvexPiPAVKitEvents> formalObserver;
@property(strong) OrvexPiPDrainLease *formalDrain;
@property BOOL formalClosed,formalObserving,formalPrepared,formalPreparing;
@property(strong) id formalMedia;
@property(copy) void (^stateChangeEventHandler)(BOOL);
@property(copy) NSString *drainRequestSession;
@property NSUInteger drainRequestGeneration;
@property(copy) NSUUID *drainRequestEpoch;
@property(strong) AVSampleBufferDisplayLayer *drainRequestLayer;
@property(weak) id<OrvexPiPDrainCompletionSink> drainRequestSink,drainBoundSink;
@property(strong) OrvexPiPDrainBinding *drainBinding;
@property BOOL drainCompletionSent;
- (void)formalPrepare:(AVSampleBufferDisplayLayer*)layer;
- (void)formalClose;
- (void)invalidatePlaybackState;
@end
@implementation VLCPictureInPictureController
- (void)invalidatePlaybackState {}
- (void)observeValueForKeyPath:(NSString*)keyPath ofObject:(id)object change:(NSDictionary*)change context:(void*)context {(void)keyPath;(void)object;(void)change;(void)context;}
'''+ '\n'.join(method(x) for x in names)+'''
@end
@interface TestSink:NSObject<OrvexPiPDrainCompletionSink>
@property(copy) BOOL (^bind)(OrvexPiPDrainBinding*);
@property(copy) void (^done)(OrvexPiPDrainBinding*,OrvexPiPDrainOutcome);
@property NSUInteger acks;
@property OrvexPiPDrainOutcome outcome;
@property(strong) OrvexPiPDrainBinding *binding;
@end
@implementation TestSink
- (BOOL)pipDrainWillBindBinding:(OrvexPiPDrainBinding*)b {self.binding=b;return self.bind?self.bind(b):YES;}
- (void)pipDrainDidDetachBinding:(OrvexPiPDrainBinding*)b outcome:(OrvexPiPDrainOutcome)o {self.acks++;self.outcome=o;if(self.done)self.done(b,o);}
@end
'''
tests='''
 for(int mode=0;mode<6;mode++){
  TestDrawable *d=[TestDrawable new];TestDrawable *media=[TestDrawable new];d.mediaController=media;
  VLCPictureInPictureController *o=[VLCPictureInPictureController new];o.drawable=d;
  TestSink *sink=[TestSink new];NSUUID *epoch=[NSUUID UUID];
  __weak VLCPictureInPictureController *weak=o;
  if(mode==1)sink.bind=^BOOL(OrvexPiPDrainBinding *v){(void)v;assertUnlocked(weak);[weak formalClose];return YES;};
  if(mode==2)sink.bind=^BOOL(OrvexPiPDrainBinding *v){(void)v;return NO;};
  if(mode==3)sink.bind=^BOOL(OrvexPiPDrainBinding *v){(void)v;[NSException raise:@"test" format:@"bind interrupted"];return YES;};
  __block BOOL checked=NO;
  sink.done=^(OrvexPiPDrainBinding *v,OrvexPiPDrainOutcome value){
   assertUnlocked(weak);
   check(!v.controller.contentSource && !v.controller.delegate && !weak.formalObserving);
   check([v.rendererEpoch isEqual:epoch] && [v.session isEqual:@"typed"] && v.generation==7 && v.layer==layer);
   check(OrvexReservedDrain!=nil); // cleanup callback precedes release; reentrant reserve denied
   check(![OrvexPiPDrainLease reserveController:v.controller layer:v.layer owner:weak]);
   check(value==OrvexPiPDrainOutcomeDidStop || value==OrvexPiPDrainOutcomeNeverStarted);
   [weak formalClose];checked=YES;
  };
  [o formalPrepare:layer drainSession:@"typed" generation:7 rendererEpoch:epoch sink:sink];
  AVPictureInPictureController *actual=sink.binding.controller;
  if(mode==0 || mode==4 || mode==5){
   check(o.formalPrepared && actual!=nil && sink.acks==0);
   OrvexPiPDrainBinding *wrong=[[OrvexPiPDrainBinding alloc]initWithSession:@"wrong" generation:9 rendererEpoch:[NSUUID UUID] controller:actual layer:layer];
   [o completeDrainBinding:wrong outcome:@"did-stop"];check(sink.acks==0);
   [o completeDrainBinding:sink.binding outcome:@"did-stop"];check(sink.acks==0); // still attached
   if(mode==4){actual.pictureInPicturePossible=YES;check([d.broker requestStartForSession:@"typed" generation:7]);[o pictureInPictureControllerDidStartPictureInPicture:actual];}
   if(mode==5){sink=nil;check(o.drainBoundSink==nil);}
   [o formalClose];
  }
  CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.01,false);
  if(mode==4){check(sink.acks==0 && OrvexReservedDrain!=nil);[o pictureInPictureControllerDidStopPictureInPicture:[AVPictureInPictureController new]];check(sink.acks==0);[o pictureInPictureControllerDidStartPictureInPicture:actual];check(sink.acks==0);[o pictureInPictureControllerDidStopPictureInPicture:actual];}
  check(!OrvexReservedDrain && !actual.delegate && !actual.contentSource);
  if(mode==2 || mode==5)check(!sink.acks && !checked);
  else {check(sink.acks==1 && checked);check(sink.outcome==(mode==4?OrvexPiPDrainOutcomeDidStop:OrvexPiPDrainOutcomeNeverStarted));}
  [o completeDrainBinding:sink.binding outcome:@"did-stop"];[o pictureInPictureControllerDidStopPictureInPicture:actual];check(sink.acks<2);
 }
'''
t=(r/'prototypes/modern-rn-adapter/PiPPresentationHost.mm').read_text()
t=t.replace('@implementation ContentSource @end','''@implementation ContentSource
- (instancetype)initWithSampleBufferDisplayLayer:(AVSampleBufferDisplayLayer*)l playbackDelegate:(id)d {(void)d;if((self=[super init]))self.sampleBufferDisplayLayer=l;return self;}
@end
#define AVPictureInPictureControllerContentSource ContentSource''').replace('@property(strong) AVSampleBufferDisplayLayer *sampleBufferDisplayLayer;','@property(strong) AVSampleBufferDisplayLayer *sampleBufferDisplayLayer;\n- (instancetype)initWithSampleBufferDisplayLayer:(AVSampleBufferDisplayLayer*)l playbackDelegate:(id)d;')
t=t.replace('@property int starts,stops;','@property int starts,stops;\n@property BOOL requiresLinearPlayback;\n+ (BOOL)isPictureInPictureSupported;\n- (instancetype)initWithContentSource:(ContentSource*)s;')
t=t.replace('@implementation AVPictureInPictureController','''@implementation AVPictureInPictureController
+ (BOOL)isPictureInPictureSupported{return YES;}
- (instancetype)initWithContentSource:(ContentSource*)s{if((self=[super init]))self.contentSource=s;return self;}''')
t=t.replace('// RENDERER',extra).replace('// FORWARDING_TESTS',tests)
(out/'typed-host.mm').write_text(t)
cmd=['xcrun','clang++','-fobjc-arc','-Wall','-Wextra','-Werror','-I',str(r/'prototypes/modern-rn-adapter'),'-I',str(r/'prototypes/modern-rn-adapter/renderer'),'-framework','Foundation','-framework','CoreFoundation',str(out/'typed-host.mm'),'-o',str(out/'typed-host')]
subprocess.run(cmd,check=True);subprocess.run([str(out/'typed-host')],check=True,timeout=10)
