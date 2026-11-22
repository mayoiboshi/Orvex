#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import "OrvexASSFixtureTrace.inc"

static unsigned checks;
static void check(BOOL c,const char *s){++checks;if(!c){fprintf(stderr,"FAIL %s\n",s);exit(2);}}
static uint32_t get(NSDictionary *x,NSString *k){return [x[k] unsignedIntValue];}
int main(){@autoreleasepool{
    Class<OrvexASSFixtureTraceRegistryAPI> api=NSClassFromString(@"OrvexASSFixtureTraceRegistry");
    check(api!=nil,"typed class discoverable");
    uint32_t one=[api beginFixedFixtureTrace];
    check(one!=0 && [api beginFixedFixtureTrace]==0,"one active exact run only");
    OrvexASSNoteTrace(0,OrvexASSTraceOpened,0,0);
    OrvexASSNoteTrace(one+1,OrvexASSTraceOpened,0,0);
    OrvexASSNoteTrace(one,OrvexASSTraceAttempt,0,0);
    OrvexASSNoteTrace(one,OrvexASSTraceOpened,0,0);
    OrvexASSNoteTrace(one,OrvexASSTraceOpenFailure,0,0);
    OrvexASSNoteTrace(one,OrvexASSTracePacket,1021333,0); // Before exact A.
    OrvexASSNoteTrace(one,OrvexASSTracePacket,1021334,0);
    OrvexASSNoteTrace(one,OrvexASSTracePacket,1021334,0);
    OrvexASSNoteTrace(one,OrvexASSTraceParsed,1021334,1);
    OrvexASSNoteTrace(one,OrvexASSTraceParsed,1021334,1);
    OrvexASSNoteTrace(one,OrvexASSTraceAllocFail,1021334,0);
    OrvexASSNoteTrace(one,OrvexASSTraceQueue,1021334,0);
    OrvexASSNoteTrace(one,OrvexASSTraceASSImages,1021334,0);
    OrvexASSNoteTrace(one,OrvexASSTraceASSImages,1071000,3);
    OrvexASSNoteTrace(one,OrvexASSTracePrepareNull,1021334,0);
    OrvexASSNoteTrace(one,OrvexASSTracePrepareEmpty,1071334,0);
    OrvexASSNoteTrace(one,OrvexASSTracePrepareNonempty,1121334,0);
    OrvexASSNoteTrace(one,OrvexASSTraceASSImages,7021334,66); // Clamp.
    OrvexASSNoteTrace(one,OrvexASSTracePrepareNonempty,7071334,0);
    OrvexASSNoteTrace(one,OrvexASSTracePrepareNonempty,11021334,0); // B end.
    NSDictionary *s=[api snapshotForToken:one],*a=s[@"a"],*b=s[@"b"];
    check(get(s,@"attempt")==1&&get(s,@"opened")==1&&get(s,@"openFailures")==1,"open flags, stale writer ignored");
    check(get(a,@"packet")==2&&get(a,@"parsed")==2&&get(a,@"allocFail")==1&&get(a,@"queue")==1,"A packet parse alloc queue distinguished");
    check(get(a,@"assEmpty")==1&&get(a,@"assNonempty")==1&&get(a,@"assImageMax")==3&&get(a,@"firstAssTick")==1071000,"libass empty and first raw tick");
    check(get(a,@"prepareNull")==1&&get(a,@"prepareEmpty")==1&&get(a,@"prepareNonempty")==1&&get(a,@"firstPrepareTick")==1121334,"actual vout feed classes independent");
    check(get(b,@"assNonempty")==1&&get(b,@"assImageMax")==64&&get(b,@"prepareNonempty")==1,"distinct B window and cap");
    dispatch_apply(1000,dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^(size_t i){
        (void)i;OrvexASSNoteTrace(one,OrvexASSTracePrepareNonempty,1121334,0);
    });
    NSDictionary *final=[api finishForToken:one];
    check(get(final[@"a"],@"prepareNonempty")==255,"concurrent count saturates");
    check([api snapshotForToken:one]==nil&&[api finishForToken:one]==nil,"closed run not live, final captured once");
    OrvexASSNoteTrace(one,OrvexASSTracePrepareNull,1021334,0);
    uint32_t two=[api beginFixedFixtureTrace];
    check(two>one,"next session gets new nonreused token");
    OrvexASSNoteTrace(one,OrvexASSTracePacket,1021334,0);
    check(get([api snapshotForToken:two][@"a"],@"packet")==0,"late old callback cannot pollute next generation");
    check(get(final[@"a"],@"prepareNonempty")==255,"caller keeps immutable final snapshot");
    check([api finishForToken:two]!=nil,"close new owner");
    printf("PASS %u trace registry checks\n",checks);
}}
