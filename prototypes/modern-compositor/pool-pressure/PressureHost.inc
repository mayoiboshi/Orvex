#import "OrvexASSPoolPressureWitness.h"
#import "OrvexASSPoolPressurePolicy.h"

static void policy(void) {
 OrvexASSPressure p={};
 check(OrvexASSPressureSkip(&p,100,0,1)&&p.active&&p.episode==1,"first skip");
 check(OrvexASSPressureSkip(&p,100,.01,2)&&p.episodeSkips==1&&p.source==1,"duplicates preserve first source, no attempt count");
 check(OrvexASSPressureSkip(&p,150,.05,2)&&p.totalSkips==2,"second distinct skip");
 check(!OrvexASSPressureSkip(&p,200,.10,1),"third distinct terminal");
 check(!OrvexASSPressureRecover(&p,100,.12,YES),"stale cannot recover");
 check(!OrvexASSPressureRecover(&p,200,.12,NO),"non-strict/unacknowledged cannot recover");
 check(!OrvexASSPressureRecover(&p,200,.151,YES),"wall deadline cannot be reset by late delivery");
 check(OrvexASSPressureRecover(&p,200,.11,YES)&&!p.active,"actual newer permitted");
 for(uint32_t i=0;i<6;i++){
  check(OrvexASSPressureSkip(&p,250+i*100,1+i,2),"bounded one-off skip");
  check(OrvexASSPressureRecover(&p,300+i*100,1.01+i,YES),"bounded one-off recovery");
 }
 check(!OrvexASSPressureSkip(&p,1000,8,2),"per-generation total includes all episodes");
}
static void allowRealTime(double seconds) {
 [[NSRunLoop currentRunLoop]runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
int main(){@autoreleasepool{
 policy();
 AVSampleBufferDisplayLayer *layer=nil;
 Owner *o=boundOwner(&layer);OrvexASSWitness*w=o.publisher.fixtureWitness;
 id<OrvexASSPoolPressureEvidence> hold=(id)w;
 check([w conformsToProtocol:@protocol(OrvexASSPoolPressureEvidence)],"conformance on real class");
 o.context.valid=YES;
 CMSampleBufferRef a=sample(1,1),fresh=sample(1,2),empty=sample(0,3),later=sample(1,4);
 check(send(o,a,1021334,2)&&w.stage==1&&w.isValid,"issued only from actual strict A");
 CMSampleTimingInfo t={};CMSampleBufferGetSampleTimingInfo(fresh,0,&t);
 check([o.publisher submitSample:fresh originalTiming:t pictureTick:1071334 hasSubpicture:YES spuOrder:7 regionCount:2],"old tuple staged, not committed");
 check([w orvexSkipBusyAtTick:1121334 source:OrvexASSPoolPressureComposition],"exact held attempt");
 check(w.isValid&&!w.isRevoked&&hold.orvexPoolPressurePending,"hold does not terminally revoke otherwise valid evidence");
 drain(); check(layer.lastSample==a && hold.orvexPoolPressurePending && o.notifications==2,"queued older tuple dropped and park notified");
 check(send(o,later,1171334,2)&&layer.lastSample==later&&!hold.orvexPoolPressurePending&&o.notifications==3,"real committed newer tuple recovers and notifies");
 allowRealTime(.16);check(!w.isRevoked&&!o.context.hasFailure,"old timer cannot revoke recovered binding");

 o=boundOwner(&layer);w=o.publisher.fixtureWitness;hold=(id)w;
 o.context.valid=YES;
 check([w orvexSkipBusyAtTick:971334 source:OrvexASSPoolPressureNormalization],"pre-A pending");
 check(send(o,empty,1021334,0)&&w.stage==0&&hold.orvexPoolPressurePending,"neutral A never clears hold");
 o.context.valid=NO;
 check(send(o,later,1071334,2)&&w.stage==0&&hold.orvexPoolPressurePending,"missing ACK never clears hold");
 allowRealTime(.18);
 check(w.isRevoked&&o.publisher.revoked&&o.context.firstFailure.reason==501&&o.context.firstFailure.status==1,"silence deadline terminal first source");

 o=boundOwner(&layer);w=o.publisher.fixtureWitness;hold=(id)w;
 check([w orvexSkipBusyAtTick:1021334 source:OrvexASSPoolPressureComposition],"first pool threshold");
 check([w orvexSkipBusyAtTick:1071334 source:OrvexASSPoolPressureNormalization],"second distinct threshold");
 check(![w orvexSkipBusyAtTick:1121334 source:OrvexASSPoolPressureNormalization]&&w.isRevoked&&o.context.firstFailure.status==2,"third threshold terminal; first source stable");
 CFRelease(a);CFRelease(fresh);CFRelease(empty);CFRelease(later);
 printf("PASS %d exact pool policy and actual witness/publisher checks\n",tests);
}}
