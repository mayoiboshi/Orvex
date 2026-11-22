#import <Foundation/Foundation.h>
typedef enum {libvlc_stopping_reason_error,libvlc_stopping_reason_eos,libvlc_stopping_reason_user} libvlc_stopping_reason_t;
typedef enum {VLCMediaPlayerStoppingReasonError,VLCMediaPlayerStoppingReasonEndOfStream,VLCMediaPlayerStoppingReasonUser} VLCMediaPlayerStoppingReason;
typedef struct { void *user; } libvlc_media_t;
static void *libvlc_media_get_user_data(libvlc_media_t *m) { return m->user; }
@interface VLCMedia:NSObject @end
@implementation VLCMedia @end
@class VLCMediaPlayer;
@protocol Observer <NSObject>
- (void)mediaPlayer:(VLCMediaPlayer *)p stoppingMedia:(VLCMedia *)m reason:(VLCMediaPlayerStoppingReason)r;
@end
@interface VLCMediaPlayer:NSObject
@property(weak) id<Observer> delegate;
@end
@implementation VLCMediaPlayer @end
@interface VLCEventsHandler:NSObject
@property(strong) id object;
@property(copy) void (^pending)(id);
- (void)handleEvent:(void (^)(id))block;
@end
@implementation VLCEventsHandler
- (void)handleEvent:(void (^)(id))block { self.pending=block; }
@end
@interface Recorder:NSObject <Observer>
@property(strong) VLCMedia *media;
@property(strong) VLCMediaPlayer *player;
@property VLCMediaPlayerStoppingReason reason;
@property int count;
@end
@implementation Recorder
- (void)mediaPlayer:(VLCMediaPlayer *)p stoppingMedia:(VLCMedia *)m reason:(VLCMediaPlayerStoppingReason)r { self.media=m;self.player=p;self.reason=r;self.count++; }
@end
static int playCalls;
static int libvlc_media_player_play(void *instance) { playCalls++; return *(int *)instance; }
@interface QueuedPlayer:NSObject { dispatch_queue_t _libVLCBackgroundQueue; void *_playerInstance; }
- (instancetype)initWithResult:(int *)result;
- (void)playWithCompletion:(void (^)(BOOL))completion;
@end
@implementation QueuedPlayer
- (instancetype)initWithResult:(int *)result { if((self=[super init])) { _playerInstance=result; _libVLCBackgroundQueue=dispatch_queue_create("host.play",DISPATCH_QUEUE_SERIAL); } return self; }
// PLAY
@end
// CALLBACK
int main() { @autoreleasepool {
  Recorder *r=[Recorder new];VLCMediaPlayer *p=[VLCMediaPlayer new];p.delegate=r;
  VLCEventsHandler *h=[VLCEventsHandler new];h.object=p;
  for(int i=0;i<3;i++) {
    __weak VLCMedia *weak;
    @autoreleasepool {
    VLCMedia *m=[VLCMedia new];weak=m;
    libvlc_media_t raw={(__bridge void*)m};
    HandleMediaPlayerStopping((__bridge void*)h,&raw,(libvlc_stopping_reason_t)i);
    m=nil; if(!weak || !h.pending) abort(); // captured object outlives async handoff
    h.pending(h.object);h.pending=nil;
    if(r.reason!=i || r.player!=p || r.media!=weak) abort();
    r.media=nil;
    }
    if(weak) abort();
  }
  HandleMediaPlayerStopping((__bridge void*)h,NULL,libvlc_stopping_reason_eos);
  libvlc_media_t empty={NULL};
  HandleMediaPlayerStopping((__bridge void*)h,&empty,libvlc_stopping_reason_eos);
  HandleMediaPlayerStopping((__bridge void*)h,&empty,(libvlc_stopping_reason_t)999);
  if(h.pending || r.count!=3) abort();
  __block int completions=0;
  for(int result=0; result>=-1; result--) {
    QueuedPlayer *q=[[QueuedPlayer alloc] initWithResult:&result];
    const BOOL expected=result==0;
    [q playWithCompletion:^(BOOL accepted) { if(!NSThread.isMainThread || accepted!=expected) abort(); completions++; }];
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:1];
    while(completions < 1-result && [deadline timeIntervalSinceNow]>0) CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.01,false);
    if(completions!=1-result) abort();
  }
  if(playCalls!=2 || completions!=2) abort();
  NSLog(@"PASS actual queued play success/failure completion on main");
  NSLog(@"PASS actual wrapper callback cause/source/media/async lifetime and null/unknown guards (host)");
} }
