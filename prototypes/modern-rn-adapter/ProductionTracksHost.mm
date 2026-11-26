#import <Foundation/Foundation.h>
typedef NS_ENUM(NSInteger, VLCMediaTrackType) { VLCMediaTrackTypeVideo=0, VLCMediaTrackTypeAudio=1, VLCMediaTrackTypeText=2 };
@interface VLCMediaTextTrack : NSObject
@property(copy) NSString *encoding;
@end
@implementation VLCMediaTextTrack @end
@interface VLCMediaTrack : NSObject
@property VLCMediaTrackType type;
@property int identifier;
@property uint32_t codec;
@property(copy) NSString *language;
@property(copy) NSString *trackDescription;
@property VLCMediaTextTrack *text;
@end
@implementation VLCMediaTrack @end
@interface VLCMedia : NSObject
@property(copy) NSArray<VLCMediaTrack *> *tracksInformation;
@end
@implementation VLCMedia @end
@interface VLCMediaPlayerTrack : VLCMediaTrack
@property(copy) NSString *trackId;
@property(copy) NSString *trackName;
@property(getter=isSelected) BOOL selected;
@property BOOL selectedExclusively;
@end
@implementation VLCMediaPlayerTrack @end
@interface VLCMediaPlayer : NSObject
@property VLCMedia *media;
@property(copy) NSArray<VLCMediaPlayerTrack *> *audioTracks;
@property(copy) NSArray<VLCMediaPlayerTrack *> *videoTracks;
@property(copy) NSArray<VLCMediaPlayerTrack *> *textTracks;
@property NSUInteger audioOff;
@property NSUInteger textOff;
- (void)deselectAllAudioTracks;
- (void)deselectAllTextTracks;
- (void)selectTextTracks:(NSArray<VLCMediaPlayerTrack *> *)tracks;
@end
@implementation VLCMediaPlayer
- (void)deselectAllAudioTracks { self.audioOff++; }
- (void)deselectAllTextTracks { self.textOff++; }
- (void)selectTextTracks:(NSArray<VLCMediaPlayerTrack *> *)tracks {
  for (VLCMediaPlayerTrack *t in self.textTracks) t.selected = [tracks containsObject:t];
}
@end
#define ORVEX_PRODUCTION_TRACKS_HOST 1
#import "OrvexModernProductionTracks.mm"
#if ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS
#import "OrvexModernProductionTrackCommands.mm"
#endif

static unsigned checks;
#define CHECK(condition) do { checks++; if (!(condition)) { fprintf(stderr, "line %d: %s\n", __LINE__, #condition); abort(); } } while (0)

