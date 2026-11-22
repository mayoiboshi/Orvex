// Mock boundaries: VLC demux/parse/selection are FakePlayer/FakeMedia; the
// resolver authenticates one synthetic grant and confines paths to fixture root.
// UI rendering, emitted events and projection teardown are stubs. Production
// directory load, async coordinated copy, confirmation, memory, restore and
// release methods are inserted VERBATIM by the runner. No actual VLC/iOS claim.
#import <Foundation/Foundation.h>
#include <memory>
#include <string>
#include <cmath>
#import "OrvexSubtitleMemory.h"
#import "OrvexSubtitleMediaIdentity.h"
#import "OrvexSubtitleSelectionPolicy.h"
static NSString *VLCMediaTracksInformationType=@"type", *VLCMediaTracksInformationTypeText=@"text", *VLCMediaTracksInformationId=@"id";
static const int VLCMediaParsedStatusDone=4, VLCMediaPlaybackSlaveTypeSubtitle=1;
struct OrvexVLCPlayerProps {std::string sourceFolderGrant,sourceFolderPath,sourceFileIdentity;};
@interface OrvexFolderScope:NSObject @end
@implementation OrvexFolderScope @end
static NSURL *fixture;
static NSString *OrvexCanonicalFileIdentity(NSURL *url) {return @"v1:document:test-volume:42";}
static NSURL *OrvexURLForFolderPath(NSString *grant,NSString *path,OrvexFolderScope **scope,NSError **error) {
 if (![grant isEqual:@"fixture-authorized-grant"] || [path hasPrefix:@"/"] || [path containsString:@".."] || [path containsString:@"\\"]) return nil;
 NSURL *url=[fixture URLByAppendingPathComponent:path];
 if (![NSFileManager.defaultManager isReadableFileAtPath:url.path]) return nil;
 if(scope)*scope=[OrvexFolderScope new];return url;
}
static void OrvexRemoveDirectoryIfEmpty(NSURL *url) {
 if(url && [NSFileManager.defaultManager contentsOfDirectoryAtURL:url includingPropertiesForKeys:nil options:0 error:nil].count==0)
  [NSFileManager.defaultManager removeItemAtURL:url error:nil];
}
@interface FakeMedia:NSObject
@property int parsedStatus;
@property NSArray *tracksInformation;
@property id delegate;
@end
@implementation FakeMedia @end
@interface FakePlayer:NSObject
@property FakeMedia *media;
@property NSArray *videoSubTitlesIndexes;
@property(nonatomic) int currentVideoSubTitleIndex;
@property BOOL isPlaying;
@property id delegate;
@property id drawable;
@property int additions;
- (int)addPlaybackSlave:(NSURL *)url type:(int)type enforce:(BOOL)enforce;
- (void)stop;
@end
@implementation FakePlayer
@synthesize currentVideoSubTitleIndex = _currentVideoSubTitleIndex;
- (void)setCurrentVideoSubTitleIndex:(int)value {
 // Model VLCKit's queued selection instead of synchronous fake readback.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_MSEC),dispatch_get_main_queue(),^{self->_currentVideoSubTitleIndex=value;});
}
- (int)addPlaybackSlave:(NSURL *)url type:(int)type enforce:(BOOL)enforce {
 if(enforce || ![NSFileManager.defaultManager isReadableFileAtPath:url.path]) return -1;
 self.additions++;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,50*NSEC_PER_MSEC),dispatch_get_main_queue(),^{self.videoSubTitlesIndexes=@[@-1,@8];});return 0;
}
- (void)stop {self.isPlaying=NO;}
@end
@interface FakeView:NSObject
@property BOOL hidden;
- (void)removeFromSuperview;
@end
@implementation FakeView
- (void)removeFromSuperview {}
@end
@interface RCTOrvexVLCPlayer:NSObject {
@public
/* IVARS */
}
@property int applied;
@property NSString *failure;
- (void)loadDirectorySubtitle:(NSString *)candidate automatic:(BOOL)automatic;
- (void)confirmDirectorySubtitle:(NSString *)requestId candidate:(NSString *)candidate previous:(int)previous baseline:(NSArray *)baseline attempts:(NSInteger)attempts;
- (BOOL)rememberSubtitleTrack:(int)track;
- (void)restoreRememberedSubtitleIfReady;
- (void)importExternalSubtitleAtURL:(NSURL *)url directoryScope:(OrvexFolderScope *)scope;
- (void)finishExternalSubtitleRequest:(NSString *)requestId error:(NSString *)error value:(NSString *)value;
- (BOOL)subtitleExternalActionsAllowed;
- (BOOL)subtitleInventoryParseCompleted;
- (void)releaseCurrentMedia;
@end
@implementation RCTOrvexVLCPlayer
- (void)renderSubtitlePanel {}
- (void)emitTrackSnapshot {}
- (void)invalidateSubtitleDirectoryContext:(BOOL)cancel { _subtitleDirectoryToken=nil; }
- (void)discardPortraitReturnProjection {}
- (void)cancelPendingExternalSubtitlePicker { NSCAssert(!_pendingSubtitleRequestId,@"normal close must occur after confirmed finish"); }
- (void)emitControlEvent:(NSString *)event requestId:(NSString *)requestId value:(NSString *)value error:(NSString *)error {
 if(error.length) self.failure=error;
 if([event isEqual:@"controlApplied"]) self.applied++;
}
/* PRODUCTION_METHODS */
@end
static void require(BOOL ok,NSString *message){if(!ok){NSLog(@"FAIL %@",message);exit(1);}}
static RCTOrvexVLCPlayer *makeController(BOOL canonical) {
 RCTOrvexVLCPlayer *c=[RCTOrvexVLCPlayer new];
 auto props=std::make_shared<OrvexVLCPlayerProps>();props->sourceFolderGrant="fixture-authorized-grant";props->sourceFolderPath="Series/615.mkv";
 props->sourceFileIdentity=canonical?"v1:document:test-volume:42":"";c->_props=props;
 c->_sessionId=NSUUID.UUID.UUIDString;c->_viewGeneration=1;c->_subtitleIntentRevision=1;
 c->_externalSubtitleSessionFolderName=NSUUID.UUID.UUIDString.lowercaseString;
 c->_isFullscreen=YES;c->_subtitleInventoryResolved=YES;c->_embeddedSubtitleTracks=@[];
 c->_subtitleSmartMatching=YES;c->_subtitleDirectoryItems=@[@{@"id":@"615.ass",@"rank":@1,@"recommended":@YES}];
 // No confirmed work/trust or automatic candidate is installed. User selects row.
 c->_player=[FakePlayer new];c->_player.media=[FakeMedia new];c->_player.media.parsedStatus=VLCMediaParsedStatusDone;
 c->_player.media.tracksInformation=@[];c->_player.videoSubTitlesIndexes=@[@-1];c->_player.currentVideoSubTitleIndex=-1;c->_player.isPlaying=YES;
 NSURL *video=[fixture URLByAppendingPathComponent:@"Series/615.mkv"];
 NSDictionary *rev=[video resourceValuesForKeys:@[NSURLFileSizeKey,NSURLContentModificationDateKey] error:nil];
 c->_subtitleMemoryKey=OrvexSubtitleMediaMemoryKey(@"10000000-0000-4000-8000-000000000001",canonical?@"v1:document:test-volume:42":@"",@"Folders/root/entry",YES,
   @{@"root":@"20000000-0000-4000-8000-000000000001",@"entry":@"30000000-0000-4000-8000-000000000001",@"path":@"Series/615.mkv",@"grant":@"fixture-authorized-grant"},rev[NSURLFileSizeKey],rev[NSURLContentModificationDateKey]);
 require([c->_subtitleMemoryKey length]>0,@"actual production identity helper generates key");
 return c;
}
static void awaitApplied(RCTOrvexVLCPlayer *c,void(^done)(void),int remaining) {
 if(c.failure.length){NSLog(@"FAIL request %@",c.failure);exit(1);}
 if(c.applied){done();return;}
 require(remaining>0,@"async lifecycle timeout");
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,50*NSEC_PER_MSEC),dispatch_get_main_queue(),^{awaitApplied(c,done,remaining-1);});
}
static void runCase(BOOL canonical,BOOL fresh,void(^done)(void)) {
 RCTOrvexVLCPlayer *first=makeController(canonical);
 void(^reopen)(void)=^{
   RCTOrvexVLCPlayer *next=makeController(canonical);
   next->_subtitleRestoreRecord=OrvexSubtitleMemoryRead(next->_subtitleMemoryKey);
   require([next->_subtitleRestoreRecord[@"kind"] isEqual:@"file"],@"saved record available on new controller/process");
   next->_subtitleRestorePending=YES;[next restoreRememberedSubtitleIfReady];
   awaitApplied(next,^{require(next->_player.currentVideoSubTitleIndex==8 && next->_player.additions==1,@"restored file loaded/selected");
     require(OrvexSubtitleMemoryFileURL(OrvexSubtitleMemoryRead(next->_subtitleMemoryKey))!=nil,@"durable copy survives restore");
     [next releaseCurrentMedia];NSLog(@"PASS %@ %@",canonical?@"canonical":@"grant-bound",fresh?@"fresh-process restore":@"manual-smartON-close-reopen");done();},100);
 };
 if(fresh){reopen();return;}
 [first loadDirectorySubtitle:@"615.ass" automatic:NO];
 awaitApplied(first,^{
   require(first->_player.currentVideoSubTitleIndex==8,@"confirmed manual selection");
   require(![first->_subtitleMemoryWarning length],@"remember reported no warning");
   NSDictionary *record=OrvexSubtitleMemoryRead(first->_subtitleMemoryKey);require(record!=nil,@"actual remember persisted");
   NSURL *session=first->_externalSubtitleDirectoryURL;
   [first releaseCurrentMedia];
   require(![NSFileManager.defaultManager fileExistsAtPath:session.path],@"production normal close deleted session folder");
   require(OrvexSubtitleMemoryFileURL(record)!=nil,@"durable copy survives production close");reopen();
 },100);
}
// Matching itself is covered by the real TS controller tests. This host boundary
// feeds that fixture's unique 615.ass candidate into the actual native auto path.
static void runAutomaticCase(void(^done)(void)) {
 RCTOrvexVLCPlayer *automatic=makeController(NO);
 automatic->_subtitleMemoryKey=[automatic->_subtitleMemoryKey stringByAppendingString:@"\nautomatic-only"];
 require(OrvexSubtitleMemoryRead(automatic->_subtitleMemoryKey)==nil,@"auto starts without saved choice");
 [automatic loadDirectorySubtitle:@"615.ass" automatic:YES];
 awaitApplied(automatic,^{
   require(automatic->_player.additions==1 && automatic->_player.currentVideoSubTitleIndex==8,@"automatic applies unique episode candidate");
   require(OrvexSubtitleMemoryRead(automatic->_subtitleMemoryKey)==nil,@"automatic selection is not persisted as manual");
   [automatic releaseCurrentMedia];
   RCTOrvexVLCPlayer *remembered=makeController(NO);
   NSDictionary *record=OrvexSubtitleMemoryRead(remembered->_subtitleMemoryKey);
   require([record[@"kind"] isEqual:@"file"],@"prior explicit file memory exists");
   remembered->_subtitleManualIntent=YES; // Same startup guard as production's stored manual kind.
   [remembered loadDirectorySubtitle:@"615.ass" automatic:YES];
   require(remembered->_player.additions==0 && !remembered->_pendingSubtitleRequestId,@"remembered manual choice blocks auto before load");
   require([OrvexSubtitleMemoryRead(remembered->_subtitleMemoryKey) isEqual:record],@"manual memory unchanged");
   [remembered releaseCurrentMedia];
   RCTOrvexVLCPlayer *off=makeController(NO);
   off->_subtitleMemoryKey=[off->_subtitleMemoryKey stringByAppendingString:@"\noff-only"];
   require(OrvexSubtitleMemoryWrite(off->_subtitleMemoryKey,@{@"kind":@"off"},nil),@"explicit off saved");
   off->_subtitleManualIntent=YES;
   [off loadDirectorySubtitle:@"615.ass" automatic:YES];
   require(off->_player.additions==0 && !off->_pendingSubtitleRequestId,@"explicit off blocks auto before load");
   require([OrvexSubtitleMemoryRead(off->_subtitleMemoryKey)[@"kind"] isEqual:@"off"],@"off memory unchanged");
   [off releaseCurrentMedia];
   NSLog(@"PASS automatic episode load/non-persistence + remembered manual/off precedence (fake VLC/auth/UI)");done();
 },100);
}
// Independently verify a true host denial. Never mock file coordination or
// retry with a direct read in production. The direct read is a fixture baseline.
static void checkCoordinatorDenial(RCTOrvexVLCPlayer *c,int remaining) {
 if (c.failure.length) {
   require([c.failure isEqual:@"字幕文件无法安全复制到应用目录"],@"expected production copy denial");
   require(c.applied==0 && c->_player.additions==0 &&
           c->_player.currentVideoSubTitleIndex==-1 && c->_pendingSubtitleRequestId==nil,
           @"denial leaves video and track selection untouched");
   require(!OrvexSubtitleMemoryRead(c->_subtitleMemoryKey),@"denial publishes no subtitle memory");
   NSURL *support=[NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory
       inDomain:NSUserDomainMask appropriateForURL:nil create:NO error:nil];
   NSURL *folder=[support URLByAppendingPathComponent:[@"Orvex/ExternalSubtitles/"
                                      stringByAppendingString:c->_externalSubtitleSessionFolderName]];
   require(folder!=nil && ![NSFileManager.defaultManager fileExistsAtPath:folder.path],
           @"denial leaves no session file or partial copy");
   NSLog(@"PASS real synthetic coordinator denial fails closed; success path not covered");
   exit(0);
 }
 require(remaining>0,@"timed out waiting for denial");
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,50*NSEC_PER_MSEC),dispatch_get_main_queue(),^{checkCoordinatorDenial(c,remaining-1);});
}
static void runCoordinatorDenial(void) {
 NSURL *url=[fixture URLByAppendingPathComponent:@"Series/615.ass"];
 require([NSData dataWithContentsOfURL:url].length>0,@"synthetic file readable without coordination");
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
   NSError *error=nil; __block BOOL accessed=NO;
   [[[NSFileCoordinator alloc] initWithFilePresenter:nil] coordinateReadingItemAtURL:url options:0
      error:&error byAccessor:^(NSURL *readURL){accessed=YES;}];
   require(!accessed && error!=nil,@"denial-only mode requires an independent true coordinator denial");
   NSLog(@"Synthetic coordinator unexpectedly unavailable to this process: %@ %ld",error.domain,(long)error.code);
   dispatch_async(dispatch_get_main_queue(),^{
     RCTOrvexVLCPlayer *c=makeController(NO);
     [c loadDirectorySubtitle:@"615.ass" automatic:NO]; checkCoordinatorDenial(c,200);
   });
 });
}
int main(int argc,char **argv){@autoreleasepool{
 require(argc==3,@"arguments");NSString *home=[NSString stringWithUTF8String:argv[1]];
 require([NSHomeDirectory() isEqual:home] && [home containsString:@"/build/subtitle-directory-lifecycle/home-"],@"isolated real Foundation home");
 fixture=[[NSURL fileURLWithPath:home] URLByAppendingPathComponent:@"fixture"];
 BOOL fresh=strcmp(argv[2],"fresh-process")==0, denial=strcmp(argv[2],"denial")==0;
 require(fresh || denial || strcmp(argv[2],"lifecycle")==0,@"expected fixture mode");
 if(!fresh){[NSFileManager.defaultManager createDirectoryAtURL:[fixture URLByAppendingPathComponent:@"Series"] withIntermediateDirectories:YES attributes:nil error:nil];
 [@"synthetic video metadata only" writeToURL:[fixture URLByAppendingPathComponent:@"Series/615.mkv"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
 [@"[Script Info]\nScriptType: v4.00+\n" writeToURL:[fixture URLByAppendingPathComponent:@"Series/615.ass"] atomically:YES encoding:NSUTF8StringEncoding error:nil];}
 if(denial) {runCoordinatorDenial(); dispatch_main();}
 dispatch_async(dispatch_get_main_queue(),^{runCase(NO,fresh,^{runCase(YES,fresh,^{if(fresh) exit(0); else runAutomaticCase(^{exit(0);});});});});
 dispatch_main();
}}
