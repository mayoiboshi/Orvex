#import <Foundation/Foundation.h>
@interface AVSampleBufferDisplayLayer:NSObject @end
@implementation AVSampleBufferDisplayLayer @end
@interface ContentSource:NSObject
@property(strong) AVSampleBufferDisplayLayer *sampleBufferDisplayLayer;
@end
@implementation ContentSource @end
@interface AVPictureInPictureController:NSObject
@property(strong) ContentSource *contentSource;
@property(weak) id delegate;
@property(getter=isPictureInPicturePossible) BOOL pictureInPicturePossible;
@property int starts,stops;
- (void)startPictureInPicture; - (void)stopPictureInPicture; - (void)invalidatePlaybackState;
@end
@implementation AVPictureInPictureController
- (void)invalidatePlaybackState {}
- (void)startPictureInPicture { self.starts++; }
- (void)stopPictureInPicture { self.stops++; }
@end
#define ORVEX_PIP_HOST_TEST 1
#import "OrvexPiPPresentation.mm"
@interface FakeEvidence:NSObject<OrvexStockFrameEvidence>
@property BOOL valid,revoked;
@end
@implementation FakeEvidence
- (BOOL)isValid {return self.valid;}
- (BOOL)isRevoked {return self.revoked;}
@end
#if ORVEX_ASS_POOL_PRESSURE
@interface FakePressureEvidence : FakeEvidence <OrvexASSPoolPressureEvidence>
@property BOOL pressurePending;
@end
@implementation FakePressureEvidence
- (BOOL)orvexPoolPressurePending {return self.pressurePending;}
@end
#endif
#if ORVEX_ASS_WARM_MANUAL_START
@interface FakeManualDrain : NSObject<OrvexPiPDrainGate>
@property(nonatomic,weak) AVPictureInPictureController *controller;
@property(nonatomic,weak) AVSampleBufferDisplayLayer *layer;
@property int starts;
@property BOOL revoked;
@end
@implementation FakeManualDrain
- (BOOL)matchesController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer {
 return !self.revoked && controller==self.controller && layer==self.layer;
}
- (BOOL)registerStartForController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer {
 if(![self matchesController:controller layer:layer])return NO;
 self.starts++;return YES;
}
- (void)revoke { self.revoked=YES; }
@end
#endif
// RENDERER
static int checks;
static void check(BOOL ok){checks++;if(!ok)abort();}
int main(){@autoreleasepool{
 AVSampleBufferDisplayLayer *layer=[AVSampleBufferDisplayLayer new];
 AVPictureInPictureController *c=[AVPictureInPictureController new];c.contentSource=[ContentSource new];c.contentSource.sampleBufferDisplayLayer=layer;
 OrvexPiPPresentation *b=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"s" generation:2 initiallyEligible:YES];
 check(![b requestStartForSession:@"s" generation:2] && c.starts==0);
 c.pictureInPicturePossible=YES;
 check(![b requestStartForSession:@"old" generation:2]);
 check(![b requestStartForSession:@"s" generation:1]);
 check([b requestStartForSession:@"s" generation:2] && c.starts==1);
 check([[b snapshot][@"phase"]isEqual:@"starting"]);
 check(![b requestStartForSession:@"s" generation:2] && c.starts==1);
 [b didStart:[AVPictureInPictureController new]];check([[b snapshot][@"phase"]isEqual:@"starting"]);
 [b didFail:c];check([[b snapshot][@"phase"]isEqual:@"idle"] && [[b snapshot][@"lastOutcome"]isEqual:@"failed"]);
 check(c.stops==0); // failure never interrupts inline or even asks controller stop
 c.pictureInPicturePossible=NO;check(![b requestStartForSession:@"s" generation:2]);
 c.pictureInPicturePossible=YES;check([b requestStartForSession:@"s" generation:2]);
 [b didStart:c];check([[b snapshot][@"phase"]isEqual:@"active"]);
 [b requestStop];check([[b snapshot][@"phase"]isEqual:@"stopping"] && c.stops==1);
 [b requestStop];check(c.stops==1 && ![[b snapshot][@"stopAcknowledged"]boolValue]);
 [b didStart:c];check(c.stops==2 && [[b snapshot][@"phase"]isEqual:@"stopping"]);
 [b didStop:c];check([[b snapshot][@"phase"]isEqual:@"idle"]);
 c.contentSource.sampleBufferDisplayLayer=[AVSampleBufferDisplayLayer new];
 check(![b requestStartForSession:@"s" generation:2]);
 [b didStart:c];check([[b snapshot][@"phase"]isEqual:@"idle"]);
 c.contentSource.sampleBufferDisplayLayer=layer;[b retire];
 check(![b requestStartForSession:@"s" generation:2]);
 [b didStart:c];check(c.stops==4 && [[b snapshot][@"phase"]isEqual:@"retired"]);
 OrvexPiPPresentation *cancel=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"new" generation:3 initiallyEligible:YES];
 check([cancel requestStartForSession:@"new" generation:3]);
 [cancel requestStop];[cancel didFail:c];
 check([[cancel snapshot][@"phase"]isEqual:@"stopping"] && ![[cancel snapshot][@"stopAcknowledged"]boolValue]);
 [cancel didStop:c]; // failure is not a stop acknowledgement
 check([cancel requestStartForSession:@"new" generation:3]);[cancel didStart:c];[cancel didFail:c];
 check([[cancel snapshot][@"phase"]isEqual:@"active"]); // failure cannot erase actual active confirmation
 [cancel retire];
 // Reusing the controller with a different source must not let a stale
 // broker stop the new route, even when the old route had really been active.
 OrvexPiPPresentation *previous=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"previous" generation:6 initiallyEligible:YES];
 check([previous requestStartForSession:@"previous" generation:6]);[previous didStart:c];
 AVSampleBufferDisplayLayer *nextLayer=[AVSampleBufferDisplayLayer new];
 c.contentSource.sampleBufferDisplayLayer=nextLayer;
 OrvexPiPPresentation *replacement=[[OrvexPiPPresentation alloc]initWithController:c layer:nextLayer session:@"replacement" generation:7 initiallyEligible:YES];
 check([replacement requestStartForSession:@"replacement" generation:7]);[replacement didStart:c];
 int beforeStaleStop=c.stops;
 [previous requestStop];[previous retire];[previous didStart:c];[previous didStop:c];
 check(c.stops==beforeStaleStop && ![[previous snapshot][@"stopAcknowledged"]boolValue]);
 check([[replacement snapshot][@"phase"]isEqual:@"active"]);
 [replacement requestStop];check(c.stops==beforeStaleStop+1);
 [replacement didStop:c];check([[replacement snapshot][@"stopAcknowledged"]boolValue]);
 c.contentSource.sampleBufferDisplayLayer=layer;

 // New default is dormant even when AVKit is possible.
 OrvexPiPPresentation *gate=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"gate" generation:7];
 check(![[gate snapshot][@"available"]boolValue]);
 check(![gate requestStartForSession:@"gate" generation:7]);
 check(![gate setEligible:YES forSession:@"old" generation:7 controller:c layer:layer]);
 check(![gate setEligible:YES forSession:@"gate" generation:6 controller:c layer:layer]);
 check(![gate setEligible:YES forSession:@"gate" generation:7 controller:[AVPictureInPictureController new] layer:layer]);
 check(![gate setEligible:YES forSession:@"gate" generation:7 controller:c layer:[AVSampleBufferDisplayLayer new]]);
 check([gate setEligible:YES forSession:@"gate" generation:7 controller:c layer:layer]);
 check([gate requestStartForSession:@"gate" generation:7]);
 int stops=c.stops;
 check([gate setEligible:NO forSession:@"gate" generation:7 controller:c layer:layer]);
 check(c.stops==stops+1 && [[gate snapshot][@"phase"]isEqual:@"stopping"]);
 check(![[gate snapshot][@"stopAcknowledged"]boolValue] && ![[gate snapshot][@"available"]boolValue]);
 [gate didStart:c];
 check(c.stops==stops+2 && [[gate snapshot][@"confirmedActive"]boolValue]);
 [gate didFail:c];check([[gate snapshot][@"phase"]isEqual:@"stopping"]);
 [gate didStop:[AVPictureInPictureController new]];check(![[gate snapshot][@"stopAcknowledged"]boolValue]);
 c.contentSource.sampleBufferDisplayLayer=[AVSampleBufferDisplayLayer new];
 [gate didStop:c];check(![[gate snapshot][@"stopAcknowledged"]boolValue]);
 c.contentSource.sampleBufferDisplayLayer=layer;
 [gate didStop:c];check([[gate snapshot][@"stopAcknowledged"]boolValue] && ![[gate snapshot][@"confirmedActive"]boolValue]);
 check(![gate setEligible:YES forSession:@"gate" generation:7 controller:c layer:layer]);
 check(![gate requestStartForSession:@"gate" generation:7]);
 [gate retire];[gate didStart:c];[gate didStop:c];
 check([[gate snapshot][@"phase"]isEqual:@"retired"] && ![[gate snapshot][@"available"]boolValue]);
 // Reentrant notification may revoke/retire; outer start must not flip it back.
 OrvexPiPPresentation *reentrant=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"r" generation:8 initiallyEligible:YES];
 __weak OrvexPiPPresentation *weakReentrant=reentrant;
 __block BOOL notified=NO;
 reentrant.changed=^(NSDictionary *state){
   if ([state[@"phase"]isEqual:@"starting"] && !notified) {
     notified=YES;
     [weakReentrant setEligible:NO forSession:@"r" generation:8 controller:c layer:layer];
   }
 };
 check([reentrant requestStartForSession:@"r" generation:8]);
 check(notified && [[reentrant snapshot][@"phase"]isEqual:@"stopping"]);
 [reentrant didStart:c];check(![[reentrant snapshot][@"available"]boolValue]);
 [reentrant didStop:c];check([[reentrant snapshot][@"stopAcknowledged"]boolValue]);
 [reentrant retire];
 OrvexPiPPresentation *active=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"a" generation:9 initiallyEligible:YES];
 check([active requestStartForSession:@"a" generation:9]);[active didStart:c];
 check(![active setEligible:NO forSession:@"a" generation:8 controller:c layer:layer] && [[active snapshot][@"available"]boolValue]);
 check([active setEligible:NO forSession:@"a" generation:9 controller:c layer:layer]);
 check([[active snapshot][@"confirmedActive"]boolValue] && ![[active snapshot][@"stopAcknowledged"]boolValue]);
 [active didStop:c];check(![[active snapshot][@"confirmedActive"]boolValue]);
 OrvexPiPPresentation *retiring=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"z" generation:10 initiallyEligible:YES];
 __weak OrvexPiPPresentation *weakRetiring=retiring;
 retiring.changed=^(NSDictionary *state){if([state[@"phase"]isEqual:@"starting"]) [weakRetiring retire];};
 check([retiring requestStartForSession:@"z" generation:10]);
 check([[retiring snapshot][@"phase"]isEqual:@"retired"] && ![[retiring snapshot][@"available"]boolValue]);
 [retiring didStop:c];check([[retiring snapshot][@"stopAcknowledged"]boolValue]);
 check(![retiring setEligible:YES forSession:@"z" generation:10 controller:c layer:layer]);
 FakeEvidence *e=[FakeEvidence new];__block BOOL appValid=YES;
 OrvexPiPPresentation *stock=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"stock" generation:11 evidence:e appEligibility:^BOOL{return appValid;}];
 [stock stockFrameEvidenceDidChange:e controller:c layer:layer];check(![[stock snapshot][@"available"]boolValue]);
 e.valid=YES;
 [stock stockFrameEvidenceDidChange:[FakeEvidence new] controller:c layer:layer];check(![[stock snapshot][@"available"]boolValue]);
 [stock stockFrameEvidenceDidChange:e controller:c layer:layer];check([[stock snapshot][@"available"]boolValue]);
 e.valid=NO;e.revoked=YES; // no false callback has reached main
 check(![[stock snapshot][@"available"]boolValue]);
 check(![stock requestStartForSession:@"stock" generation:11]);
 check(![stock setEligible:YES forSession:@"stock" generation:11 controller:c layer:layer]);
 [stock stockFrameEvidenceDidChange:e controller:c layer:layer];check(![[stock snapshot][@"stopAcknowledged"]boolValue]);
 FakeEvidence *e2=[FakeEvidence new];e2.valid=YES;
 OrvexPiPPresentation *selected=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"selected" generation:12 evidence:e2 appEligibility:^BOOL{return appValid;}];
 [selected stockFrameEvidenceDidChange:e2 controller:c layer:layer];
 appValid=NO; // selection changes before its notification
 check(![selected requestStartForSession:@"selected" generation:12]);
 appValid=YES;check(![selected requestStartForSession:@"selected" generation:12]);
 OrvexPiPPresentation *late=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"late" generation:13 evidence:e2 appEligibility:^BOOL{return appValid;}];
 [late stockFrameEvidenceDidChange:e2 controller:c layer:layer];check([late requestStartForSession:@"late" generation:13]);
 appValid=NO;int beforeLateStop=c.stops;[late didStart:c];
 check(c.stops==beforeLateStop+1 && [[late snapshot][@"phase"]isEqual:@"stopping"] && ![[late snapshot][@"stopAcknowledged"]boolValue]);
 [late didStop:c];check([[late snapshot][@"stopAcknowledged"]boolValue]);
 [stock retire];[selected retire];[late retire];
