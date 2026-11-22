#!/usr/bin/env python3
"""Source + actual helper tests, not engine/render/App/device validation."""
import pathlib,subprocess
r=pathlib.Path(__file__).resolve().parents[1]
for script in ['test-modern-track-adapter.sh','test-modern-session.sh']:
 subprocess.run(['bash',str(r/'scripts'/script)],cwd=r,check=True)
scratch=r/'build/ass-launch-control-host'
scratch.mkdir(parents=True,exist_ok=True)
out=scratch/'ass-context-host'
subprocess.run(['xcrun','clang++','-fobjc-arc','-Wall','-Wextra','-Werror','-I',str(r/'prototypes/modern-rn-adapter'),'-framework','Foundation',str(r/'prototypes/modern-rn-dev/ass-fixture/LaunchContextHost.mm'),'-o',str(out)],check=True)
subprocess.run([str(out)],check=True)
for live in ['0','1']:
 diag=out.with_name('ass-context-diag-'+live+'-host')
 subprocess.run(['xcrun','clang++','-DORVEX_ASS_FIRST_FAILURE=1','-DORVEX_ASS_LIVE_CAUSES='+live,'-fobjc-arc','-Wall','-Wextra','-Werror','-I',str(r/'prototypes/modern-rn-adapter'),'-framework','Foundation',str(r/'prototypes/modern-rn-dev/ass-fixture/LaunchContextHost.mm'),'-o',str(diag)],check=True)
 subprocess.run([str(diag)],check=True)
s=(r/'prototypes/modern-rn-dev/ModernNativePlayer.mm').read_text()
assert s.index('[owner.tracks armASSFixtureLaunch]')<s.index('[owner start]')
for option in [':spu',':no-osd',':sub-track-id=spu/3',':no-sub-autodetect-file',':sub-source=',':sub-filter=']:
 assert option in s
assert 'evidence.context!=view->_assContext' in s
assert 'controller!=view->_assController || layer!=view->_assLayer' in s
assert 'current->_assEvidence==evidence && [current assResidentEligible]' in s
assert 'e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2' in s
assert 'size.unsignedLongLongValue>1024*1024' in s
assert 'if(self.assContext)return;' in s
p=(r/'prototypes/modern-rn-dev/generate-project.rb').read_text()
assert "if variant=='ass-fixture' && ENV['ORVEX_ASS_FIXTURE_RESOURCE']" in p
assert "if variant=='ass-fixture' && !ENV['ORVEX_ASS_FIXTURE_RESOURCE']" in p
assert "Digest::SHA256.file(fixture)" in p
print('PASS fixture launch identity/start ordering and explicit resource opt-in source contracts')

# Execute the actual native early-failure cleanup, not a model of its ordering.
a=s.index('- (void)failASSLaunchOwner:');b=s.index('- (BOOL)assResidentEligible',a)
method=s[a:b]
probe="""#import <Foundation/Foundation.h>
@interface Context:NSObject
@property BOOL revoked;
-(void)revoke;
@end
@implementation Context
-(void)revoke{self.revoked=YES;}
@end
@interface OrvexModernSession:NSObject
@property int retires;
@property(copy) dispatch_block_t onRetire;
-(void)retire;
@end
@implementation OrvexModernSession
-(void)retire{self.retires++;if(self.onRetire)self.onRetire();}
@end
@interface Video:NSObject
@property id assContext,assRegistered,assChanged,sessionOwner;
@end
@implementation Video @end
@interface Probe:NSObject{@public Context *_assContext;Video *_video;id _assEvidence,_assController,_assLayer,_player,_subtitleScopes;BOOL _assMode,_stockAudioReady;int _emits;}
-(void)emit:(NSString*)type error:(NSString*)error;
@end
@implementation Probe
-(void)emit:(NSString*)type error:(NSString*)error{_emits++;}
"""+method+"""
@end
int main(){@autoreleasepool{
 for(int i=0;i<2;i++){
  Probe *p=[Probe new];Context *c=[Context new];p->_assContext=c;p->_video=[Video new];p->_video.assContext=c;
  p->_player=[NSObject new];p->_assMode=YES;p->_stockAudioReady=YES;
  OrvexModernSession *owner=i?[OrvexModernSession new]:nil;
  owner.onRetire=^{assert(!p->_video.assContext&&!p->_player&&!p->_assMode&&c.revoked);};
  [p failASSLaunchOwner:owner];assert(c.revoked&&!p->_video.assContext&&!p->_assContext&&!p->_player&&!p->_stockAudioReady&&p->_emits==1);
  assert(!owner||owner.retires==1);
 }
 NSLog(@"PASS actual native early-failure cleanup, nil owner and synchronous retire callback");
}}
"""
path=scratch/'ass-cleanup-host.mm';path.write_text(probe)
subprocess.run(['xcrun','clang++','-fobjc-arc','-Wall','-Wextra','-Werror','-framework','Foundation',str(path),'-o',str(path.with_suffix(''))],check=True)
subprocess.run([str(path.with_suffix(''))],check=True)
