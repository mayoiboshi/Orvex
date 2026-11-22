#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#define ORVEX_PIP_HOST_TEST 1
#define ORVEX_STOCK_FRAME_EVIDENCE 1
#define ORVEX_FORMAL_PIP_OBSERVER 1
#undef TARGET_OS_IOS
#define TARGET_OS_IOS 1
@class AVPictureInPictureController,AVSampleBufferDisplayLayer;
#import "OrvexPiPAVKitEvents.h"
#import "OrvexStockEvidenceToken.inc"
@protocol VLCPictureInPictureMediaControlling<NSObject>
- (BOOL)isMediaSeekable;
@end
@interface Media:NSObject<VLCPictureInPictureMediaControlling>@end
@implementation Media
- (BOOL)isMediaSeekable{return YES;}
@end
typedef const void *CMSampleBufferRef;
enum { AVQueuedSampleBufferRenderingStatusFailed = 2 };
@interface AVSampleBufferDisplayLayer:NSObject
@property int status,enqueues;
@property BOOL failOnEnqueue;
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample;
@end
@implementation AVSampleBufferDisplayLayer
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sample { self.enqueues++; if(self.failOnEnqueue)self.status=AVQueuedSampleBufferRenderingStatusFailed; }
@end
@interface AVPictureInPictureControllerContentSource:NSObject
@property(strong)AVSampleBufferDisplayLayer*sampleBufferDisplayLayer;
- (instancetype)initWithSampleBufferDisplayLayer:(AVSampleBufferDisplayLayer*)layer playbackDelegate:(id)delegate;
@end
@implementation AVPictureInPictureControllerContentSource
- (instancetype)initWithSampleBufferDisplayLayer:(AVSampleBufferDisplayLayer*)layer playbackDelegate:(id)delegate{if((self=[super init]))_sampleBufferDisplayLayer=layer;return self;}
@end
@interface AVPictureInPictureController:NSObject
@property(strong)AVPictureInPictureControllerContentSource*contentSource;
@property(weak)id delegate;
@property BOOL requiresLinearPlayback,canStartPictureInPictureAutomaticallyFromInline;
@property int stops;
+ (BOOL)isPictureInPictureSupported;
- (instancetype)initWithContentSource:(AVPictureInPictureControllerContentSource*)source;
- (void)stopPictureInPicture;
@end
@implementation AVPictureInPictureController
+ (BOOL)isPictureInPictureSupported{return YES;}
- (instancetype)initWithContentSource:(AVPictureInPictureControllerContentSource*)source{if((self=[super init]))_contentSource=source;return self;}
- (void)stopPictureInPicture{self.stops++;}
- (void)addObserver:(NSObject*)observer forKeyPath:(NSString*)key options:(NSKeyValueObservingOptions)options context:(void*)context{}
- (void)removeObserver:(NSObject*)observer forKeyPath:(NSString*)key{}
@end
@interface Observer:NSObject<OrvexStockEvidenceObserver>
@property int changes,retires;
@property BOOL lastValid,mainOnly;
@end
@implementation Observer
- (void)didStart:(id)c{} - (void)didStop:(id)c{} - (void)didFail:(id)c{}
- (void)possibleDidChange{} - (void)requestStop{} - (void)retire{self.retires++;}
- (void)stockFrameEvidenceDidChange:(id<OrvexStockFrameEvidence>)token controller:(AVPictureInPictureController*)c layer:(AVSampleBufferDisplayLayer*)l{self.changes++;self.lastValid=token.isValid;self.mainOnly=NSThread.isMainThread;}
@end
@interface Drawable:NSObject<OrvexStockEvidenceDrawable,OrvexPiPObservedDrawable>
@property BOOL wants,nilObserver;
@property int legacyCalls,stockCalls;
@property(strong)id<VLCPictureInPictureMediaControlling>mediaController;
@property(strong)Observer*observer;
@property(strong)id<OrvexStockFrameEvidence>lastToken;
@property(copy)void(^onFactory)(void);
@end
@implementation Drawable
- (BOOL)orvexWantsStockFrameEvidence{return self.wants;}
- (id<OrvexPiPAVKitEvents>)orvexObserverForController:(AVPictureInPictureController*)c layer:(AVSampleBufferDisplayLayer*)l{self.legacyCalls++;return self.nilObserver?nil:self.observer;}
- (id<OrvexStockEvidenceObserver>)orvexStockObserverForController:(AVPictureInPictureController*)c layer:(AVSampleBufferDisplayLayer*)l evidence:(id<OrvexStockFrameEvidence>)token{self.stockCalls++;self.lastToken=token;if(self.onFactory)self.onFactory();return self.nilObserver?nil:self.observer;}
@end
@interface Harness:NSObject<OrvexStockTokenOwner,OrvexStockEvidenceController>
@property(strong)AVPictureInPictureController*avPipController;
@property(strong)AVSampleBufferDisplayLayer*formalLayer;
@property(strong)id<OrvexPiPAVKitEvents>formalObserver;
@property(strong)id<VLCPictureInPictureMediaControlling>formalMedia;
@property(weak)Drawable*drawable;
@property BOOL formalClosed,formalPrepared,formalPreparing,formalObserving;
@property(strong)OrvexStockEvidenceToken*stockEvidence;
- (void)formalPrepare:(AVSampleBufferDisplayLayer*)layer;
- (void)formalClose;
@end
@implementation Harness
// ACTUAL_METHODS
@end
static int checks;
static void check(BOOL ok,const char*why){checks++;if(!ok){fprintf(stderr,"FAIL %s\n",why);exit(2);}}
static Drawable*drawable(BOOL stock){Drawable*d=[Drawable new];d.wants=stock;d.mediaController=[Media new];d.observer=[Observer new];return d;}
static BOOL actualEnqueue(id<OrvexStockEvidenceController> stockController, AVSampleBufferDisplayLayer *stockLayer) {
 BOOL admissible=YES, stockEnqueued=NO; CMSampleBufferRef sampleBuffer=nullptr;
 // ACTUAL_ENQUEUE
 return stockEnqueued;
}
int main(){@autoreleasepool{
 AVSampleBufferDisplayLayer*layer=[AVSampleBufferDisplayLayer new];
 Drawable*legacy=drawable(NO);Harness*l=[Harness new];l.drawable=legacy;legacy.nilObserver=YES;[l formalPrepare:layer];check(!l.formalPrepared&&!l.formalPreparing,"nil legacy factory can retry");legacy.nilObserver=NO;[l formalPrepare:layer];check(l.formalPrepared&&!l.stockEvidence&&legacy.legacyCalls==2,"legacy remains separate");
 Drawable*d=drawable(YES);Harness*h=[Harness new];h.drawable=d;d.nilObserver=YES;[h formalPrepare:layer];id<OrvexStockFrameEvidence>old=d.lastToken;check(!h.formalPrepared&&!h.formalPreparing&&old.isRevoked&&!old.isValid,"nil stock factory token invalidated");check(d.legacyCalls==0,"no fallback from explicit stock to legacy");d.nilObserver=NO;[h formalPrepare:layer];check(h.formalPrepared&&h.stockEvidence!=old&&!h.stockEvidence.isValid&&!h.stockEvidence.isRevoked,"retry creates dormant new binding");
 for(int i=0;i<10000;i++)[h formalObserveStockFrame:YES layer:layer];check(h.stockEvidence.isValid,"valid synchronous before delivery");check(d.observer.changes==0,"delivery queued not synchronous");dispatch_sync(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{[h formalObserveStockFrame:NO layer:nil];});check(h.stockEvidence.isRevoked&&!h.stockEvidence.isValid&&d.observer.changes==0,"cross-thread revoke beats queued positive");[h formalObserveStockFrame:YES layer:layer];check(!h.stockEvidence.isValid,"revoke sticky");
 Drawable*f=drawable(YES);Harness*first=[Harness new];first.drawable=f;[first formalPrepare:layer];[first formalObserveStockFrame:NO layer:nil];[first formalObserveStockFrame:YES layer:layer];check(first.stockEvidence.isRevoked&&!first.stockEvidence.isValid,"first failed observation terminal");
 Drawable*w=drawable(YES);Harness*wrong=[Harness new];wrong.drawable=w;[wrong formalPrepare:layer];[wrong formalObserveStockFrame:YES layer:[AVSampleBufferDisplayLayer new]];check(wrong.stockEvidence.isRevoked,"wrong layer cannot grant");
 Drawable*c=drawable(YES);Harness*closed=[Harness new];closed.drawable=c;[closed formalPrepare:layer];[closed formalObserveStockFrame:YES layer:layer];[closed formalClose];check(closed.stockEvidence.isRevoked&&!closed.stockEvidence.isValid&&c.observer.retires==0,"close revokes before delayed teardown");
 Drawable*s=drawable(YES);Harness*stale=[Harness new];stale.drawable=s;__weak Harness*weakStale=stale;s.onFactory=^{[weakStale formalClose];};[stale formalPrepare:layer];check(stale.formalClosed&&!stale.formalPrepared&&!stale.formalPreparing&&s.lastToken.isRevoked&&s.observer.retires==1,"close during factory cannot bind");
 OrvexStockEvidenceToken*lost;__weak Harness*weakOwner;@autoreleasepool{Harness*owner=[Harness new];weakOwner=owner;lost=[[OrvexStockEvidenceToken alloc]initWithOwner:owner];[lost recordEligible:YES];owner=nil;}check(!weakOwner&&!lost.isValid&&lost.isRevoked,"queued token does not retain owner");
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,.05,false);
 check(d.observer.changes==1&&!d.observer.lastValid&&d.observer.mainOnly,"10000 positives + false coalesce latest once");check(f.observer.changes==1&&!f.observer.lastValid,"first rejection delivered latest");check(w.observer.changes==1&&!w.observer.lastValid,"wrong-layer revocation delivered");check(c.observer.retires==1&&closed.avPipController==nil,"old teardown still executes");check(!h.stockEvidence.isValid&&h.formalLayer==layer,"queued delivery cannot resurrect");
 // A matching later owner has an independent token, never inherited evidence.
 Drawable*n=drawable(YES);Harness*next=[Harness new];next.drawable=n;[next formalPrepare:layer];[next formalObserveStockFrame:YES layer:layer];CFRunLoopRunInMode(kCFRunLoopDefaultMode,.03,false);check(n.observer.changes==1&&n.observer.lastValid&&next.stockEvidence.isValid,"new independent valid binding");
 AVSampleBufferDisplayLayer *failed=[AVSampleBufferDisplayLayer new]; failed.status=AVQueuedSampleBufferRenderingStatusFailed;
 Drawable*fd=drawable(YES);Harness*fh=[Harness new];fh.drawable=fd;[fh formalPrepare:failed];[fh formalObserveStockFrame:YES layer:failed];
 check(!actualEnqueue(fh,failed)&&fh.stockEvidence.isRevoked&&failed.enqueues==1,"pre-failed layer revokes synchronously without suppressing stock enqueue");
 AVSampleBufferDisplayLayer *late=[AVSampleBufferDisplayLayer new];late.failOnEnqueue=YES;Drawable*ld=drawable(YES);Harness*lh=[Harness new];lh.drawable=ld;[lh formalPrepare:late];
 check(!actualEnqueue(lh,late)&&lh.stockEvidence.isRevoked&&late.enqueues==1,"enqueue-triggered failure revoked");
 check(actualEnqueue(next,layer)&&next.stockEvidence.isValid,"nonfailed enqueue only admission evidence");
 check(!actualEnqueue(next,nil),"nil layer never accepted");
 NSLog(@"PASS %d actual token/controller methods; real main dispatch, fake AVKit",checks);
}}