static VLCMediaPlayerTrack *Row(NSString *key, VLCMediaTrackType type) {
  VLCMediaPlayerTrack *t = [VLCMediaPlayerTrack new];
  t.trackId = key; t.trackName = key; t.type = type;
  return t;
}
static void intrinsicChecks() {
  VLCMediaPlayer *p = [VLCMediaPlayer new];
  VLCMedia *m = [VLCMedia new]; p.media = m;
  OrvexModernProductionTracks *owner = [[OrvexModernProductionTracks alloc]
      initWithPlayer:p media:m session:@"one" generation:9];
  NSArray *(^rows)(void) = ^{ return [owner intrinsicSubtitleRowsAfterLocalParse]; };
  CHECK(!rows());
  VLCMediaTrack *video = [VLCMediaTrack new]; video.type = VLCMediaTrackTypeVideo;
  m.tracksInformation = @[video]; p.textTracks = @[];
  CHECK(!rows());
  p.videoTracks = @[Row(@"opaque-video", VLCMediaTrackTypeVideo)];
  CHECK(rows() && !rows().count);

  VLCMediaTrack *pa = [VLCMediaTrack new]; pa.type = VLCMediaTrackTypeText;
  pa.identifier = 31; pa.codec = 998; pa.language = @"ja"; pa.trackDescription = @"dialogue";
  pa.text = [VLCMediaTextTrack new]; pa.text.encoding = @"utf8";
  VLCMediaPlayerTrack *a = Row(@"opaque-es/20", VLCMediaTrackTypeText);
  a.identifier = 31; a.codec = 998; a.language = @"ja"; a.trackDescription = @"dialogue";
  a.text = [VLCMediaTextTrack new]; a.text.encoding = @"utf8";
  VLCMediaTrack *pb = [VLCMediaTrack new]; pb.type = VLCMediaTrackTypeText; pb.identifier = 32;
  VLCMediaPlayerTrack *b = Row(@"opaque-es/21", VLCMediaTrackTypeText); b.identifier = 32;
  m.tracksInformation = @[video, pa, pb]; p.textTracks = @[a];
  CHECK(!rows());
  p.textTracks = @[b,a];
  NSArray *inventory = rows();
  NSArray *live = [owner rowsForSubtitles:YES];
  CHECK(inventory.count == 2 && [inventory[0][@"id"] isEqual:live[1][@"id"]] &&
        [inventory[1][@"id"] isEqual:live[0][@"id"]] && [inventory[0][@"name"] isEqual:a.trackName] &&
        ![inventory[0][@"id"] isEqual:@31]);
  CHECK(([inventory[0][@"descriptor"] isEqual:@{@"codec":@998, @"language":@"ja",
        @"description":@"dialogue", @"encoding":@"utf8"}]));
  a.text.encoding = @"wrong"; CHECK(!rows()); a.text.encoding = @"utf8";
  b.identifier = 31; CHECK(!rows()); b.identifier = 32;
  pb.identifier = 31; CHECK(!rows()); pb.identifier = 32;
  pb.identifier = -1; CHECK(!rows()); pb.identifier = 32;
  b.trackId = a.trackId; CHECK(!rows()); b.trackId = @"opaque-es/21";
  p.textTracks = @[a, b, Row(@"late-slave", VLCMediaTrackTypeText)]; CHECK(!rows());
  p.textTracks = @[a, b]; CHECK(rows().count == 2);
  p.media = [VLCMedia new]; CHECK(!rows());
  p.media = m; CHECK(!rows());
}


static void sidecarProvenanceChecks() {
  NSURL *aURL = [NSURL URLWithString:@"file:///synthetic/A/episode.ass"];
  NSURL *bURL = [NSURL URLWithString:@"file:///synthetic/B/episode.ass"];
  CHECK([aURL.lastPathComponent isEqual:bURL.lastPathComponent]);
  NSString *aPrefix = @"3ad28a2aa81326001e037f0de1f16b0b/spu/";
  NSString *bPrefix = @"1cd7e3517ca4f476efe5635c46aded3f/spu/";
  CHECK([OrvexPrivateSlaveSubtitlePrefix(aURL) isEqual:aPrefix]);
  CHECK([OrvexPrivateSlaveSubtitlePrefix(bURL) isEqual:bPrefix]);
  CHECK(!OrvexPrivateSlaveSubtitlePrefix([NSURL URLWithString:@"https://example.invalid/episode.ass"]));
  VLCMediaPlayer *p = [VLCMediaPlayer new];
  VLCMedia *m = [VLCMedia new]; p.media = m;
  OrvexModernProductionTracks *owner = [[OrvexModernProductionTracks alloc]
      initWithPlayer:p media:m session:@"sidecar-owner" generation:9];
  VLCMediaPlayerTrack *a = Row([aPrefix stringByAppendingString:@"auto/0"], VLCMediaTrackTypeText);
  VLCMediaPlayerTrack *b = Row([bPrefix stringByAppendingString:@"auto/0"], VLCMediaTrackTypeText);
  a.trackName = b.trackName = aURL.lastPathComponent;
  p.textTracks = @[b];
  CHECK(![owner verifiedSubtitleTokenForCopiedURL:aURL]);
  p.textTracks = @[b,a];
  NSNumber *aToken = [owner verifiedSubtitleTokenForCopiedURL:aURL];
  NSNumber *bToken = [owner verifiedSubtitleTokenForCopiedURL:bURL];
  CHECK(aToken && bToken && ![aToken isEqual:bToken]);
  CHECK([owner submitToken:aToken.integerValue subtitles:YES session:@"sidecar-owner" generation:9]);
  CHECK(a.selectedExclusively && !b.selectedExclusively);
  CHECK(![[owner observedSelectionForSubtitles:YES] isEqual:aToken]);
  a.selected = YES; CHECK([[owner observedSelectionForSubtitles:YES] isEqual:aToken]);
  p.textTracks = @[a,b,Row([aPrefix stringByAppendingString:@"1"], VLCMediaTrackTypeText)];
  CHECK(![owner verifiedSubtitleTokenForCopiedURL:aURL]);
  p.textTracks = @[a,b,Row(a.trackId, VLCMediaTrackTypeText)];
  CHECK(![owner verifiedSubtitleTokenForCopiedURL:aURL]);
  p.textTracks = @[b,Row([aPrefix stringByAppendingString:@"auto/-1"], VLCMediaTrackTypeText)];
  CHECK(![owner verifiedSubtitleTokenForCopiedURL:aURL]);
  p.textTracks = @[b,Row([aPrefix stringByAppendingString:@"0"], VLCMediaTrackTypeAudio)];
  CHECK(![owner verifiedSubtitleTokenForCopiedURL:aURL]);
  p.textTracks = @[a,b]; p.media = [VLCMedia new];
  CHECK(![owner verifiedSubtitleTokenForCopiedURL:aURL]);
}

