#import <React/RCTViewComponentView.h>
#import <React/UIView+React.h>
#import <ReactAppDependencyProvider/RCTAppDependencyProvider.h>
#import <react/renderer/components/OrvexNativeSpec/ComponentDescriptors.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <react/renderer/components/OrvexNativeSpec/RCTComponentViewHelpers.h>
#import <VLCKit/VLCKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "OrvexModernSession.h"
#import "OrvexPiPPresentation.h"
#import "OrvexPreparedASSOwnerContext.h"
#import <CommonCrypto/CommonDigest.h>
#include <climits>
#import "ass-fixture/OrvexASSLaunchContext.inc"
#if ORVEX_ASS_PIPELINE_TRACE
#import "ass-fixture/OrvexASSDevTraceLease.inc"
#endif
using namespace facebook::react;

// Dev-only provider bypasses the production generated map whose other custom
// component classes intentionally are NOT linked into this minimal target.
@interface OrvexModernDependencyProvider : RCTAppDependencyProvider @end
@implementation OrvexModernDependencyProvider
- (NSDictionary *)thirdPartyFabricComponents { return @{@"OrvexVLCPlayer":NSClassFromString(@"RCTOrvexVLCPlayer")}; }
@end
@interface OrvexOrderedEvents : NSObject<VLCEventsConfiguring> @end
@implementation OrvexOrderedEvents
- (dispatch_queue_t)dispatchQueue { return dispatch_get_main_queue(); }
- (BOOL)isAsync { return YES; }
@end
#if ORVEX_ASS_WARM_MANUAL_START
@interface OrvexWarmManualEvidence : NSObject<OrvexStockFrameEvidence>
@property(nonatomic,copy) BOOL (^valid)(void);
@end
@implementation OrvexWarmManualEvidence
- (BOOL)isValid {return NSThread.isMainThread && self.valid && self.valid();}
- (BOOL)isRevoked {return NO;} // Temporary absence is sampled at start and didStart.
@end
#endif
#if ORVEX_PREPARED_ASS_OWNER_INTENT
@interface OrvexPreparedASSOwner : NSObject<OrvexPreparedASSOwnerContext>
@property(nonatomic,readonly,weak) OrvexModernSession *owner;
@property(atomic,getter=isRetired) BOOL retired;
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
@property(nonatomic,copy) CALayer *(^warmHost)(void);
- (void)removeWarmAdoption;
#if ORVEX_ASS_WARM_TYPED_BIND
- (BOOL)isPreparingWarmControllerForLayer:(AVSampleBufferDisplayLayer *)layer;
#if ORVEX_ASS_WARM_MANUAL_START
- (BOOL)allowsWarmManualStartOnLayer:(AVSampleBufferDisplayLayer *)layer;
@property(nonatomic,copy) dispatch_block_t warmManualRefresh;
#endif
#endif
#endif
- (instancetype)initWithOwner:(OrvexModernSession *)owner session:(NSString *)session
 generation:(NSUInteger)generation exactOwner:(BOOL (^)(void))exactOwner;
@end
@implementation OrvexPreparedASSOwner {
 BOOL (^_exactOwner)(void);
#if ORVEX_ASS_WARM_OWNER_EXPORT
 id<OrvexASSWarmLayerObservation> _warmLayerObservation;
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
 dispatch_block_t _removeWarmLayer;
#if ORVEX_ASS_WARM_TYPED_BIND
 __weak AVSampleBufferDisplayLayer *_preparingWarmControllerLayer;
#if ORVEX_ASS_WARM_MANUAL_START
 __weak AVSampleBufferDisplayLayer *_warmManualLayer;
 BOOL (^_warmManualProof)(void);
 NSTimer *_warmManualTimer;
#endif
#endif
#endif
#endif
}
@synthesize session=_session,generation=_generation;
- (instancetype)initWithOwner:(OrvexModernSession *)owner session:(NSString *)session
 generation:(NSUInteger)generation exactOwner:(BOOL (^)(void))exactOwner {
 if(!owner||!session.length||!generation||!exactOwner)return nil;
 if((self=[super init])){_owner=owner;_session=[session copy];_generation=generation;_exactOwner=[exactOwner copy];}
 return self;
}
- (BOOL)isCurrent {
 OrvexModernSession *owner=self.owner;
 return !self.isRetired && owner && !owner.isLiveASSCommandRevoked && _exactOwner();
}
#if ORVEX_ASS_WARM_OWNER_EXPORT
- (BOOL)orvexRecordWarmLayer:(id<OrvexASSWarmLayerObservation>)observation {
 if(!NSThread.isMainThread || !self.isCurrent || !observation ||
    ![observation conformsToProtocol:@protocol(OrvexASSWarmLayerObservation)] ||
    [self orvexCurrentWarmLayerObservation] ||
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
    ![observation warmLayerForOwner:self] ||
#else
    ![observation detachedLayerForOwner:self] ||
#endif
    !self.isCurrent)return NO;
 _warmLayerObservation=observation;
 return YES;
}
- (id<OrvexASSWarmLayerObservation>)orvexCurrentWarmLayerObservation {
 if(!NSThread.isMainThread || !self.isCurrent)return nil;
 id<OrvexASSWarmLayerObservation> observation=_warmLayerObservation;
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
 return [observation warmLayerForOwner:self] && self.isCurrent ? observation : nil;
#else
 return [observation detachedLayerForOwner:self] && self.isCurrent ? observation : nil;
#endif
}
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
- (CALayer *)orvexWarmAdoptionHost {
 if(!NSThread.isMainThread || !self.isCurrent || !self.warmHost)return nil;
 CALayer *host=self.warmHost();
 return self.isCurrent?host:nil;
}
#if ORVEX_ASS_WARM_ACTIVE_SEEK
- (CALayer *)orvexWarmSeekStructuralHost {
 if(!NSThread.isMainThread || self.isRetired || !self.owner || !self.warmHost || !_exactOwner())return nil;
 CALayer *host=self.warmHost();
 return !self.isRetired && self.owner && _exactOwner()?host:nil;
}
#endif
- (BOOL)orvexRegisterWarmRemoval:(dispatch_block_t)remove {
 if(!NSThread.isMainThread || !self.isCurrent || !remove || _removeWarmLayer)return NO;
 _removeWarmLayer=[remove copy];
 return YES;
}
#if ORVEX_ASS_WARM_TYPED_BIND
- (BOOL)isPreparingWarmControllerForLayer:(AVSampleBufferDisplayLayer *)layer {
 if(!NSThread.isMainThread || !layer || _preparingWarmControllerLayer!=layer)return NO;
 CALayer *host=[self orvexWarmAdoptionHost];
 return host && layer.hidden && layer.superlayer==host && self.isCurrent;
}
- (void)orvexPrepareWarmControllerForLayer:(AVSampleBufferDisplayLayer *)layer
                                    using:(dispatch_block_t)prepare {
 if(!NSThread.isMainThread || !layer || !prepare || _preparingWarmControllerLayer)return;
 _preparingWarmControllerLayer=layer;
 @try { if([self isPreparingWarmControllerForLayer:layer])prepare(); }
 @finally { _preparingWarmControllerLayer=nil; }
}
#endif
#if ORVEX_ASS_WARM_MANUAL_START
- (void)orvexSetWarmManualAdmissionForLayer:(AVSampleBufferDisplayLayer *)layer proof:(BOOL (^)(void))proof {
 CALayer *host=[self orvexWarmAdoptionHost];
 if(!host || !layer || !proof || _warmManualProof || layer.superlayer!=host || !layer.hidden || !proof() || !self.isCurrent)return;
 _warmManualLayer=layer; _warmManualProof=[proof copy];
 if(self.warmManualRefresh)self.warmManualRefresh();
 __weak OrvexPreparedASSOwner *weakSelf=self;
 _warmManualTimer=[NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer){
   OrvexPreparedASSOwner *current=weakSelf;
   if(!current || current.isRetired){[timer invalidate];return;}
   if(current.warmManualRefresh)current.warmManualRefresh();
 }];
}
- (BOOL)allowsWarmManualStartOnLayer:(AVSampleBufferDisplayLayer *)layer {
 CALayer *host=[self orvexWarmAdoptionHost];
 return host && layer && layer==_warmManualLayer && layer.hidden && layer.superlayer==host &&
   _warmManualProof && _warmManualProof() && self.isCurrent;
}
#endif
- (void)removeWarmAdoption {
 if(!NSThread.isMainThread)return;
#if ORVEX_ASS_WARM_MANUAL_START
 _warmManualProof=nil;_warmManualLayer=nil;
 [_warmManualTimer invalidate];_warmManualTimer=nil;
 if(self.warmManualRefresh)self.warmManualRefresh();self.warmManualRefresh=nil;
#endif
 dispatch_block_t remove=_removeWarmLayer;
 _removeWarmLayer=nil;
 if(remove)remove();
}
#endif
#endif
@end
#endif
@interface OrvexDevDrawable:UIView<VLCDrawable,VLCPictureInPictureDrawable,OrvexPiPObservedDrawable,OrvexStockEvidenceDrawable,OrvexASSFixtureDrawable
#if ORVEX_PREPARED_ASS_OWNER_INTENT
 ,OrvexPreparedASSOwnerDrawable
