#import "OrvexComposedPublisher.h"
#import "OrvexVoutShadowAdapter.h"
#import "OrvexPiPDrainBinding.inc"
#define ORVEX_COMPOSED_PUBLISHER 1
@interface OrvexComposedPublisher (HostInterleaving)
- (void)commitLatest;
@end
@implementation UIView
- (void)drawSubpicture:(id)cue{self.draws++;self.lastCue=cue;}
@end
@implementation AVSampleBufferDisplayLayer
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample{if(_lastSample)CFRelease(_lastSample);_lastSample=(CMSampleBufferRef)CFRetain(sample);self.enqueues++;if(self.duringEnqueue)self.duringEnqueue();}
- (void)dealloc{if(_lastSample)CFRelease(_lastSample);}
@end
@implementation AVPictureInPictureControllerContentSource @end
@implementation AVPictureInPictureController @end
static int checks;
static void check(BOOL ok,const char*why){checks++;if(!ok){fprintf(stderr,"FAIL %s\n",why);exit(2);}}
// FIXTURES
@interface Formal:NSObject<OrvexPiPDrainPreparing>
@property(strong)AVPictureInPictureController*actual;
@property(strong)OrvexPiPDrainBinding*binding;
@property BOOL refuse;
@end
@implementation Formal
- (void)formalPrepare:(AVSampleBufferDisplayLayer*)layer drainSession:(NSString*)session generation:(NSUInteger)generation rendererEpoch:(NSUUID*)epoch sink:(id<OrvexPiPDrainCompletionSink>)sink{
 if(self.refuse)return;
 self.actual=[AVPictureInPictureController new];self.actual.contentSource=[AVPictureInPictureControllerContentSource new];self.actual.contentSource.sampleBufferDisplayLayer=layer;
 self.binding=[[OrvexPiPDrainBinding alloc]initWithSession:session generation:generation rendererEpoch:epoch controller:self.actual layer:layer];
 check([sink pipDrainWillBindBinding:self.binding],"actual prepare splice receives accepted binding");
}
@end
@interface VLCSampleBufferDisplayView:NSObject
@property(strong)AVSampleBufferDisplayLayer*displayLayer;
@end
@implementation VLCSampleBufferDisplayView @end
@interface VLCSampleBufferSubpicture:NSObject @end
@implementation VLCSampleBufferSubpicture @end
@interface VLCSampleBufferSubpictureView:UIView @end
@implementation VLCSampleBufferSubpictureView @end
@interface Drawable:NSObject<OrvexComposedPublisherDrawable>
@property(copy)NSDictionary*context;
@end
@implementation Drawable
- (NSDictionary*)orvexComposedPublisherContext{return self.context;}
@end
static id currentDrawable;
#undef var_InheritAddress
#define var_InheritAddress HostInheritAddress
static void*HostInheritAddress(vout_display_t*vd,const char*name){(void)vd;(void)name;return (__bridge void*)currentDrawable;}
@interface VLCSampleBufferDisplay:NSObject<OrvexComposedPublisherRenderer>{
 @public NSDictionary*_orvexCompositionContext;OrvexComposedPublisher*_orvexPublisher;BOOL _formalClosed;
}
@property(strong)AVSampleBufferDisplayLayer*displayLayer;
@property(strong)VLCSampleBufferSubpictureView*spuView;
@property(strong)VLCSampleBufferSubpicture*subpicture;
@property(strong)Formal*formalController;
@property NSUInteger stockPrepares;
@property BOOL formalClosed;
- (void)preparePictureInPicture;
- (void)readContext:(vout_display_t*)vd;
@end
@implementation VLCSampleBufferDisplay
- (void)preparePictureInPicture{self.stockPrepares++;}
- (void)readContext:(vout_display_t*)vd {
// ACTUAL_CONTEXT
}
// ACTUAL_OWNS
@end
static bool IsSubpictureDrawNeeded(vout_display_t*vd,const vlc_render_subpicture*spu){(void)spu;VLCSampleBufferDisplay*sys=(__bridge VLCSampleBufferDisplay*)vd->sys;sys.subpicture=[VLCSampleBufferSubpicture new];return true;}
// ACTUAL_RENDER_SUBPICTURE
static void prepare(VLCSampleBufferDisplay*sys){VLCSampleBufferDisplayView*displayView=[VLCSampleBufferDisplayView new];displayView.displayLayer=sys.displayLayer;VLCSampleBufferSubpictureView*spuView=sys.spuView;
// ACTUAL_PREPARE
[sys preparePictureInPicture];
}
static void submit(OrvexComposedPublisher*framePublisher,const picture_t*pic,const vlc_render_subpicture*fixtureSpu,CMSampleBufferRef sampleBuffer,CMSampleBufferRef candidate,OrvexComposeStatus status){BOOL composedIntent=YES,composedSubmitted=NO;
// ACTUAL_SUBMIT
if(!composedSubmitted)[framePublisher revoke];
}
static VLCSampleBufferDisplay*renderer(BOOL composed){VLCSampleBufferDisplay*r=[VLCSampleBufferDisplay new];r.displayLayer=[AVSampleBufferDisplayLayer new];r.spuView=[VLCSampleBufferSubpictureView new];r.formalController=[Formal new];if(composed){Drawable*d=[Drawable new];d.context=@{@"session":@"s",@"generation":@1};currentDrawable=d;}else currentDrawable=[NSObject new];[r readContext:NULL];currentDrawable=nil;return r;}
static void drain(){CFRunLoopRunInMode(kCFRunLoopDefaultMode,.03,false);}
int main(){@autoreleasepool{
 VLCSampleBufferDisplay*r=renderer(YES);prepare(r);OrvexComposedPublisher*p=r->_orvexPublisher;check(p&&r.spuView.hidden&&r.stockPrepares==0,"fresh prepare creates bound publisher and suppresses sibling");
 CMSampleBufferRef original=sample(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);video_format_t source=fmt(),display=source;picture_t pic={};pic.format=source;pic.date=VLC_TICK_0+733000;vout_display_place_t place={.x=2,.y=4,.width=8,.height=8};vout_display_t vd={};vd.source=&source;vd.fmt=&display;vd.place=&place;
 uint8_t argb[4]={255,255,0,0};picture_t cue={};cue.format.i_chroma=VLC_CODEC_ARGB;cue.format.i_visible_width=cue.format.i_visible_height=1;cue.i_planes=1;cue.p[0].p_pixels=argb;cue.p[0].i_pitch=4;cue.p[0].i_lines=1;cue.p[0].i_pixel_pitch=4;subpicture_region_rendered region={.p_picture=&cue,.place=place,.i_alpha=128};subpicture_region_rendered*ptr=&region;vlc_render_subpicture spu={};spu.regions.data=&ptr;spu.regions.size=spu.regions.cap=1;spu.i_order=9;
 OrvexVoutShadowAdapter*a=[[OrvexVoutShadowAdapter alloc]initWithSoftware:YES];
 auto stage=[&](OrvexComposedPublisher*pub,const vlc_render_subpicture*current){@autoreleasepool{OrvexComposeStatus status;CMSampleBufferRef c=[a copyCandidateForDisplay:&vd picture:&pic subpicture:current original:original directCVPX:YES status:&status];check(c&&status==OrvexComposeOK,"real adapter candidate");submit(pub,&pic,current,original,c,status);CFRelease(c);}};
 stage(p,&spu);check(r.displayLayer.enqueues==0,"no producer thread enqueue");drain();check(p.committedFrames==1&&r.displayLayer.enqueues==1&&r.spuView.hidden,"main publisher enqueues real owned cue sample");pixel(r.displayLayer.lastSample,188,0,187,"published current rendered cue pixels");CMSampleTimingInfo t,u;CMSampleBufferGetSampleTimingInfo(original,0,&t);CMSampleBufferGetSampleTimingInfo(r.displayLayer.lastSample,0,&u);check(same(t.presentationTimeStamp,u.presentationTimeStamp)&&same(t.decodeTimeStamp,u.decodeTimeStamp)&&same(t.duration,u.duration),"published exact timing");
 stage(p,NULL);drain();pixel(r.displayLayer.lastSample,0,0,255,"published cue gap no stale subtitle");vd.sys=(decltype(vd.sys))(__bridge void*)r;RenderSubpicture(&vd,&spu);drain();check(r.spuView.draws==0,"actual RenderSubpicture composed mode never schedules sibling");
 for(int i=0;i<100;i++)stage(p,&spu);drain();check(r.displayLayer.enqueues==3,"100 stages coalesced to one latest commit");
 stage(p,NULL);[p revoke];drain();check(r.displayLayer.enqueues==3&&p.revoked,"revocation before main admission blocks queued output");
 VLCSampleBufferDisplay*stock=renderer(NO);prepare(stock);check(stock.stockPrepares==1&&!stock->_orvexPublisher&&!stock.spuView.hidden,"non-opt-in uses unchanged stock prepare");vout_display_t svd={};svd.sys=(decltype(svd.sys))(__bridge void*)stock;RenderSubpicture(&svd,&spu);stock.subpicture=[VLCSampleBufferSubpicture new];drain();check(stock.spuView.draws==1&&stock.spuView.lastCue==stock.subpicture,"stock queued draw retains original latest-cue behavior");
 RenderSubpicture(&svd,&spu);stock->_orvexCompositionContext=@{@"session":@"s",@"generation":@2};drain();check(stock.spuView.draws==1,"old queued stock cue cannot draw after composed intent");
 stock->_orvexCompositionContext=nil;RenderSubpicture(&svd,&spu);UIView*oldView=stock.spuView;stock.spuView=[VLCSampleBufferSubpictureView new];drain();check(oldView.draws==1&&!stock.spuView.draws,"old queued cue cannot draw into newer view");
 VLCSampleBufferDisplay*n=renderer(YES);prepare(n);OrvexComposedPublisher*np=n->_orvexPublisher;stage(np,&spu);n->_orvexPublisher=nil;drain();check(np.revoked&&n.displayLayer.enqueues==0,"newer renderer owner prevents pending publish");
 n=renderer(YES);prepare(n);np=n->_orvexPublisher;stage(np,&spu);submit(np,&pic,NULL,original,NULL,OrvexComposeUnsupported);drain();check(np.revoked&&n.displayLayer.enqueues==0,"unsupported revokes pending and never substitutes stock");
 n=renderer(YES);prepare(n);np=n->_orvexPublisher;n.displayLayer.status=AVQueuedSampleBufferRenderingStatusFailed;stage(np,NULL);drain();check(np.revoked&&n.displayLayer.enqueues==0,"failed layer prevents commit");
 n=renderer(YES);prepare(n);np=n->_orvexPublisher;__weak OrvexComposedPublisher*weak=np;n.displayLayer.duringEnqueue=^{[weak revoke];};stage(np,&spu);drain();check(np.revoked&&n.displayLayer.enqueues==1,"reentrant revoke permits only already-admitted old frame");stage(np,NULL);drain();check(n.displayLayer.enqueues==1,"revoked publisher never enqueues again");
 n=renderer(YES);prepare(n);np=n->_orvexPublisher;stage(np,NULL);[np pipDrainDidDetachBinding:n.formalController.binding outcome:OrvexPiPDrainOutcomeDidStop];drain();check(np.revoked&&n.displayLayer.enqueues==0,"typed detach revokes exact pending publisher no restoration");
 n=renderer(YES);prepare(n);np=n->_orvexPublisher;stage(np,NULL);[np pipDrainDidDetachBinding:r.formalController.binding outcome:OrvexPiPDrainOutcomeDidStop];drain();check(!np.revoked&&n.displayLayer.enqueues==1,"old binding detach cannot affect new publisher");
 n=renderer(YES);prepare(n);np=n->_orvexPublisher;stage(np,NULL);[np commitLatest];check(n.displayLayer.enqueues==1,"main claimLatest does not lose frame before queued ready notification");drain();check(n.displayLayer.enqueues==1,"delayed ready/commit block cannot duplicate output");
 CFRelease(original);printf("PASS %d actual publisher/splice/cue/ownership assertions; fake AVKit, real compositor\n",checks);
}}
