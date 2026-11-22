#import <Foundation/Foundation.h>
#import "OrvexASSStartupGate.h"
#define ORVEX_ASS_FIRST_FAILURE 1
#define VLC_UNUSED(x) (void)(x)
typedef struct {uint32_t reason;int64_t mediaTick;} OrvexASSFirstFailure;
static uint32_t firstReason;
static void OrvexASSRecord(id context,OrvexASSFirstFailure f){(void)context;if(!firstReason)firstReason=f.reason;}
@interface Publisher:NSObject
@property BOOL revoked;
@property(strong)id acceptedBinding;
@property(copy)NSString*session;
@property NSUInteger generation;
@property(strong)NSUUID*rendererEpoch;
- (void)revoke;
@end
@implementation Publisher
- (void)revoke{_revoked=YES;}
@end
@protocol OrvexPiPDrainPreparing <NSObject>
- (void)formalPrepare:(id)layer drainSession:(NSString*)s generation:(NSUInteger)g rendererEpoch:(NSUUID*)epoch sink:(Publisher*)sink;
@end
@interface Sys:NSObject {
@public OrvexASSStartupGate _orvexASSStartup;
@public id _orvexASSContext;
@public Publisher *_orvexPublisher;
}
@property BOOL formalClosed;
@property(strong)id formalController;
@end
@implementation Sys @end
@interface Controller:NSObject<OrvexPiPDrainPreparing>
@property BOOL noBind,throws,lateTimeout,throwsAfterBinding;
@property NSUInteger closes;
@property(weak)Sys*sys;
- (void)formalClose;
@end
@implementation Controller
- (void)formalPrepare:(id)layer drainSession:(NSString*)s generation:(NSUInteger)g rendererEpoch:(NSUUID*)epoch sink:(Publisher*)sink {
 (void)layer;(void)s;(void)g;(void)epoch;
 if(_throws)[NSException raise:@"test" format:@"injected"];
 if(_lateTimeout){@synchronized(_sys){_sys->_orvexASSStartup.aborted=1;}}
 if(!_noBind)sink.acceptedBinding=[NSObject new];
 if(_throwsAfterBinding)[NSException raise:@"test" format:@"after binding"];
}
- (void)formalClose{_closes++;}
@end
@interface Legacy:NSObject
@property NSUInteger closes;
- (void)formalClose;
@end
@implementation Legacy
- (void)formalClose{_closes++;}
@end
@interface View:NSObject
@property(strong)id displayLayer;
@end
@implementation View @end
static void actualPrepare(Sys*sys,Publisher*publisher,View*displayView){
 sys->_orvexPublisher=publisher;
 // ACTUAL_PREPARE
}
static int attempts;
static int64_t vlc_tick_now(void){return 100;}
typedef struct {int64_t date;} Picture;
static void actualFrame(Sys*sys,Publisher*framePublisher,Picture*pic){BOOL composedIntent=YES;
 // ACTUAL_FRAME
 attempts++;
}
static int tests;
static void check(BOOL b,const char*s){tests++;if(!b){fprintf(stderr,"FAIL %s\n",s);exit(2);}}
static Sys*sys(void){Sys*s=[Sys new];s->_orvexASSContext=[NSObject new];Controller*c=[Controller new];c.sys=s;s.formalController=c;return s;}
int main(){@autoreleasepool{
 OrvexASSStartupGate g={};for(int i=0;i<128;i++)check(OrvexASSStartupObserve(&g,100)==1,"prebind frame drops within128");check(OrvexASSStartupObserve(&g,100)==2,"129th frame aborts");OrvexASSStartupFinish(&g,1);check(OrvexASSStartupObserve(&g,100)==2,"late success cannot undo timeout");
 OrvexASSStartupGate t={};check(OrvexASSStartupObserve(&t,100)==1&&OrvexASSStartupObserve(&t,5000101)==2,"time budget");
 OrvexASSStartupGate ready={};OrvexASSStartupFinish(&ready,1);check(OrvexASSStartupObserve(&ready,100)==0,"finished bound advances");
 View*v=[View new];v.displayLayer=[NSObject new];Sys*s=sys();Publisher*p=[Publisher new];firstReason=0;actualPrepare(s,p,v);check(s->_orvexASSStartup.finished&&!s->_orvexASSStartup.aborted&&!p.revoked&&p.acceptedBinding,"actual prepare binds before finished");
 s=sys();p=[Publisher new];((Controller*)s.formalController).noBind=YES;firstReason=0;actualPrepare(s,p,v);check(s->_orvexASSStartup.aborted&&p.revoked&&firstReason==121&&((Controller*)s.formalController).closes==1,"actual no-bind fails/drains explicitly");
 s=sys();p=[Publisher new];((Controller*)s.formalController).throws=YES;firstReason=0;actualPrepare(s,p,v);check(p.revoked&&firstReason==123,"actual throw does not strand prepare");
 s=sys();p=[Publisher new];s->_orvexASSStartup.aborted=1;firstReason=0;actualPrepare(s,p,v);check(p.revoked&&!p.acceptedBinding&&firstReason==120,"timeout before prepare skips bind and drains");
 s=sys();p=[Publisher new];((Controller*)s.formalController).lateTimeout=YES;firstReason=0;actualPrepare(s,p,v);check(p.revoked&&p.acceptedBinding&&((Controller*)s.formalController).closes==1,"timeout during native prepare drains actual late binding");
 s=sys();p=[Publisher new];s.formalClosed=YES;firstReason=0;actualPrepare(s,p,v);check(p.revoked&&!p.acceptedBinding&&!firstReason,"ordinary close no startup diagnostic");
 s=sys();p=[Publisher new];Legacy*legacy=[Legacy new];s.formalController=legacy;firstReason=0;actualPrepare(s,p,v);check(p.revoked&&firstReason==122&&legacy.closes==1,"actual missing typed conformance recorded122");
 s=sys();p=[Publisher new];Picture pic={1};firstReason=0;attempts=0;actualFrame(s,nil,&pic);check(!attempts&&!firstReason,"actual prebind frame skips compose without false failure");actualPrepare(s,p,v);actualFrame(s,p,&pic);check(attempts==1&&!p.revoked,"actual postbind frame advances");
 s=sys();p=[Publisher new];((Controller*)s.formalController).throwsAfterBinding=YES;firstReason=0;actualPrepare(s,p,v);check(p.acceptedBinding&&p.revoked&&s->_orvexASSStartup.aborted&&firstReason==123,"bound then exception never publishes ready state");
 s=sys();p=[Publisher new];actualPrepare(s,p,v);attempts=0;actualFrame(s,nil,&pic);check(attempts==1&&!p.revoked,"ready gate recaptures publisher under same lock despite older nil snapshot");
 printf("PASS %d startup/actual prepare assertions; no AVKit/device\n",tests);
}return 0;}