#endif
 >
#if ORVEX_PREPARED_ASS_OWNER_INTENT
@property(atomic,strong) OrvexPreparedASSOwner *preparedASSOwner;
- (void)prepareASSOwner:(OrvexModernSession *)owner session:(NSString *)session generation:(NSUInteger)generation;
- (void)retirePreparedASSOwner:(OrvexModernSession *)owner;
#endif
#if ORVEX_LIVE_ASS_PUBLICATION
@property(atomic,weak) OrvexModernSession *sessionOwner;
#else
@property(nonatomic,weak) OrvexModernSession *sessionOwner;
#endif
@property(atomic,strong) OrvexASSLaunchContext *assContext;
@property(nonatomic,copy) void (^assRegistered)(id<OrvexASSFixtureEvidence>);
@property(nonatomic,copy) void (^assChanged)(id<OrvexASSFixtureEvidence>,AVPictureInPictureController *,AVSampleBufferDisplayLayer *);
@property(nonatomic) BOOL wantsStockEvidence;
@property(nonatomic,copy) id<OrvexStockEvidenceObserver> (^stockObserverFactory)(AVPictureInPictureController *,AVSampleBufferDisplayLayer *,id<OrvexStockFrameEvidence>);
#if ORVEX_ASS_WARM_MANUAL_START
@property(nonatomic,weak) UIButton *warmManualButton;
#endif
@property(nonatomic,copy) id<OrvexPiPAVKitEvents> (^observerFactory)(AVPictureInPictureController *,AVSampleBufferDisplayLayer *);
@end
@implementation OrvexDevDrawable
#if ORVEX_PREPARED_ASS_OWNER_INTENT
- (void)prepareASSOwner:(OrvexModernSession *)owner session:(NSString *)session generation:(NSUInteger)generation {
 NSAssert(NSThread.isMainThread,@"Prepared ASS owner queue");
 if(!owner || owner!=self.sessionOwner || owner.isLiveASSCommandRevoked || self.preparedASSOwner)return;
 __weak OrvexDevDrawable *drawable=self;
 __weak OrvexModernSession *expected=owner;
 OrvexPreparedASSOwner *context=[[OrvexPreparedASSOwner alloc]initWithOwner:owner session:session generation:generation exactOwner:^BOOL{
   OrvexModernSession *live=expected;
   return live && drawable.sessionOwner==live;
 }];
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
 __weak OrvexPreparedASSOwner *exactContext=context;
 context.warmHost=^CALayer *{
   OrvexDevDrawable *view=drawable;
   OrvexPreparedASSOwner *candidate=exactContext;
   return view.window && candidate && view.preparedASSOwner==candidate &&
       view.sessionOwner==expected ? view.layer : nil;
 };
#endif
 self.preparedASSOwner=context;
}
- (void)retirePreparedASSOwner:(OrvexModernSession *)owner {
 NSAssert(NSThread.isMainThread,@"Prepared ASS owner queue");
 OrvexPreparedASSOwner *current=self.preparedASSOwner;
 if(!owner || current.owner!=owner)return;
 current.retired=YES;
#if ORVEX_ASS_WARM_HIDDEN_ADOPTION
 [current removeWarmAdoption];
#endif
 self.preparedASSOwner=nil;
}
- (id<OrvexPreparedASSOwnerContext>)orvexPreparedASSOwnerContext {
 OrvexPreparedASSOwner *context=self.preparedASSOwner;
 return context.isCurrent?context:nil;
}
#endif
- (id<VLCPictureInPictureMediaControlling>)mediaController {return self.sessionOwner;}
#if ORVEX_LIVE_ASS_PUBLICATION
- (void)orvexInstallLiveASSSeekDiscontinuity:(dispatch_block_t)clear {
 NSAssert(NSThread.isMainThread, @"Exact drawable owner lane");
 OrvexModernSession *owner=self.sessionOwner;
 if (!owner || owner.isLiveASSCommandRevoked || !clear) return;
 __weak OrvexModernSession *expected=owner;
 __weak OrvexDevDrawable *drawable=self;
 owner.liveASSSeekDiscontinuity=^{
   OrvexModernSession *live=expected;
   if (live && drawable.sessionOwner==live && live.isLiveASSCommandRevoked) clear();
 };
}
#if ORVEX_ASS_RENDERER_SEEK_MATCH
- (OrvexPendingASSSeekSupplier)orvexPendingASSSeekSupplierForSession:(NSString *)session
                                                          generation:(NSUInteger)generation {
 OrvexModernSession *owner=self.sessionOwner;
 if (![owner ownsASSRendererSession:session generation:generation]) return nil;
 __weak OrvexModernSession *expected=owner;
 __weak OrvexDevDrawable *drawable=self;
 return ^id<OrvexPendingASSSeekReceipt>{
   OrvexModernSession *live=expected;
   OrvexDevDrawable *view=drawable;
   if (!view || !live || view.sessionOwner!=live || !live.isLiveASSCommandRevoked) return nil;
   id<OrvexPendingASSSeekReceipt> snapshot=live.pendingASSSeekSnapshot;
   return view.sessionOwner==live && live.isLiveASSCommandRevoked ? snapshot : nil;
 };
}
#endif
- (BOOL (^)(void))orvexLiveASSCommandProof {
 OrvexModernSession *owner=self.sessionOwner;
 if(!owner || owner.isLiveASSCommandRevoked)return nil;
 __weak OrvexModernSession *expected=owner;
 __weak OrvexDevDrawable *drawable=self;
 return ^BOOL{
   OrvexModernSession *live=expected;
   return live && drawable.sessionOwner==live && !live.isLiveASSCommandRevoked;
 };
}
#endif
- (void (^)(id<VLCPictureInPictureWindowControlling>))pictureInPictureReady {return ^(id<VLCPictureInPictureWindowControlling> controller){};}
- (id<OrvexPiPAVKitEvents>)orvexObserverForController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer {return self.observerFactory?self.observerFactory(controller,layer):nil;}
- (BOOL)orvexWantsStockFrameEvidence {return self.wantsStockEvidence;}
- (id<OrvexStockEvidenceObserver>)orvexStockObserverForController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer evidence:(id<OrvexStockFrameEvidence>)evidence {return self.stockObserverFactory?self.stockObserverFactory(controller,layer,evidence):nil;}
- (id<OrvexASSFixtureContext>)orvexASSFixtureContext {return self.assContext;}
- (void)orvexASSFixtureDidCreateEvidence:(id<OrvexASSFixtureEvidence>)evidence {if(self.assRegistered)self.assRegistered(evidence);}
- (void)orvexASSFixtureWitnessDidChange:(id<OrvexASSFixtureEvidence>)evidence controller:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer {if(self.assChanged)self.assChanged(evidence,controller,layer);}
- (BOOL)canStartPictureInPictureAutomaticallyFromInline {return NO;}
- (void)layoutSubviews {[super layoutSubviews];if(self.assContext)return;for(UIView *view in self.subviews){
#if ORVEX_ASS_WARM_MANUAL_START
 if(view==self.warmManualButton)continue;
#endif
 view.frame=self.bounds;
}}
@end

