#import <Foundation/Foundation.h>
enum { VLCMediaTrackTypeText=2 };
@interface VLCMediaPlayerTrack : NSObject
@property uint32_t codec;
@property NSInteger type;
@property(copy) NSString *trackId;
@property(copy) NSString *trackName;
@property(getter=isSelected) BOOL selected;
@property(getter=isSelectedExclusively) BOOL selectedExclusively;
@end
@implementation VLCMediaPlayerTrack
@end
@interface VLCMediaPlayer : NSObject
@property(copy) NSArray<VLCMediaPlayerTrack *> *audioTracks;
@property(copy) NSArray<VLCMediaPlayerTrack *> *textTracks;
@property NSInteger offRequests;
- (void)deselectAllTextTracks;
@end
@implementation VLCMediaPlayer
- (void)deselectAllTextTracks { self.offRequests++; }
@end
#define ORVEX_TRACK_HOST_TEST 1
#import "OrvexModernTrackAdapter.mm"
static int checks;
static void check(BOOL ok) { checks++; if (!ok) abort(); }
static VLCMediaPlayerTrack *track(NSString *key) { VLCMediaPlayerTrack *t=[VLCMediaPlayerTrack new]; t.trackId=key; return t; }
int main() { @autoreleasepool {
  VLCMediaPlayer *player=[VLCMediaPlayer new];
  VLCMediaPlayerTrack *a=track(@"1/2"), *s=track(@"1/2"), *s2=track(@"1/3");
  player.audioTracks=@[a]; player.textTracks=@[s,s2];
  OrvexModernTrackAdapter *bridge=[[OrvexModernTrackAdapter alloc] initWithPlayer:player session:@"one" generation:7];
  NSDictionary *snapshot=[bridge snapshot];
  NSInteger audio=[snapshot[@"audio"][0][@"id"] integerValue];
  NSInteger sub=[snapshot[@"subtitles"][0][@"id"] integerValue];
  check(audio != sub);
  check(![bridge requestToken:sub subtitle:YES session:@"old" generation:7]);
  check(![bridge requestToken:sub subtitle:YES session:@"one" generation:6]);
  check(![bridge requestToken:audio subtitle:YES session:@"one" generation:7]);
  check(![bridge requestToken:999 subtitle:YES session:@"one" generation:7]);
  check([bridge requestToken:sub subtitle:YES session:@"one" generation:7] && s.selectedExclusively);
  check(![[bridge snapshot][@"subtitles"][0][@"selected"] boolValue]); // acceptance != confirmed state
  s.selected=YES;
  check([[bridge snapshot][@"subtitles"][0][@"selected"] boolValue]);
  player.textTracks=@[s2,s];
  check([[bridge snapshot][@"subtitles"][1][@"id"] integerValue] == sub);
  s.selectedExclusively=NO; player.textTracks=@[s2];
  check(![bridge requestToken:sub subtitle:YES session:@"one" generation:7] && !s.selectedExclusively);
  check([bridge requestToken:audio subtitle:NO session:@"one" generation:7] && a.selectedExclusively);
  check(![bridge requestToken:-1 subtitle:NO session:@"one" generation:7]);
  check([bridge requestToken:-1 subtitle:YES session:@"one" generation:7] && player.offRequests==1);
  VLCMediaPlayerTrack *duplicate=track(@"1/2"), *empty=track(@"");
  a.selectedExclusively=NO; player.audioTracks=@[a,duplicate,empty];
  check([[bridge snapshot][@"audio"] count]==0);
  check(![bridge requestToken:audio subtitle:NO session:@"one" generation:7] && !a.selectedExclusively && !duplicate.selectedExclusively);
  player.audioTracks=@[empty];
  check(![bridge requestToken:audio subtitle:NO session:@"one" generation:7] && !empty.selectedExclusively);
  [bridge invalidate];
  check(![bridge requestToken:-1 subtitle:YES session:@"one" generation:7] && player.offRequests==1);
  check([[bridge snapshot][@"audio"] count]==0);
  __weak VLCMediaPlayer *weakPlayer=player;
  player=nil; check(weakPlayer==nil); // bridge cannot extend decoder lifetime
  // Actual opt-in gate: a selected list alone is not an ACK.
  for (int scenario=0;scenario<9;scenario++) {
    VLCMediaPlayer *p=[VLCMediaPlayer new]; VLCMediaPlayerTrack *t=track(@"fresh/7");
    t.type=VLCMediaTrackTypeText;t.codec=0x20617373;p.textTracks=@[t];
    OrvexModernTrackAdapter *g=[[OrvexModernTrackAdapter alloc]initWithPlayer:p session:@"new" generation:2];
    NSInteger tok=[[g snapshot][@"subtitles"][0][@"id"]integerValue];
    [g observeTextSelectionACK:t.trackId]; // prior event cannot qualify later request
    check(![g requestEmbeddedTextOnce:tok session:@"old" generation:2]);
    check([g requestEmbeddedTextOnce:tok session:@"new" generation:2]);
    check(![g requestEmbeddedTextOnce:tok session:@"new" generation:2]);
    t.selected=YES;
    check(![[g embeddedTextControlSnapshot][@"acknowledged"]boolValue]);
    [g observeTextSelectionACK:t.trackId];
    check([[g embeddedTextControlSnapshot][@"acknowledged"]boolValue]);
    check(![[g embeddedTextControlSnapshot][@"rendererReady"]boolValue]);
    if(scenario==0)[g observeTextSelectionACK:nil];
    if(scenario==1){t.codec=0;[g observeTextTrackMutation:nil];}
    if(scenario==2){p.textTracks=@[t,t];[g observeTextTrackMutation:nil];}
    if(scenario==3)[g observeTextTrackMutation:t.trackId];
    if(scenario==4){t.selected=NO;[g embeddedTextControlSnapshot];}
    if(scenario==5)[g invalidate];
    if(scenario==6)[g requestToken:-1 subtitle:YES session:@"new" generation:2];
    if(scenario==7){p.textTracks=@[];[g observeTextTrackMutation:nil];}
    if(scenario==8)[g observeTextSelectionACK:@"other/8"];
    check([[g embeddedTextControlSnapshot][@"revoked"]boolValue]);
    t.codec=0x20617373;t.selected=YES;p.textTracks=@[t];[g observeTextSelectionACK:t.trackId];
    check(![[g embeddedTextControlSnapshot][@"acknowledged"]boolValue]);
    check([[g embeddedTextControlSnapshot][@"revision"]unsignedIntegerValue]==2);
  }
  for (int bad=0;bad<4;bad++) {
    VLCMediaPlayer *p=[VLCMediaPlayer new];VLCMediaPlayerTrack *t=track(@"test/1");
    t.codec=0x20617373;t.type=VLCMediaTrackTypeText;
    if(bad==0)t.codec=0;if(bad==1)t.type=0;if(bad==2)t.selected=YES;
    p.textTracks=@[t];OrvexModernTrackAdapter *g=[[OrvexModernTrackAdapter alloc]initWithPlayer:p session:@"test" generation:1];
    NSInteger tok=[[g snapshot][@"subtitles"][0][@"id"]integerValue];
    if(bad==3)p.textTracks=@[t,t];
    check(![g requestEmbeddedTextOnce:tok session:@"test" generation:1]);
    check(!t.selectedExclusively && ![[g embeddedTextControlSnapshot][@"optedIn"]boolValue]);
  }
  // Launch-pinned fixture starts dormant before the demuxer creates its track.
  VLCMediaPlayer *fp=[VLCMediaPlayer new];fp.textTracks=@[];
  OrvexModernTrackAdapter *fg=[[OrvexModernTrackAdapter alloc]initWithPlayer:fp session:@"fixture" generation:1];
  check([fg armASSFixtureLaunch] && ![fg armASSFixtureLaunch]);
  check(![[fg embeddedTextControlSnapshot][@"revoked"]boolValue]);
  VLCMediaPlayerTrack *ft=track(@"spu/3");ft.type=VLCMediaTrackTypeText;ft.codec=0x20617373;fp.textTracks=@[ft];
  [fg observeTextTrackMutation:nil];check(![[fg embeddedTextControlSnapshot][@"acknowledged"]boolValue]);
  ft.selected=YES;[fg observeTextSelectionACK:ft.trackId];check([[fg embeddedTextControlSnapshot][@"acknowledged"]boolValue]);
  check(![fg requestToken:-1 subtitle:YES session:@"fixture" generation:1] && fp.offRequests==0);
  check([[fg embeddedTextControlSnapshot][@"revoked"]boolValue]);
  NSLog(@"PASS %d actual modern-track-adapter host checks; fake VLC, no media",checks);
} }
