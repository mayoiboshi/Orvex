// Exactly one reserved binding per process. No timer, polling, decoder, raw C
// pointers or implicit successful detach. Main owns AVKit operations.
@interface OrvexPiPDrainLease : NSObject <OrvexPiPDrainGate>
+ (instancetype)reserveController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer owner:(id)owner;
- (void)beginDrain:(void (^)(NSString *outcome))completion;
- (void)willStart:(AVPictureInPictureController *)controller;
- (BOOL)didStart:(AVPictureInPictureController *)controller;
- (void)didStop:(AVPictureInPictureController *)controller;
@end
static OrvexPiPDrainLease *OrvexReservedDrain;
@implementation OrvexPiPDrainLease {
 AVPictureInPictureController *_controller;
 AVSampleBufferDisplayLayer *_layer;
 id _owner;
 NSLock *_lock;
 NSUInteger _eventRevision;
 BOOL _revoked,_issued,_active,_draining,_finished,_stopped;
 void (^_completion)(NSString *);
}
+ (instancetype)reserveController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer owner:(id)owner {
 NSAssert(NSThread.isMainThread,@"drain owner queue");
 if(OrvexReservedDrain || !controller || !layer || !owner || controller.contentSource.sampleBufferDisplayLayer!=layer)return nil;
 OrvexPiPDrainLease *lease=[self new];lease->_controller=controller;lease->_layer=layer;lease->_owner=owner;lease->_lock=[NSLock new];
 OrvexReservedDrain=lease;return lease;
}
- (BOOL)matchesController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer {
 NSAssert(NSThread.isMainThread,@"drain owner queue");
 return !_finished && controller==_controller && layer==_layer && controller.contentSource.sampleBufferDisplayLayer==_layer;
}
- (BOOL)registerStartForController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer {
 NSAssert(NSThread.isMainThread,@"drain owner queue");
 if(![self matchesController:controller layer:layer])return NO;
 [_lock lock];BOOL allowed=!_revoked&&!_issued&&!_draining;if(allowed)_issued=YES;[_lock unlock];return allowed;
}
- (void)revoke {[_lock lock];_revoked=YES;[_lock unlock];}
- (void)finish:(NSString *)outcome {
 NSAssert(NSThread.isMainThread,@"drain owner queue");
 __attribute__((objc_precise_lifetime)) OrvexPiPDrainLease *hold=self;
 (void)hold;
 if(_finished)return;_finished=YES;
 // Completion performs owner-specific observer/detach cleanup before releasing
 // the reserved slot. The local owner lease survives through that cleanup.
 __attribute__((objc_precise_lifetime)) id owner=_owner;void (^done)(NSString *)=_completion;_completion=nil;
 if(done)done(outcome);
 _owner=nil;_controller=nil;_layer=nil;
 if(OrvexReservedDrain==self)OrvexReservedDrain=nil;
 (void)owner;
}
- (void)beginDrain:(void (^)(NSString *))completion {
 NSAssert(NSThread.isMainThread,@"drain owner queue");
 if(_finished||_draining)return;
 [self revoke];_draining=YES;_completion=[completion copy];
 if(_stopped && !_active){[self finish:@"did-stop"];return;}
 if(!_issued && !_active){[self finish:@"never-started"];return;}
 [_controller stopPictureInPicture];
}
- (void)willStart:(AVPictureInPictureController *)controller {
 NSAssert(NSThread.isMainThread,@"drain owner queue");
 if(![self matchesController:controller layer:_layer])return;
 [_lock lock];BOOL stop=_revoked||!_issued||_draining;
 if(!_issued){_issued=YES;_revoked=YES;}[_lock unlock];
 _stopped=NO;if(stop)[controller stopPictureInPicture];
}
- (BOOL)didStart:(AVPictureInPictureController *)controller {
 NSAssert(NSThread.isMainThread,@"drain owner queue");
 __attribute__((objc_precise_lifetime)) OrvexPiPDrainLease *hold=self;(void)hold;
 if(![self matchesController:controller layer:_layer])return NO;
 NSUInteger event=++_eventRevision;
 _active=YES;_stopped=NO;
 [_lock lock];BOOL stop=_revoked||!_issued||_draining;if(!_issued)_revoked=YES;[_lock unlock];
 if(stop)[controller stopPictureInPicture]; // May synchronously deliver didStop.
 return !_finished && _active && event==_eventRevision;
}
- (void)didStop:(AVPictureInPictureController *)controller {
 NSAssert(NSThread.isMainThread,@"drain owner queue");
 if(![self matchesController:controller layer:_layer])return;
 ++_eventRevision;_active=NO;_stopped=YES;
 if(_draining)[self finish:@"did-stop"];
 // Before close, retain reservation and issued history. This experimental
 // binding allows one start only; a new binding waits for full drain.
}
@end
