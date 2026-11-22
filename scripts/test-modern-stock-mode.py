#!/usr/bin/env python3
"""Actual app predicate + local mode contract; no player, URL or UIKit execution."""
import pathlib, subprocess, tempfile
r=pathlib.Path(__file__).resolve().parents[1];s=(r/'prototypes/modern-rn-dev/ModernNativePlayer.mm').read_text()
a=s.index('- (BOOL)stockAppEligible');b=s.index('\n}',a)+2
method=s[a:b]
text='''#import <Foundation/Foundation.h>
@interface VLCMediaPlayerTrack:NSObject
@property BOOL isSelected;
@end
@implementation VLCMediaPlayerTrack @end
@interface Player:NSObject
@property NSArray *textTracks;
@end
@implementation Player @end
@interface Probe:NSObject { @public BOOL _stockMode,_stockAudioReady,_closed,_switching,_pickingSubtitle;id _owner,_pendingURL,_activePicker;Player *_player;NSArray *_subtitleScopes; }
@end
@implementation Probe
'''+method+'''
@end
int main(){@autoreleasepool {
 Probe *p=[Probe new];p->_stockMode=YES;p->_stockAudioReady=YES;p->_owner=[NSObject new];p->_player=[Player new];
 VLCMediaPlayerTrack *t=[VLCMediaPlayerTrack new];p->_player.textTracks=@[t];
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
 assert(![p stockAppEligible]); // Any discovered subtitle track blocks local PiP.
#else
 assert([p stockAppEligible]);
#endif
 t.isSelected=YES;assert(![p stockAppEligible]);t.isSelected=NO;
 p->_player.textTracks=@[];assert([p stockAppEligible]);
 p->_pickingSubtitle=YES;assert(![p stockAppEligible]);p->_pickingSubtitle=NO;
 p->_activePicker=[NSObject new];assert(![p stockAppEligible]);p->_activePicker=nil;
 p->_pendingURL=[NSObject new];assert(![p stockAppEligible]);p->_pendingURL=nil;
 p->_subtitleScopes=@[[NSObject new]];assert(![p stockAppEligible]);p->_subtitleScopes=nil;
 p->_switching=YES;assert(![p stockAppEligible]);p->_switching=NO;
 p->_closed=YES;assert(![p stockAppEligible]);p->_closed=NO;
 p->_stockAudioReady=NO;assert(![p stockAppEligible]);p->_stockAudioReady=YES;
 p->_stockMode=NO;assert(![p stockAppEligible]);p->_stockMode=YES;
 p->_owner=nil;assert(![p stockAppEligible]);p->_owner=[NSObject new];p->_player=nil;assert(![p stockAppEligible]);
 NSLog(@"PASS 12 actual app eligibility checks");
}}
'''
with tempfile.TemporaryDirectory(prefix='orvex-stock-policy-') as p:
 out=pathlib.Path(p);(out/'stock-policy-host.mm').write_text(text)
 for mode in ('0','1'):
  subprocess.run(['xcrun','clang++','-fobjc-arc','-Wall','-Wextra','-Werror','-DORVEX_REAL_LOCAL_PIP_CANDIDATE='+mode,
      '-framework','Foundation',str(out/'stock-policy-host.mm'),'-o',str(out/'stock-policy-host')],check=True)
  subprocess.run([str(out/'stock-policy-host')],check=True,timeout=10)
# These contracts do not replace a renderer/runtime check.
assert ':no-sub-autodetect-file' in s and ':sub-track-id=orvex-await-no-subtitle-validation' in s
assert 'if(_stockMode) {' in s and '!((_stockMode || _assMode) && [type isEqual:@"subtitle"])' in s
assert s.index('!url.isFileURL') < s.index('BOOL scope=[url startAccessingSecurityScopedResource]')
assert '114f5fa5b1887e1378d04c7a4b56a5070b69866569a61e2da6390c95a4563069' in s
assert 'current->_owner==expected && current->_generation==epoch && [current stockAppEligible]' in s
print('PASS 5 source contracts; no media or runtime AVKit claim')