@interface RCTOrvexVLCPlayer : RCTViewComponentView<RCTOrvexVLCPlayerViewProtocol,UIDocumentPickerDelegate>
@end
// Bounded, per-generation diagnostic only. These observations never grant PiP.
struct OrvexASSDevObservation {
 NSUInteger stage=0;
 BOOL renderer=NO, witnessRevoked=NO, trackACK=NO, trackRevoked=NO, available=NO;
#if ORVEX_ASS_PIPELINE_TRACE
 NSUInteger traceListed=0, traceMatching=0, traceSelected=0;
 BOOL traceACK=NO;
 void rememberTraceTrack(NSDictionary *s) {
  traceListed=MAX(traceListed,[s[@"listed"] unsignedIntegerValue]);
  traceMatching=MAX(traceMatching,[s[@"matching"] unsignedIntegerValue]);
  traceSelected=MAX(traceSelected,[s[@"selected"] unsignedIntegerValue]);
  traceACK|=[s[@"ack"] boolValue];
 }
 NSDictionary *traceTrackSnapshot() const {
  return @{@"listed":@(traceListed),@"matching":@(traceMatching),@"selected":@(traceSelected),@"ack":@(traceACK),@"verifiedACK":@(trackACK)};
 }
#endif
 void rememberStage(NSUInteger current) { stage=MAX(stage,current); }
 void rememberControl(NSDictionary *control) {
  trackACK |= [control[@"acknowledged"] boolValue];
  trackRevoked |= [control[@"revoked"] boolValue];
 }
 void rememberOutput(NSDictionary *pip, BOOL revoked) {
  available |= [pip[@"available"] boolValue];
  witnessRevoked |= revoked;
 }
 NSDictionary *snapshot() const {
  return @{@"renderer":@(renderer),@"witnessRevoked":@(witnessRevoked),@"trackACK":@(trackACK),
           @"trackRevoked":@(trackRevoked),@"available":@(available)};
 }
};
@implementation RCTOrvexVLCPlayer {
 OrvexDevDrawable *_video;
 OrvexPiPPresentation *_pip;
#if ORVEX_ASS_WARM_MANUAL_START
 UIButton *_warmManualButton;
 __weak AVPictureInPictureController *_warmManualController;
 __weak AVSampleBufferDisplayLayer *_warmManualLayer;
#if ORVEX_ASS_WARM_MANUAL_RESTORE
 __weak UIWindow *_warmManualStartWindow;
 __weak UIWindowScene *_warmManualStartScene;
 __weak UIView *_warmManualStartInlineVideo;
#endif
#endif
 BOOL _pendingASS,_assMode;
#if ORVEX_ASS_FIRST_FAILURE
 NSDictionary *_assFinishedFailure;
#endif
 OrvexASSLaunchContext *_assContext;
 id<OrvexASSFixtureEvidence> _assEvidence;
 OrvexASSDevObservation _assObservation;
#if ORVEX_ASS_PIPELINE_TRACE
 OrvexASSDevTraceLease *_assTraceLease;
#endif
 AVPictureInPictureController *_assController;
 AVSampleBufferDisplayLayer *_assLayer;
 BOOL _pendingSample,_sampleEligible,_pendingNoSubs,_stockMode,_pickingNoSubs,_stockAudioReady;
 id<OrvexStockFrameEvidence> _stockEvidence;
 AVPictureInPictureController *_stockController;
 AVSampleBufferDisplayLayer *_stockLayer;
 VLCMediaPlayer *_player;
 OrvexModernSession *_owner;
 NSString *_session,*_name,*_lastCommand,*_pendingMountSession;
 NSUInteger _generation;
 NSURL *_pendingURL;
 BOOL _pendingScope,_switching,_closed,_pickingSubtitle;
 __weak OrvexModernSession *_pickerOwner;
 UIDocumentPickerViewController *_activePicker;
 NSMutableArray<NSURL *> *_subtitleScopes;
}
- (instancetype)initWithFrame:(CGRect)frame {
 if((self=[super initWithFrame:frame])) {
  _props=std::make_shared<const OrvexVLCPlayerProps>();
  _video=[OrvexDevDrawable new];_video.backgroundColor=UIColor.blackColor;self.contentView=_video;
  _session=@"modern-dev";_name=@"未选择文件";
#if ORVEX_ASS_WARM_MANUAL_START
  _warmManualButton=[UIButton buttonWithType:UIButtonTypeSystem];
  UIButtonConfiguration *button=UIButtonConfiguration.plainButtonConfiguration;
  button.image=[UIImage systemImageNamed:@"pip.enter"];
  _warmManualButton.configuration=button;
  _warmManualButton.accessibilityLabel=@"进入画中画";
  _warmManualButton.translatesAutoresizingMaskIntoConstraints=NO;
  [_warmManualButton addTarget:self action:@selector(requestWarmManualPiP) forControlEvents:UIControlEventTouchUpInside];
  _warmManualButton.hidden=YES;_warmManualButton.enabled=NO;
  _video.warmManualButton=_warmManualButton;[_video addSubview:_warmManualButton];
  [NSLayoutConstraint activateConstraints:@[
   [_warmManualButton.trailingAnchor constraintEqualToAnchor:_video.safeAreaLayoutGuide.trailingAnchor constant:-8],
   [_warmManualButton.topAnchor constraintEqualToAnchor:_video.safeAreaLayoutGuide.topAnchor constant:8],
   [_warmManualButton.widthAnchor constraintEqualToConstant:44],
   [_warmManualButton.heightAnchor constraintEqualToConstant:44]]];
#endif
 }
 return self;
}
+ (ComponentDescriptorProvider)componentDescriptorProvider { return concreteComponentDescriptorProvider<OrvexVLCPlayerComponentDescriptor>(); }
#if ORVEX_ASS_WARM_MANUAL_START
- (BOOL)warmManualPiPRouteAllowsStart {
 if(!NSThread.isMainThread || _closed || _switching || _activePicker || !_owner || _stockMode || _assMode || _sampleEligible)return NO;
 OrvexPreparedASSOwner *context=_video.preparedASSOwner;
 UIWindow *window=_video.window;
 AVPictureInPictureController *controller=_warmManualController;
 AVSampleBufferDisplayLayer *layer=_warmManualLayer;
 if(!window || window!=self.window || !window.isKeyWindow ||
    window.windowScene.activationState!=UISceneActivationStateForegroundActive ||
    CGRectIsEmpty(_video.bounds) || !controller || !layer ||
    controller.contentSource.sampleBufferDisplayLayer!=layer ||
    context.owner!=_owner || context.generation!=_generation || ![context.session isEqual:_session])return NO;
 for(UIView *v=_video;v;v=v.superview)if(v.hidden || v.alpha<=0.01)return NO;
 return [context allowsWarmManualStartOnLayer:layer];
}
#if ORVEX_ASS_WARM_MANUAL_RESTORE
// Reuse the still-mounted ordinary video route. The separate PiP-only layer
// stays hidden inline; un-hiding it would cover the existing stock renderer.
static void OrvexWaitForWarmManualInlineRoute(
    BOOL (^current)(void), BOOL (^visible)(void),
    CFTimeInterval deadline, void (^done)(BOOL)) {
 if (!current() || CACurrentMediaTime() >= deadline) {done(NO);return;}
 if (visible() && current()) {done(YES);return;}
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,50*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
   OrvexWaitForWarmManualInlineRoute(current,visible,deadline,done);
 });
}

- (UIView *)warmManualOriginalInlineVideo {
 UIView *candidate=nil;
 for (UIView *child in _video.subviews) {
   if (![child.layer isKindOfClass:AVSampleBufferDisplayLayer.class] || child.layer==_warmManualLayer) continue;
   if (candidate) return nil; // Ambiguous original inline output.
   candidate=child;
 }
 return candidate;
}

- (BOOL)ownsWarmManualRestoreRoute:(OrvexPiPPresentation *)broker
                        controller:(AVPictureInPictureController *)controller
                             layer:(AVSampleBufferDisplayLayer *)output
                           context:(OrvexPreparedASSOwner *)context {
 if (!NSThread.isMainThread || !broker || !controller || !output || !context ||
     _closed || _switching || _activePicker || !_owner || _stockMode || _assMode || _sampleEligible ||
     _pip!=broker || _warmManualController!=controller || _warmManualLayer!=output ||
     _video.preparedASSOwner!=context || context.owner!=_owner ||
#if ORVEX_ASS_WARM_ACTIVE_SEEK
     [context orvexWarmSeekStructuralHost]!=_video.layer ||
#else
     !context.isCurrent ||
#endif
     context.generation!=_generation || ![context.session isEqual:_session] ||
     controller.contentSource.sampleBufferDisplayLayer!=output ||
     !output.hidden || output.superlayer!=_video.layer || output.status==AVQueuedSampleBufferRenderingStatusFailed) return NO;
 UIWindow *original=_warmManualStartWindow;
 UIWindowScene *scene=_warmManualStartScene;
 UIView *inlineVideo=_warmManualStartInlineVideo;
 return inlineVideo && inlineVideo.superview==_video && inlineVideo.layer.superlayer==_video.layer &&
        original && scene && original==_video.window && original==self.window &&
        original.windowScene==scene && scene.session.scene==scene &&
        scene.activationState!=UISceneActivationStateUnattached;
}

