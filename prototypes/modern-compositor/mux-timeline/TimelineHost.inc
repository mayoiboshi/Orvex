static Owner *boundOwner(AVSampleBufferDisplayLayer **layer) {
 Owner *o=[Owner new];Context *c=[Context new];c.session=@"fixture";c.generation=1;
 c.assetSHA256=@"e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2";
 c.selectedTrackID=@"spu/3";c.selectedCodec=@"ssa ";o.context=c;
 AVSampleBufferDisplayLayer *l=[AVSampleBufferDisplayLayer new];UIView *v=[UIView new];NSObject *preparer=[NSObject new];
 o.publisher=[[OrvexComposedPublisher alloc]initWithSession:c.session generation:c.generation renderer:o layer:l sibling:v preparingController:preparer];
 o.publisher.fixtureWitness=[[OrvexASSWitness alloc]initWithContext:c publisher:o.publisher drawable:o];
 o.publisher.diagnosticContext=c;
 AVPictureInPictureController *av=[AVPictureInPictureController new];av.contentSource=[AVPictureInPictureControllerContentSource new];av.contentSource.sampleBufferDisplayLayer=l;
 OrvexPiPDrainBinding *binding=[[OrvexPiPDrainBinding alloc]initWithSession:c.session generation:c.generation rendererEpoch:o.publisher.rendererEpoch controller:av layer:l];
 check([o.publisher pipDrainWillBindBinding:binding],"actual same publisher binding");
 // Publisher stores weak references to renderer-owned UIKit/controller objects.
 *layer=l;
 objc_setAssociatedObject(o,@selector(activate:),@[l,v,preparer,av],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
 return o;
}
int main(){@autoreleasepool{
 const int64_t start=21334,onset=1021334,nextA=1071334,gap=4021334,onsetB=7021334,tail=11021334;
 AVSampleBufferDisplayLayer *l=nil;
 Owner *o=boundOwner(&l);OrvexASSWitness *w=o.publisher.fixtureWitness;
 CMSampleBufferRef empty=sample(0,123456789),a=sample(1,123456790),b=sample(2,123456791);

 // Real inspect + actual unchanged publisher + didEnqueue for every submission.
 check(send(o,empty,start,0)&&w.stage==0&&!w.isRevoked,"mux origin clear");
 o.context.valid=YES;
 check(send(o,empty,onset,0)&&w.stage==0&&!w.isValid&&!o.context.hasFailure,"exact empty A boundary is neutral even with ACK");
 check(l.lastSample==empty && CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(l.lastSample),CMTimeMake(123456789,1000000))==0,"actual same empty tuple enqueues without changing CM PTS");
 check(send(o,a,nextA,2)&&w.stage==1&&w.isValid&&o.notifications==1,"next strict A commits and grants after ACK");
 // Media tick guard does not retime CMSampleBuffer. Use fresh tuple PTS for gap onward.
 CMSampleBufferRef laterGap=sample(0,123456792),laterB=sample(2,123456793),laterTail=sample(0,123456794);
 check(send(o,laterGap,gap,0)&&w.stage==2,"exact corrected gap strict clear");
 check(send(o,laterB,onsetB,2)&&w.stage==3,"exact corrected B has no grace");
 check(send(o,laterTail,tail,0)&&w.stage==3&&!w.isRevoked,"exact corrected tail clear");
 CFRelease(laterGap); CFRelease(laterB); CFRelease(laterTail);

 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(send(o,empty,onset,0)&&send(o,a,nextA,2)&&w.stage==0&&!w.isValid,"neutral + strict A do not bypass missing ACK");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(!send(o,empty,start-1,0)&&w.isRevoked&&o.context.firstFailure.reason==301,"pre-origin rejected explicitly");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(!send(o,empty,nextA,0)&&o.context.firstFailure.reason==304,"first post-boundary empty fails closed");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(!send(o,empty,onset,1)&&o.context.firstFailure.reason==304,"nonzero region count not neutral");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(!send(o,a,onset,0)&&o.context.firstFailure.reason==304,"positive marker pixels not proved empty");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(!send(o,b,onset,2)&&o.context.firstFailure.reason==304,"wrong marker fails at A boundary");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(!send(o,empty,onsetB,0)&&o.context.firstFailure.reason==304,"no speculative B grace");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(!send(o,a,gap,2)&&o.context.firstFailure.reason==304,"no speculative A stale gap");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(!send(o,b,tail,2)&&o.context.firstFailure.reason==304,"no speculative B stale tail");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check(send(o,b,tail-50000,2)&&!w.isRevoked&&w.stage==0,"final B frame before corrected edge remains B; no stage shortcut");
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 o.context.valid=YES;
 check(send(o,a,onset,2)&&w.stage==1,"strict A at boundary accepted immediately");
 check(!send(o,empty,onset,0)&&w.isRevoked&&o.context.firstFailure.reason==304,"duplicate neutral never overwrites witnessed A");
 // First strict A can also have been seen without any publisher or ACK success.
 o=boundOwner(&l);w=o.publisher.fixtureWitness;
 check([w inspectSample:a tick:onset regionCount:2]&&w.stage==0,"pending strict A without enqueue");
 check(![w inspectSample:empty tick:onset regionCount:0]&&w.isRevoked&&o.context.firstFailure.reason==304,"empty duplicate can never replace validated pending A");
 CFRelease(empty); CFRelease(a); CFRelease(b);
 printf("PASS %d actual inspector/publisher host checks; synthetic pixels and fake AVKit\n",tests);
}}
