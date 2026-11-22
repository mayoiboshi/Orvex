#!/usr/bin/env python3
"""Replay the exact core/wrapper bridge, exercise its boundaries, and compile real iOS sources."""
import argparse
import hashlib
import json
import shlex
import subprocess
from pathlib import Path

ap = argparse.ArgumentParser(description=__doc__)
for arg in ('vlc','reference-build'):
    ap.add_argument('--'+arg, type=Path, required=True)
ns = ap.parse_args()
vlc, ref = ns.vlc.resolve(), ns.reference_build.resolve()
root = Path(__file__).resolve().parents[1]
out = root/'build/ass-tracked-seek-bridge'
provenance = root/'prototypes/modern-compositor/provenance'
adapter = root/'prototypes/modern-rn-adapter'
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
def run(args, **kw):
    subprocess.run(args,check=True,timeout=90,**kw)
for lane,d in json.loads((provenance/'tracked-bridge-manifest.json').read_text()).items():
    base = vlc if lane == 'core' else ref/'wrapper'
    target = out/lane/d['file']
    patch = provenance/d['patch']
    assert sha(base/d['file']) == d['base'] and sha(patch) == d['patchSHA256']
    target.parent.mkdir(parents=True,exist_ok=True)
    target.write_bytes((base/d['file']).read_bytes())
    run(['patch','--batch','-p1','-i',str(patch)],cwd=out/lane)
    assert sha(target) == d['patched']
    if lane == 'core':
        core = target
    else:
        wrapper = target
source = core.read_text()
body = source[source.index('uint64_t orvex_libvlc_queue_tracked_seek'):source.index('\n#endif\n\nint libvlc_media_player_set_time')]
test = out/'core-host.c'
test.write_text('''
#include <assert.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
typedef int64_t libvlc_time_t, vlc_tick_t;
typedef struct thread { void *item; } thread_t;
struct vlc_player_input { thread_t *thread; bool started; int state, capabilities; };
typedef struct { struct vlc_player_input *input; bool locked; } vlc_player_t;
typedef struct { vlc_player_t *player; } libvlc_media_player_t;
typedef struct { void *p_input_item; } libvlc_media_t;
enum { VLC_PLAYER_STATE_PLAYING=1, VLC_PLAYER_STATE_PAUSED=2, VLC_PLAYER_CAP_SEEK=8 };
static vlc_player_t *expected_player;
static thread_t *expected_thread;
static unsigned calls, unlocks;
static bool accepts = true;
static void vlc_player_Lock(vlc_player_t *p){assert(p==expected_player && !p->locked);p->locked=true;}
static void vlc_player_Unlock(vlc_player_t *p){assert(p==expected_player && p->locked);p->locked=false;unlocks++;}
static struct vlc_player_input *vlc_player_get_input_locked(vlc_player_t *p){assert(p->locked);return p->input;}
static void *input_GetItem(thread_t *t){assert(expected_player->locked);return t->item;}
static vlc_tick_t vlc_tick_from_libvlc_time(libvlc_time_t t){return t;}
static uint64_t input_OrvexQueueTrackedSeek(thread_t *t,vlc_tick_t tick,bool fast){
 assert(expected_player->locked && t==expected_thread && tick==125000 && !fast);calls++;return accepts ? 17 : 0;
}
'''+body+'''
int main(void){
 int left,right; thread_t t={&left}; struct vlc_player_input i={&t,true,VLC_PLAYER_STATE_PLAYING,VLC_PLAYER_CAP_SEEK};
 vlc_player_t p={&i,false}; libvlc_media_player_t mp={&p}; libvlc_media_t m={&left}, other={&right};
 expected_player=&p;expected_thread=&t;
 assert(!orvex_libvlc_queue_tracked_seek(NULL,&m,125000));
 assert(!orvex_libvlc_queue_tracked_seek(&mp,NULL,125000));
 assert(!orvex_libvlc_queue_tracked_seek(&mp,&m,-1) && !unlocks);
 p.input=NULL;assert(!orvex_libvlc_queue_tracked_seek(&mp,&m,125000));p.input=&i;
 i.started=false;assert(!orvex_libvlc_queue_tracked_seek(&mp,&m,125000));i.started=true;
 i.state=3;assert(!orvex_libvlc_queue_tracked_seek(&mp,&m,125000));i.state=VLC_PLAYER_STATE_PAUSED;
 i.capabilities=0;assert(!orvex_libvlc_queue_tracked_seek(&mp,&m,125000));i.capabilities=VLC_PLAYER_CAP_SEEK;
 assert(!orvex_libvlc_queue_tracked_seek(&mp,&other,125000) && !calls && unlocks==5);
 accepts=false;assert(!orvex_libvlc_queue_tracked_seek(&mp,&m,125000) && calls==1);
 accepts=true;assert(orvex_libvlc_queue_tracked_seek(&mp,&m,125000)==17 && calls==2);
 assert(!p.locked && unlocks==7);puts("PASS exact locked libVLC bridge and rejected/accepted FIFO");
}
''')
run(['xcrun','clang','-std=gnu11','-Wall','-Wextra','-Werror','-fsanitize=address,undefined',str(test),'-o',str(out/'core-host')])
run([str(out/'core-host')])

