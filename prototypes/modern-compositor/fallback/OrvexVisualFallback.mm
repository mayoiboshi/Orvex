#import "OrvexVisualFallback.h"
@protocol OrvexFallbackCueDrawing <NSObject>
- (void)drawSubpicture:(id)cue;
@end
@implementation OrvexStockVisualHost
- (instancetype)initWithVideo:(UIView *)video subtitle:(UIView *)subtitle layer:(AVSampleBufferDisplayLayer *)layer {
 if(!video||!subtitle||!layer)return nil;
 if((self=[super init])){_videoView=video;_subtitleView=subtitle;_layer=layer;}return self;
}
@end
@interface OrvexStockFrame:NSObject
@property(nonatomic,readonly)CMSampleBufferRef sample;
@property(nonatomic,readonly,strong)id cue;
- (instancetype)initWithSample:(CMSampleBufferRef)sample cue:(id)cue;
@end
@implementation OrvexStockFrame
- (instancetype)initWithSample:(CMSampleBufferRef)sample cue:(id)cue{if((self=[super init])){_sample=(CMSampleBufferRef)CFRetain(sample);_cue=cue;}return self;}
- (void)dealloc{if(_sample)CFRelease(_sample);}
@end
@implementation OrvexVisualFallback {
 __weak id<OrvexFallbackRenderer> _renderer;
 UIView *_oldVideo,*_oldSubtitle;
 OrvexComposedPublisher *_drainingPublisher;
 OrvexPiPDrainBinding *_expectedBinding;
 BOOL _requested,_closed,_queued,_attempted,_drainRequested,_oldDetached,_wasBound;
 OrvexStockFrame *_pending;
 OrvexStockVisualHost *_host;
}
- (instancetype)initWithRenderer:(id<OrvexFallbackRenderer>)renderer publisher:(OrvexComposedPublisher *)publisher oldVideo:(UIView *)oldVideo oldSubtitle:(UIView *)oldSubtitle {
 NSAssert(NSThread.isMainThread,@"fallback creation");
 if(!renderer||!publisher||!oldVideo||!oldSubtitle)return nil;
 if((self=[super init])){_renderer=renderer;_publisher=publisher;_oldVideo=oldVideo;_oldSubtitle=oldSubtitle;}
 return self;
}
- (BOOL)requested {@synchronized(self){return _requested;}}
- (BOOL)closed {@synchronized(self){return _closed;}}
- (OrvexStockVisualHost *)host {NSAssert(NSThread.isMainThread,@"host owner");return _host;}
- (void)schedule {
 @synchronized(self){if(_queued)return;_queued=YES;}
 dispatch_async(dispatch_get_main_queue(),^{@autoreleasepool{[self consumeLatest];}});
}
- (void)holdPublisherForDrain {
 OrvexComposedPublisher *publisher=_publisher;
 OrvexPiPDrainBinding *binding=publisher.acceptedBinding;
 @synchronized(self){if(binding&&!_oldDetached){_wasBound=YES;if(!_expectedBinding){_expectedBinding=binding;_drainingPublisher=publisher;}}}
}
- (void)request {
 [self holdPublisherForDrain];
 @synchronized(self){if(_closed)return;_requested=YES;}
 [_publisher revoke];[self schedule];
}
- (BOOL)offerSample:(CMSampleBufferRef)sample cue:(id)cue {
 CMSampleTimingInfo t={};
 if(!sample||!CMSampleBufferDataIsReady(sample)||CMSampleBufferGetNumSamples(sample)!=1||!CMSampleBufferGetImageBuffer(sample)||
   CMSampleBufferGetSampleTimingInfo(sample,0,&t)||!CMTIME_IS_NUMERIC(t.presentationTimeStamp))return NO;
 @synchronized(self){if(_closed)return NO;_requested=YES;_pending=[[OrvexStockFrame alloc]initWithSample:sample cue:cue];}
 [self holdPublisherForDrain];[_publisher revoke];[self schedule];return YES;
}
- (void)beginOldDrain {
 NSAssert(NSThread.isMainThread,@"old visual drain");
 if(_drainRequested)return;_drainRequested=YES;
 [self holdPublisherForDrain];
 OrvexComposedPublisher *publisher;@synchronized(self){publisher=_drainingPublisher?:_publisher;}
 // Controller-only close, never sample-renderer close or any player command.
 id<OrvexPiPControllerPreparing> controller=publisher.preparingController;
 [controller formalClose];
}
- (void)consumeLatest {
 NSAssert(NSThread.isMainThread,@"fallback consume");
 BOOL closed;@synchronized(self){_queued=NO;closed=_closed;}
 [self beginOldDrain];
 if(closed){[self finishClosedViews];return;}
 id<OrvexFallbackRenderer> renderer=_renderer;
 if(!_attempted){_attempted=YES;@try{_host=[renderer orvexCreateStockHostForFallback:self];}@catch(NSException *exception){(void)exception;[self close];return;}}
 if(!_host||![renderer orvexOwnsStockHost:_host fallback:self]){[self close];return;}
 OrvexStockFrame *frame;
 @synchronized(self){if(_closed)return;frame=_pending;_pending=nil;}
 if(!frame)return; // No next input means no promise of a new visible frame.
 AVSampleBufferDisplayLayer *layer=_host.layer;UIView *subtitle=_host.subtitleView;
 if(layer.status==AVQueuedSampleBufferRenderingStatusFailed)return;
 @try {
  // Both operations belong to this one owned frame and captured NEW host.
  [(id<OrvexFallbackCueDrawing>)subtitle drawSubpicture:frame.cue];
  [layer enqueueSampleBuffer:frame.sample];
 }@catch(NSException *exception){(void)exception;[self close];}
}
- (void)composedPublisherWasRevoked:(OrvexComposedPublisher *)publisher {
 NSAssert(NSThread.isMainThread,@"fallback revoke observation");
 if(publisher==_publisher)[self request];
}
- (void)composedPublisher:(OrvexComposedPublisher *)publisher detachedBinding:(OrvexPiPDrainBinding *)binding outcome:(OrvexPiPDrainOutcome)outcome {
 NSAssert(NSThread.isMainThread,@"fallback typed detach");
 if(publisher!=_publisher||binding!=publisher.acceptedBinding)return;
 @synchronized(self){if(_expectedBinding&&binding!=_expectedBinding)return;}
 if(outcome!=OrvexPiPDrainOutcomeDidStop&&outcome!=OrvexPiPDrainOutcomeNeverStarted)return;
 UIView *video,*subtitle;
 @synchronized(self){_oldDetached=YES;video=_oldVideo;subtitle=_oldSubtitle;_oldVideo=nil;_oldSubtitle=nil;_drainingPublisher=nil;_expectedBinding=nil;}
 [video removeFromSuperview];[subtitle removeFromSuperview];
}
- (void)finishClosedViews {
 [_host.videoView removeFromSuperview];[_host.subtitleView removeFromSuperview];_host=nil;
 // An unbound publisher never admitted any frame/start. This is ordinary source
 // destruction, NOT a fabricated didStop. Bound old views require the real ACK.
 // Window-child detachment is required before VLC's queued window Disable.
 // Retain the old view/layer objects and AVKit source separately until ACK.
 [_oldVideo removeFromSuperview];[_oldSubtitle removeFromSuperview];
 BOOL oldDetached,wasBound;@synchronized(self){oldDetached=_oldDetached;wasBound=_wasBound;}
 if(oldDetached||(!wasBound&&!_publisher.hasEverBound)){_oldVideo=nil;_oldSubtitle=nil;}
}
- (void)close {
 [self holdPublisherForDrain];
 @synchronized(self){_closed=YES;_pending=nil;}
 [_publisher revoke];[self schedule];
}
@end