#if ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS
static void runUntil(BOOL (^done)(void), NSTimeInterval limit) {
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:limit];
  while (!done() && end.timeIntervalSinceNow > 0)
    [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
}
static NSDictionary *command(NSString *request, NSString *type, id token, NSString *generation) {
  return @{@"sessionId":@"one", @"generation":generation, @"requestId":request,
           @"type":type, @"value":token};
}
static void commandChecks() {
  VLCMediaPlayer *p = [VLCMediaPlayer new];
  VLCMedia *m = [VLCMedia new];
  p.media = m;
  VLCMediaPlayerTrack *a = Row(@"opaque-a", VLCMediaTrackTypeAudio);
  VLCMediaPlayerTrack *b = Row(@"opaque-b", VLCMediaTrackTypeAudio);
  VLCMediaPlayerTrack *s = Row(@"opaque-s", VLCMediaTrackTypeText);
  a.selected = YES; s.selected = YES;
  p.audioTracks = @[a,b]; p.textTracks = @[s];
  __block BOOL current = YES;
  OrvexModernProductionTrackCommands *(^newLane)(void) = ^{
    OrvexModernProductionTracks *facade = [[OrvexModernProductionTracks alloc]
        initWithPlayer:p media:m session:@"one" generation:9];
    return [[OrvexModernProductionTrackCommands alloc] initWithPlayer:p media:m session:@"one"
        mediaID:@"library-media" generation:9 tracks:facade isCurrent:^BOOL {return current;}];
  };
  OrvexModernProductionTracks *ui = [[OrvexModernProductionTracks alloc]
      initWithPlayer:p media:m session:@"one" generation:9];
  // The real host can present subtitle rows first. Keep the same numeric
  // tokens in command acknowledgments irrespective of read order.
  NSNumber *sToken = [ui rowsForSubtitles:YES][0][@"id"];
  NSNumber *aToken = [ui rowsForSubtitles:NO][0][@"id"];
  NSNumber *bToken = [ui rowsForSubtitles:NO][1][@"id"];
  CHECK(![[OrvexModernProductionTrackCommands alloc] initWithPlayer:p media:m session:@"wrong"
        mediaID:@"library-media" generation:9 tracks:ui isCurrent:^BOOL {return YES;}]);
  CHECK(![[OrvexModernProductionTrackCommands alloc] initWithPlayer:p media:m session:@"one"
        mediaID:@"library-media" generation:8 tracks:ui isCurrent:^BOOL {return YES;}]);
  OrvexModernProductionTrackCommands *lane = [[OrvexModernProductionTrackCommands alloc]
      initWithPlayer:p media:m session:@"one" mediaID:@"library-media" generation:9 tracks:ui isCurrent:^BOOL {return current;}];
  CHECK(aToken && bToken && sToken && [lane rowsForSubtitles:NO].count == 2);
  CHECK([[lane rowsForSubtitles:YES][0][@"id"] isEqual:sToken] && lane.writesAvailable);
  NSMutableArray<NSDictionary *> *events = [NSMutableArray array];
  void (^ack)(NSDictionary *) = ^(NSDictionary *event) { [events addObject:event]; };
  CHECK(![lane consumeCommand:command(@"1",@"audioTrack",bToken,@"8") defaultToken:nil completion:ack]);
  CHECK(![lane consumeCommand:command(@"1junk",@"audioTrack",bToken,@"9") defaultToken:nil completion:ack]);
  CHECK(![lane consumeCommand:command(@"1",@"rate",@2,@"9") defaultToken:nil completion:ack]);
  CHECK([lane consumeCommand:command(@"1",@"audioTrack",bToken,@"9") defaultToken:nil completion:ack]);
  CHECK(events.count == 0 && b.selectedExclusively && !lane.writesAvailable);
  CHECK(![lane consumeCommand:command(@"1",@"audioTrack",bToken,@"9") defaultToken:nil completion:ack]);
  CHECK([lane consumeCommand:command(@"2",@"audioTrack",aToken,@"9") defaultToken:nil completion:ack]);
  CHECK(events.count == 1 && [events[0][@"type"] isEqual:@"controlFailed"] &&
        [events[0][@"controlRequestId"] isEqual:@"2"] && !a.selectedExclusively);
  // No success on submit or ambiguous live selection.
  b.selected = YES;
  runUntil(^BOOL {return events.count > 1;}, .08);
  CHECK(events.count == 1);
  a.selected = NO;
  runUntil(^BOOL {return events.count == 2;}, .35);
  CHECK((events.count == 2 && [events[1] isEqual:@{@"type":@"controlApplied",
      @"sessionId":@"one", @"generation":@"9", @"mediaId":@"library-media",
      @"controlType":@"audioTrack", @"controlRequestId":@"1",
      @"controlValue":bToken.stringValue, @"controlError":@""}]));
  CHECK([lane consumeCommand:command(@"3",@"subtitleTrack",@(-1),@"9") defaultToken:nil completion:ack]);
  CHECK(p.textOff == 1 && events.count == 2 && !lane.writesAvailable);
  s.selected = NO;
  runUntil(^BOOL {return events.count == 3;}, .35);
  CHECK(events.count == 3 && [events[2][@"controlValue"] isEqual:@"-1"] && lane.writesAvailable);
  CHECK([lane consumeCommand:command(@"4",@"audioAuto",@0,@"9") defaultToken:aToken completion:ack]);
  CHECK(a.selectedExclusively && events.count == 3);
  runUntil(^BOOL {return events.count == 4;}, 1.55);
  CHECK(events.count == 4 && [events[3][@"type"] isEqual:@"controlFailed"] && !lane.writesAvailable);
  a.selected = YES; b.selected = NO; b.selectedExclusively = NO;
  CHECK([lane consumeCommand:command(@"5",@"audioTrack",bToken,@"9") defaultToken:nil completion:ack]);
  CHECK(events.count == 5 && [events[4][@"type"] isEqual:@"controlFailed"] && !b.selectedExclusively);
  lane = newLane();
  bToken = [lane rowsForSubtitles:NO][1][@"id"];
  CHECK([lane consumeCommand:command(@"1",@"audioTrack",bToken,@"9") defaultToken:nil completion:ack]);
  p.media = [VLCMedia new]; a.selected = NO; b.selected = YES;
  runUntil(^BOOL {return events.count > 5;}, .1);
  CHECK(events.count == 5 && [lane rowsForSubtitles:NO].count == 0);
  p.media = m;
  lane = newLane();
  aToken = [lane rowsForSubtitles:NO][0][@"id"];
  CHECK([lane consumeCommand:command(@"1",@"audioTrack",aToken,@"9") defaultToken:nil completion:ack]);
  current = NO; a.selected = YES; b.selected = NO;
  runUntil(^BOOL {return events.count > 5;}, .1);
  CHECK(events.count == 5);
  current = YES; lane = newLane();
  CHECK([lane consumeCommand:command(@"1",@"audioTrack",@YES,@"9") defaultToken:nil completion:ack]);
  CHECK(events.count == 6 && [events[5][@"type"] isEqual:@"controlFailed"]);
  aToken = [lane rowsForSubtitles:NO][0][@"id"];
  CHECK([lane consumeCommand:command(@"2",@"audioTrack",aToken,@"9") defaultToken:nil completion:ack]);
  CHECK(events.count == 6); // Already selected isn't a synchronous ACK either.
  [lane invalidate];
  runUntil(^BOOL {return events.count > 6;}, .1);
  CHECK(events.count == 6);
}
#endif

