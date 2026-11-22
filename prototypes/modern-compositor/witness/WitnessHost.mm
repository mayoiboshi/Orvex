#import "OrvexASSWitness.h"
#import "OrvexPiPDrainBinding.inc"
@implementation UIColor @end
@implementation UIView @end
@implementation UITapGestureRecognizer @end
@implementation AVPictureInPictureControllerContentSource @end
@implementation AVPictureInPictureController @end
@implementation AVSampleBufferDisplayLayer
- (void)enqueueSampleBuffer:(CMSampleBufferRef)s {if(_lastSample)CFRelease(_lastSample);_lastSample=(CMSampleBufferRef)CFRetain(s);_enqueues++;if(_duringEnqueue)_duringEnqueue();}
- (void)dealloc{if(_lastSample)CFRelease(_lastSample);}
@end
@interface Context:NSObject<OrvexASSFixtureContext>
@property(nonatomic,copy)NSString *session,*assetSHA256,*selectedTrackID,*selectedCodec;
@property(nonatomic) NSUInteger generation;
@property BOOL valid,revoked;
@end
@implementation Context
- (BOOL)isValid{return _valid&&!_revoked;}- (BOOL)isRevoked{return _revoked;}
@end
@interface Owner:NSObject<OrvexComposedPublisherRenderer,OrvexASSFixtureDrawable>
@property(strong)Context*context;
@property(strong)OrvexComposedPublisher*publisher;
@property NSUInteger notifications;
- (NSDictionary*)activate:(id)provided;
@end
@implementation Owner
- (NSDictionary*)activate:(id)provided {
 NSDictionary *_orvexCompositionContext=nil;
 id<OrvexASSFixtureContext> _orvexASSContext=nil;
 __weak id<OrvexASSFixtureDrawable> _orvexASSDrawable=nil;
 // ACTUAL_CONTEXT
 if(_orvexASSContext && _orvexASSDrawable!=provided)return nil;
 return _orvexCompositionContext;
}
- (BOOL)orvexOwnsComposedPublisher:(OrvexComposedPublisher*)p{return p==_publisher;}
- (id<OrvexASSFixtureContext>)orvexASSFixtureContext{return _context;}
- (void)orvexASSFixtureDidCreateEvidence:(id<OrvexASSFixtureEvidence>)e{(void)e;}
- (void)orvexASSFixtureWitnessDidChange:(id<OrvexASSFixtureEvidence>)e controller:(AVPictureInPictureController*)c layer:(AVSampleBufferDisplayLayer*)l{(void)e;(void)c;(void)l;_notifications++;}
@end
static int tests;
static void check(BOOL b,const char*s){tests++;if(!b){fprintf(stderr,"FAIL %s\n",s);exit(2);}}
static void drain(){for(int i=0;i<12;i++)[[NSRunLoop currentRunLoop]runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.001]];}
static CMSampleBufferRef sample(int kind,int64_t pts){
 CVPixelBufferRef p=NULL;check(!CVPixelBufferCreate(NULL,512,288,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{}},&p),"create fixture output");
 CVPixelBufferLockBaseAddress(p,0);uint8_t*b=(uint8_t*)CVPixelBufferGetBaseAddress(p);size_t stride=CVPixelBufferGetBytesPerRow(p);
 for(int y=0;y<288;y++)for(int x=0;x<512;x++){uint8_t*q=b+y*stride+x*4;q[0]=50;q[1]=40;q[2]=25;q[3]=255;
 BOOL a=(x>=32&&x<116&&y>=232&&y<244)||(x>=32&&x<52&&y>=244&&y<268);
 BOOL z=(x>=392&&x<444&&y>=76&&y<90)||(x>=428&&x<444&&y>=90&&y<116);
 if((kind==1&&a)||(kind==2&&z)){q[2]=255;q[1]=kind==1?255:0;q[0]=kind==1?0:255;}}
 CVPixelBufferUnlockBaseAddress(p,0);CMVideoFormatDescriptionRef f=NULL;CMVideoFormatDescriptionCreateForImageBuffer(NULL,p,&f);CMSampleTimingInfo t={CMTimeMake(1,20),CMTimeMake(pts,1000000),kCMTimeInvalid};CMSampleBufferRef s=NULL;CMSampleBufferCreateReadyWithImageBuffer(NULL,p,f,&t,&s);CFRelease(f);CFRelease(p);return s;
}
static void send(Owner*o,CMSampleBufferRef s,int64_t tick,NSUInteger count){CMSampleTimingInfo t={};CMSampleBufferGetSampleTimingInfo(s,0,&t);[o.publisher submitSample:s originalTiming:t pictureTick:tick hasSubpicture:count>0 spuOrder:count?7:0 regionCount:count];drain();}
typedef int64_t vlc_tick_t;
#define VLC_TICK_FROM_SEC(x) ((x)*1000000LL)
static vlc_tick_t fakeNow=1000000;
static vlc_tick_t vlc_tick_now(){return fakeNow;}
struct PrerollSys {id<OrvexASSFixtureContext> _orvexASSContext;NSUInteger _orvexASSPrerollCount;vlc_tick_t _orvexASSPrerollStart;};
struct PrerollPic {BOOL b_force;};
static void actualPreroll(PrerollSys *sys,PrerollPic *pic,OrvexComposedPublisher *framePublisher){BOOL composedIntent=YES;
 // ACTUAL_PREROLL
}
int main(){@autoreleasepool{
 Owner*o=[Owner new];Context*c=[Context new];c.session=@"fixture";c.generation=1;c.assetSHA256=@"e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2";c.selectedTrackID=@"spu/3";c.selectedCodec=@"ssa ";o.context=c;
 check([[o activate:o][@"session"] isEqual:c.session],"actual renderer activates ASS-only protocol without generic conformance");
 check(![o activate:[NSObject new]],"ordinary drawable cannot activate context");
 AVSampleBufferDisplayLayer*l=[AVSampleBufferDisplayLayer new];UIView*v=[UIView new];NSObject*preparer=[NSObject new];
 o.publisher=[[OrvexComposedPublisher alloc]initWithSession:c.session generation:c.generation renderer:o layer:l sibling:v preparingController:preparer];
 OrvexASSWitness*w=[[OrvexASSWitness alloc]initWithContext:c publisher:o.publisher drawable:o];o.publisher.fixtureWitness=w;
 AVPictureInPictureController*av=[AVPictureInPictureController new];av.contentSource=[AVPictureInPictureControllerContentSource new];av.contentSource.sampleBufferDisplayLayer=l;
 OrvexPiPDrainBinding*binding=[[OrvexPiPDrainBinding alloc]initWithSession:c.session generation:c.generation rendererEpoch:o.publisher.rendererEpoch controller:av layer:l];check([o.publisher pipDrainWillBindBinding:binding],"real publisher bind");
 CMSampleBufferRef empty=sample(0,1),a=sample(1,2000001),gap=sample(0,5000001),b=sample(2,8000001);
 send(o,empty,1,0);check(!w.isValid&&!w.isRevoked&&w.stage==0,"initial no cue dormant");send(o,a,2000001,2);check(!w.isValid&&w.stage==0,"pixels without ACK cannot grant");c.valid=YES;send(o,a,2000001,2);check(w.isValid&&w.stage==1&&o.notifications==1&&l.lastSample==a,"same enqueued A tuple grants after ACK");send(o,gap,5000001,0);check(w.isValid&&w.stage==2&&o.notifications==2,"current gap clears A in same layer");send(o,b,8000001,2);check(w.isValid&&w.stage==3&&o.notifications==3,"distinct B after gap");
 check(![w inspectSample:a tick:9000001 regionCount:2]&&w.isRevoked&&!w.isValid,"stale A at B time synchronously revokes before dispatch");
 c.selectedTrackID=@"spu/2";check(![[OrvexASSWitness alloc]initWithContext:c publisher:o.publisher drawable:o],"wrong actual track rejected");c.selectedTrackID=@"spu/3";c.assetSHA256=@"wrong";check(![[OrvexASSWitness alloc]initWithContext:c publisher:o.publisher drawable:o],"wrong asset rejected");

 c.assetSHA256=@"e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2";
 auto fresh=[&](){return [[OrvexASSWitness alloc]initWithContext:c publisher:o.publisher drawable:o];};
 check(![fresh() inspectSample:a tick:5000001 regionCount:2],"A pixels during gap rejected");
 check(![fresh() inspectSample:b tick:2000001 regionCount:2],"B pixels during A rejected");
 check(![fresh() inspectSample:empty tick:2000001 regionCount:0],"missing actual A cannot grant");
 check(![fresh() inspectSample:gap tick:5000001 regionCount:2],"gap with live regions rejected");
 check(![fresh() inspectSample:a tick:2000001 regionCount:0],"marker without same-call SPU rejected");
 check(![fresh() inspectSample:a tick:2000001 regionCount:17],"region budget enforced");
 check(![fresh() inspectSample:empty tick:0 regionCount:0],"invalid media PTS rejected");
 OrvexASSWitness*ordered=fresh();check([ordered inspectSample:b tick:8000001 regionCount:2]&&![ordered inspectSample:a tick:2000001 regionCount:2],"backwards epoch media PTS rejected");
 c.selectedCodec=@"ass";check(!fresh(),"codec spelling cannot substitute exact runtime fourcc");c.selectedCodec=@"ssa ";
 OrvexASSWitness*late=fresh();c.revoked=YES;check(!late.isValid&&late.isRevoked,"context revocation synchronous without notification");c.revoked=NO;
 send(o,a,9000001,2);check(o.publisher.revoked,"actual submit invalid witness revokes publisher");

 o.publisher=[[OrvexComposedPublisher alloc]initWithSession:c.session generation:c.generation renderer:o layer:l sibling:v preparingController:preparer];
 PrerollSys ps={c,0,0};PrerollPic pp={YES};for(int i=0;i<64;i++)actualPreroll(&ps,&pp,o.publisher);
 check(!o.publisher.revoked&&ps._orvexASSPrerollCount==64,"actual forced startup stays dormant through bounded budget");actualPreroll(&ps,&pp,o.publisher);check(o.publisher.revoked,"actual 65th forced frame explicitly revokes");
 o.publisher=[[OrvexComposedPublisher alloc]initWithSession:c.session generation:c.generation renderer:o layer:l sibling:v preparingController:preparer];
 PrerollSys timed={c,1,1000000};fakeNow=6000001;actualPreroll(&timed,&pp,o.publisher);check(o.publisher.revoked,"actual elapsed startup budget explicitly revokes");
 CFRelease(empty);CFRelease(a);CFRelease(gap);CFRelease(b);
 printf("PASS %d actual publisher fixture witness assertions; synthetic pixels, fake AVKit\n",tests);
}return 0;}
