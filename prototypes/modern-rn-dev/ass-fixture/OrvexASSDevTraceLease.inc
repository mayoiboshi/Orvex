// Diagnostic owner only. The player release closure keeps it until real Stopped.
#import "../../modern-compositor/fixture-trace/OrvexASSFixtureTrace.h"
@interface OrvexASSDevTraceLease : NSObject
@property(nonatomic,readonly) uint32_t token;
- (uint32_t)begin;
- (NSDictionary *)snapshot;
- (void)finish;
@end
@implementation OrvexASSDevTraceLease {
 Class<OrvexASSFixtureTraceRegistryAPI> _registry;
 uint32_t _token;
 NSDictionary *_finished;
}
- (uint32_t)begin {
 NSAssert(NSThread.isMainThread,@"Trace lease owner");
 if(_registry || _token || _finished)return 0;
 Class c=NSClassFromString(@"OrvexASSFixtureTraceRegistry");
 if(![c conformsToProtocol:@protocol(OrvexASSFixtureTraceRegistryAPI)] ||
    ![c respondsToSelector:@selector(beginFixedFixtureTrace)] ||
    ![c respondsToSelector:@selector(snapshotForToken:)] ||
    ![c respondsToSelector:@selector(finishForToken:)])return 0;
 _registry=(Class<OrvexASSFixtureTraceRegistryAPI>)c;
 _token=[_registry beginFixedFixtureTrace];return _token;
}
- (uint32_t)token{return _token;}
- (NSDictionary *)snapshot {
 NSAssert(NSThread.isMainThread,@"Trace lease owner");
 return _finished ?: (_token?[_registry snapshotForToken:_token]:nil);
}
- (void)finish {
 if(!_token)return;
 NSAssert(NSThread.isMainThread,@"Trace lease owner");
 if(_token){_finished=[_registry finishForToken:_token];_token=0;}
}
@end
