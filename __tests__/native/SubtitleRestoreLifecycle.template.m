// Host behavioral harness. Production methods are extracted verbatim by the runner.
// Fake VLC transport/parser states isolate lifecycle ordering; not actual iOS/VLC rendering.
#import <Foundation/Foundation.h>
#import "OrvexSubtitleSelectionPolicy.h"
static double fakeClock=100;
static double CACurrentMediaTime(void) { return fakeClock; }
enum {VLCMediaParsedStatusInit=0,VLCMediaParsedStatusSkipped=1,VLCMediaParsedStatusFailed=2,VLCMediaParsedStatusTimeout=3,VLCMediaParsedStatusDone=4,VLCMediaPlayerStatePlaying=5,VLCMediaPlayerStatePaused=6,VLCMediaPlayerStateStopped=8,VLCMediaPlayerStateEnded=9,VLCMediaPlayerStateError=10,VLCMediaParseLocal=0};
typedef int VLCMediaPlayerState;
NSString *VLCMediaTracksInformationType=@"type", *VLCMediaTracksInformationTypeText=@"text", *VLCMediaTracksInformationId=@"id", *VLCMediaTracksInformationCodec=@"codec", *VLCMediaTracksInformationLanguage=@"language", *VLCMediaTracksInformationDescription=@"description", *VLCMediaTracksInformationTextEncoding=@"encoding";
static NSURL *OrvexSubtitleMemoryFileURL(NSDictionary *record) { return [record[@"kind"] isEqual:@"file"] ? [NSURL fileURLWithPath:@"/synthetic/stored.ass"] : nil; }
@interface FakeMedia:NSObject
@property int parsedStatus; @property NSArray *tracksInformation; @property int parseCalls; @property int stopCalls;
- (int)parseWithOptions:(int)options timeout:(int)timeout;
- (void)parseStop;
@end
@implementation FakeMedia
- (int)parseWithOptions:(int)options timeout:(int)timeout { self.parseCalls++;self.parsedStatus=0;return 0; }
- (void)parseStop { self.stopCalls++;self.parsedStatus=2; }
@end
@interface FakePlayer:NSObject
@property FakeMedia *media; @property NSArray *videoSubTitlesIndexes; @property NSArray *videoSubTitlesNames; @property int currentVideoSubTitleIndex; @property int state; @property BOOL isPlaying;
@end
@implementation FakePlayer @end
#define RCTOrvexVLCPlayer Probe
@interface Probe:NSObject {
@public
 FakePlayer *_player;
 NSArray *_pendingSubtitleBaseline; int _pendingSubtitlePreviousTrack; NSString *_pendingSubtitleCandidate;
 BOOL _subtitleInventoryResolved,_subtitleRestorePending,_pendingSubtitleRestore,_pendingSubtitleRemember,_subtitlePlaybackPaused,_subtitleParseRequested,_pendingSubtitleApplied;
 NSArray *_embeddedSubtitleTracks; NSDictionary *_subtitleRestoreRecord;
 NSMutableDictionary *_subtitleDirectoryTracks,*_subtitleTrackFiles;
 NSString *_subtitleDirectoryStatus,*_pendingSubtitleRequestId,*_pendingSubtitleSessionId,*_sessionId,*_pendingSubtitleRoute,*_pendingSubtitleFileName;
 NSURL *_pendingSubtitleFileURL;
 NSUInteger _viewGeneration,_pendingSubtitleGeneration,_pendingSubtitleIntent,_subtitleIntentRevision,_subtitleParseAttempts;
 NSTimeInterval _subtitleParseRetryAfter,_subtitleParseStartedAt;
 int imported,remembered,finished;
}
- (void)observeSubtitleTransportState:(VLCMediaPlayerState)state;
- (void)settleAppliedManualSubtitleBeforeDismiss;
- (void)requestSubtitleInventoryParseIfNeeded;
- (void)refreshEmbeddedSubtitleInventory;
- (void)restoreRememberedSubtitleIfReady;
- (void)confirmDirectorySubtitle:(NSString*)r candidate:(NSString*)c previous:(int)p baseline:(NSArray*)b attempts:(NSInteger)a;
@end
@implementation Probe
- (void)renderSubtitlePanel {}
- (void)importExternalSubtitleAtURL:(NSURL*)url directoryScope:(id)scope { imported++; }
- (BOOL)rememberSubtitleTrack:(int)track { remembered++;return YES; }
- (void)finishExternalSubtitleRequest:(NSString*)r error:(NSString*)e value:(NSString*)v { finished++; _pendingSubtitleRequestId=nil; }
// PRODUCTION_METHODS
@end
static Probe *makeProbe(void) {
 Probe *p=[Probe new];p->_player=[FakePlayer new];p->_player.media=[FakeMedia new];
 p->_player.videoSubTitlesIndexes=@[];p->_player.videoSubTitlesNames=@[];p->_player.media.tracksInformation=@[];
 p->_player.currentVideoSubTitleIndex=5;p->_subtitleRestoreRecord=@{@"kind":@"off"};p->_subtitleRestorePending=YES;
 p->_player.state=7;p->_player.isPlaying=YES;p->_player.media.parsedStatus=4;p->_sessionId=@"session";return p;
}
int main(void) { @autoreleasepool {
 Probe *p=makeProbe();[p refreshEmbeddedSubtitleInventory];
 NSCAssert(!p->_subtitleRestorePending && p->_player.currentVideoSubTitleIndex==-1,@"ESAdded cache must not block real playing restore");
 Probe *paused=makeProbe();paused->_player.isPlaying=NO;paused->_subtitlePlaybackPaused=YES;[paused refreshEmbeddedSubtitleInventory];
 NSCAssert(!paused->_subtitleRestorePending,@"observed same-session paused with ESAdded can restore");
 Probe *opening=makeProbe();opening->_player.isPlaying=NO;[opening refreshEmbeddedSubtitleInventory];
 NSCAssert(opening->_subtitleRestorePending,@"opening without true playing/paused must wait");
 opening->_player.isPlaying=YES;[opening refreshEmbeddedSubtitleInventory];NSCAssert(!opening->_subtitleRestorePending,@"late Playing resumes");
 Probe *file=makeProbe();file->_subtitleRestoreRecord=@{@"kind":@"file",@"name":@"choice.ass"};[file refreshEmbeddedSubtitleInventory];
 NSCAssert(file->imported==1 && file->_pendingSubtitleRestore && !file->_pendingSubtitleRemember,@"remembered file uses guarded loader despite ESAdded");
 Probe *retry=makeProbe();retry->_player.media.parsedStatus=2;retry->_subtitleParseRequested=YES;retry->_subtitleParseAttempts=1;
 [retry refreshEmbeddedSubtitleInventory];NSCAssert(!retry->_subtitleInventoryResolved && retry->_subtitleRestorePending,@"failed parse never means no embedded");
 fakeClock+=2;[retry refreshEmbeddedSubtitleInventory];NSCAssert(retry->_player.media.parseCalls==1,@"failed parse actively retries");
 retry->_player.media.parsedStatus=4;[retry refreshEmbeddedSubtitleInventory];NSCAssert(!retry->_subtitleRestorePending,@"retry success restores");
 Probe *bounded=makeProbe();bounded->_player.media.parsedStatus=0;
 for(int i=0;i<120;i++){ [bounded refreshEmbeddedSubtitleInventory];bounded->_player.media.parsedStatus=2;fakeClock+=2; }
 NSCAssert(bounded->_player.media.parseCalls==3 && !bounded->_subtitleInventoryResolved && bounded->_subtitleRestorePending,@"retry budget bounded, failure stays unknown");
 Probe *stuck=makeProbe();stuck->_player.media.parsedStatus=0;[stuck refreshEmbeddedSubtitleInventory];fakeClock+=13;[stuck refreshEmbeddedSubtitleInventory];
 NSCAssert(stuck->_player.media.stopCalls==1 && !stuck->_subtitleInventoryResolved,@"stuck parser stops without guessing empty inventory");
 Probe *success=makeProbe();success->_player.videoSubTitlesIndexes=@[@42];success->_player.currentVideoSubTitleIndex=-1;
 success->_pendingSubtitleRequestId=@"r";success->_pendingSubtitleSessionId=success->_sessionId;success->_pendingSubtitleRemember=YES;
 [success confirmDirectorySubtitle:@"r" candidate:@"x.ass" previous:-1 baseline:@[] attempts:20];
 NSCAssert(success->remembered==0,@"same-turn SPU variable readback is not confirmation");
 Probe *cancel=makeProbe();cancel->_player.videoSubTitlesIndexes=@[@42];cancel->_pendingSubtitleRequestId=@"r";cancel->_pendingSubtitleSessionId=cancel->_sessionId;cancel->_pendingSubtitleRemember=YES;
 [cancel confirmDirectorySubtitle:@"r" candidate:@"x.ass" previous:-1 baseline:@[] attempts:20];cancel->_subtitleIntentRevision++;
 Probe *switched=makeProbe();switched->_player.videoSubTitlesIndexes=@[@42];switched->_pendingSubtitleRequestId=@"r";switched->_pendingSubtitleSessionId=switched->_sessionId;switched->_pendingSubtitleRemember=YES;
 [switched confirmDirectorySubtitle:@"r" candidate:@"x.ass" previous:-1 baseline:@[] attempts:20];switched->_viewGeneration++;
 Probe *queuedPause=makeProbe();queuedPause->_player.isPlaying=NO;queuedPause->_player.state=VLCMediaPlayerStatePaused;
 VLCMediaPlayerState observed=queuedPause->_player.state;queuedPause->_player.state=7;
 dispatch_async(dispatch_get_main_queue(),^{ [queuedPause observeSubtitleTransportState:observed];[queuedPause refreshEmbeddedSubtitleInventory]; });
 Probe *dismiss=makeProbe();dismiss->_player.videoSubTitlesIndexes=@[@42];dismiss->_pendingSubtitleRequestId=@"r";dismiss->_pendingSubtitleSessionId=dismiss->_sessionId;dismiss->_pendingSubtitleRemember=YES;dismiss->_pendingSubtitleCandidate=@"x.ass";dismiss->_pendingSubtitleBaseline=@[];dismiss->_pendingSubtitlePreviousTrack=-1;
 [dismiss confirmDirectorySubtitle:@"r" candidate:@"x.ass" previous:-1 baseline:@[] attempts:20];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,10*NSEC_PER_MSEC),dispatch_get_main_queue(),^{ [dismiss settleAppliedManualSubtitleBeforeDismiss]; });
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
   NSCAssert(!queuedPause->_subtitleRestorePending,@"Paused observation survives queued ESAdded overwrite");
   NSCAssert(dismiss->remembered==1 && dismiss->finished==1,@"normal dismiss preserves already applied manual choice once");
   NSCAssert(success->remembered==1 && success->finished==1,@"independent later read confirms once");
   NSCAssert(cancel->remembered==0 && switched->remembered==0,@"Off/new session invalidate delayed confirmation");
   NSLog(@"PASS extracted production lifecycle: ESAdded/real playing, paused, late ready, file loader, failed retry/success, bounded retries, watchdog, delayed SPU and stale intent/session");exit(0);
 });
 dispatch_main();
}}