#if ORVEX_ASS_POOL_PRESSURE
 FakePressureEvidence *press=[FakePressureEvidence new];press.valid=YES;appValid=YES;
 OrvexPiPPresentation *flow=[[OrvexPiPPresentation alloc]initWithController:c layer:layer session:@"pressure" generation:21 evidence:press appEligibility:^BOOL{return appValid;}];
 [flow stockFrameEvidenceDidChange:press controller:c layer:layer];
 check([[flow snapshot][@"available"] boolValue]);
 int baseStarts=c.starts,baseStops=c.stops;
 press.pressurePending=YES; // render thread was faster than main's notification
 check(![[flow snapshot][@"available"] boolValue]);
 check(![flow requestStartForSession:@"pressure" generation:21] && c.starts==baseStarts && c.stops==baseStops);
 [flow stockFrameEvidenceDidChange:press controller:c layer:layer];
 press.pressurePending=NO;
 [flow stockFrameEvidenceDidChange:press controller:c layer:layer];
 check([[flow snapshot][@"available"] boolValue]);
 check([flow requestStartForSession:@"pressure" generation:21] && c.starts==baseStarts+1);
 press.pressurePending=YES;
 [flow didStart:c]; // actual AVKit event on the same binding, but too late
 check(c.stops==baseStops+1 && [[flow snapshot][@"phase"] isEqual:@"stopping"]);
 check(![[flow snapshot][@"lastOutcome"] isEqual:@"started"] && ![[flow snapshot][@"stopAcknowledged"] boolValue]);
 press.pressurePending=NO;
 check(![flow requestStartForSession:@"pressure" generation:21]); // wait for true stop
 [flow didStop:c];
 check([flow requestStartForSession:@"pressure" generation:21]);
 [flow didStart:c];check([[flow snapshot][@"phase"] isEqual:@"active"]);
 press.pressurePending=YES;
 [flow stockFrameEvidenceDidChange:press controller:c layer:layer];
 check([[flow snapshot][@"phase"] isEqual:@"active"] && c.stops==baseStops+1);
 check(![[flow snapshot][@"available"] boolValue]); // active can drain briefly, can't start a new one
 press.revoked=YES;press.valid=NO;
 [flow stockFrameEvidenceDidChange:press controller:c layer:layer];
 check(c.stops==baseStops+2 && [[flow snapshot][@"phase"] isEqual:@"stopping"]);
 press.pressurePending=NO;[flow didStop:c];
 check(![flow requestStartForSession:@"pressure" generation:21]); // actual terminal cannot recover