- (BOOL)warmManualInlineRouteVisible {
 UIWindow *window=_warmManualStartWindow;
 UIWindowScene *scene=_warmManualStartScene;
 if (!window.isKeyWindow || scene.activationState!=UISceneActivationStateForegroundActive ||
     CGRectIsEmpty(_video.bounds)) return NO;
 UIView *inlineVideo=_warmManualStartInlineVideo;
 if (!inlineVideo || CGRectIsEmpty(inlineVideo.bounds) ||
     ((AVSampleBufferDisplayLayer *)inlineVideo.layer).status!=AVQueuedSampleBufferRenderingStatusRendering) return NO;
 for (UIView *node=inlineVideo;node;node=node.superview) {
   if (node.hidden || node.alpha<=0.01 || node.layer.hidden || node.layer.opacity<=0.01) return NO;
   if (node==window) return YES;
 }
 return NO;
}
#endif
- (void)refreshWarmManualButton {
 BOOL ready=[self warmManualPiPRouteAllowsStart] &&
     [_pip canOfferManualStartForSession:_session generation:_generation];
#if ORVEX_ASS_WARM_MANUAL_RESTORE
 ready=ready && [self warmManualOriginalInlineVideo]!=nil;
#endif
 _warmManualButton.hidden=!ready;
 _warmManualButton.enabled=ready;
 if(ready && _video.subviews.lastObject!=_warmManualButton)[_video bringSubviewToFront:_warmManualButton];
}
- (void)requestWarmManualPiP {
 if(![self warmManualPiPRouteAllowsStart] ||
    ![_pip canOfferManualStartForSession:_session generation:_generation])return;
#if ORVEX_ASS_WARM_MANUAL_RESTORE
 // Capture before entering AVKit, which may synchronously notify its delegate.
 OrvexPiPPresentation *requested=_pip;
 _warmManualStartWindow=_video.window;
 _warmManualStartScene=_warmManualStartWindow.windowScene;
 _warmManualStartInlineVideo=[self warmManualOriginalInlineVideo];
 if (!_warmManualStartInlineVideo) {
    _warmManualStartWindow=nil;_warmManualStartScene=nil;return;
 }
 if (![requested requestManualStartForSession:_session generation:_generation] && _pip==requested) {
    _warmManualStartWindow=nil;_warmManualStartScene=nil;_warmManualStartInlineVideo=nil;
 }
#else
 [_pip requestManualStartForSession:_session generation:_generation];
#endif
 [self refreshWarmManualButton];
}
#endif
- (BOOL)assObservationLive {
 if(!_assMode || !_owner || !_player || _closed || _switching)return NO;
 VLCMediaPlayerState state=_player.state;
 return state==VLCMediaPlayerStateOpening || state==VLCMediaPlayerStatePlaying || state==VLCMediaPlayerStatePaused;
}
- (void)emit:(NSString *)type error:(NSString *)error {
#if ORVEX_ASS_WARM_MANUAL_START
 [self refreshWarmManualButton];
#endif
 if(!_eventEmitter || _closed) return;
 OrvexVLCPlayerEventEmitter::OnPlaybackEvent e{};
 e.type=type.UTF8String;e.sessionId=_session.UTF8String;e.generation=std::to_string(_generation);e.name=_name.UTF8String;
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
 if(_generation)e.mediaId=std::string("local-")+std::to_string(_generation);
#endif
 e.positionMs=(int)MIN(INT_MAX,[_owner mediaTime]);e.durationMs=(int)MIN(INT_MAX,[_owner mediaLength]);e.isPlaying=[_owner isMediaPlaying];
 e.error=(error?:@"").UTF8String;
 NSMutableDictionary *tracks=[(_owner ? [_owner.tracks snapshot] : @{@"audio":@[],@"subtitles":@[]}) mutableCopy];
 NSDictionary *control=[_owner.tracks embeddedTextControlSnapshot] ?: @{};
 NSDictionary *pip=_pip ? [_pip snapshot] : @{@"available":@NO,@"phase":@"unavailable"};
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
 NSMutableDictionary *productPiP=[(_stockMode ? pip : @{@"available":@NO,@"phase":@"unavailable"}) mutableCopy];
 productPiP[@"schemaVersion"]=@1;productPiP[@"backend"]=@"modern-vlckit";productPiP[@"subtitleOutput"]=@"none";
 productPiP[@"sessionId"]=_session;productPiP[@"generation"]=@(_generation);
 pip=productPiP;
#endif
 if(_assMode) {
  _assObservation.rememberStage(_assEvidence.stage);
  if([self assObservationLive]) {
   _assObservation.rememberControl(control);
   _assObservation.rememberOutput(pip,[_assEvidence isRevoked]);
  }
  tracks[@"assObservation"]=_assObservation.snapshot();
#if ORVEX_ASS_PIPELINE_TRACE
  if(!_switching)_assObservation.rememberTraceTrack([_owner.tracks assFixtureTraceTrackSnapshot]);
  tracks[@"assTraceTrack"]=_assObservation.traceTrackSnapshot();
  tracks[@"assTraceEngine"]=[_assTraceLease snapshot] ?: (id)NSNull.null;
#endif
#if ORVEX_ASS_FIRST_FAILURE
  tracks[@"assFirstFailure"]=[_assContext firstFailureSnapshot] ?: _assFinishedFailure;
#if ORVEX_ASS_LIVE_CAUSES
  if(!tracks[@"assFirstFailure"] && _assObservation.witnessRevoked)
   tracks[@"assFirstFailure"]=@{@"reason":@499,@"status":@((_assObservation.renderer?1:0)|(_assObservation.trackACK?2:0)|(_assObservation.trackRevoked?4:0)|(_assObservation.available?8:0))};
#endif
#endif
 }
 tracks[@"assFixtureProof"]=@(_assMode);tracks[@"assWitnessStage"]=@(_assObservation.stage);
#if ORVEX_ASS_LIVE_CAUSES
 tracks[@"assBuild"]=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"];
#endif
 tracks[@"embeddedTextControl"]=control;
 tracks[@"stockNoSubtitleValidation"]=@(_stockMode);
 tracks[@"pictureInPicture"]=pip;
 NSData *data=[NSJSONSerialization dataWithJSONObject:tracks options:0 error:nil];
 e.tracksJson=[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding].UTF8String;
 std::static_pointer_cast<const OrvexVLCPlayerEventEmitter>(_eventEmitter)->onPlaybackEvent(e);
}
- (void)failASSLaunchOwner:(OrvexModernSession *)owner {
 // No start has been submitted. Retire releases that owner's audio/file lease;
 // clear drawable opt-in before any subsequent load may construct a renderer.
 [_assContext revoke];_video.assContext=nil;_video.assRegistered=nil;_video.assChanged=nil;_video.sessionOwner=nil;
 _assEvidence=nil;_assController=nil;_assLayer=nil;_assContext=nil;_assMode=NO;_stockAudioReady=NO;
 _player=nil;_subtitleScopes=nil;
 [owner retire];[self emit:@"error" error:@"固定字幕会话配置失败"];
}
- (BOOL)assResidentEligible {
 NSAssert(NSThread.isMainThread,@"Fixture native owner queue");
 if(!_assMode || !_assContext || _closed || _switching || !_owner || !_player || _activePicker || _pendingURL || _subtitleScopes.count || !_stockAudioReady){
#if ORVEX_ASS_LIVE_CAUSES
  if(_assContext && [self assObservationLive]){
   OrvexASSFirstFailure f={};f.reason=401;
   f.status=(!_stockAudioReady?1:0)|(_activePicker?2:0)|(_pendingURL?4:0)|(_subtitleScopes.count?8:0);
   [_assContext orvexRecordFirstFailure:f];
  }
#endif
  return NO;
 }
 NSDictionary *control=[_owner.tracks embeddedTextControlSnapshot];
 // Real track delegate ACK invokes this on its ordered main queue, before any
 // queued progress event. Do not manufacture an ACK from a track list refresh.
 BOOL live=[self assObservationLive];
 if(live)_assObservation.rememberControl(control);
#if ORVEX_ASS_PIPELINE_TRACE
 _assObservation.rememberTraceTrack([_owner.tracks assFixtureTraceTrackSnapshot]);
#endif
#if ORVEX_ASS_LIVE_CAUSES
 [_assContext applyControlSnapshot:control recordLiveFailure:live];
#else
 [_assContext applyControlSnapshot:control];
#endif
 return !_assContext.isRevoked; // Pending ACK stays dormant, never self-grants evidence.
}
- (void)refreshASSEligibility {
 if(!_assMode)return;
 if(![self assResidentEligible])[_assContext revoke];
 if(_pip && _assEvidence)[_pip stockFrameEvidenceDidChange:_assEvidence controller:_assController layer:_assLayer];
}
- (BOOL)stockAppEligible {
 if(!_stockMode || !_stockAudioReady || _closed || _switching || !_owner || !_player || _pendingURL || _pickingSubtitle || _activePicker || _subtitleScopes.count)return NO;
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
 // This candidate declines sources with any discovered subtitle track.
 // Receive readiness only with launch-time explicit empty SPU selection.
 return _player.textTracks.count==0;
#else
 for(VLCMediaPlayerTrack *track in _player.textTracks)if(track.isSelected)return NO;
 return YES;
#endif
}
- (void)refreshStockEligibility {
 if(_stockMode && _pip && _stockEvidence)
  [_pip stockFrameEvidenceDidChange:_stockEvidence controller:_stockController layer:_stockLayer];
}
- (void)openPending {
 if(_closed || _owner || !_pendingURL) return;
 NSURL *url=_pendingURL;BOOL scope=_pendingScope;_pendingURL=nil;_pendingScope=NO;
 _generation++;_switching=NO;_name=url.lastPathComponent;_sampleEligible=_pendingSample;_pendingSample=NO;
 _assMode=_pendingASS;_pendingASS=NO;_assEvidence=nil;_assController=nil;_assLayer=nil;
 _assObservation={};
#if ORVEX_ASS_FIRST_FAILURE
 _assFinishedFailure=nil;
#endif
 _assContext=_assMode?[[OrvexASSLaunchContext alloc]initWithSession:_session generation:_generation]:nil;
#if ORVEX_ASS_PIPELINE_TRACE
 OrvexASSDevTraceLease *traceLease=_assMode?[OrvexASSDevTraceLease new]:nil;
 _assTraceLease=traceLease;
#else
 _video.assContext=_assContext;
#endif
 _stockMode=_pendingNoSubs;_pendingNoSubs=NO;_stockEvidence=nil;_stockController=nil;_stockLayer=nil;
 _video.wantsStockEvidence=_stockMode;
 // Own immutable serial callback configuration BEFORE constructing the player.
 static dispatch_once_t once;dispatch_once(&once,^{VLCLibrary.sharedEventsConfiguration=[OrvexOrderedEvents new];});
 NSError *audioError=nil;
 [[AVAudioSession sharedInstance]setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:&audioError];
 if(!audioError)[[AVAudioSession sharedInstance]setActive:YES error:&audioError];
 if(audioError)_sampleEligible=NO; // No PiP claim without audio-session setup.
 const BOOL audioLease=!audioError;_stockAudioReady=audioLease;
 // ORVEX_ASS_MEDIA_SETUP_BEGIN
 _player=[VLCMediaPlayer new];_player.drawable=_video;
 VLCMedia *media=[VLCMedia mediaWithURL:url];
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
 if(!_stockMode)_player.media=media;
#elif ORVEX_ASS_CONFIG_BEFORE_MEDIA
 // Fresh LibVLC setMedia synchronously creates the input and reads its options.
 if(!_assMode)_player.media=media;
#else
 _player.media=media;
#endif
 if(_assMode) {
  for(NSString *option in @[@":spu",@":no-osd",@":sub-track=-1",@":sub-track-id=spu/3",@":no-sub-autodetect-file",@":sub-source=",@":sub-filter="])[media addOption:option];
 }
 if(_stockMode) {
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
  [media addOption:@":no-spu"];
#else
  [media addOption:@":spu"];
#endif
  [media addOption:@":no-osd"];
  [media addOption:@":sub-track=-1"];
  [media addOption:@":sub-track-id=orvex-await-no-subtitle-validation"];
  [media addOption:@":no-sub-autodetect-file"];
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
  // Prevent embedded/sidecar auto-selection before an input can start.
  [media addOption:@":sub-source="];[media addOption:@":sub-filter="];
  _player.media=media;
#endif
 }
 NSString *font=[NSBundle.mainBundle pathForResource:@"NotoSansCJKsc-Regular" ofType:@"otf" inDirectory:@"Fonts"];
 if(font) { [media addOption:[@":ssa-fontsdir=" stringByAppendingString:font.stringByDeletingLastPathComponent]];[media addOption:@":ssa-fallback-family=Noto Sans CJK SC"];[media addOption:[@":ssa-fallback-file=" stringByAppendingString:font]]; }
#if ORVEX_ASS_CONFIG_BEFORE_MEDIA
 if(_assMode) {
#if ORVEX_ASS_PIPELINE_TRACE
  // Only the verified bundled asset can enter _assMode. The lease belongs to
  // this same generation; its release remains owned by actual media teardown.
  if(_assContext) {
   uint32_t token=[traceLease begin];
   if(token) {
    [_assContext bindFixtureTraceToken:token];
    [media addOption:[NSString stringWithFormat:@":%s=%u",ORVEX_ASS_TRACE_OPTION,(unsigned)token]];
   }
  }
  _video.assContext=_assContext;
#endif
  _player.media=media;
 }
#endif
 // ORVEX_ASS_MEDIA_SETUP_END
 NSMutableArray<NSURL *> *sidecars=[NSMutableArray new];_subtitleScopes=sidecars;
 OrvexModernSession *owner=[[OrvexModernSession alloc]initWithPlayer:_player session:_session generation:_generation releaseLease:^{
#if ORVEX_ASS_PIPELINE_TRACE
   [traceLease finish];
#endif
   for(NSURL *s in sidecars) [s stopAccessingSecurityScopedResource];[sidecars removeAllObjects];
   if(scope) [url stopAccessingSecurityScopedResource];
   if(audioLease)[[AVAudioSession sharedInstance]setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
 }];
 if(!owner) {
#if ORVEX_ASS_CONFIG_BEFORE_MEDIA && ORVEX_ASS_PIPELINE_TRACE
  // No owner exists to invoke the release block.
  [traceLease finish];
#endif
  if(audioLease)[[AVAudioSession sharedInstance]setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil]; if(scope)[url stopAccessingSecurityScopedResource];_player=nil;if(_assMode){[self failASSLaunchOwner:nil];return;}[self emit:@"error" error:@"无法建立独立播放会话"];return;
 }
 if(_assMode && ![owner.tracks armASSFixtureLaunch]){[self failASSLaunchOwner:owner];return;}
#if ORVEX_ASS_PIPELINE_TRACE && !ORVEX_ASS_CONFIG_BEFORE_MEDIA
 // `_assMode` is reachable only through the exact hash-checked local loader.
 if(_assMode && _assContext){
  uint32_t token=[traceLease begin];
  if(token){
   [_assContext bindFixtureTraceToken:token];
   [_player.media addOption:[NSString stringWithFormat:@":%s=%u",ORVEX_ASS_TRACE_OPTION,(unsigned)token]];
  }
 }
 _video.assContext=_assContext;
#endif
 _owner=owner;_video.sessionOwner=owner;__weak RCTOrvexVLCPlayer *weakSelf=self;__weak OrvexModernSession *expected=owner;
 const NSUInteger epoch=_generation;
 _video.assRegistered=^(id<OrvexASSFixtureEvidence> evidence){
  RCTOrvexVLCPlayer *view=weakSelf;
  if(!view || view->_owner!=expected || view->_generation!=epoch || !view->_assMode)return;
  if(view->_assEvidence || evidence.context!=view->_assContext || !evidence.rendererEpoch){
#if ORVEX_ASS_LIVE_CAUSES
   OrvexASSFirstFailure f={};f.reason=404;
   f.status=(view->_assEvidence?1:0)|(evidence.context!=view->_assContext?2:0)|(!evidence.rendererEpoch?4:0);
   [view->_assContext orvexRecordFirstFailure:f];
#endif
   [view->_assContext revoke];return;
  }
  view->_assEvidence=evidence;
  view->_assObservation.renderer=YES;
 };
 _video.assChanged=^(id<OrvexASSFixtureEvidence> evidence,AVPictureInPictureController *controller,AVSampleBufferDisplayLayer *layer){
  RCTOrvexVLCPlayer *view=weakSelf;
  if(!view || view->_owner!=expected || view->_generation!=epoch || evidence!=view->_assEvidence || evidence.context!=view->_assContext || controller!=view->_assController || layer!=view->_assLayer)return;
  [view refreshASSEligibility];[view emit:@"pipState" error:nil];
 };
 _video.observerFactory=^id<OrvexPiPAVKitEvents>(AVPictureInPictureController *controller,AVSampleBufferDisplayLayer *layer){
   RCTOrvexVLCPlayer *view=weakSelf;
   if(view && view->_assMode){
    if(view->_closed || view->_switching || !expected || view->_owner!=expected || view->_generation!=epoch || !view->_assEvidence || view->_assController || ![view assResidentEligible])return nil;
    id<OrvexASSFixtureEvidence> evidence=view->_assEvidence;
    OrvexPiPPresentation *pip=[[OrvexPiPPresentation alloc]initWithController:controller layer:layer session:view->_session generation:epoch evidence:evidence appEligibility:^BOOL{
      RCTOrvexVLCPlayer *current=weakSelf;
      return current && expected && current->_owner==expected && current->_generation==epoch && current->_assEvidence==evidence && [current assResidentEligible];
    }];
    if(!pip)return nil;view->_pip=pip;view->_assController=controller;view->_assLayer=layer;
    __weak OrvexPiPPresentation *weakPip=pip;
    pip.changed=^(NSDictionary *state){RCTOrvexVLCPlayer *current=weakSelf;if(current && current->_pip==weakPip)[current emit:@"pipState" error:nil];};
    return pip;
   }
#if ORVEX_ASS_WARM_TYPED_BIND
   if(view && expected && !view->_closed && !view->_switching && view->_owner==expected &&
      view->_generation==epoch && !view->_stockMode && !view->_sampleEligible) {
     OrvexPreparedASSOwner *context=view->_video.preparedASSOwner;
     if(context.owner==expected && context.generation==epoch &&
        [context isPreparingWarmControllerForLayer:layer] &&
        controller.contentSource.sampleBufferDisplayLayer==layer) {
#if ORVEX_ASS_WARM_MANUAL_START
       if(view->_pip)return nil;
       OrvexWarmManualEvidence *evidence=[OrvexWarmManualEvidence new];
       __weak AVPictureInPictureController *expectedController=controller;
       __weak AVSampleBufferDisplayLayer *expectedLayer=layer;
       __weak OrvexPreparedASSOwner *expectedContext=context;
       evidence.valid=^BOOL{
          RCTOrvexVLCPlayer *current=weakSelf;
          OrvexPreparedASSOwner *live=expectedContext;
          return current && live && !current->_closed && !current->_switching && !current->_activePicker &&
            current->_owner==expected && current->_generation==epoch &&
            current->_video.preparedASSOwner==live && current->_warmManualController==expectedController &&
            current->_warmManualLayer==expectedLayer && [live allowsWarmManualStartOnLayer:expectedLayer];
       };
       OrvexPiPPresentation *pip=[[OrvexPiPPresentation alloc]initWithController:controller layer:layer
                  session:context.session generation:epoch evidence:evidence appEligibility:evidence.valid];
       if(!pip)return nil;
       view->_warmManualController=controller;view->_warmManualLayer=layer;view->_pip=pip;
       context.warmManualRefresh=^{[weakSelf refreshWarmManualButton];};
       __weak OrvexPiPPresentation *weakPip=pip;
#if ORVEX_ASS_WARM_MANUAL_RESTORE && (ORVEX_FORMAL_PIP_INLINE_RESTORE || ORVEX_FORMAL_PIP_SCENE_RESTORE)
       BOOL (^stillOwnsRoute)(void)=^BOOL{
          RCTOrvexVLCPlayer *current=weakSelf;
          return current && [current ownsWarmManualRestoreRoute:weakPip controller:expectedController
                                                          layer:expectedLayer context:expectedContext];
       };
       pip.inlineRouteIsRestored=^BOOL{
          return stillOwnsRoute() && [weakSelf warmManualInlineRouteVisible] && stillOwnsRoute();
       };
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
       // Observe only the system returning to the already bound scene. Never
       // request scene activation, navigate, seek, or mount another player.
       pip.activateInlineRoute=^(void (^done)(BOOL)){
          RCTOrvexVLCPlayer *origin=weakSelf;
          if (!origin) {done(NO);return;}
          __weak UIWindow *window=origin->_warmManualStartWindow;
          __weak UIWindowScene *scene=origin->_warmManualStartScene;
          OrvexWaitForWarmManualInlineRoute(^BOOL{
             RCTOrvexVLCPlayer *live=weakSelf;
             return live && window && scene && live->_warmManualStartWindow==window &&
                    live->_warmManualStartScene==scene && stillOwnsRoute();
          },^BOOL{
             return [weakSelf warmManualInlineRouteVisible];
          },CACurrentMediaTime()+1.5,done);
       };
#endif
#endif
       pip.changed=^(NSDictionary *state){
          RCTOrvexVLCPlayer *current=weakSelf;
          if(current && current->_pip==weakPip)[current emit:@"pipState" error:nil];
       };
       return pip;
#else
       return [[OrvexPiPPresentation alloc]initWithController:controller layer:layer
                  session:context.session generation:epoch initiallyEligible:NO];
#endif
     }
   }
#endif
   if(!view || view->_closed || view->_switching || !view->_sampleEligible || !expected || view->_owner!=expected || view->_generation!=epoch)return nil;
   for(VLCMediaPlayerTrack *track in view->_player.textTracks)if(track.isSelected)return nil;
   OrvexPiPPresentation *pip=[[OrvexPiPPresentation alloc]initWithController:controller layer:layer session:view->_session generation:epoch initiallyEligible:YES];
   [view->_pip retire];view->_pip=pip;__weak OrvexPiPPresentation *weakPip=pip;
   pip.changed=^(NSDictionary *state){RCTOrvexVLCPlayer *current=weakSelf;if(current && current->_pip==weakPip)[current emit:@"pipState" error:nil];};
   return pip;
 };
 _video.stockObserverFactory=^id<OrvexStockEvidenceObserver>(AVPictureInPictureController *controller,AVSampleBufferDisplayLayer *layer,id<OrvexStockFrameEvidence> evidence){
   RCTOrvexVLCPlayer *view=weakSelf;
   if(!view || !view->_stockMode || view->_closed || view->_switching || !expected || view->_owner!=expected || view->_generation!=epoch)return nil;
   OrvexPiPPresentation *pip=[[OrvexPiPPresentation alloc]initWithController:controller layer:layer session:view->_session generation:epoch evidence:evidence appEligibility:^BOOL{
     RCTOrvexVLCPlayer *current=weakSelf;
     return current && expected && current->_owner==expected && current->_generation==epoch && [current stockAppEligible];
   }];
   if(!pip)return nil;
   [view->_pip retire];view->_pip=pip;view->_stockEvidence=evidence;view->_stockController=controller;view->_stockLayer=layer;
   __weak OrvexPiPPresentation *weakPip=pip;
   pip.changed=^(NSDictionary *state){RCTOrvexVLCPlayer *current=weakSelf;if(current && current->_pip==weakPip)[current emit:@"pipState" error:nil];};
#if ORVEX_FORMAL_PIP_INLINE_RESTORE || ORVEX_FORMAL_PIP_SCENE_RESTORE
   __weak AVSampleBufferDisplayLayer *weakLayer=layer;
   pip.inlineRouteIsRestored=^BOOL{
     RCTOrvexVLCPlayer *current=weakSelf;
     AVSampleBufferDisplayLayer *output=weakLayer;
     if(!current || !expected || current->_owner!=expected || current->_generation!=epoch ||
        current->_pip!=weakPip || !weakPip || current->_closed || current->_switching ||
        current->_activePicker || current->_stockLayer!=output || !output) return NO;
     UIView *video=current->_video;
     UIWindow *window=video.window;
     if(!window || window!=current.window || !window.isKeyWindow ||
        window.windowScene.activationState!=UISceneActivationStateForegroundActive ||
        CGRectIsEmpty(video.bounds) || CGRectIsEmpty(output.bounds))return NO;
     for(UIView *v=video;v;v=v.superview)if(v.hidden || v.alpha<=0.01)return NO;
     for(CALayer *node=output;node;node=node.superlayer){
       if(node.hidden || node.opacity<=0.01)return NO;
       if(node==video.layer)return YES;
     }
     return NO;
   };
#endif
#if ORVEX_FORMAL_PIP_SCENE_RESTORE
   pip.activateInlineRoute=^(void (^done)(BOOL)){
     RCTOrvexVLCPlayer *current=weakSelf;
     UIWindow *candidate=current ? current->_video.window : nil;
     UIWindowScene *scene=candidate.windowScene;
     UISceneSession *session=scene.session;
     if (!current || current->_pip!=weakPip || current->_owner!=expected ||
         current->_generation!=epoch || current->_closed || current->_switching ||
         current->_activePicker || !weakLayer || current->_stockLayer!=weakLayer ||
         !candidate || candidate!=current.window || !session || session.scene!=scene) {
       done(NO);return;
     }
     __weak UIWindow *weakWindow=candidate;
     __block id sceneObserver=nil, keyObserver=nil, disconnectObserver=nil;
     __block BOOL finished=NO;
     void (^finish)(BOOL)=^(BOOL success){
       if (finished) return;
       finished=YES;
       NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
       if (sceneObserver) [center removeObserver:sceneObserver];
       if (keyObserver) [center removeObserver:keyObserver];
       if (disconnectObserver) [center removeObserver:disconnectObserver];
       sceneObserver=nil;keyObserver=nil;disconnectObserver=nil;
       done(success);
     };
     void (^verify)(void)=^{
       UIWindow *window=weakWindow;
       OrvexPiPPresentation *bound=weakPip;
       BOOL (^visible)(void)=bound.inlineRouteIsRestored;
       RCTOrvexVLCPlayer *live=weakSelf;
       if (window && live && live->_video.window==window && window.windowScene.session==session &&
           visible && visible()) finish(YES);
     };
     NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
     sceneObserver=[center addObserverForName:UISceneDidActivateNotification object:scene
       queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note){verify();}];
     keyObserver=[center addObserverForName:UIWindowDidBecomeKeyNotification object:candidate
       queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note){verify();}];
     disconnectObserver=[center addObserverForName:UISceneDidDisconnectNotification object:scene
       queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note){finish(NO);}];
     dispatch_after(dispatch_time(DISPATCH_TIME_NOW,1500*NSEC_PER_MSEC),dispatch_get_main_queue(),^{finish(NO);});
     if (scene.activationState!=UISceneActivationStateForegroundActive) {
       // Request only this existing scene; no new session or replacement player.
       [UIApplication.sharedApplication activateSceneSessionForRequest:[UISceneSessionActivationRequest requestWithSession:session]
         errorHandler:^(__unused NSError *error){dispatch_async(dispatch_get_main_queue(),^{finish(NO);});}];
     }
     verify();
   };
