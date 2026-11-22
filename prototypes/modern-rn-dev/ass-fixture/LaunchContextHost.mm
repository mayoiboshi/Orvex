#import <Foundation/Foundation.h>
@class AVPictureInPictureController,AVSampleBufferDisplayLayer;
#define ORVEX_PIP_HOST_TEST 1
#import "OrvexASSLaunchContext.inc"
int main(){@autoreleasepool{
 OrvexASSLaunchContext *c=[[OrvexASSLaunchContext alloc]initWithSession:@"fixture" generation:7];
 assert(!c.isValid&&!c.isRevoked);
 NSDictionary *pending=@{@"revision":@1,@"optedIn":@YES,@"trackID":@"spu/3",@"codec":@(0x20617373),@"acknowledged":@NO};
 [c applyControlSnapshot:pending];assert(!c.isValid&&!c.isRevoked);
 NSMutableDictionary *ack=[pending mutableCopy];ack[@"acknowledged"]=@YES;
 [c applyControlSnapshot:ack];assert(c.isValid&&!c.isRevoked);
 [c applyControlSnapshot:pending];assert(c.isRevoked&&!c.isValid);
 [c applyControlSnapshot:ack];assert(c.isRevoked&&!c.isValid);
 for(int i=0;i<100;i++){
  OrvexASSLaunchContext *v=[[OrvexASSLaunchContext alloc]initWithSession:@"fixture" generation:8];
  dispatch_group_t g=dispatch_group_create();
  dispatch_group_async(g,dispatch_get_global_queue(0,0),^{[v revoke];});
  [v applyControlSnapshot:ack];dispatch_group_wait(g,DISPATCH_TIME_FOREVER);
  assert(v.isRevoked&&!v.isValid);[v applyControlSnapshot:ack];assert(!v.isValid);
 }
#if ORVEX_ASS_FIRST_FAILURE
 OrvexASSLaunchContext *d=[[OrvexASSLaunchContext alloc]initWithSession:@"fixture" generation:9];
 assert(!d.firstFailureSnapshot);
 [d orvexRecordFirstFailure:(OrvexASSFirstFailure){}];
 assert(!d.firstFailureSnapshot);
 OrvexASSFirstFailure first={};
 first.reason=OrvexASSFailureCandidate;first.mediaTick=50;first.attachmentMask=OrvexASSAttachTopLeft;first.osStatus=-44;
 dispatch_group_t g=dispatch_group_create();
 dispatch_group_async(g,dispatch_get_global_queue(0,0),^{[d orvexRecordFirstFailure:first];});
 dispatch_group_wait(g,DISPATCH_TIME_FOREVER);
 [d revoke];
 OrvexASSFirstFailure later={};later.reason=OrvexASSFailureMailbox;
 for(int i=0;i<100;i++)dispatch_group_async(g,dispatch_get_global_queue(0,0),^{[d orvexRecordFirstFailure:later];});
 dispatch_group_wait(g,DISPATCH_TIME_FOREVER);
 NSDictionary *f=d.firstFailureSnapshot;
 assert([f[@"reason"]unsignedIntValue]==OrvexASSFailureCandidate&&[f[@"tick"]longLongValue]==50);
 assert([f[@"att"]unsignedLongLongValue]==OrvexASSAttachTopLeft&&[f[@"os"]intValue]==-44);
 assert(d.isRevoked&&!d.isValid); // telemetry never changes qualification.
#if ORVEX_ASS_LIVE_CAUSES
 assert([c.firstFailureSnapshot[@"reason"]unsignedIntValue]==403); // live ACK dropped, not the other owner's error
 OrvexASSLaunchContext *bad=[[OrvexASSLaunchContext alloc]initWithSession:@"fixture" generation:10];
 [bad applyControlSnapshot:@{}];
 assert(bad.isRevoked && [bad.firstFailureSnapshot[@"reason"]unsignedIntValue]==402);
 [bad applyControlSnapshot:ack];assert(!bad.isValid);
 OrvexASSLaunchContext *normal=[[OrvexASSLaunchContext alloc]initWithSession:@"fixture" generation:11];
 [normal applyControlSnapshot:ack];
 [normal applyControlSnapshot:@{@"revoked":@YES} recordLiveFailure:NO];
 assert(normal.isRevoked&&!normal.firstFailureSnapshot); // normal terminal invalidation is not a live failure.
#else
 assert(!c.firstFailureSnapshot); // another generation is not contaminated.
#endif
 NSLog(@"PASS first failure retained across background producers and revoke");
#endif
 NSLog(@"PASS actual launch context pending/ACK/revoke and 100 revoke-vs-ACK races");
}}
