// VLC/UI are Foundation stand-ins. Tests reproduce queued callback ordering and
// source/session guards, not actual decoding/end-of-stream on a physical device.
#import <Foundation/Foundation.h>
#include <algorithm>
#include <cmath>
#define UIUserInterfaceIdiomPhone 0
#define UI_USER_INTERFACE_IDIOM() 0
static const int OrvexGestureAxisSeek=1;
static double CACurrentMediaTime(void){return NSProcessInfo.processInfo.systemUptime;}
static void OrvexTestDiagnostic(NSString *s){}
typedef NS_ENUM(NSInteger,VLCMediaPlayerState){VLCMediaPlayerStatePlaying,VLCMediaPlayerStatePaused,VLCMediaPlayerStateEnded,VLCMediaPlayerStateStopped,VLCMediaPlayerStateError};
struct FakeTapPolicy{bool stateCallbackMayRevealControls(){return false;}};
@interface FakeControl:NSObject
@property BOOL hidden;@property NSString *text;@property NSString *accessibilityLabel;@property float value;
@end
@implementation FakeControl @end
@interface FakeMedia:NSObject
@property NSNumber *length;
@end
@implementation FakeMedia @end
@interface VLCMediaPlayer:NSObject
@property VLCMediaPlayerState state;@property BOOL isPlaying;@property BOOL isSeekable;
@property FakeMedia *media;@property NSNumber *time;@property float rate;
@property(nonatomic) float position;@property int seeks;@property int plays;@property int pauses;
- (void)play; - (void)pause;
@end
@implementation VLCMediaPlayer
@synthesize position=_position;
- (void)setPosition:(float)x{_position=x;self.seeks++;}
- (void)play{self.plays++;}- (void)pause{self.pauses++;}
@end
// POLICY
@interface Probe:NSObject{
@public
// IVARS
}
@property NSMutableArray *events;@property NSMutableArray *controls;
- (void)mediaPlayerStateChanged:(NSNotification *)note;
- (void)mediaPlayerTimeChanged:(NSNotification *)note;
- (void)advanceResumeRestoreObservedAt:(NSTimeInterval)at position:(NSInteger)position;
- (void)stageEndedReplayPosition:(NSInteger)milliseconds;
- (void)applyControlCommand:(NSString *)json;
- (void)skipBy:(NSInteger)milliseconds;
- (NSInteger)checkpointDuration;- (void)refreshProgress;- (NSString *)togglePlaybackWithRequestedAction;
@end
@implementation Probe
- (void)resetTapTransportFeedback{}
- (void)cancelPendingResumeForManualSeek{}
- (void)observeSubtitleTransportState:(VLCMediaPlayerState)s{}
- (BOOL)phoneVolumeObservationAllowed{return NO;}
- (void)startSystemVolumeObservation{}- (void)stopSystemVolumeObservation{}- (void)hideVolumeFeedback{}
- (void)cancelActiveGestureRestoringRate:(BOOL)r{}
- (void)applyFit:(id)fit requestId:(id)request{}
- (void)updatePlaybackIcon{}- (void)showFullscreenControlsAndScheduleHide{}- (void)showInlineControlsAndScheduleHide{}
- (BOOL)usesPortraitChrome{return NO;}
- (void)emitTrackSnapshot{}- (void)refreshEmbeddedSubtitleInventory{}- (void)layoutOverlayControls{}
- (void)emitEvent:(NSString *)type error:(NSString *)error {
 [self.events addObject:@{@"type":type,@"duration":@([self checkpointDuration])}];
}
- (void)emitControlEvent:(NSString *)type requestId:(id)request value:(id)value error:(id)error {
 [self.controls addObject:@{@"type":type,@"control":_activeControlType?:@"",@"value":value?:@""}];
}
// METHODS
@end
static int checks;
static void check(BOOL ok,NSString *why){checks++;if(!ok){NSLog(@"FAIL %@",why);exit(1);}}
static Probe *fixture(void){Probe *p=[Probe new];p.events=[NSMutableArray new];p.controls=[NSMutableArray new];p->_sessionId=@"s";p->_viewGeneration=1;
 p->_player=[VLCMediaPlayer new];p->_player.media=[FakeMedia new];p->_player.media.length=@10000;p->_player.time=@0;p->_player.isSeekable=YES;p->_player.isPlaying=YES;p->_preferredRate=1;
 p->_resumeRestoreStartedAt=CACurrentMediaTime();p->_startPositionApplied=YES;return p;}