#endif
   [view refreshStockEligibility];return pip;
 };
 owner.fixtureControlChanged=^{RCTOrvexVLCPlayer *view=weakSelf;if(view && view->_owner==expected)[view refreshASSEligibility];};
 owner.changed=^{RCTOrvexVLCPlayer *view=weakSelf;if(view && view->_owner==expected){[view refreshASSEligibility];[view refreshStockEligibility];[view->_pip playbackDidChange];[view emit:@"progress" error:nil];}};
 owner.terminal=^(NSDictionary *event){RCTOrvexVLCPlayer *view=weakSelf;if(!view || view->_owner!=expected)return;
   // Stopped invalidates the track adapter before this callback. Preserve the
   // last observed live control state and final witness stage, not a teardown ACK.
   view->_assObservation.rememberStage(view->_assEvidence.stage);
#if ORVEX_ASS_FIRST_FAILURE
   view->_assFinishedFailure=[view->_assContext firstFailureSnapshot];
#endif
#if ORVEX_PREPARED_ASS_OWNER_INTENT
   [view->_video retirePreparedASSOwner:expected];
#endif
   [view->_assContext revoke];view->_video.assContext=nil;view->_video.assRegistered=nil;view->_video.assChanged=nil;view->_assEvidence=nil;view->_assController=nil;view->_assLayer=nil;[view->_pip retire];view->_pip=nil;view->_video.sessionOwner=nil;view->_video.observerFactory=nil;view->_video.stockObserverFactory=nil;view->_video.wantsStockEvidence=NO;view->_stockEvidence=nil;view->_stockController=nil;view->_stockLayer=nil;[view emit:[event[@"naturalEOF"]boolValue]?@"ended":@"stopped" error:nil];view->_owner=nil;view->_player=nil;[view adoptPendingMount];[view openPending];};