app = (adapter/'SessionHost.mm').read_text().split('static int checks;')[0]
app = app.replace('@property int seekOffset;', '@property int seekOffset;\n@property uint64_t trackedResult;\n@property int64_t trackedTarget;\n@property(copy) dispatch_block_t beforeTracked;')
app = app.replace('- (void)deselectAllTextTracks {}', '''- (uint64_t)orvexQueueTrackedSeekToMilliseconds:(int64_t)target expectedMedia:(VLCMedia *)media {
 assert(self.media==media);self.trackedTarget=target;
 if (self.beforeTracked) self.beforeTracked();
 return self.trackedResult;
}
- (void)deselectAllTextTracks {}''')
app += '''
@interface MissingBridge : VLCMediaPlayer @end
@implementation MissingBridge
- (BOOL)respondsToSelector:(SEL)selector {
 if (selector==@selector(orvexQueueTrackedSeekToMilliseconds:expectedMedia:)) return NO;
 return [super respondsToSelector:selector];
}
@end
int main(void){@autoreleasepool{
 for (int scenario=0; scenario<5; scenario++) {
  VLCMediaPlayer *p=scenario==4 ? [MissingBridge new] : [VLCMediaPlayer new];
  p.media=[VLCMedia new];p.time=[VLCTime new];p.time.value=@1000;
  p.seekable=YES;p.trackedResult=scenario==1 ? 0 : 17;p.acceptsSeek=YES;
  OrvexModernSession *s=[[OrvexModernSession alloc] initWithPlayer:p session:@"owner" generation:1 releaseLease:^{}];
  __block unsigned clears=0, done=0, dispatches=0;
  __weak OrvexModernSession *weakSession=s;
  s.liveASSSeekDiscontinuity=^{assert(weakSession.isLiveASSCommandRevoked);clears++;};
  p.beforeTracked=^{assert(weakSession.isLiveASSCommandRevoked && clears==1);dispatches++;};
  if (scenario==3) p.media=[VLCMedia new];
  [s seekBy:250 completion:^{done++;}];
  assert(clears==1 && !p.seekOffset && !p.seekDone && s.isLiveASSCommandRevoked);
  assert(dispatches==(scenario<3) && p.trackedTarget==(scenario<3 ? 1250 : 0));
  if (scenario==2) {assert(!done);[s retire];assert(done==1);}
  CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.07,false);
  assert(done==1 && s.isLiveASSCommandRevoked);
 }
 NSLog(@"PASS actual session order, exact media, bridge rejection/absence, retirement and no re-arm");
}}
'''
test = out/'app-host.mm'
test.write_text(app)
run(['xcrun','clang++','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror','-DORVEX_LIVE_ASS_PUBLICATION=1',
     '-DORVEX_ASS_TRACKED_SEEK=1','-I'+str(adapter),'-framework','Foundation','-framework','CoreFoundation',
     str(test),'-o',str(out/'app-host')])
run([str(out/'app-host')])
run(['bash',str(root/'scripts/test-modern-session.sh')],cwd=root)
legacy = out/'proof-only-host'
run(['xcrun','clang++','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror',
     '-DORVEX_LIVE_ASS_PUBLICATION=1','-DORVEX_ASS_TRACKED_SEEK=0',
     '-framework','Foundation','-framework','CoreFoundation',
     str(adapter/'SessionHost.mm'),'-o',str(legacy)])
run([str(legacy)])

# Native compiler arguments come from the verified isolated arm64 build logs.
def log_syntax(log, needle, cwd, path, flags):
    command = next(shlex.split(l) for l in log.read_text().splitlines()
                   if l.lstrip().startswith('/Applications/') and needle in l and ' -MMD ' in l)
    run(command[:command.index('-MMD')] + flags + ['-fsyntax-only',str(path)],cwd=cwd)
sdk = subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
cfg = vlc/'build-iphoneos-arm64/build'
# Replay the preceding input declaration in a private include tree.
# The 0027 source uses this include through pinned src/player/player.h.
run(['python3',str(root/'scripts/test-ass-tracked-seek.py'),'--vlc',str(vlc)],cwd=root)
privsrc = out/'core/src'
priv = privsrc/'player/player.h'
priv.parent.mkdir(parents=True,exist_ok=True)
priv.write_bytes((vlc/'src/player/player.h').read_bytes())
pinned0026=root/'build/ass-tracked-seek-check/src'
incs = [out/'core/lib',privsrc,pinned0026,cfg,cfg/'include',vlc/'include',
        vlc/'src',vlc/'src/input',vlc/'lib',vlc/'compat/stdbit',vlc/'contrib/arm64-iphoneos27.2/include']
for gate in (0,1):
    flag=f'-DORVEX_ASS_TRACKED_SEEK={gate}'
    run(['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11',
         '-DHAVE_CONFIG_H',flag,'-fsyntax-only',*('-I'+str(p) for p in incs),str(core)])
    log_syntax(ref/'wrapper-build.log','/Sources/Playback/VLCMediaPlayer.m',ref/'wrapper',wrapper,[flag])
    log_syntax(ref/'rn-build.log',str(adapter/'OrvexModernSession.mm'),ref,adapter/'OrvexModernSession.mm',
               [flag,f'-DORVEX_LIVE_ASS_PUBLICATION={gate}'])
print('PASS exact bridge replay, real core/app host boundaries and real arm64 core/wrapper/App gates 0/1; no link or device')
