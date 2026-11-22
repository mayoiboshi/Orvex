#!/usr/bin/env python3
"""Exercise extracted actual mount/recycle handoff methods, no UIKit or media."""
import pathlib,subprocess
root=pathlib.Path(__file__).resolve().parents[1]
s=(root/'prototypes/modern-rn-dev/ModernNativePlayer.mm').read_text()
def method(name):
 a=s.index('- (void)'+name);b=s.index('{',a)+1;depth=1
 while depth:
  if s[b]=='{':depth+=1
  elif s[b]=='}':depth-=1
  b+=1
 return s[a:b]
observation=s[s.index('struct OrvexASSDevObservation {'):s.index('@implementation RCTOrvexVLCPlayer {')]
text='#import <Foundation/Foundation.h>\n'+observation+'''
@interface Probe:NSObject {@public id _owner; NSString *_session,*_pendingMountSession,*_lastCommand; NSUInteger _generation; BOOL _closed,_switching,_assMode; OrvexASSDevObservation _assObservation; int events;}
- (void)emit:(NSString*)type error:(NSString*)error;
- (void)adoptPendingMount;
@end
@implementation Probe
- (void)emit:(NSString*)type error:(NSString*)error {events++;}
'''+method('acceptMountSession:')+'\n'+method('adoptPendingMount')+'''
@end
int main(){@autoreleasepool{
 Probe*p=[Probe new];p->_owner=[NSObject new];p->_session=@"old";p->_generation=9;p->_closed=YES;p->_switching=YES;p->_lastCommand=@"old-command";p->_assMode=YES;p->_assObservation.stage=3;
 [p acceptMountSession:@"new"];assert([p->_pendingMountSession isEqual:@"new"]&&p->_closed&&p->_generation==9&&p->events==0);
 [p adoptPendingMount];assert(p->_closed&&p->_generation==9&&p->_assMode&&p->_assObservation.stage==3);
 [p acceptMountSession:@"newest"];p->_owner=nil;[p adoptPendingMount];
 assert(!p->_assMode&&p->_assObservation.stage==0);
 assert([p->_session isEqual:@"newest"]&&!p->_closed&&!p->_switching&&p->_generation==0&&!p->_lastCommand&&p->events==1);
 [p adoptPendingMount];assert(p->events==1);
 p->_owner=[NSObject new];[p acceptMountSession:@"unrelated"];assert(!p->_pendingMountSession&&[p->_session isEqual:@"newest"]);
 p->_closed=YES;p->_owner=nil;[p acceptMountSession:@"next"];assert(!p->_closed&&[p->_session isEqual:@"next"]&&p->events==2);
 for(int i=0;i<100;i++)[p acceptMountSession:@"next"];assert(p->events==2);
 NSLog(@"PASS 8 actual mount handoff assertions; delayed Stopped, latest mount, repeated props");
}}
'''
out=root/'build/modern-dev-reuse-host';out.mkdir(parents=True,exist_ok=True);(out/'reuse-host.mm').write_text(text)
subprocess.run(['xcrun','clang++','-fobjc-arc','-Wall','-Wextra','-Werror','-framework','Foundation',str(out/'reuse-host.mm'),'-o',str(out/'reuse-host')],check=True)
subprocess.run([str(out/'reuse-host')],check=True,timeout=10)
