#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
@class OrvexOwnedCompositionEpoch;
// This tuple owns already composed pixels; SPU metadata is copied from exactly
// the RenderPicture call that created those pixels. It is not a text-track ID.
@interface OrvexOwnedCompositionTuple : NSObject
@property(nonatomic,readonly) CMSampleBufferRef sample;
@property(nonatomic,readonly) CMSampleTimingInfo timing;
@property(nonatomic,readonly) int64_t pictureTick,spuOrder;
@property(nonatomic,readonly) NSUInteger regionCount;
@property(nonatomic,readonly) BOOL hasSubpicture;
@property(nonatomic,readonly,copy) NSString *sessionID;
@property(nonatomic,readonly) uint64_t generation;
@property(nonatomic,readonly,strong) NSUUID *epochID;
@end
@interface OrvexOwnedCompositionEpoch : NSObject
@property(nonatomic,readonly,copy) NSString *sessionID;
@property(nonatomic,readonly) uint64_t generation;
@property(nonatomic,readonly,strong) NSUUID *epochID;
@property(nonatomic,readonly,weak) id renderer,layer,controller;
@property(nonatomic,readonly) BOOL invalidated;
- (instancetype)initWithSession:(NSString *)session generation:(uint64_t)generation
 renderer:(id)renderer layer:(id)layer controller:(id)controller;
// Synchronous render-thread call, retains sample only after admission. Caller
// retains its own +1 and always releases it. A failed admission revokes epoch.
- (BOOL)stageSample:(CMSampleBufferRef)sample originalTiming:(CMSampleTimingInfo)timing
 pictureTick:(int64_t)tick hasSubpicture:(BOOL)hasSubpicture
 spuOrder:(int64_t)order regionCount:(NSUInteger)count
 renderer:(id)renderer layer:(id)layer controller:(id)controller;
// Main-only host claim. No callback is invoked; a returned tuple owns pixels,
// never permission to publish them. At most one claimed tuple can remain alive.
- (OrvexOwnedCompositionTuple *)claimReadyForSession:(NSString *)session
 generation:(uint64_t)generation renderer:(id)renderer layer:(id)layer controller:(id)controller;
// Main output actor can claim latest directly without relying on notification
// ordering. Same identity/in-flight/completion gates; still not output authority.
- (OrvexOwnedCompositionTuple *)claimLatestForSession:(NSString *)session
 generation:(uint64_t)generation renderer:(id)renderer layer:(id)layer controller:(id)controller;
// Completion is identity checked and does not release caller ownership. A new
// claim also waits for the previous tuple to deallocate (no extra pool lease).
- (BOOL)completeTuple:(OrvexOwnedCompositionTuple *)tuple epochID:(NSUUID *)epochID;
- (void)invalidate; // Drops pending immediately; not a PiP didStop acknowledgment.
@end