#endif
#if ORVEX_ASS_WARM_MANUAL_START
 AVPictureInPictureController *manual=[AVPictureInPictureController new];
 manual.contentSource=[ContentSource new];manual.contentSource.sampleBufferDisplayLayer=layer;
 FakeEvidence *fresh=[FakeEvidence new];fresh.valid=YES;
 __block BOOL appRoute=YES;
 OrvexPiPPresentation *warm=[[OrvexPiPPresentation alloc]initWithController:manual layer:layer
   session:@"ordinary" generation:27 evidence:fresh appEligibility:^BOOL{return appRoute;}];
 FakeManualDrain *drain=[FakeManualDrain new];drain.controller=manual;drain.layer=layer;
 manual.pictureInPicturePossible=YES;
 check(![warm canOfferManualStartForSession:@"ordinary" generation:27] && manual.starts==0);
 check([warm installDrainGate:drain]);
 manual.pictureInPicturePossible=NO;
 check(![warm canOfferManualStartForSession:@"ordinary" generation:27]);
 manual.pictureInPicturePossible=YES;
 check(![warm canOfferManualStartForSession:@"ordinary" generation:28]);
 check(![warm canOfferManualStartForSession:@"old" generation:27]);
 fresh.valid=NO;
 check(![warm canOfferManualStartForSession:@"ordinary" generation:27]);
 fresh.valid=YES;appRoute=NO;
 check(![warm canOfferManualStartForSession:@"ordinary" generation:27]);
 appRoute=YES;
 manual.contentSource.sampleBufferDisplayLayer=nextLayer;
 check(![warm canOfferManualStartForSession:@"ordinary" generation:27]);
 manual.contentSource.sampleBufferDisplayLayer=layer;
 check([warm canOfferManualStartForSession:@"ordinary" generation:27] && manual.starts==0);
 check(![warm requestStartForSession:@"ordinary" generation:27] && manual.starts==0);
 check([warm requestManualStartForSession:@"ordinary" generation:27] && manual.starts==1 && drain.starts==1 &&
       [[warm snapshot][@"phase"] isEqual:@"starting"] && ![[warm snapshot][@"confirmedActive"] boolValue]);
 check(![warm canOfferManualStartForSession:@"ordinary" generation:27]);
 [warm didStart:c];check([[warm snapshot][@"phase"] isEqual:@"starting"]);
 [warm didStart:manual];check([[warm snapshot][@"phase"] isEqual:@"active"]);
 [warm didStop:manual];
 check(![warm canOfferManualStartForSession:@"ordinary" generation:27] &&
       ![warm requestManualStartForSession:@"ordinary" generation:27] && manual.starts==1);
 OrvexPiPPresentation *lateManual=[[OrvexPiPPresentation alloc]initWithController:manual layer:layer
   session:@"late" generation:28 evidence:fresh appEligibility:^BOOL{return appRoute;}];
 FakeManualDrain *lateDrain=[FakeManualDrain new];lateDrain.controller=manual;lateDrain.layer=layer;
 check([lateManual installDrainGate:lateDrain] && [lateManual requestManualStartForSession:@"late" generation:28]);
 fresh.valid=NO;
 [lateManual didStart:manual];
 check([[lateManual snapshot][@"phase"] isEqual:@"stopping"] && manual.stops==1);
 [lateManual didStop:manual];fresh.valid=YES;
 check(![lateManual canOfferManualStartForSession:@"late" generation:28]);
#endif
 // FORWARDING_TESTS
 NSLog(@"PASS %d actual presentation host checks; fake AVKit, no player",checks);
}}
