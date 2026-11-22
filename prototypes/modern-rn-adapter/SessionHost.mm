#import <Foundation/Foundation.h>
typedef NSInteger VLCMediaTrackType;
typedef NS_ENUM(NSInteger,VLCMediaPlayerState) { VLCMediaPlayerStateStopped,VLCMediaPlayerStateOpening,VLCMediaPlayerStatePlaying,VLCMediaPlayerStatePaused,VLCMediaPlayerStateError,VLCMediaPlayerStateStopping };
typedef NS_ENUM(NSInteger,VLCMediaPlayerStoppingReason) { VLCMediaPlayerStoppingReasonError,VLCMediaPlayerStoppingReasonEndOfStream,VLCMediaPlayerStoppingReasonUser };
@protocol VLCMediaPlayerDelegate <NSObject>
@end
@protocol VLCPictureInPictureMediaControlling <NSObject> @end
@interface VLCTime : NSObject
@property(strong) NSNumber *value;
@end
@implementation VLCTime @end
@interface VLCMedia : NSObject
@property(strong) VLCTime *length;
@end
@implementation VLCMedia @end
enum { VLCMediaTrackTypeText=2 };
@interface VLCMediaPlayerTrack : NSObject
@property uint32_t codec;
@property NSInteger type;
@property(copy) NSString *trackId;
@property(copy) NSString *trackName;
@property(getter=isSelected) BOOL selected;
@property(getter=isSelectedExclusively) BOOL selectedExclusively;
@end
@implementation VLCMediaPlayerTrack @end
@interface VLCMediaPlayer : NSObject
@property(strong) VLCMedia *media;
@property(weak) id<VLCMediaPlayerDelegate> delegate;
@property(strong) id drawable;
@property VLCMediaPlayerState state;
@property(copy) NSArray *audioTracks;
@property(copy) NSArray *textTracks;
@property NSInteger plays,stops,pauses;
@property(getter=isPlaying) BOOL playing;
@property(getter=isSeekable) BOOL seekable;
@property(strong) VLCTime *time;
@property BOOL acceptsSeek;
@property int seekOffset;
#if ORVEX_LIVE_ASS_PUBLICATION
@property(copy) dispatch_block_t beforeWrapperSeek;
#endif
@property(copy) dispatch_block_t seekDone;
@property(copy) void (^playCompletion)(BOOL);
- (void)pause;
- (BOOL)jumpWithOffset:(int)offset completion:(dispatch_block_t)completion;
- (void)playWithCompletion:(void (^)(BOOL))completion; - (void)play; - (void)stop; - (void)deselectAllTextTracks;
@end
@implementation VLCMediaPlayer
- (void)play { self.plays++; }
- (void)playWithCompletion:(void (^)(BOOL))completion { self.plays++; self.playCompletion=completion; }
- (void)stop { self.stops++; }
- (void)pause { self.pauses++; }
- (BOOL)jumpWithOffset:(int)offset completion:(dispatch_block_t)completion {
#if ORVEX_LIVE_ASS_PUBLICATION
 if (self.beforeWrapperSeek) self.beforeWrapperSeek();
#endif
 self.seekOffset=offset;self.seekDone=completion;return self.acceptsSeek;
}
- (void)deselectAllTextTracks {}
@end
#define ORVEX_TRACK_HOST_TEST 1
#define ORVEX_SESSION_HOST_TEST 1
#import "OrvexModernTrackAdapter.mm"
#import "OrvexModernSession.mm"
static int checks;
static void check(BOOL ok) { checks++; if(!ok) { NSLog(@"FAIL assertion %d",checks); abort(); } }
static void drain(void) { // Execute blocks queued on main without engine/event loop.
  CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.02,false);
}
static VLCMediaPlayer *player(void) { VLCMediaPlayer *p=[VLCMediaPlayer new];p.media=[VLCMedia new]; return p; }
int main() { @autoreleasepool {
  __block int released=0,terminals=0; __block NSDictionary *event;
  VLCMediaPlayer *p=player(); VLCMedia *m=p.media;
  OrvexModernSession *s=[[OrvexModernSession alloc] initWithPlayer:p session:@"one" generation:9 releaseLease:^{released++;}];
  s.terminal=^(NSDictionary *e){terminals++;event=e;};
  check(s!=nil && p.delegate==s && p.media==m);
  [s start];[s start];check(p.plays==1);
  [s retire];check(p.stops==0 && released==0); // queued play must settle
  p.state=VLCMediaPlayerStateOpening;[s mediaPlayerStateChanged:p.state];drain();
  check(p.stops==1 && released==0);
  [s mediaPlayer:p stoppingMedia:m reason:VLCMediaPlayerStoppingReasonEndOfStream];
  p.state=VLCMediaPlayerStateStopped;[s mediaPlayerStateChanged:p.state];drain();
  check(released==1 && terminals==1 && [event[@"cause"] isEqual:@"user"] && ![event[@"naturalEOF"] boolValue]);
  [s mediaPlayerStateChanged:VLCMediaPlayerStateStopped];[s retire];drain();check(released==1 && terminals==1);
  check(p.media==nil && p.delegate==nil);
  for (int scenario=0;scenario<5;scenario++) {
    p=player();m=p.media;event=nil;
    s=[[OrvexModernSession alloc] initWithPlayer:p session:@"two" generation:10 releaseLease:^{released++;}];
    s.terminal=^(NSDictionary *e){event=e;};[s start];
    p.state=VLCMediaPlayerStatePlaying;[s mediaPlayerStateChanged:p.state];drain();
    if(scenario==0) [s mediaPlayer:p stoppingMedia:m reason:VLCMediaPlayerStoppingReasonEndOfStream];
    if(scenario==1) [s mediaPlayer:p stoppingMedia:m reason:VLCMediaPlayerStoppingReasonError];
    if(scenario==2) [s mediaPlayer:p stoppingMedia:m reason:VLCMediaPlayerStoppingReasonUser];
    if(scenario==3) [s mediaPlayer:player() stoppingMedia:m reason:VLCMediaPlayerStoppingReasonEndOfStream];
    if(scenario==4) [s mediaPlayer:p stoppingMedia:[VLCMedia new] reason:VLCMediaPlayerStoppingReasonEndOfStream];
    p.state=VLCMediaPlayerStateStopped;[s mediaPlayerStateChanged:p.state];drain();
    check([event[@"naturalEOF"] boolValue] == (scenario==0));
    check([event[@"generation"] integerValue]==10);
  }
  p=player(); p.state=VLCMediaPlayerStateStopping;
  check([[OrvexModernSession alloc] initWithPlayer:p session:@"bad" generation:0 releaseLease:^{}]==nil);
  p=player(); __block int abandoned=0;
  @autoreleasepool {
    OrvexModernSession *unused=[[OrvexModernSession alloc] initWithPlayer:p session:@"unused" generation:0 releaseLease:^{abandoned++;}];
    check(unused!=nil);
    check([[OrvexModernSession alloc] initWithPlayer:p session:@"steal" generation:0 releaseLease:^{}]==nil);
    unused=nil;
  }
  check(abandoned==1 && p.delegate==nil);
  p=player(); __block int failedRelease=0;event=nil;
  s=[[OrvexModernSession alloc] initWithPlayer:p session:@"failed" generation:11 releaseLease:^{failedRelease++;}];
  s.terminal=^(NSDictionary *e){event=e;};[s start];[s retire];
  check(failedRelease==0 && p.stops==0);
  p.playCompletion(NO); // libvlc returned failure, no state event at all
  check(failedRelease==1 && ![event[@"naturalEOF"] boolValue] && p.delegate==nil);
  p.playCompletion(NO);check(failedRelease==1);
  p=player();p.time=[VLCTime new];p.time.value=@1000;p.media.length=[VLCTime new];p.media.length.value=@5000;
  p.seekable=YES;p.acceptsSeek=YES;
  s=[[OrvexModernSession alloc] initWithPlayer:p session:@"controls" generation:12 releaseLease:^{}];
  [s start];[s pause];check(p.pauses==1 && ![s isMediaPlaying]);
  p.state=VLCMediaPlayerStatePlaying;p.playing=YES;[s mediaPlayerStateChanged:p.state];drain();
  check(p.pauses==2 && ![s isMediaPlaying]);
  [s play];check([s isMediaPlaying] && p.plays==2); // resume is queued AFTER an earlier queued pause
  [s mediaPlayerStateChanged:VLCMediaPlayerStatePlaying];drain();
  __block int seekCompletions=0;
#if ORVEX_LIVE_ASS_PUBLICATION
  check(!s.isLiveASSCommandRevoked);
  p.seekable=NO;
  [s seekBy:1 completion:nil]; check(!s.isLiveASSCommandRevoked);
  p.seekable=YES;
  __weak OrvexModernSession *expected=s;
  __block unsigned clears=0;
  s.liveASSSeekDiscontinuity=^{check(expected.isLiveASSCommandRevoked);++clears;};
  p.beforeWrapperSeek=^{check(expected.isLiveASSCommandRevoked && clears==1);};
#endif
  [s seekBy:INT64_MAX completion:^{seekCompletions++;}];check(p.seekOffset==4000);
  [s seekBy:-INT64_MAX completion:^{seekCompletions++;}];check(seekCompletions==1 && p.seekOffset==4000);
  p.seekDone();drain();check(seekCompletions==2);
#if ORVEX_LIVE_ASS_PUBLICATION
  check(s.isLiveASSCommandRevoked && clears==1 && !s.liveASSSeekDiscontinuity); // no re-arm
#endif
  p.seekDone();drain();check(seekCompletions==2);
  p.acceptsSeek=NO;[s seekBy:-INT64_MAX completion:^{seekCompletions++;}];check(p.seekOffset == -1000 && seekCompletions==3);
  p.seekDone();drain();check(seekCompletions==3);
  p.acceptsSeek=YES;[s seekBy:1 completion:^{seekCompletions++;}];
  [s retire];check(seekCompletions==4);
  p.seekDone();drain();check(seekCompletions==4);
  p.state=VLCMediaPlayerStateStopped;[s mediaPlayerStateChanged:p.state];drain();
  check([s mediaTime]==0 && ![s isMediaSeekable]);
#if ORVEX_LIVE_ASS_PUBLICATION
  p=player(); p.seekable=YES; p.acceptsSeek=NO;
  s=[[OrvexModernSession alloc] initWithPlayer:p session:@"new-owner" generation:13 releaseLease:^{}];
  check(!s.isLiveASSCommandRevoked);
  [s seekBy:1 completion:nil]; check(s.isLiveASSCommandRevoked); // uncertain rejection stays closed
  [s retire];
#endif
  p=player();s=[[OrvexModernSession alloc] initWithPlayer:p session:@"latest-intent" generation:13 releaseLease:^{}];
  [s start];[s pause];[s play];check(p.plays==1); // start still pending
  p.state=VLCMediaPlayerStateOpening;[s mediaPlayerStateChanged:p.state];drain();
  p.state=VLCMediaPlayerStatePaused;[s mediaPlayerStateChanged:p.state];drain();
  check(p.plays==2); // actual old pause reconciles latest play once
  [s mediaPlayerStateChanged:p.state];drain();check(p.plays==2);
  p.state=VLCMediaPlayerStatePlaying;p.playing=YES;[s mediaPlayerStateChanged:p.state];drain();
  check([s isMediaPlaying]);
  [s pause];[s play];check(p.plays==3); // cached isPlaying must not discard newer play
  p.state=VLCMediaPlayerStatePaused;p.playing=NO;[s mediaPlayerStateChanged:p.state];drain();check(p.plays==3);
  p.state=VLCMediaPlayerStatePlaying;p.playing=YES;[s mediaPlayerStateChanged:p.state];drain();check([s isMediaPlaying]);
  [s retire];p.state=VLCMediaPlayerStateStopped;[s mediaPlayerStateChanged:p.state];drain();
  p=player();s=[[OrvexModernSession alloc]initWithPlayer:p session:@"ack" generation:25 releaseLease:^{}];
  VLCMediaPlayerTrack *t=[VLCMediaPlayerTrack new];t.trackId=@"text/9";t.codec=0x20617373;t.type=VLCMediaTrackTypeText;p.textTracks=@[t];
  NSInteger token=[[s.tracks snapshot][@"subtitles"][0][@"id"]integerValue];
  check([s.tracks requestEmbeddedTextOnce:token session:@"ack" generation:25]);t.selected=YES;
  [s mediaPlayerTrackSelected:0 selectedId:t.trackId unselectedId:nil];
  check(![[s.tracks embeddedTextControlSnapshot][@"acknowledged"]boolValue]);
  [s mediaPlayerTrackSelected:VLCMediaTrackTypeText selectedId:t.trackId unselectedId:nil];
  check([[s.tracks embeddedTextControlSnapshot][@"acknowledged"]boolValue]);
  [s mediaPlayerTrackRemoved:t.trackId withType:VLCMediaTrackTypeText];
  check([[s.tracks embeddedTextControlSnapshot][@"revoked"]boolValue]);
  [s mediaPlayerTrackSelected:VLCMediaTrackTypeText selectedId:t.trackId unselectedId:nil];
  check(![[s.tracks embeddedTextControlSnapshot][@"acknowledged"]boolValue]);
  [s retire];p.state=VLCMediaPlayerStateStopped;[s mediaPlayerStateChanged:p.state];drain();
  p=player();p.textTracks=@[];p.seekable=YES;
  s=[[OrvexModernSession alloc]initWithPlayer:p session:@"fixture-no-seek" generation:26 releaseLease:^{}];
  check([s.tracks armASSFixtureLaunch]);check(![s isMediaSeekable]);
  __block NSUInteger synchronousControls=0;
  s.fixtureControlChanged=^{synchronousControls++;};
  __block BOOL completed=NO;int before=p.seekOffset;
  [s seekBy:100 completion:^{completed=YES;}];check(completed && p.seekOffset==before);check(synchronousControls==1);
  check([[s.tracks embeddedTextControlSnapshot][@"revoked"]boolValue]);
  [s retire];p.state=VLCMediaPlayerStateStopped;[s mediaPlayerStateChanged:p.state];drain();
  NSLog(@"PASS %d actual session/track owner host assertions; fake VLC",checks);
} }
