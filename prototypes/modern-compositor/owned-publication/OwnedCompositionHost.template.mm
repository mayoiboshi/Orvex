#import "OrvexOwnedComposition.h"
#import "OrvexVoutShadowAdapter.h"
static int checks;
static void check(BOOL ok,const char*why){checks++;if(!ok){fprintf(stderr,"FAIL %s\n",why);exit(2);}}
// FIXTURES
@interface HostRenderer:NSObject {
 @public OrvexOwnedCompositionEpoch *_orvexOwnedEpoch;
}
@property(strong)id displayLayer,formalController;
@end
@implementation HostRenderer @end
static void splice(HostRenderer*sys,const picture_t*pic,const vlc_render_subpicture*fixtureSpu,CMSampleBufferRef sampleBuffer,CMSampleBufferRef candidate,OrvexComposeStatus status){
 OrvexOwnedCompositionEpoch *ownedEpoch=sys->_orvexOwnedEpoch; BOOL ownedPrepared=NO;
 // ACTUAL_SPLICE
 if(!ownedPrepared)[ownedEpoch invalidate];
}
static void drain(){CFRunLoopRunInMode(kCFRunLoopDefaultMode,.01,false);}
static OrvexOwnedCompositionEpoch*epoch(HostRenderer*r){return [[OrvexOwnedCompositionEpoch alloc]initWithSession:@"session" generation:3 renderer:r layer:r.displayLayer controller:r.formalController];}
static OrvexOwnedCompositionTuple*claim(HostRenderer*r,OrvexOwnedCompositionEpoch*e){return [e claimReadyForSession:@"session" generation:3 renderer:r layer:r.displayLayer controller:r.formalController];}
int main(){@autoreleasepool{
 HostRenderer*r=[HostRenderer new];r.displayLayer=[NSObject new];r.formalController=[NSObject new];r->_orvexOwnedEpoch=epoch(r);OrvexOwnedCompositionEpoch*e=r->_orvexOwnedEpoch;
 CMSampleBufferRef original=sample(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);CMSampleTimingInfo timing;CMSampleBufferGetSampleTimingInfo(original,0,&timing);
 video_format_t source=fmt(),display=source;picture_t pic={};pic.format=source;pic.date=VLC_TICK_0+733000;vout_display_place_t place={.x=2,.y=4,.width=8,.height=8};vout_display_t vd={};vd.source=&source;vd.fmt=&display;vd.place=&place;
 uint8_t argb[4]={255,255,0,0};picture_t cue={};cue.format.i_chroma=VLC_CODEC_ARGB;cue.format.i_visible_width=cue.format.i_visible_height=1;cue.i_planes=1;cue.p[0].p_pixels=argb;cue.p[0].i_pitch=4;cue.p[0].i_lines=1;cue.p[0].i_pixel_pitch=4;subpicture_region_rendered region={.p_picture=&cue,.place=place,.i_alpha=128};subpicture_region_rendered*ptr=&region;vlc_render_subpicture spu={};spu.regions.data=&ptr;spu.regions.size=spu.regions.cap=1;spu.i_order=77;
 OrvexVoutShadowAdapter*a=[[OrvexVoutShadowAdapter alloc]initWithSoftware:YES];
 auto stage=[&](const vlc_render_subpicture*current){@autoreleasepool{OrvexComposeStatus status;CMSampleBufferRef c=[a copyCandidateForDisplay:&vd picture:&pic subpicture:current original:original directCVPX:YES status:&status];check(c&&status==OrvexComposeOK,"actual adapter composed pool candidate");splice(r,&pic,current,original,c,status);CFRelease(c);}};
 stage(&spu);check(!claim(r,e),"not claimable before owner queue preparation");drain();
 @autoreleasepool{OrvexOwnedCompositionTuple*t=claim(r,e);check(t&&t.sample&&t.hasSubpicture&&t.spuOrder==77&&t.regionCount==1,"owned same-call SPU scalars");check(same(t.timing.presentationTimeStamp,timing.presentationTimeStamp)&&same(t.timing.duration,timing.duration)&&same(t.timing.decodeTimeStamp,timing.decodeTimeStamp),"exact complete timing including CM epoch");check(t.pictureTick==pic.date&&t.generation==3&&[t.sessionID isEqual:@"session"],"session and picture tick copied");argb[1]=0;argb[2]=255;spu.i_order=78;pixel(t.sample,188,0,187,"borrow mutated after compose leaves owned red cue");
 stage(NULL);drain();check(!claim(r,e),"busy in-flight cannot claim second tuple");check(![e completeTuple:t epochID:[NSUUID UUID]],"wrong completion epoch rejected");check([e completeTuple:t epochID:e.epochID],"matching completion accepted");check(!claim(r,e),"completion alone cannot exceed live surface budget");}
 @autoreleasepool{OrvexOwnedCompositionTuple*t=claim(r,e);check(t&&!t.hasSubpicture&&!t.regionCount&&!t.spuOrder,"cue gap is explicit same-frame tuple");pixel(t.sample,0,0,255,"gap has no previous cue pixels");[e completeTuple:t epochID:e.epochID];}
 for(int i=0;i<100;i++)stage(&spu);drain();@autoreleasepool{OrvexOwnedCompositionTuple*t=claim(r,e);check(t.spuOrder==78,"single latest pending survives 100 replacements within pool3");pixel(t.sample,0,188,187,"latest green cue bytes");[e completeTuple:t epochID:e.epochID];}
 stage(NULL);[e invalidate];drain();check(e.invalidated&&!claim(r,e),"revoke clears pending before delayed preparation");
 OrvexOwnedCompositionEpoch*fresh=epoch(r);check(![fresh.epochID isEqual:e.epochID],"same session/gen/object tuple fresh UUID prevents ABA");r->_orvexOwnedEpoch=fresh;stage(NULL);drain();@autoreleasepool{OrvexOwnedCompositionTuple*t=claim(r,fresh);check(t&&![e completeTuple:t epochID:e.epochID],"old epoch cannot complete fresh tuple");[fresh completeTuple:t epochID:fresh.epochID];}
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);r.displayLayer=[NSObject new];drain();check(!claim(r,e)&&e.invalidated,"layer replacement refuses queued sample");
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);drain();check(![e claimReadyForSession:@"other" generation:3 renderer:r layer:r.displayLayer controller:r.formalController]&&e.invalidated,"session mismatch revokes");
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);CMSampleTimingInfo wrong=timing;wrong.presentationTimeStamp.epoch++;check(![e stageSample:original originalTiming:wrong pictureTick:pic.date hasSubpicture:NO spuOrder:0 regionCount:0 renderer:r layer:r.displayLayer controller:r.formalController]&&e.invalidated,"timing mismatch cannot publish");
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);OrvexComposeStatus status=OrvexComposeUnsupported;splice(r,&pic,NULL,original,NULL,status);drain();check(e.invalidated&&!claim(r,e),"unsupported exact splice clears previous candidate");
 OrvexOwnedCompositionEpoch*dead;@autoreleasepool{HostRenderer*x=[HostRenderer new];x.displayLayer=[NSObject new];x.formalController=[NSObject new];dead=epoch(x);[dead stageSample:original originalTiming:timing pictureTick:pic.date hasSubpicture:NO spuOrder:0 regionCount:0 renderer:x layer:x.displayLayer controller:x.formalController];x=nil;}drain();check(dead.invalidated,"queued mailbox does not retain renderer/layer/controller");
 for(int mode=0;mode<2;mode++){
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);CMSampleTimingInfo changed=timing;
 if(mode==0)changed.presentationTimeStamp.value--;else changed.presentationTimeStamp.epoch++;
 CMSampleBufferRef retimed=NULL;check(!CMSampleBufferCreateCopyWithNewTiming(NULL,original,1,&changed,&retimed),"retimed synthetic fixture");
 check(![e stageSample:retimed originalTiming:changed pictureTick:pic.date hasSubpicture:NO spuOrder:0 regionCount:0 renderer:r layer:r.displayLayer controller:r.formalController]&&e.invalidated,"backward PTS or CM epoch change needs fresh renderer epoch");CFRelease(retimed);
 }
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);drain();[e invalidate];check(!claim(r,e),"late revoke after readiness blocks claim");
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);drain();check(![e claimReadyForSession:@"session" generation:4 renderer:r layer:r.displayLayer controller:r.formalController]&&e.invalidated,"wrong generation rejects");
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);r.formalController=[NSObject new];drain();check(!claim(r,e)&&e.invalidated,"controller replaced rejects");
 r->_orvexOwnedEpoch=epoch(r);e=r->_orvexOwnedEpoch;stage(NULL);drain();
 @autoreleasepool{OrvexOwnedCompositionTuple*t=claim(r,e);check(t!=nil,"unfinished tuple claimed");}
 stage(NULL);drain();check(!claim(r,e),"release without identity completion fails closed");[e invalidate];
 CFRelease(original);printf("PASS %d owned composition splice/ownership/pool/timing assertions; synthetic only\n",checks);
}}