int main() {
  @autoreleasepool {
    VLCMediaPlayer *p = [VLCMediaPlayer new];
    VLCMedia *media = [VLCMedia new];
    p.media = media;
    VLCMediaPlayerTrack *a = Row(@"x/1", VLCMediaTrackTypeAudio);
    VLCMediaPlayerTrack *s = Row(@"x/1", VLCMediaTrackTypeText);
    VLCMediaPlayerTrack *t = Row(@"x/2", VLCMediaTrackTypeText);
    p.audioTracks = @[a]; p.textTracks = @[s,t];
    CHECK([[OrvexModernProductionTracks alloc] initWithPlayer:p media:[VLCMedia new] session:@"one" generation:9] == nil);
    OrvexModernProductionTracks *b = [[OrvexModernProductionTracks alloc] initWithPlayer:p media:media session:@"one" generation:9];
    CHECK(b);
    BOOL (^submit)(NSInteger, BOOL) = ^BOOL(NSInteger id_, BOOL sub) {
      return [b submitToken:id_ subtitles:sub session:@"one" generation:9];
    };
    CHECK(!submit(1,NO));
    NSInteger at = [[b rowsForSubtitles:NO][0][@"id"] integerValue];
    NSInteger st = [[b rowsForSubtitles:YES][0][@"id"] integerValue];
    CHECK(at != st && !submit(at,YES) && !submit(st,NO));
    CHECK(![b submitToken:st subtitles:YES session:@"other" generation:9]);
    CHECK(![b submitToken:st subtitles:YES session:@"one" generation:8]);
    CHECK(submit(st,YES) && s.selectedExclusively);
    CHECK([[b observedSelectionForSubtitles:YES] isEqual:@(-1)]);
    s.selected = YES; p.textTracks = @[t,s];
    CHECK([[b observedSelectionForSubtitles:YES] isEqual:@(st)]);
    CHECK([[b rowsForSubtitles:YES][1][@"id"] isEqual:@(st)]);
    t.selected = YES; CHECK([b observedSelectionForSubtitles:YES] == nil); t.selected = NO;
    p.textTracks = @[t]; CHECK(!submit(st,YES));
    p.textTracks = @[s,t]; CHECK(![[b rowsForSubtitles:YES][0][@"id"] isEqual:@(st)]);
    NSInteger newST = [[b rowsForSubtitles:YES][0][@"id"] integerValue];
    [b forgetTrackID:s.trackId subtitles:YES];
    CHECK(!submit(newST, YES));
    CHECK(![[b rowsForSubtitles:YES][0][@"id"] isEqual:@(newST)]);
    p.textTracks = @[s,t,a];
    CHECK([b rowsForSubtitles:YES].count == 1);
    CHECK([b observedSelectionForSubtitles:YES] == nil);
    CHECK(submit(-1,YES) && submit(-1,NO) && p.audioOff == 1 && p.textOff == 1);
    CHECK([b observedSelectionForSubtitles:YES] == nil); // No ACK inferred from deselect submission.
    CHECK(submit(at,NO) && a.selectedExclusively);
    __block BOOL offMainAccepted = YES;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
      offMainAccepted = submit(-1,NO);
      dispatch_semaphore_signal(done);
    });
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    CHECK(!offMainAccepted && p.audioOff == 1);
    p.media = [VLCMedia new];
    CHECK(!submit(-1,YES) && [b rowsForSubtitles:NO].count == 0);
    p.media = media;
    CHECK(!submit(at,NO) && [b observedSelectionForSubtitles:NO] == nil);
    __weak VLCMediaPlayer *weakPlayer;
    __weak VLCMedia *weakMedia;
    OrvexModernProductionTracks *noRetention;
    @autoreleasepool {
      VLCMediaPlayer *other = [VLCMediaPlayer new];
      VLCMedia *otherMedia = [VLCMedia new];
      other.media = otherMedia;
      weakPlayer = other; weakMedia = otherMedia;
      noRetention = [[OrvexModernProductionTracks alloc] initWithPlayer:other media:otherMedia
                                                              session:@"other" generation:1];
    }
    CHECK(!weakPlayer && !weakMedia && [noRetention rowsForSubtitles:NO].count == 0);
#if ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS
    commandChecks();
#endif
    intrinsicChecks();
    sidecarProvenanceChecks();
    printf("%u production track ownership checks passed\n", checks);
  }
  return 0;
}
