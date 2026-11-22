#!/usr/bin/env python3
"""Execute the actual trace lease and context against a fake engine registry."""
from pathlib import Path
import subprocess
import tempfile

root=Path(__file__).resolve().parents[1]
dev=root/'prototypes/modern-rn-dev'
src=(dev/'ModernNativePlayer.mm').read_text()
session=(root/'prototypes/modern-rn-adapter/OrvexModernSession.mm').read_text()
open_pending=src.split('- (void)openPending {',1)[1].split('- (void)pick:',1)[0]
assert open_pending.index('[owner.tracks armASSFixtureLaunch]') < open_pending.index('[owner start]')
early=open_pending.split('#if ORVEX_ASS_CONFIG_BEFORE_MEDIA\n if(_assMode) {',1)[1].split('// ORVEX_ASS_MEDIA_SETUP_END',1)[0]
assert early.index('[traceLease begin]') < early.index('bindFixtureTraceToken:token') < early.index('ORVEX_ASS_TRACE_OPTION')
assert early.index('ORVEX_ASS_TRACE_OPTION') < early.index('_video.assContext=_assContext;') < early.index('_player.media=media;')
old=open_pending.split('#if ORVEX_ASS_PIPELINE_TRACE && !ORVEX_ASS_CONFIG_BEFORE_MEDIA',1)[1]
assert open_pending.index('[owner.tracks armASSFixtureLaunch]') < open_pending.index(old)
assert old.index('[traceLease begin]') < old.index('bindFixtureTraceToken:token') < old.index('ORVEX_ASS_TRACE_OPTION')
assert old.index('ORVEX_ASS_TRACE_OPTION') < old.index('_video.assContext=_assContext;') < old.index('[owner start]')
assert '[traceLease finish]' in open_pending.split('if(!owner) {',1)[1].split('[owner.tracks armASSFixtureLaunch]')[0]
stopped=session.split('- (void)finishStopped',1)[1].split('- (void)stopWhenSettled',1)[0]
assert stopped.index('VLCMediaPlayerStateStopped') < stopped.index('if (release) release()') < stopped.index('self.terminal(event)')
load=src.split('- (void)loadASSFixture {',1)[1].split('- (void)documentPickerWasCancelled',1)[0]
assert load.index('CC_SHA256(')<load.index('_pendingASS=YES')
ui=(dev/'index-ass.js').read_text()
assert 'tracks.assTraceEngine' in ui and ui.count('pip.available')==1
harness=r'''
#import <Foundation/Foundation.h>
#define ORVEX_ASS_PIPELINE_TRACE 1
#import "OrvexASSLaunchContext.inc"
#import "OrvexASSDevTraceLease.inc"

static uint32_t active=0,last=0;
static BOOL wrongToken=NO;
@interface OrvexASSFixtureTraceRegistry : NSObject<OrvexASSFixtureTraceRegistryAPI> @end
@implementation OrvexASSFixtureTraceRegistry
+ (uint32_t)beginFixedFixtureTrace {
 if(active)return 0;
 return active=++last;
}
+ (NSDictionary *)snapshotForToken:(uint32_t)t { if(t!=active){wrongToken=YES;return nil;}return @{@"sample":@1}; }
+ (NSDictionary *)finishForToken:(uint32_t)t { if(t!=active){wrongToken=YES;return nil;}active=0;return @{@"sample":@2}; }
@end

int main(){ @autoreleasepool{
 OrvexASSLaunchContext *c=[[OrvexASSLaunchContext alloc]initWithSession:@"fixed" generation:1];
 OrvexASSDevTraceLease *a=[OrvexASSDevTraceLease new], *b=[OrvexASSDevTraceLease new];
 assert([c conformsToProtocol:@protocol(OrvexASSFixtureTraceContextToken)]);
 assert(![a snapshot] && !c.orvexFixtureTraceToken);
 uint32_t first=[a begin];assert(first==1 && a.token==first && ![b begin]);
 assert([a.snapshot[@"sample"]intValue]==1 && ![b snapshot]);
 [c bindFixtureTraceToken:first];[c bindFixtureTraceToken:3];
 assert(c.orvexFixtureTraceToken==first && !c.isValid);
 [c revoke];assert(c.orvexFixtureTraceToken==first && c.isRevoked);
 [a finish];[a finish];assert(!a.token && !active && [a.snapshot[@"sample"]intValue]==2 && ![a begin]);
 OrvexASSDevTraceLease *next=[OrvexASSDevTraceLease new];
 assert([next begin]==2 && next.token==2);
 [a finish];[b finish];
 assert(active==2 && !wrongToken && [a.snapshot[@"sample"]intValue]==2);
 [next finish];assert(!active && !wrongToken);
 puts("PASS fixed trace lease identity, immutable token, release ordering and retained terminal snapshot");
}}
'''
with tempfile.TemporaryDirectory(prefix='orvex-ass-trace-lease-') as tmp:
    source=Path(tmp)/'host.mm'; executable=Path(tmp)/'host';source.write_text(harness)
    subprocess.run(['xcrun','clang++','-fobjc-arc','-Wall','-Wextra','-Werror','-I',str(dev/'ass-fixture'),
      '-I',str(root/'prototypes/modern-rn-adapter'),'-framework','Foundation',str(source),'-o',str(executable)],check=True)
    subprocess.run([str(executable)],check=True)
