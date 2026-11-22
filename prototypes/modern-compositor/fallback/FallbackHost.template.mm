#import "OrvexComposedPublisher.h"
#import "OrvexVoutShadowAdapter.h"
#import "OrvexVisualFallback.h"
#define ORVEX_VISUAL_FALLBACK 1
#define ORVEX_FORMAL_PIP_OBSERVER 1
#define ORVEX_OWNED_COMPOSITION_PREPARATION 1
#define ORVEX_VISIBLE_FIXTURE_TEST 0
#define VLCView UIView
#include <vlc_window.h>
#include <assert.h>
#ifdef NDEBUG
#error Window lifecycle assertions must remain enabled
#endif
#import "OrvexPiPDrainBinding.inc"
#define ORVEX_COMPOSED_PUBLISHER 1
@interface OrvexComposedPublisher (HostInterleaving)
- (void)commitLatest;
@end
@implementation UIColor
+ (instancetype)blackColor{return [self new];}
@end
@implementation UIView
- (instancetype)init{if((self=[super init]))_children=[NSMutableArray new];return self;}
- (void)addSubview:(UIView*)v{self.addCalls++;if(self.throwOnAddNumber==self.addCalls)[NSException raise:@"test-add" format:@"injected second attach failure"];[v removeFromSuperview];[self.children addObject:v];v.parent=self;[self didAddSubview:v];if(self.duringAdd)self.duringAdd();}
- (void)removeFromSuperview{if(!self.parent)return;self.removals++;UIView*parent=self.parent;[parent willRemoveSubview:self];[parent.children removeObject:self];self.parent=nil;}
- (void)didAddSubview:(UIView*)v{(void)v;}
- (void)willRemoveSubview:(UIView*)v{(void)v;}
- (void)addGestureRecognizer:(UITapGestureRecognizer*)g{g.view=self;}
- (void)removeGestureRecognizer:(UITapGestureRecognizer*)g{g.view=nil;}
- (void)drawSubpicture:(id)cue{self.draws++;self.lastCue=cue;}
@end
@implementation UITapGestureRecognizer @end
@interface VLCVideoUIView:UIView {
 BOOL _enabled;
 int _subviews;
 UIView *_viewContainer;
 UITapGestureRecognizer *_tapRecognizer;
}
- (void)enable;
- (void)disable;
- (int)childCount;
@end
@implementation VLCVideoUIView
- (instancetype)init{if((self=[super init]))_viewContainer=[UIView new];return self;}
- (int)childCount{return _subviews;}
// ACTUAL_WINDOW_ADD
// ACTUAL_WINDOW_REMOVE
// ACTUAL_WINDOW_ENABLE
// ACTUAL_WINDOW_DISABLE
@end
// ACTUAL_DISABLE_WRAPPER
@implementation AVSampleBufferDisplayLayer
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample{if(_lastSample)CFRelease(_lastSample);_lastSample=(CMSampleBufferRef)CFRetain(sample);self.enqueues++;if(self.duringEnqueue)self.duringEnqueue();}
- (void)dealloc{if(_lastSample)CFRelease(_lastSample);}
@end
@implementation AVPictureInPictureControllerContentSource @end
@implementation AVPictureInPictureController @end
static int checks;
static void check(BOOL ok,const char*why){checks++;if(!ok){fprintf(stderr,"FAIL %s\n",why);exit(2);}}
// FIXTURES
@interface Formal:NSObject<OrvexPiPDrainPreparing,OrvexPiPControllerPreparing>
@property(strong)AVPictureInPictureController*actual;
@property(strong)OrvexPiPDrainBinding*binding;
@property BOOL refuse,autoAck,closeIssued;
@property NSUInteger closes;
@property(weak)id<OrvexPiPDrainCompletionSink>sink;
- (void)ack;
@end
@implementation Formal
- (void)formalPrepare:(AVSampleBufferDisplayLayer*)layer{(void)layer;}
- (void)formalClose{if(self.closeIssued)return;self.closeIssued=YES;self.closes++;if(self.autoAck)[self ack];}
- (void)ack{self.actual.contentSource=nil;[self.sink pipDrainDidDetachBinding:self.binding outcome:OrvexPiPDrainOutcomeDidStop];}
- (void)formalPrepare:(AVSampleBufferDisplayLayer*)layer drainSession:(NSString*)session generation:(NSUInteger)generation rendererEpoch:(NSUUID*)epoch sink:(id<OrvexPiPDrainCompletionSink>)sink{
 self.sink=sink;if(self.refuse)return;
 self.actual=[AVPictureInPictureController new];self.actual.contentSource=[AVPictureInPictureControllerContentSource new];self.actual.contentSource.sampleBufferDisplayLayer=layer;
 self.binding=[[OrvexPiPDrainBinding alloc]initWithSession:session generation:generation rendererEpoch:epoch controller:self.actual layer:layer];
 check([sink pipDrainWillBindBinding:self.binding],"actual prepare splice receives accepted binding");
}
@end
@interface VLCSampleBufferDisplayView:UIView
@property(strong)AVSampleBufferDisplayLayer*displayLayer;
@end
@implementation VLCSampleBufferDisplayView
- (instancetype)init{if((self=[super init]))_displayLayer=[AVSampleBufferDisplayLayer new];return self;}
@end
@class VLCSampleBufferSubpicture;
@interface VLCSampleBufferSubpictureRegion:NSObject
@property(weak)VLCSampleBufferSubpicture*subpicture;
@property CGRect backingFrame;
@property CGImageRef image;
@property CGFloat alpha;
@end
@implementation VLCSampleBufferSubpictureRegion
- (void)dealloc{if(_image)CGImageRelease(_image);}
@end
@interface VLCSampleBufferSubpicture:NSObject
@property int64_t order;
@property(strong)NSArray<VLCSampleBufferSubpictureRegion*>*regions;
@end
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
static NSUInteger deletedCoreHandles;
static void DeletePipController(void*handle){(void)handle;deletedCoreHandles++;}
@interface Matcher:NSObject
- (void)close;
@end
@implementation Matcher
- (void)close{}
@end
@interface VLCSampleBufferDisplay:NSObject<OrvexComposedPublisherRenderer,OrvexFallbackRenderer>{
 @public NSDictionary*_orvexCompositionContext;OrvexComposedPublisher*_orvexPublisher;OrvexVisualFallback*_orvexFallback;OrvexOwnedCompositionEpoch*_orvexOwnedEpoch;void*_pipcontroller;BOOL _formalClosed;
}
@property(strong)AVSampleBufferDisplayLayer*displayLayer;
@property(strong)VLCSampleBufferSubpictureView*spuView;
@property(strong)VLCSampleBufferSubpicture*subpicture;
@property(strong)Formal*formalController;
@property(strong)VLCSampleBufferDisplayView*displayView;
@property(strong)UIView*window;
@property(strong)Matcher*displayModeMatcher;
@property NSUInteger stockPrepares;
@property BOOL formalClosed;
- (void)close;
- (void)preparePictureInPicture;
- (void)readContext:(vout_display_t*)vd;
@end
@implementation VLCSampleBufferDisplay
- (void)preparePictureInPicture{self.stockPrepares++;}
- (void)readContext:(vout_display_t*)vd {
// ACTUAL_CONTEXT
}
// ACTUAL_CLOSE
// ACTUAL_CREATE_HOST
// ACTUAL_OWNS_HOST
// ACTUAL_OWNS
@end
#import "FallbackCueCopy.inc"
static bool IsSubpictureDrawNeeded(vout_display_t*vd,const vlc_render_subpicture*spu){(void)spu;VLCSampleBufferDisplay*sys=(__bridge VLCSampleBufferDisplay*)vd->sys;sys.subpicture=[VLCSampleBufferSubpicture new];return true;}
// ACTUAL_RENDER_SUBPICTURE
static void prepare(VLCSampleBufferDisplay*sys){VLCSampleBufferDisplayView*displayView=sys.displayView;VLCSampleBufferSubpictureView*spuView=sys.spuView;
// ACTUAL_PREPARE
[sys preparePictureInPicture];
}
static void __attribute__((unused)) submit(OrvexComposedPublisher*framePublisher,const picture_t*pic,const vlc_render_subpicture*fixtureSpu,CMSampleBufferRef sampleBuffer,CMSampleBufferRef candidate,OrvexComposeStatus status){BOOL composedIntent=YES,composedSubmitted=NO;
// ACTUAL_SUBMIT
if(!composedSubmitted)[framePublisher revoke];
}
static VLCSampleBufferDisplay*renderer(BOOL composed){VLCSampleBufferDisplay*r=[VLCSampleBufferDisplay new];r.window=[VLCVideoUIView new];[(VLCVideoUIView*)r.window enable];r.displayView=[VLCSampleBufferDisplayView new];r.displayLayer=r.displayView.displayLayer;r.spuView=[VLCSampleBufferSubpictureView new];[r.window addSubview:r.displayView];[r.window addSubview:r.spuView];r.formalController=[Formal new];if(composed){Drawable*d=[Drawable new];d.context=@{@"session":@"s",@"generation":@1};currentDrawable=d;}else currentDrawable=[NSObject new];[r readContext:NULL];currentDrawable=nil;return r;}
static void drain(){CFRunLoopRunInMode(kCFRunLoopDefaultMode,.03,false);}