#if ORVEX_PREPARED_ASS_OWNER_INTENT
 // A fresh stopped player already owns media, but no input thread has started.
 // This does not set composed publisher context or allow PiP.
 if(url.isFileURL && audioLease && !_closed && !_switching && !_assMode && !_stockMode && !_sampleEligible)
   [_video prepareASSOwner:owner session:_session generation:epoch];
#endif
 [owner start];[self emit:@"opened" error:nil];
}
- (void)pick:(BOOL)subtitle {
 [_owner.tracks revokeEmbeddedTextControl];[_assContext revoke];
 if(_assMode){[self refreshASSEligibility];return;}
 if(_closed || _switching || _activePicker || (subtitle&&(_stockMode || !_owner || !_player.media)))return;
 UIViewController *presenter=self.window.rootViewController;while(presenter.presentedViewController)presenter=presenter.presentedViewController;
 if(!presenter)return;
 _pickingSubtitle=subtitle;_pickerOwner=_owner;
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
 UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:@[UTTypeData] asCopy:NO];
#else
 UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:subtitle?@[UTTypeData]:@[UTTypeMovie,UTTypeVideo] asCopy:NO];
#endif
 _activePicker=picker;[self refreshStockEligibility];picker.delegate=self;picker.allowsMultipleSelection=NO;[presenter presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
 if(controller!=_activePicker)return;
 BOOL subtitle=_pickingSubtitle,noSubs=_pickingNoSubs;OrvexModernSession *expected=_pickerOwner;_pickingNoSubs=NO;
 _activePicker=nil;_pickerOwner=nil;_pickingSubtitle=NO;
 NSURL *url=urls.firstObject;
 // Validate BEFORE obtaining a scope. nil==nil is not a live subtitle session.
 if(_closed || !url || !url.isFileURL || (subtitle && (_stockMode)) || (subtitle && (!expected || !_owner || _owner!=expected || _switching || !_player.media)))return;
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
 if(subtitle || !noSubs || ![@[@"mp4",@"m4v",@"mov",@"mkv"] containsObject:url.pathExtension.lowercaseString]){
  [self emit:@"error" error:@"请选择 MP4、M4V、MOV 或 MKV 本地视频"];return;
 }
#endif
 BOOL scope=[url startAccessingSecurityScopedResource];
 if(!scope && ![NSFileManager.defaultManager isReadableFileAtPath:url.path]){[self emit:@"error" error:@"文件访问未获授权"];return;}
 if(subtitle){
  if( ![@[@"ass",@"ssa",@"srt",@"vtt"]containsObject:url.pathExtension.lowercaseString]){if(scope)[url stopAccessingSecurityScopedResource];return;}
  _sampleEligible=NO;[_pip retire];_pip=nil;
#if ORVEX_PREPARED_ASS_OWNER_INTENT
  [_video retirePreparedASSOwner:_owner];
#endif
  int result=[_player addPlaybackSlave:url type:VLCMediaPlaybackSlaveTypeSubtitle enforce:YES];
  if(result==0 && scope)[_subtitleScopes addObject:url];else if(scope)[url stopAccessingSecurityScopedResource];
  [self emit:result==0?@"subtitleRequested":@"error" error:result==0?nil:@"字幕载入请求失败"];return;
 }
 if(_pendingScope)[_pendingURL stopAccessingSecurityScopedResource];_pendingURL=url;_pendingScope=scope;_pendingSample=NO;_pendingNoSubs=noSubs;
#if ORVEX_PREPARED_ASS_OWNER_INTENT
 [_video retirePreparedASSOwner:_owner];
#endif
 if(_owner){_switching=YES;[_pip retire];_pip=nil;[_owner retire];}else [self openPending];
}
- (void)loadControlledSample {
 if(_closed || _switching || _activePicker)return;
 NSURL *url=[NSBundle.mainBundle URLForResource:@"pip-clock-tone" withExtension:@"mp4"];
 NSData *bytes=url?[NSData dataWithContentsOfURL:url]:nil;unsigned char digest[CC_SHA256_DIGEST_LENGTH];
 if(!bytes){[self emit:@"error" error:@"缺少受控合成样本"];return;}
 CC_SHA256(bytes.bytes,(CC_LONG)bytes.length,digest);NSMutableString *hash=[NSMutableString new];for(int i=0;i<CC_SHA256_DIGEST_LENGTH;i++)[hash appendFormat:@"%02x",digest[i]];
 if(![hash isEqual:@"114f5fa5b1887e1378d04c7a4b56a5070b69866569a61e2da6390c95a4563069"]){[self emit:@"error" error:@"合成样本校验失败"];return;}
 if(_pendingScope)[_pendingURL stopAccessingSecurityScopedResource];_pendingURL=url;_pendingScope=NO;_pendingSample=YES;_pendingNoSubs=NO;_pendingASS=NO;[_assContext revoke];
 if(_owner){_switching=YES;[_pip retire];_pip=nil;[_owner retire];}else [self openPending];
}
- (void)loadASSFixture {
 if(_closed || _switching || _activePicker)return;
 NSURL *url=[NSBundle.mainBundle URLForResource:@"single-ass-qa" withExtension:@"mkv"];
 NSNumber *size=nil;[url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
 if(!url.isFileURL || !size || size.unsignedLongLongValue>1024*1024){[self emit:@"error" error:@"未包含已核验ASS样本"];return;}
 NSData *bytes=[NSData dataWithContentsOfURL:url];unsigned char digest[CC_SHA256_DIGEST_LENGTH];
 if(!bytes){[self emit:@"error" error:@"ASS样本不可读"];return;}
 CC_SHA256(bytes.bytes,(CC_LONG)bytes.length,digest);NSMutableString *hash=[NSMutableString new];for(int i=0;i<CC_SHA256_DIGEST_LENGTH;i++)[hash appendFormat:@"%02x",digest[i]];
 if(![hash isEqual:@"e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2"]){[self emit:@"error" error:@"ASS样本校验失败"];return;}
 if(_pendingScope)[_pendingURL stopAccessingSecurityScopedResource];
 _pendingURL=url;_pendingScope=NO;_pendingSample=NO;_pendingNoSubs=NO;_pendingASS=YES;
 [_assContext revoke];
 if(_owner){_switching=YES;[_pip retire];_pip=nil;[_owner retire];}else [self openPending];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
 if(controller==_activePicker){_activePicker=nil;_pickerOwner=nil;_pickingSubtitle=NO;_pickingNoSubs=NO;}
}
- (void)clearPicker {
 UIDocumentPickerViewController *picker=_activePicker;_activePicker=nil;_pickerOwner=nil;_pickingSubtitle=NO;_pickingNoSubs=NO;
 picker.delegate=nil;[picker dismissViewControllerAnimated:NO completion:nil];
}
- (void)acceptMountSession:(NSString *)session {
 if(!_closed && !_pendingMountSession.length && [session isEqual:_session])return;
 if(session.length && (!_owner || _closed)){
   _pendingMountSession=session;[self adoptPendingMount];
 }
}
- (void)adoptPendingMount {
 if(_owner || !_pendingMountSession.length)return;
 NSString *session=_pendingMountSession;_pendingMountSession=nil;
 if(![session isEqual:_session]){_generation=0;_lastCommand=nil;_assMode=NO;_assObservation={};}
 _session=session;_closed=NO;_switching=NO;
 [self emit:@"idle" error:nil];
}
- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps {
 const auto &p=*std::static_pointer_cast<const OrvexVLCPlayerProps>(props);
 NSString *session=[NSString stringWithUTF8String:p.sessionId.c_str()];
 // Save a replacement mount even while the previous decoder is retiring.
 [self acceptMountSession:session];
 NSString *command=[NSString stringWithUTF8String:p.controlCommand.c_str()];
 if(command.length && ![command isEqual:_lastCommand]){
  _lastCommand=[command copy];NSDictionary *c=[NSJSONSerialization JSONObjectWithData:[command dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
  if([c isKindOfClass:NSDictionary.class] && [c[@"sessionId"]isEqual:_session] && [c[@"generation"]unsignedIntegerValue]==_generation){
   NSString *type=c[@"type"];
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
   if([type isEqual:@"pictureInPicture"] && _stockMode){
    [self refreshStockEligibility];
    NSString *phase=[_pip snapshot][@"phase"];
    if([c[@"value"] isEqual:@"start"] && [phase isEqual:@"idle"])[_pip requestStartForSession:_session generation:_generation];
    else if([c[@"value"] isEqual:@"stop"] && ([@[@"starting",@"active"] containsObject:phase ?: @""]))[_pip requestStop];
   }else if([type isEqual:@"pickSourceNoSubs"] && !_activePicker && !_switching && !_closed){
    NSString *phase=[_pip snapshot][@"phase"];
    if(![@[@"starting",@"active",@"stopping"] containsObject:phase ?: @""]){_pickingNoSubs=YES;[self pick:NO];}
   }else if(!_switching && [type isEqual:@"play"])[_owner play];
   else if(!_switching && [type isEqual:@"pause"])[_owner pause];
#else
   if([type isEqual:@"assFixture"])[self loadASSFixture];
   else if([type isEqual:@"sample"])[self loadControlledSample];
   else if([type isEqual:@"pip"]){
#if ORVEX_ASS_WARM_MANUAL_START
 if(_warmManualController)return;
#endif
 [self refreshASSEligibility];[self refreshStockEligibility];if([[[_pip snapshot]objectForKey:@"phase"]isEqual:@"idle"])[_pip requestStartForSession:_session generation:_generation];else [_pip requestStop];}
   else if([type isEqual:@"pickSourceNoSubs"]){if(!_activePicker && !_switching && !_closed){_pickingNoSubs=YES;[self pick:NO];}}
   else if([type isEqual:@"pickSource"]){if(!_activePicker){_pickingNoSubs=NO;[self pick:NO];}}else if([type isEqual:@"pickSubtitle"])[self pick:YES];
   // Hidden native command only: no JS control, publisher opt-in or PiP grant.
   else if([type isEqual:@"embeddedTextOnce"]){
#if ORVEX_PREPARED_ASS_OWNER_INTENT
    [_video retirePreparedASSOwner:_owner];
#endif
    BOOL accepted=!_closed && !_switching && !_stockMode && !_sampleEligible && !_pip && !_activePicker && !_subtitleScopes.count &&
      [_owner.tracks requestEmbeddedTextOnce:[c[@"value"]integerValue] session:_session generation:_generation];
    [self emit:accepted?@"controlPending":@"controlRejected" error:nil];
   }
   else if(!_switching){if([type isEqual:@"play"])[_owner play];else if([type isEqual:@"pause"])[_owner pause];
    else if([type isEqual:@"audio"]||[type isEqual:@"subtitle"]){
#if ORVEX_PREPARED_ASS_OWNER_INTENT
      if([type isEqual:@"subtitle"])[_video retirePreparedASSOwner:_owner];
#endif
      BOOL accepted=!((_stockMode || _assMode) && [type isEqual:@"subtitle"]) && [_owner.tracks requestToken:[c[@"value"]integerValue] subtitle:[type isEqual:@"subtitle"] session:_session generation:_generation];[self emit:accepted?@"controlPending":@"controlRejected" error:nil];}}
#endif
  }
 }
 [super updateProps:props oldProps:oldProps];
}
- (void)prepareForRecycle {
#if ORVEX_PREPARED_ASS_OWNER_INTENT
 [_video retirePreparedASSOwner:_owner];
#endif
 [_assContext revoke];_video.assContext=nil;_video.assRegistered=nil;_video.assChanged=nil;
 _closed=YES;_pendingMountSession=nil;[self clearPicker];[_pip retire];_pip=nil;_video.observerFactory=nil;_video.stockObserverFactory=nil;_video.wantsStockEvidence=NO;_stockEvidence=nil;_stockController=nil;_stockLayer=nil;_owner.changed=nil;[_owner retire];
 if(_pendingScope)[_pendingURL stopAccessingSecurityScopedResource];_pendingURL=nil;_pendingScope=NO;
 [super prepareForRecycle];
}
- (void)dealloc { [_assContext revoke];_activePicker.delegate=nil;[_pip retire];_owner.changed=nil;[_owner retire];if(_pendingScope)[_pendingURL stopAccessingSecurityScopedResource]; }
@end
