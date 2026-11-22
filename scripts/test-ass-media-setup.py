#!/usr/bin/env python3
"""Execute actual isolated media preparation against a synchronous setMedia stub."""
import pathlib
import subprocess
import tempfile

r=pathlib.Path(__file__).resolve().parents[1]
v=(r/'prototypes/modern-rn-dev/ModernNativePlayer.mm').read_text()
src=v.split('// ORVEX_ASS_MEDIA_SETUP_BEGIN\n',1)[1].split('// ORVEX_ASS_MEDIA_SETUP_END',1)[0]
setup=v.split('- (void)openPending {',1)[1].split('- (void)pick:',1)[0]
assert setup.index('// ORVEX_ASS_MEDIA_SETUP_END') < setup.index('initWithPlayer:_player')
assert setup.index('if(!owner) {') < setup.index('// No owner exists to invoke the release block.') < setup.index('armASSFixtureLaunch')
assert setup.index('armASSFixtureLaunch') < setup.index('[owner start]')
assert '[traceLease finish];' in setup.split('// No owner exists to invoke the release block.')[1].split('armASSFixtureLaunch')[0]
assert '[traceLease finish];' in setup.split('releaseLease:^{')[1].split('if(!owner)')[0]
assert '#if ORVEX_ASS_PIPELINE_TRACE && !ORVEX_ASS_CONFIG_BEFORE_MEDIA' in setup
assert setup.index('_owner=owner;') < setup.index('[owner start]')
head=r'''
#import <Foundation/Foundation.h>
#include <stdint.h>
#define ORVEX_ASS_TRACE_OPTION "orvex-ass-fixture-trace-token"
@interface Context:NSObject
@property uint32_t token;
- (void)bindFixtureTraceToken:(uint32_t)token;
@end
@implementation Context
- (void)bindFixtureTraceToken:(uint32_t)token{assert(!_token);_token=token;}
@end
@interface Video:NSObject
@property(strong) Context *assContext;
@end
@implementation Video @end
@interface OrvexASSDevTraceLease:NSObject
@property uint32_t token;
@property NSUInteger calls;
- (uint32_t)begin;
@end
@implementation OrvexASSDevTraceLease
- (uint32_t)begin{_calls++;return _token;}
@end
@interface VLCMedia:NSObject
@property(strong) NSMutableArray *options;
+ (instancetype)mediaWithURL:(NSURL *)url;
- (void)addOption:(NSString *)option;
@end
@implementation VLCMedia
+ (instancetype)mediaWithURL:(NSURL*)url{assert(url);VLCMedia*m=[self new];m.options=[NSMutableArray new];return m;}
- (void)addOption:(NSString*)option{[_options addObject:option];}
@end
@interface VLCMediaPlayer:NSObject
@property(strong) Video *drawable;
@property(nonatomic,strong) VLCMedia *media;
@property(strong) NSArray *atSet;
@property NSUInteger sets;
@property uint32_t atSetToken;
@end
@implementation VLCMediaPlayer
@synthesize media=_media;
- (void)setMedia:(VLCMedia*)media {
  _sets++;_media=media;
  // Pinned VLC creates an input, then applies options before returning.
  _atSet=[media.options copy];_atSetToken=_drawable.assContext.token;
}
@end
@interface HostBundle:NSObject
+ (instancetype)mainBundle;
- (NSString*)pathForResource:(NSString*)name ofType:(NSString*)type inDirectory:(NSString*)directory;
@end
@implementation HostBundle
+ (instancetype)mainBundle{return [self new];}
- (NSString*)pathForResource:(NSString*)n ofType:(NSString*)t inDirectory:(NSString*)d{
  return [NSString stringWithFormat:@"/fixture/%@/%@.%@",d,n,t];
}
@end
#define NSBundle HostBundle
static VLCMediaPlayer *configure(BOOL _assMode,BOOL _stockMode, OrvexASSDevTraceLease *traceLease) {
 VLCMediaPlayer *_player=nil; Video *_video=[Video new]; Context *_assContext=[Context new];
 (void)traceLease;(void)_assContext;
 NSURL *url=[NSURL fileURLWithPath:@"/fixed-fixture.mkv"];
'''
tail=r'''
 return _player;
}
int main(){@autoreleasepool{
 OrvexASSDevTraceLease *trace=[OrvexASSDevTraceLease new];trace.token=19;
#if ORVEX_REAL_LOCAL_PIP_CANDIDATE
 VLCMediaPlayer *stock=configure(NO,YES,trace);
 assert(stock.sets==1 && stock.atSetToken==0 && trace.calls==0);
 assert([stock.atSet containsObject:@":no-spu"] && ![stock.atSet containsObject:@":spu"]);
 assert([stock.atSet containsObject:@":sub-track-id=orvex-await-no-subtitle-validation"]);
 assert([stock.atSet containsObject:@":no-sub-autodetect-file"]);
 assert([stock.atSet containsObject:@":sub-source="] && [stock.atSet containsObject:@":sub-filter="]);
 VLCMediaPlayer *ordinary=configure(NO,NO,trace);
 assert(ordinary.sets==1 && !ordinary.atSet.count);
#else
 VLCMediaPlayer *ass=configure(YES,NO,trace);
 assert(ass.sets==1);
 assert([ass.media.options containsObject:@":sub-track-id=spu/3"]);
#if ORVEX_ASS_CONFIG_BEFORE_MEDIA
 assert([ass.atSet isEqual:ass.media.options]);
 assert([ass.atSet containsObject:@":sub-track-id=spu/3"]);
 assert([ass.atSet containsObject:@":ssa-fallback-file=/fixture/Fonts/NotoSansCJKsc-Regular.otf"]);
 assert([ass.atSet containsObject:@":orvex-ass-fixture-trace-token=19"]);
 assert(ass.atSetToken==19 && trace.calls==1);
 OrvexASSDevTraceLease *unavailable=[OrvexASSDevTraceLease new];
 VLCMediaPlayer *noTrace=configure(YES,NO,unavailable);
 assert(unavailable.calls==1 && noTrace.atSetToken==0);
 assert(![noTrace.atSet containsObject:@":orvex-ass-fixture-trace-token=0"]);
 assert([noTrace.atSet containsObject:@":sub-track-id=spu/3"]);
#else
 assert(ass.atSet.count==0 && ass.atSetToken==0 && trace.calls==0);
#endif
 NSUInteger oldCalls=trace.calls;
 VLCMediaPlayer *ordinary=configure(NO,NO,trace);
 assert(ordinary.sets==1 && !ordinary.atSet.count && ordinary.atSetToken==0 && trace.calls==oldCalls);
 VLCMediaPlayer *stock=configure(NO,YES,trace);
 assert(stock.sets==1 && !stock.atSet.count && stock.atSetToken==0 && trace.calls==oldCalls);
 assert([stock.media.options containsObject:@":sub-track-id=orvex-await-no-subtitle-validation"]);
#endif
}}
'''
with tempfile.TemporaryDirectory(prefix='orvex-ass-media-setup-') as tmp:
    test=pathlib.Path(tmp)/'probe.mm'
    test.write_text(head+src+tail)
    for real,gate in (('0','0'),('0','1'),('1','0')):
        exe=pathlib.Path(tmp)/('proof'+real+gate)
        subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror',
                        '-DORVEX_ASS_PIPELINE_TRACE=1','-DORVEX_ASS_CONFIG_BEFORE_MEDIA='+gate,
                        '-DORVEX_REAL_LOCAL_PIP_CANDIDATE='+real,
                        '-framework','Foundation',str(test),'-o',str(exe)],check=True)
        subprocess.run([str(exe)],check=True)
print('PASS actual B8/B9 and real-local media option ordering, trace publication, legacy modes and owner lifecycle wiring')