static void offer(VLCSampleBufferDisplay*sys,vout_display_t*vd,const vlc_render_subpicture*fixtureSpu,CMSampleBufferRef sampleBuffer){
 OrvexComposedPublisher *framePublisher=sys->_orvexPublisher;OrvexVisualFallback*frameFallback=sys->_orvexFallback;BOOL composedSubmitted=NO;
 // ACTUAL_OFFER
}
int main(){@autoreleasepool{
 CMSampleBufferRef original=sample(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);
 vout_display_t vd={};vout_display_cfg_t cfg={};cfg.display.height=1080;vd.cfg=&cfg;video_format_t format=fmt();vd.source=vd.fmt=&format;
 uint8_t pixels[16]={255,255,0,0,255,0,255,0,255,0,0,255,255,255,255,255};picture_t cue={};cue.format.i_chroma=VLC_CODEC_ARGB;cue.format.i_visible_width=cue.format.i_visible_height=2;cue.i_planes=1;cue.p[0].p_pixels=pixels;cue.p[0].i_pitch=8;cue.p[0].i_lines=2;cue.p[0].i_pixel_pitch=4;subpicture_region_rendered region={.p_picture=&cue,.place={.x=20,.y=30,.width=40,.height=50},.i_alpha=128};subpicture_region_rendered*ptr=&region;vlc_render_subpicture spu={};spu.i_order=7;spu.regions.data=&ptr;spu.regions.size=spu.regions.cap=1;
 VLCSampleBufferDisplay*r=renderer(YES);prepare(r);OrvexComposedPublisher*p=r->_orvexPublisher;OrvexVisualFallback*f=r->_orvexFallback;UIView*oldVideo=r.displayView,*oldSubtitle=r.spuView;AVSampleBufferDisplayLayer*oldLayer=r.displayLayer;
 check(f&&!f.requested,"actual prepare installs fallback observer before bind");offer(r,&vd,&spu,original);pixels[1]=0;spu.i_order=8;drain();
 check(f.requested&&!f.closed&&f.host&&r.displayLayer!=oldLayer,"rejected composition creates exactly one fresh stock host");check(r.formalController.closes==1&&oldLayer.enqueues==0&&r.displayLayer.enqueues==1,"controller-only drain old layer receives no raw sample");check(r.formalController.actual.contentSource.sampleBufferDisplayLayer==oldLayer,"old PiP content source remains exclusive pending ACK");check(oldVideo.parent==r.window&&oldSubtitle.parent==r.window,"no ACK leaves old visuals retained");check(r.displayLayer.lastSample==original,"new inline consumes identical original stock sample");
 CMSampleTimingInfo a,b;CMSampleBufferGetSampleTimingInfo(original,0,&a);CMSampleBufferGetSampleTimingInfo(r.displayLayer.lastSample,0,&b);check(same(a.duration,b.duration)&&same(a.presentationTimeStamp,b.presentationTimeStamp)&&same(a.decodeTimeStamp,b.decodeTimeStamp),"stock host clock/PTS unmodified");
 VLCSampleBufferSubpicture*copied=r.spuView.lastCue;check(copied.order==7&&copied.regions.count==1,"cue copied from same call not later order");CFDataRef data=CGDataProviderCopyData(CGImageGetDataProvider(copied.regions[0].image));check(CFDataGetBytePtr(data)[1]==255,"cue pixels remain owned after borrowed pixels mutate");CFRelease(data);check(copied.regions[0].backingFrame.origin.y==1000&&fabs(copied.regions[0].alpha-128./255)<.001,"original stock cue geometry/alpha preserved");
 offer(r,&vd,NULL,original);drain();check(!r.spuView.lastCue&&r.displayLayer.enqueues==2,"same-frame gap clears cue instead of stale reuse");
 for(int i=0;i<100;i++){spu.i_order=i;offer(r,&vd,&spu,original);}drain();check(r.displayLayer.enqueues==3&&[(VLCSampleBufferSubpicture*)r.spuView.lastCue order]==99,"bounded pending keeps latest frame and matching cue");check(r.formalController.closes==1&&r.window.children.count==4,"no repeated host allocation or drain request");
 vd.sys=(decltype(vd.sys))(__bridge void*)r;RenderSubpicture(&vd,&spu);drain();check(r.spuView.draws==3,"actual RenderSubpicture does not double draw fallback cues");
 OrvexPiPDrainBinding*wrong=[[OrvexPiPDrainBinding alloc]initWithSession:p.session generation:p.generation rendererEpoch:p.rendererEpoch controller:r.formalController.actual layer:oldLayer];[p pipDrainDidDetachBinding:wrong outcome:OrvexPiPDrainOutcomeDidStop];check(oldVideo.removals==0,"foreign typed binding cannot cleanup old host");[r.formalController ack];check(oldVideo.removals==1&&oldSubtitle.removals==1&&r.displayView.parent==r.window,"real matching typed detach cleans old views only");
 offer(r,&vd,NULL,original);drain();check(r.displayLayer.enqueues==4&&r.formalController.closes==1,"inline continues after old binding detaches");
 cue.p[0].i_pitch=1;offer(r,&vd,&spu,original);drain();check(!r.spuView.lastCue&&r.displayLayer.enqueues==5,"uncopyable current cue clears stale cue while video continues");cue.p[0].i_pitch=8;
 VLCSampleBufferDisplay*n=renderer(YES);prepare(n);UIView*nOld=n.displayView;[n->_orvexPublisher revoke];drain();check(n->_orvexFallback.host&&n.displayLayer.enqueues==0&&nOld.removals==0,"rejection without input waits for next frame, no invented frame/ACK");[n.formalController ack];
 n=renderer(YES);n.formalController.autoAck=YES;prepare(n);nOld=n.displayView;offer(n,&vd,NULL,original);drain();check(nOld.removals==1&&n.displayLayer.enqueues==1,"reentrant exact detach before new host install remains safe");
 n=renderer(YES);n.formalController.refuse=YES;prepare(n);nOld=n.displayView;offer(n,&vd,NULL,original);drain();check(n.displayLayer.enqueues==1&&!n->_orvexPublisher.hasEverBound&&nOld.removals==0,"never-bound refusal still uses fresh stock layer without fake ACK");[n->_orvexFallback close];drain();check(nOld.removals==1,"unbound source close performs normal view destruction");
 n=renderer(YES);prepare(n);AVSampleBufferDisplayLayer*before=n.displayLayer;offer(n,&vd,&spu,original);n.formalClosed=YES;drain();check(before.enqueues==0&&n->_orvexFallback.closed,"closed owner cannot install/commit new fallback host");[n.formalController ack];
 __weak OrvexVisualFallback*held;__weak OrvexComposedPublisher*heldPublisher;Formal*drainingController;
 @autoreleasepool{VLCSampleBufferDisplay*x=renderer(YES);prepare(x);held=x->_orvexFallback;heldPublisher=x->_orvexPublisher;drainingController=x.formalController;offer(x,&vd,NULL,original);drain();[x close];drain();x=nil;}
 check(held&&heldPublisher,"bounded visual lease survives renderer destruction while ACK absent");[drainingController ack];drain();check(!held&&!heldPublisher,"matching typed ACK releases retained visual lease");
 VLCSampleBufferDisplay*stock=renderer(NO);prepare(stock);check(stock.stockPrepares==1&&!stock->_orvexFallback&&!stock->_orvexPublisher,"non-opt-in stock path remains unchanged");
 n=renderer(YES);prepare(n);nOld=n.displayView;[n close];drain();check(nOld.removals==1&&n.formalController.closes==1&&n.formalController.actual.contentSource!=nil,"actual core close detaches window child but retains PiP layer/source");[n.formalController ack];check(nOld.removals==1,"typed cleanup does not double decrement window children");
 check(deletedCoreHandles==2,"actual source close releases its core handle independently of visual lease");

 for(int background=0;background<2;background++){@autoreleasepool{
  VLCSampleBufferDisplay*x=renderer(YES);prepare(x);UIView*old=x.displayView;AVSampleBufferDisplayLayer*oldLayer=x.displayLayer;Formal*controller=x.formalController;
  offer(x,&vd,NULL,original);drain();VLCVideoUIView*window=(VLCVideoUIView*)x.window;check(window.childCount==4,"actual window has old+new two-view pairs");
  __block vlc_window_t nativeWindow={};nativeWindow.sys=(void*)(__bridge void*)window;
  void(^closeAndDisable)(void)=^{[x close];Disable(&nativeWindow);};
  if(background)dispatch_sync(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),closeAndDisable);else closeAndDisable();
  drain();check(window.childCount==0&&window.children.count==0,"actual queued Disable sees zero subviews from main/background close");
  check(!old.parent&&controller.actual.contentSource.sampleBufferDisplayLayer==oldLayer,"detaching window does not pretend AVKit source stopped");
  [controller ack];drain();check(window.childCount==0&&old.removals==1,"late ACK cannot corrupt disabled window child count");
 }}

 n=renderer(YES);prepare(n);before=n.displayLayer;offer(n,&vd,NULL,original);VLCVideoUIView*pendingWindow=(VLCVideoUIView*)n.window;vlc_window_t pendingNative={};pendingNative.sys=(void*)(__bridge void*)pendingWindow;[n close];Disable(&pendingNative);drain();check(pendingWindow.childCount==0&&before.enqueues==0,"queued fallback install cancelled before window Disable");[n.formalController ack];
 uint8_t padded[48]={};padded[20]=255;padded[21]=11;padded[24]=255;padded[25]=22;padded[36]=255;padded[37]=33;padded[40]=255;padded[41]=44;
 video_format_t savedFormat=cue.format;plane_t savedPlane=cue.p[0];cue.p[0].p_pixels=padded;cue.p[0].i_pitch=16;cue.p[0].i_lines=3;cue.format.i_x_offset=1;cue.format.i_y_offset=1;
 BOOL supported=NO;VLCSampleBufferSubpicture*offsetCue=OrvexCopyFallbackCue(&vd,&spu,&supported);check(supported&&offsetCue.regions.count==1,"padded offset multirow cue accepted");data=CGDataProviderCopyData(CGImageGetDataProvider(offsetCue.regions[0].image));const uint8_t*q=CFDataGetBytePtr(data);check(CFDataGetLength(data)==16&&q[1]==11&&q[5]==22&&q[9]==33&&q[13]==44,"tight owned cue copy respects both offsets and row pitch");CFRelease(data);cue.format=savedFormat;cue.p[0]=savedPlane;
 spu.regions.cap=0;supported=YES;check(!OrvexCopyFallbackCue(&vd,&spu,&supported)&&!supported,"bad vector capacity rejected");spu.regions.cap=1;cue.p[0].i_pitch=-1;supported=YES;check(!OrvexCopyFallbackCue(&vd,&spu,&supported)&&!supported,"negative pitch rejected");cue.format=savedFormat;cue.p[0]=savedPlane;

 n=renderer(YES);prepare(n);VLCVideoUIView*failedWindow=(VLCVideoUIView*)n.window;failedWindow.throwOnAddNumber=4;offer(n,&vd,NULL,original);drain();check(n->_orvexFallback.closed&&failedWindow.childCount==0,"partial new-host attach failure removes all attached children without retry loop");check(n.formalController.actual.contentSource!=nil,"partial attach failure does not fabricate old binding stop");vlc_window_t failedNative={};failedNative.sys=(void*)(__bridge void*)failedWindow;[n close];Disable(&failedNative);drain();[n.formalController ack];
 n=renderer(YES);prepare(n);VLCVideoUIView*reentrantWindow=(VLCVideoUIView*)n.window;__weak VLCSampleBufferDisplay*weakRenderer=n;__weak VLCVideoUIView*weakWindow=reentrantWindow;__block vlc_window_t reentrantNative={};reentrantNative.sys=(void*)(__bridge void*)reentrantWindow;reentrantWindow.duringAdd=^{weakWindow.duringAdd=nil;[weakRenderer close];Disable(&reentrantNative);};offer(n,&vd,NULL,original);drain();check(reentrantWindow.childCount==0&&n->_orvexFallback.closed,"close during new-host attach still detaches before queued Disable");[n.formalController ack];
 CFRelease(original);printf("PASS %d actual fallback/cue/clock/drain-ownership assertions; fake AVKit, original stock sample\n",checks);
}}
