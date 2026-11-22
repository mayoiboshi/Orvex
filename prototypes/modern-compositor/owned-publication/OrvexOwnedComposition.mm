#import "OrvexOwnedComposition.h"
static BOOL SameTime(CMTime a,CMTime b) {
 return a.value==b.value&&a.timescale==b.timescale&&a.flags==b.flags&&a.epoch==b.epoch;
}
@interface OrvexOwnedCompositionTuple ()
- (instancetype)initWithSample:(CMSampleBufferRef)sample timing:(CMSampleTimingInfo)timing
 tick:(int64_t)tick hasSubpicture:(BOOL)has order:(int64_t)order count:(NSUInteger)count
 epoch:(OrvexOwnedCompositionEpoch *)epoch;
@end
@implementation OrvexOwnedCompositionTuple
- (instancetype)initWithSample:(CMSampleBufferRef)sample timing:(CMSampleTimingInfo)timing
 tick:(int64_t)tick hasSubpicture:(BOOL)has order:(int64_t)order count:(NSUInteger)count
 epoch:(OrvexOwnedCompositionEpoch *)epoch {
 if((self=[super init])){_sample=(CMSampleBufferRef)CFRetain(sample);_timing=timing;_pictureTick=tick;
  _hasSubpicture=has;_spuOrder=order;_regionCount=count;_sessionID=[epoch.sessionID copy];
  _generation=epoch.generation;_epochID=epoch.epochID;}
 return self;
}
- (void)dealloc { if(_sample)CFRelease(_sample); }
@end
@implementation OrvexOwnedCompositionEpoch {
 __weak OrvexOwnedCompositionTuple *_inFlight;
 BOOL _invalidated,_scheduled,_hasPTS,_ready,_completed;
 CMTime _lastPTS;
 OrvexOwnedCompositionTuple *_pending;
}
- (instancetype)initWithSession:(NSString *)session generation:(uint64_t)generation
 renderer:(id)renderer layer:(id)layer controller:(id)controller {
 if(!session.length||!generation||!renderer||!layer||!controller)return nil;
 if((self=[super init])){_sessionID=[session copy];_generation=generation;_completed=YES;_epochID=[NSUUID UUID];
  _renderer=renderer;_layer=layer;_controller=controller;}
 return self;
}
- (BOOL)invalidated {@synchronized(self){return _invalidated||!_renderer||!_layer||!_controller;}}
- (void)invalidate {@synchronized(self){_invalidated=YES;_pending=nil;_ready=NO;}}
- (BOOL)stageSample:(CMSampleBufferRef)sample originalTiming:(CMSampleTimingInfo)timing
 pictureTick:(int64_t)tick hasSubpicture:(BOOL)has spuOrder:(int64_t)order regionCount:(NSUInteger)count
 renderer:(id)renderer layer:(id)layer controller:(id)controller {
 @synchronized(self) {
  CMSampleTimingInfo actual={};
  BOOL valid=!self.invalidated&&renderer&&layer&&controller&&renderer==_renderer&&layer==_layer&&controller==_controller&&
   sample&&CMSampleBufferDataIsReady(sample)&&CMSampleBufferGetNumSamples(sample)==1&&CMSampleBufferGetImageBuffer(sample)&&
   !CMSampleBufferGetSampleTimingInfo(sample,0,&actual)&&CMTIME_IS_NUMERIC(timing.presentationTimeStamp)&&timing.presentationTimeStamp.timescale>0&&
   SameTime(actual.presentationTimeStamp,timing.presentationTimeStamp)&&SameTime(actual.decodeTimeStamp,timing.decodeTimeStamp)&&SameTime(actual.duration,timing.duration)&&
   count<=16&&(has||(!count&&!order));
  if(valid&&_hasPTS)valid=timing.presentationTimeStamp.epoch==_lastPTS.epoch&&CMTimeCompare(timing.presentationTimeStamp,_lastPTS)>=0;
  if(!valid){[self invalidate];return NO;}
  _ready=NO;_hasPTS=YES;_lastPTS=timing.presentationTimeStamp;
  _pending=[[OrvexOwnedCompositionTuple alloc]initWithSample:sample timing:timing tick:tick hasSubpicture:has order:order count:count epoch:self];
  if(_scheduled)return YES;
  _scheduled=YES;
  // Capture only the mailbox, not a sample, raw VLC borrow or stale owner.
  dispatch_async(dispatch_get_main_queue(), ^{[self prepareForInspection];});
  return YES;
 }
}
- (void)prepareForInspection {
 NSAssert(NSThread.isMainThread,@"Composition inspection owner queue");
 @synchronized(self) {
  _scheduled=NO;
  if(self.invalidated){[self invalidate];return;}
  _ready=_pending!=nil;
 }
}
- (OrvexOwnedCompositionTuple *)claimReadyForSession:(NSString *)session
 generation:(uint64_t)generation renderer:(id)renderer layer:(id)layer controller:(id)controller {
 return [self claimForSession:session generation:generation renderer:renderer layer:layer controller:controller requireReady:YES];
}
- (OrvexOwnedCompositionTuple *)claimLatestForSession:(NSString *)session
 generation:(uint64_t)generation renderer:(id)renderer layer:(id)layer controller:(id)controller {
 return [self claimForSession:session generation:generation renderer:renderer layer:layer controller:controller requireReady:NO];
}
- (OrvexOwnedCompositionTuple *)claimForSession:(NSString *)session
 generation:(uint64_t)generation renderer:(id)renderer layer:(id)layer controller:(id)controller requireReady:(BOOL)requireReady {
 if(!NSThread.isMainThread)return nil;
 @synchronized(self) {
  if(self.invalidated||![session isEqualToString:_sessionID]||generation!=_generation||
   !renderer||renderer!=_renderer||!layer||layer!=_layer||!controller||controller!=_controller){[self invalidate];return nil;}
  if((requireReady&&!_ready)||!_pending||_inFlight||!_completed)return nil;
  OrvexOwnedCompositionTuple *tuple=_pending;_pending=nil;_ready=NO;_inFlight=tuple;_completed=NO;
  return tuple;
 }
}
- (BOOL)completeTuple:(OrvexOwnedCompositionTuple *)tuple epochID:(NSUUID *)epochID {
 @synchronized(self) {
  if(!tuple||tuple!=_inFlight||![epochID isEqual:_epochID]||![tuple.epochID isEqual:_epochID])return NO;
  _completed=YES;return YES;
 }
}
@end
