#import <Foundation/Foundation.h>
#import "OrvexOwnedComposition.h"
#ifdef ORVEX_PUBLISHER_HOST
#ifdef ORVEX_FALLBACK_HOST
#import "FallbackFakeAV.h"
#else
#import "PublisherFakeAV.h"
#endif
#endif
#import "OrvexPiPDrainCompletion.h"
#ifndef ORVEX_PUBLISHER_HOST
#import <UIKit/UIKit.h>
#else
@class UIView;
#endif
@class OrvexComposedPublisher;
@protocol OrvexComposedVisualObserver <NSObject>
- (void)composedPublisherWasRevoked:(OrvexComposedPublisher *)publisher;
- (void)composedPublisher:(OrvexComposedPublisher *)publisher detachedBinding:(OrvexPiPDrainBinding *)binding outcome:(OrvexPiPDrainOutcome)outcome;
@end
@protocol OrvexComposedPublisherRenderer <NSObject>
// Main-only current identity check, never called while holding publisher locks.
- (BOOL)orvexOwnsComposedPublisher:(OrvexComposedPublisher *)publisher;
@end
@protocol OrvexComposedPublisherDrawable <NSObject>
// Explicit opt-in only. No RN class implements this in this source experiment.
// Immutable dictionary: session NSString, generation positive NSNumber.
- (NSDictionary *)orvexComposedPublisherContext;
@end
@interface OrvexComposedPublisher:NSObject<OrvexPiPDrainCompletionSink>
@property(nonatomic,readonly,copy) NSString *session;
@property(nonatomic,readonly) NSUInteger generation;
@property(nonatomic,readonly,strong) NSUUID *rendererEpoch;
@property(nonatomic,readonly,weak) id renderer,preparingController;
@property(nonatomic,readonly,weak) AVSampleBufferDisplayLayer *layer;
@property(nonatomic,readonly,weak) UIView *sibling;
@property(nonatomic,readonly) BOOL revoked;
@property(nonatomic,readonly) NSUInteger committedFrames;
- (instancetype)initWithSession:(NSString *)session generation:(NSUInteger)generation
 renderer:(id<OrvexComposedPublisherRenderer>)renderer layer:(AVSampleBufferDisplayLayer *)layer
 sibling:(UIView *)sibling preparingController:(id)controller;
- (BOOL)submitSample:(CMSampleBufferRef)sample originalTiming:(CMSampleTimingInfo)timing
 pictureTick:(int64_t)tick hasSubpicture:(BOOL)has spuOrder:(int64_t)order regionCount:(NSUInteger)count;
// Main-only visual lease observer. Does not grant start or output permission.
- (BOOL)installVisualObserver:(id<OrvexComposedVisualObserver>)observer;
@property(nonatomic,readonly,strong) OrvexPiPDrainBinding *acceptedBinding;
@property(nonatomic,readonly) BOOL hasEverBound;
- (void)revoke; // No output restoration or synthesized drain completion.
@end
