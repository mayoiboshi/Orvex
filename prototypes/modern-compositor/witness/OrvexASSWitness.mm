#import "OrvexASSWitness.h"
#import <CoreVideo/CoreVideo.h>
static NSString *const Asset=@"e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2";
// Interior 3x3 probes avoid anti-aliased vector edges. RGB thresholds are a
// fixture witness, not an independent validation of the CI color transform.
static BOOL ColorAt(const uint8_t *base,size_t stride,int x,int y,int color) {
 for(int dy=-1;dy<=1;dy++)for(int dx=-1;dx<=1;dx++){
  const uint8_t *p=base+(y+dy)*stride+(x+dx)*4;
  if(p[3]<250)return NO;
  if(color==1){if(p[2]<235||p[1]<235||p[0]>20)return NO;}
  else if(color==2){if(p[2]<235||p[0]<235||p[1]>20)return NO;}
  else if(p[2]>180||p[1]>180||p[0]>180)return NO;
 }
 return YES;
}
static NSInteger Inspect(CMSampleBufferRef sample,int64_t tick,NSUInteger count) {
 if(!sample||tick<1||tick>=12000001||count>16)return -1;
 CVPixelBufferRef p=CMSampleBufferGetImageBuffer(sample);
 if(!p||CVPixelBufferGetPixelFormatType(p)!=kCVPixelFormatType_32BGRA||CVPixelBufferGetWidth(p)!=512||CVPixelBufferGetHeight(p)!=288||CVPixelBufferIsPlanar(p))return -1;
 if(CVPixelBufferLockBaseAddress(p,kCVPixelBufferLock_ReadOnly))return -1;
 NSInteger result=-1;
 const uint8_t *b=(const uint8_t *)CVPixelBufferGetBaseAddress(p);size_t stride=CVPixelBufferGetBytesPerRow(p);
 if(b&&stride>=512*4){
  BOOL a=ColorAt(b,stride,38,238,1)&&ColorAt(b,stride,80,238,1)&&ColorAt(b,stride,38,260,1)&&ColorAt(b,stride,80,260,0);
  BOOL z=ColorAt(b,stride,398,82,2)&&ColorAt(b,stride,438,82,2)&&ColorAt(b,stride,438,110,2)&&ColorAt(b,stride,398,110,0);
  BOOL empty=ColorAt(b,stride,38,238,0)&&ColorAt(b,stride,80,238,0)&&ColorAt(b,stride,38,260,0)&&ColorAt(b,stride,80,260,0)&&ColorAt(b,stride,398,82,0)&&ColorAt(b,stride,438,82,0)&&ColorAt(b,stride,438,110,0)&&ColorAt(b,stride,398,110,0);
  int64_t us=tick-1;
  if(us<1000000)result=(!count&&empty)?0:-1;
  else if(us<4000000)result=(count&&a&&!z)?1:-1;
  else if(us<7000000)result=(!count&&empty)?2:-1;
  else if(us<11000000)result=(count&&z&&!a)?3:-1;
  else result=(!count&&empty)?4:-1;
 }
 CVPixelBufferUnlockBaseAddress(p,kCVPixelBufferLock_ReadOnly);return result;
}
@implementation OrvexASSWitness {
 __weak OrvexComposedPublisher *_publisher;
 __weak id<OrvexASSFixtureDrawable> _drawable;
 BOOL _revoked;
 NSUInteger _stage;
 int64_t _lastTick;
}
@synthesize context=_context,rendererEpoch=_rendererEpoch;
- (instancetype)initWithContext:(id<OrvexASSFixtureContext>)context publisher:(OrvexComposedPublisher *)publisher drawable:(id<OrvexASSFixtureDrawable>)drawable {
 if(!context||!publisher||!drawable||![context.assetSHA256 isEqual:Asset]||![context.selectedTrackID isEqual:@"spu/3"]||![context.selectedCodec isEqual:@"ssa "]||![context.session isEqual:publisher.session]||context.generation!=publisher.generation)return nil;
 if((self=[super init])){_context=context;_rendererEpoch=publisher.rendererEpoch;_publisher=publisher;_drawable=drawable;}return self;
}
- (NSUInteger)stage {@synchronized(self){return _stage;}}
- (BOOL)isRevoked {BOOL r;@synchronized(self){r=_revoked;}OrvexComposedPublisher *publisher=_publisher;return r||!publisher||publisher.revoked||_context.isRevoked;}
- (BOOL)isValid {NSUInteger s=self.stage;return !self.isRevoked&&_context.isValid&&s>0;}
- (void)revoke {@synchronized(self){_revoked=YES;}}
- (BOOL)inspectSample:(CMSampleBufferRef)sample tick:(int64_t)tick regionCount:(NSUInteger)count {
 if(self.isRevoked||Inspect(sample,tick,count)<0){[self revoke];return NO;}
 @synchronized(self){if(_revoked||(_lastTick&&tick<_lastTick)){_revoked=YES;return NO;}_lastTick=tick;}
 return YES;
}
- (void)didEnqueueTuple:(OrvexOwnedCompositionTuple *)tuple binding:(OrvexPiPDrainBinding *)binding {
 NSAssert(NSThread.isMainThread,@"fixture witness commit");
 OrvexComposedPublisher *publisher=_publisher;
 if(self.isRevoked||!publisher||binding!=publisher.acceptedBinding||![binding.rendererEpoch isEqual:_rendererEpoch]||![tuple.sessionID isEqual:_context.session]||tuple.generation!=_context.generation)return;
 NSInteger observed=Inspect(tuple.sample,tuple.pictureTick,tuple.regionCount);
 if(observed<0){[self revoke];[publisher revoke];return;}
 BOOL changed=NO;BOOL contextValid=_context.isValid;
 @synchronized(self){
  if(_revoked)return;
  // Missing A/gap cannot be repaired by seeing B: a stale cue must not bootstrap.
  if(observed==1&&_stage==0&&contextValid){_stage=1;changed=YES;}
  else if(observed==2&&_stage==1){_stage=2;changed=YES;}
  else if(observed==3&&_stage==2){_stage=3;changed=YES;}
 }
 if(changed&&!self.isRevoked)[_drawable orvexASSFixtureWitnessDidChange:self controller:binding.controller layer:binding.layer];
}
@end
