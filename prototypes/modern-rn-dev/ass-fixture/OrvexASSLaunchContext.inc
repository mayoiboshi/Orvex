// Included only by the isolated dev native view and host test, never production.
#import "../../modern-compositor/witness/OrvexASSFixtureWitness.h"
#if ORVEX_ASS_FIRST_FAILURE
#import "../../modern-compositor/diagnostics/OrvexASSFirstFailure.h"
#endif
#if ORVEX_ASS_PIPELINE_TRACE
#import "../../modern-compositor/fixture-trace/OrvexASSFixtureTrace.h"
#endif
@interface OrvexASSLaunchContext:NSObject<OrvexASSFixtureContext
#if ORVEX_ASS_FIRST_FAILURE
,OrvexASSFailureSink
#endif
#if ORVEX_ASS_PIPELINE_TRACE
,OrvexASSFixtureTraceContextToken
#endif
>
- (instancetype)initWithSession:(NSString *)session generation:(NSUInteger)generation;
- (void)applyControlSnapshot:(NSDictionary *)snapshot;
#if ORVEX_ASS_LIVE_CAUSES
- (void)applyControlSnapshot:(NSDictionary *)snapshot recordLiveFailure:(BOOL)live;
#endif
- (void)revoke;
#if ORVEX_ASS_PIPELINE_TRACE
- (void)bindFixtureTraceToken:(uint32_t)token;
#endif
#if ORVEX_ASS_FIRST_FAILURE
- (NSDictionary *)firstFailureSnapshot;
#endif
@end
@implementation OrvexASSLaunchContext {
 NSLock *_lock;
 BOOL _valid,_revoked;
 NSString *_session;
 NSUInteger _generation;
#if ORVEX_ASS_PIPELINE_TRACE
 uint32_t _traceToken;
#endif
#if ORVEX_ASS_FIRST_FAILURE
 OrvexASSFirstFailure _firstFailure;
#endif
}
- (instancetype)initWithSession:(NSString *)session generation:(NSUInteger)generation {
 if(!session.length || generation==0)return nil;
 if((self=[super init])){_lock=[NSLock new];_session=[session copy];_generation=generation;}return self;
}
- (NSString *)session{return _session;}
- (NSUInteger)generation{return _generation;}
#if ORVEX_ASS_PIPELINE_TRACE
- (void)bindFixtureTraceToken:(uint32_t)token {
 NSAssert(NSThread.isMainThread,@"Trace token owner");
 [_lock lock];if(!_revoked && !_traceToken)_traceToken=token;[_lock unlock];
}
- (uint32_t)orvexFixtureTraceToken { [_lock lock];uint32_t token=_traceToken;[_lock unlock];return token; }
#endif
- (NSString *)assetSHA256{return @"e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2";}
- (NSString *)selectedTrackID{return @"spu/3";}
- (NSString *)selectedCodec{return @"ssa ";} // Actual VLC FOURCC 0x20617373.
- (BOOL)isValid{[_lock lock];BOOL v=_valid&&!_revoked;[_lock unlock];return v;}
- (BOOL)isRevoked{[_lock lock];BOOL v=_revoked;[_lock unlock];return v;}
- (void)revoke{[_lock lock];_revoked=YES;_valid=NO;[_lock unlock];}
#if ORVEX_ASS_FIRST_FAILURE
- (void)orvexRecordFirstFailure:(OrvexASSFirstFailure)failure {
 if(!failure.reason)return;
 [_lock lock];
 if(!_firstFailure.reason)_firstFailure=failure;
 [_lock unlock];
}
- (NSDictionary *)firstFailureSnapshot {
 [_lock lock];OrvexASSFirstFailure f=_firstFailure;[_lock unlock];
 if(!f.reason)return nil;
 return @{@"reason":@(f.reason),@"status":@(f.status),@"tick":@(f.mediaTick),@"stage":@(f.stage),
          @"format":@(f.fourcc),@"pic":@(f.pictureChroma),@"src":@(f.sourceChroma),@"out":@(f.outputChroma),
          @"w":@(f.width),@"h":@(f.height),@"pw":@(f.placeWidth),@"ph":@(f.placeHeight),
          @"regions":@(f.regionCount),@"forced":@(f.forced),@"att":@(f.attachmentMask),
          @"desc":@(f.descriptorMask),@"os":@(f.osStatus)};
}
#endif
- (void)applyControlSnapshot:(NSDictionary *)s {
#if ORVEX_ASS_LIVE_CAUSES
 [self applyControlSnapshot:s recordLiveFailure:YES];
}
- (void)applyControlSnapshot:(NSDictionary *)s recordLiveFailure:(BOOL)live {
#endif
 NSAssert(NSThread.isMainThread,@"Fixture control belongs to main");
 BOOL identity=[s[@"revision"]unsignedIntegerValue]==1 && [s[@"optedIn"]boolValue] && [s[@"trackID"]isEqual:self.selectedTrackID] && [s[@"codec"]unsignedIntValue]==0x20617373;
 [_lock lock];
#if ORVEX_ASS_LIVE_CAUSES
 if(live && !_revoked && !_firstFailure.reason){
  if(!identity || [s[@"revoked"]boolValue]){
   _firstFailure.reason=402;
   _firstFailure.status=(!identity?1:0)|([s[@"revoked"]boolValue]?2:0);
  }else if(_valid && ![s[@"acknowledged"]boolValue]){
   _firstFailure.reason=403;
  }
 }
#endif
 if(!identity || [s[@"revoked"]boolValue]){_revoked=YES;_valid=NO;}
 else if(!_revoked){if([s[@"acknowledged"]boolValue])_valid=YES;else if(_valid){_valid=NO;_revoked=YES;}}
 [_lock unlock];
}
@end