static void event(Probe *p,VLCMediaPlayerState state){p->_player.state=state;[p mediaPlayerStateChanged:[NSNotification notificationWithName:@"state" object:p->_player]];}
static NSUInteger count(Probe *p,NSString *type){return [p.events filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"type == %@",type]].count;}
int main(){@autoreleasepool{
 dispatch_async(dispatch_get_main_queue(),^{
 Probe *a=fixture();a->_startPositionMs=10000;a->_startPositionApplied=NO;a->_resumeManualAwaitingTime=YES;
 event(a,VLCMediaPlayerStateEnded);event(a,VLCMediaPlayerStateStopped);event(a,VLCMediaPlayerStateEnded);
 Probe *b=fixture();event(b,VLCMediaPlayerStatePlaying);event(b,VLCMediaPlayerStateEnded);event(b,VLCMediaPlayerStateStopped);
 Probe *c=fixture();event(c,VLCMediaPlayerStateError);event(c,VLCMediaPlayerStateEnded);
 Probe *d=fixture();event(d,VLCMediaPlayerStateStopped);
 Probe *e=fixture();event(e,VLCMediaPlayerStateEnded);e->_sessionId=@"next";
 Probe *f=fixture();event(f,VLCMediaPlayerStateEnded);f->_viewGeneration++;
 Probe *g=fixture();event(g,VLCMediaPlayerStateEnded);g->_player=[VLCMediaPlayer new];
 Probe *retired=fixture();VLCMediaPlayer *oldSource=retired->_player;oldSource.state=VLCMediaPlayerStateEnded;
 retired->_player=fixture()->_player;retired->_sessionId=@"new-session";
 [retired mediaPlayerStateChanged:[NSNotification notificationWithName:@"state" object:oldSource]];
 Probe *h=fixture();h->_player.media.length=@0;h->_startPositionApplied=NO;h->_startPositionMs=5000;event(h,VLCMediaPlayerStateEnded);
 Probe *r=fixture();r->_startPositionMs=10000;r->_startPositionApplied=NO;[r advanceResumeRestoreObservedAt:0 position:0];
 check(r->_startPositionApplied&&r->_startPositionMs==0&&r->_player.seeks==0,@"EOF bookmark does not seek to duration-1");
 Probe *n=fixture();n->_startPositionMs=5000;n->_startPositionApplied=NO;[n advanceResumeRestoreObservedAt:0 position:0];
 check(n->_player.seeks==1&&fabs(n->_player.position-0.5)<0.00001&&!n->_startPositionApplied,@"normal resume seeks unchanged");
 [n advanceResumeRestoreObservedAt:CACurrentMediaTime()+0.01 position:5000];check(n->_startPositionApplied,@"fresh time confirms normal resume");
 dispatch_async(dispatch_get_main_queue(),^{
 check(count(a,@"ended")==1,@"Ended→Stopped and duplicateEnded emits exactlyonce");
 check(a->_naturalEndReached&&a->_startPositionApplied&&!a->_resumeManualAwaitingTime&&[a checkpointDuration]==10000,@"EOF removes pendingresume gate");
 check(count(b,@"playing")==1&&count(b,@"ended")==1,@"captured playing not misclassified by latercached Ended/Stopped");
 check(count(c,@"error")==1&&count(c,@"ended")==0,@"error is not natural completion");
 check(count(d,@"ended")==0,@"explicit stopped never completion");
 check(e.events.count==0&&f.events.count==0&&g.events.count==0&&retired.events.count==0,@"stale session/generation/source rejected");
 check(count(h,@"ended")==1&&[h.events.lastObject[@"duration"] integerValue]==0,@"definitive unknown-duration EOF delivered");
 NSUInteger before=a.events.count;[a refreshProgress];check(a.events.count==before,@"timer cannot overwrite completed history");
 event(a,VLCMediaPlayerStatePlaying);event(a,VLCMediaPlayerStateError);
 [a mediaPlayerTimeChanged:[NSNotification notificationWithName:@"time" object:a->_player]];
 [a togglePlaybackWithRequestedAction];check(a->_player.plays==0&&[a.controls.lastObject[@"control"] isEqual:@"replay"]&&[a.controls.lastObject[@"value"] isEqual:@""],@"replay asks JS new session from0, no terminal player.play");
 [a stageEndedReplayPosition:3000];
 check(a->_endedReplayPositionMs==3000 && a->_player.seeks==0 && a.events.count==before,@"explicit seek stages position without seek/checkpoint in terminal session");
 [a togglePlaybackWithRequestedAction];check([a.controls.lastObject[@"value"] isEqual:@"3000"],@"explicit replayposition preserved");
 a->_player.isSeekable=NO;a->_player.time=@10000;a->_pausedSeekTargetMs=nil;
 [a skipBy:-7000];
 check(a->_endedReplayPositionMs==3000&&a->_player.seeks==0,@"EOF notseekable skip stages target without seeking deadinput");
 NSUInteger controlsBefore=a.controls.count;
 [a applyControlCommand:@"{\"sessionId\":\"s\",\"generation\":\"1\",\"requestId\":\"1\",\"type\":\"playPause\",\"value\":true}"];
 dispatch_async(dispatch_get_main_queue(),^{
 check(a.controls.count==controlsBefore+1&&[a.controls.lastObject[@"type"] isEqual:@"controlRequested"]&&[a.controls.lastObject[@"control"] isEqual:@"replay"]&&[a.controls.lastObject[@"value"] isEqual:@"3000"]&&a->_player.plays==0,@"actual admitted playPause command emits staged replay without old play or false applied");
 check(a.events.count==before,@"late state/time events suppressed afterEOF");NSLog(@"PASS %d production-extracted native EOF/resume assertions (VLC/UI mocked)",checks);exit(0);});
 });
 });dispatch_main();
}}
