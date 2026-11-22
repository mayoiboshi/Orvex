#!/usr/bin/env python3
"""Validate disposable prepared-owner intent, without enabling a renderer or PiP."""
import argparse
from pathlib import Path
import shlex
import subprocess
import tempfile

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--repo',type=Path)
p.add_argument('--native',type=Path)
p.add_argument('--headers',type=Path)
a=p.parse_args()
r=(a.repo or Path(__file__).resolve().parents[1]).resolve()
adapter=r/'prototypes/modern-rn-adapter'
native=(a.native or r/'prototypes/modern-rn-dev/ModernNativePlayer.mm').resolve()
headers=(a.headers or adapter).resolve()
s=native.read_text()
cls=s[s.index('@interface OrvexPreparedASSOwner :'):s.index('\n#endif\n@interface OrvexDevDrawable:')]
methods=s[s.index('- (void)prepareASSOwner:',s.index('@implementation OrvexDevDrawable')):s.index('\n#endif\n- (id<VLCPictureInPictureMediaControlling>)mediaController')]
openpending=s[s.index('- (void)openPending {'):s.index('- (void)pick:',s.index('- (void)openPending {'))]
assert (openpending.index('_player.media=media') < openpending.index('initWithPlayer:_player') <
        openpending.index('_owner=owner;_video.sessionOwner=owner') <
        openpending.index('prepareASSOwner:owner session:_session generation:epoch') < openpending.index('[owner start]'))
gate=openpending.split(' // A fresh stopped player already owns media',1)[1].split('#endif',1)[0]
assert 'url.isFileURL && audioLease && !_closed && !_switching && !_assMode && !_stockMode && !_sampleEligible' in gate
assert 'orvexComposedPublisherContext' not in s and 'OrvexComposedPublisherDrawable' not in s
assert 'orvexPreparedASSOwnerContext' not in (r/'build/ass-discontinuity-src/modules/video_output/apple/VLCSampleBufferDisplay.m').read_text()
assert s.index('retirePreparedASSOwner:_owner];',s.index('if(subtitle){',s.index('didPickDocumentsAtURLs:'))) < s.index('addPlaybackSlave:url')

def run(cmd, **kw):
    subprocess.run(cmd,check=True,timeout=45,**kw)

with tempfile.TemporaryDirectory(prefix='orvex-prepared-ass-test.') as tmp:
    o=Path(tmp)
    host=o/'host.mm'
    host.write_text('''
#import "OrvexPreparedASSOwnerContext.h"
#if ORVEX_PREPARED_ASS_OWNER_INTENT
@interface OrvexModernSession : NSObject
@property(atomic,getter=isLiveASSCommandRevoked) BOOL liveASSCommandRevoked;
@end
@implementation OrvexModernSession @end
''' + cls + '''
@interface OrvexDevDrawable:NSObject<OrvexPreparedASSOwnerDrawable>
@property(atomic,weak) OrvexModernSession *sessionOwner;
@property(atomic,strong) OrvexPreparedASSOwner *preparedASSOwner;
@end
@implementation OrvexDevDrawable
''' + methods + '''
@end
#endif
int main(){ @autoreleasepool {
 #if ORVEX_PREPARED_ASS_OWNER_INTENT
 OrvexDevDrawable *d=[OrvexDevDrawable new];
 OrvexModernSession *a=[OrvexModernSession new],*b=[OrvexModernSession new];
 [d prepareASSOwner:a session:@"a" generation:9];
 assert(![d orvexPreparedASSOwnerContext]);
 d.sessionOwner=a;
 [d prepareASSOwner:a session:@"" generation:9];assert(![d orvexPreparedASSOwnerContext]);
 [d prepareASSOwner:a session:@"a" generation:0];assert(![d orvexPreparedASSOwnerContext]);
 NSMutableString *session=[@"a" mutableCopy];
 [d prepareASSOwner:a session:session generation:9];[session appendString:@"-mutated"];
 id<OrvexPreparedASSOwnerContext> first=[d orvexPreparedASSOwnerContext];
 assert(first.isCurrent && [first.session isEqualToString:@"a"] && first.generation==9);
 [d prepareASSOwner:a session:@"different" generation:10];assert([d orvexPreparedASSOwnerContext]==first);
 [d retirePreparedASSOwner:b];assert(first.isCurrent);
 dispatch_sync(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0), ^{assert(first.isCurrent && [d orvexPreparedASSOwnerContext]==first);});
 a.liveASSCommandRevoked=YES;assert(!first.isCurrent && ![d orvexPreparedASSOwnerContext]);
 [d retirePreparedASSOwner:a];a.liveASSCommandRevoked=NO;
 assert(!first.isCurrent && ![d orvexPreparedASSOwnerContext]);
 d.sessionOwner=b;[d prepareASSOwner:b session:@"b" generation:10];
 id<OrvexPreparedASSOwnerContext> second=[d orvexPreparedASSOwnerContext];
 [d retirePreparedASSOwner:a];assert(second.isCurrent && second.generation==10);
 d.sessionOwner=nil;assert(!second.isCurrent && ![d orvexPreparedASSOwnerContext]);
 [d retirePreparedASSOwner:b];assert(!second.isCurrent && !first.isCurrent);
 #endif
}}
''')
    appbuild=r/'build/modern-rn-ass-dev-b10'
    log=(appbuild/'rn-build.log').read_text()
    line=next(l for l in log.splitlines() if l.lstrip().startswith('/Applications/') and str(r/'prototypes/modern-rn-dev/ModernNativePlayer.mm') in l)
    native_cmd=shlex.split(line)
    for intent,live in ((0,0),(0,1),(1,1)):
        flags=[f'-DORVEX_PREPARED_ASS_OWNER_INTENT={intent}',f'-DORVEX_LIVE_ASS_PUBLICATION={live}']
        run(['xcrun','clang++','-std=c++20','-fobjc-arc','-I'+str(headers),*flags,'-Wall','-Wextra','-Werror',
             '-framework','Foundation',str(host),'-o',str(o/'host')])
        run([str(o/'host')])
        run(native_cmd[:native_cmd.index('-MMD')]+['-I'+str(headers),'-I'+str(r/'prototypes/modern-rn-dev'),'-fmodules-cache-path='+str(o/'modules'),*flags,'-fsyntax-only',str(native)],cwd=appbuild)
print('PASS exact prepared owner lifetime/immutable identity/ordering; actual isolated Fabric iOS arm64 syntax gate off/on; no render activation')
