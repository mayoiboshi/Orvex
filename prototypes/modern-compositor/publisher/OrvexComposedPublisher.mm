#import "OrvexComposedPublisher.h"
@implementation OrvexComposedPublisher {
 OrvexOwnedCompositionEpoch *_mailbox;
 OrvexPiPDrainBinding *_binding;
 id<OrvexComposedVisualObserver> _visualObserver;
 BOOL _revoked,_commitQueued,_committing,_hasEverBound;
 NSUInteger _committedFrames;
}
- (instancetype)initWithSession:(NSString *)session generation:(NSUInteger)generation
 renderer:(id<OrvexComposedPublisherRenderer>)renderer layer:(AVSampleBufferDisplayLayer *)layer
 sibling:(UIView *)sibling preparingController:(id)controller {
 NSAssert(NSThread.isMainThread,@"publisher creation");
 if(!session.length||!generation||!renderer||!layer||!sibling||!controller)return nil;
 if((self=[super init])){_session=[session copy];_generation=generation;_rendererEpoch=[NSUUID UUID];
  _renderer=renderer;_layer=layer;_sibling=sibling;_preparingController=controller;}
 return self;
}
- (BOOL)revoked {@synchronized(self){return _revoked||!_renderer||!_layer||!_sibling||!_preparingController;}}
- (NSUInteger)committedFrames {@synchronized(self){return _committedFrames;}}
- (OrvexPiPDrainBinding *)acceptedBinding {@synchronized(self){return _binding;}}
- (BOOL)hasEverBound {@synchronized(self){return _hasEverBound;}}
- (BOOL)installVisualObserver:(id<OrvexComposedVisualObserver>)observer {
 NSAssert(NSThread.isMainThread,@"visual observer installation");
 @synchronized(self){if(!observer||_visualObserver)return NO;_visualObserver=observer;}
 if(self.revoked)dispatch_async(dispatch_get_main_queue(),^{[observer composedPublisherWasRevoked:self];});
 return YES;
}
- (void)revoke {
 OrvexOwnedCompositionEpoch *mailbox;id<OrvexComposedVisualObserver> observer;BOOL first;
 @synchronized(self){first=!_revoked;_revoked=YES;mailbox=_mailbox;observer=_visualObserver;}
 [mailbox invalidate];
 if(first&&observer)dispatch_async(dispatch_get_main_queue(),^{[observer composedPublisherWasRevoked:self];});
}
- (BOOL)pipDrainWillBindBinding:(OrvexPiPDrainBinding *)binding {
 NSAssert(NSThread.isMainThread,@"publisher binding");
 id<OrvexComposedPublisherRenderer> renderer=_renderer;
 BOOL current=[renderer orvexOwnsComposedPublisher:self];
 BOOL sourceMatches=binding.controller.contentSource.sampleBufferDisplayLayer==_layer;
 @synchronized(self){
  if(self.revoked||_binding||!current||![binding.session isEqual:_session]||binding.generation!=_generation||
    ![binding.rendererEpoch isEqual:_rendererEpoch]||binding.layer!=_layer||!binding.controller||!sourceMatches)return NO;
  _binding=binding;_hasEverBound=YES;
  _mailbox=[[OrvexOwnedCompositionEpoch alloc]initWithSession:_session generation:_generation renderer:renderer layer:_layer controller:binding.controller];
  return _mailbox!=nil;
 }
}
- (void)pipDrainDidDetachBinding:(OrvexPiPDrainBinding *)binding outcome:(OrvexPiPDrainOutcome)outcome {
 NSAssert(NSThread.isMainThread,@"publisher detach");
 @synchronized(self){if(binding!=_binding)return;}
 // Both outcomes retire this publisher; neither resumes stock or replaces a view.
 [self revoke];
 id<OrvexComposedVisualObserver> observer;
 @synchronized(self){observer=_visualObserver;}
 [observer composedPublisher:self detachedBinding:binding outcome:outcome];
 @synchronized(self){_binding=nil;_mailbox=nil;_visualObserver=nil;}
}
- (BOOL)submitSample:(CMSampleBufferRef)sample originalTiming:(CMSampleTimingInfo)timing
 pictureTick:(int64_t)tick hasSubpicture:(BOOL)has spuOrder:(int64_t)order regionCount:(NSUInteger)count {
 OrvexOwnedCompositionEpoch *mailbox;OrvexPiPDrainBinding *binding;
 @synchronized(self){if(self.revoked||!_binding)return NO;mailbox=_mailbox;binding=_binding;}
 BOOL accepted=[mailbox stageSample:sample originalTiming:timing pictureTick:tick hasSubpicture:has spuOrder:order regionCount:count renderer:_renderer layer:_layer controller:binding.controller];
 if(!accepted){[self revoke];return NO;}
 @synchronized(self){if(self.revoked)return NO;if(_commitQueued)return YES;_commitQueued=YES;}
 dispatch_async(dispatch_get_main_queue(),^{@autoreleasepool{[self commitLatest];}});
 return YES;
}
- (void)commitLatest {
 NSAssert(NSThread.isMainThread,@"publisher commit");
 OrvexOwnedCompositionEpoch *mailbox;OrvexPiPDrainBinding *binding;
 @synchronized(self){_commitQueued=NO;if(self.revoked)return;mailbox=_mailbox;binding=_binding;}
 id<OrvexComposedPublisherRenderer> renderer=_renderer;
 if(![renderer orvexOwnsComposedPublisher:self]||binding.controller.contentSource.sampleBufferDisplayLayer!=_layer){[self revoke];return;}
 OrvexOwnedCompositionTuple *tuple=[mailbox claimLatestForSession:_session generation:_generation renderer:renderer layer:_layer controller:binding.controller];
 if(!tuple)return;
 AVSampleBufferDisplayLayer *layer=_layer;UIView *sibling=_sibling;
 @synchronized(self){
  // Commit linearizes here. Concurrent later revoke may leave this one already
  // admitted frame finishing only on its captured OLD visual binding.
  if(self.revoked||_committing||binding!=_binding){[mailbox completeTuple:tuple epochID:mailbox.epochID];return;}
  _committing=YES;
 }
 @try {
  if(!layer||!sibling||layer.status==AVQueuedSampleBufferRenderingStatusFailed){[self revoke];return;}
  // Fresh composed mode never drew stock/SPU. Main serial transaction touches
  // only captured views, and does not invoke AV/UI operations under our lock.
  sibling.hidden=YES;
  [layer enqueueSampleBuffer:tuple.sample];
  if(layer.status==AVQueuedSampleBufferRenderingStatusFailed)[self revoke];
  else {@synchronized(self){_committedFrames++;}}
 } @catch(NSException *exception){(void)exception;[self revoke];}
 @finally {
  [mailbox completeTuple:tuple epochID:mailbox.epochID];
  @synchronized(self){_committing=NO;}
 }
}
@end
