#!/usr/bin/env python3
"""Replay frozen controller; test extracted actual declarations and ARM class_ro protocols."""
import pathlib,json,hashlib,subprocess,re
r=pathlib.Path(__file__).resolve().parents[1];d=r/'prototypes/modern-rn-adapter/renderer';o=r/'build/controller-runtime-conformance';o.mkdir(parents=True,exist_ok=True)
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
m=json.loads((d/'controller-conformance-manifest.json').read_text());base=r/m['base'];patch=d/'0013-controller-runtime-conformance.patch'
assert sha(base)==m['baseSHA256'] and sha(patch)==m['patchSHA256']
p=o/'modules/video_output/apple/VLCPictureInPictureController.m';p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(base.read_bytes())
subprocess.run(['patch','--batch','-p1','-i',str(patch)],cwd=o,check=True,timeout=10);assert sha(p)==m['patchedSHA256']
commands=[]
def run(c,log):
 commands.append(c)
 with (o/log).open('w') as f:subprocess.run(c,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=60)
# Use exact real interface protocol clauses, not a manually corrected fake class.
for label,src,expected in [('old',base,0),('fixed',p,1)]:
 s=src.read_text();decl=s[s.index('@interface VLCPictureInPictureController:'):s.index('@property (nonatomic, readonly) NSObject *avPipController;')]
 category=re.search(r'#if ORVEX_FORMAL_PIP_TYPED_DRAIN\n@interface VLCPictureInPictureController \(OrvexTypedDrain\).*?\n#endif',s,re.S)
 protocols=['AVPictureInPictureSampleBufferPlaybackDelegate','AVPictureInPictureControllerDelegate','VLCPictureInPictureWindowControlling','OrvexPiPControllerPreparing','OrvexStockTokenOwner','OrvexStockEvidenceController','OrvexPiPDrainPreparing']
 host='#import <Foundation/Foundation.h>\n'+''.join('@protocol '+x+' <NSObject> @end\n' for x in protocols)+decl+'@end\n'+(category.group() if category else '')+'\n@implementation VLCPictureInPictureController @end\n'
 host+='int main(){@autoreleasepool{id c=[VLCPictureInPictureController new];BOOL old=[c conformsToProtocol:@protocol(OrvexPiPControllerPreparing)],typed=[c conformsToProtocol:@protocol(OrvexPiPDrainPreparing)];printf("primary=%d typed=%d\\n",old,typed);return !(old&&typed=='+str(expected)+');}}\n'
 hp=o/(label+'.m');hp.write_text(host);run(['xcrun','clang','-fobjc-arc','-DORVEX_FORMAL_PIP_OBSERVER=1','-DORVEX_STOCK_FRAME_EVIDENCE=1','-DORVEX_FORMAL_PIP_TYPED_DRAIN=1','-DORVEX_CONTINUOUS_SYNTHETIC_FIXTURE=0','-framework','Foundation',str(hp),'-o',str(o/label)],label+'-compile.log');run([str(o/label)],label+'-runtime.log')
recorded=json.loads((r/'build/pip-drain-typed/compile-commands.json').read_text());c=next(c for c in recorded if '-c' in c);prefix=c[:c.index('-c')]
prefix=[x for x in prefix if not x.startswith('-DORVEX_FORMAL_PIP_TYPED_DRAIN=')]
for gate in [0,1]:
 obj=o/f'controller-gate{gate}.o';run(prefix+[f'-DORVEX_FORMAL_PIP_TYPED_DRAIN={gate}','-c',str(p),'-o',str(obj)],f'gate{gate}.log')
# Inspect direct class protocol list indentation, not protocol objects emitted by references.
metadata={}
for label,obj,want in [('old',r/'build/pip-drain-typed/controller.o',False),('gate0',o/'controller-gate0.o',False),('gate1',o/'controller-gate1.o',True)]:
 output=subprocess.check_output(['xcrun','otool','-ov',str(obj)]).decode(errors='replace');(o/(label+'-metadata.txt')).write_text(output)
 start=output.rfind('        baseProtocols ',0,output.index('__OBJC_CLASS_PROTOCOLS_$_VLCPictureInPictureController'));end=output.find('        ivars ',start)
 section=output[start:end if end!=-1 else len(output)]
 names=re.findall(r'^            list\[\d+\].*__OBJC_PROTOCOL_\$_([^\s]+)',section,re.M)
 assert 'OrvexPiPControllerPreparing' in names,(label,names)
 assert ('OrvexPiPDrainPreparing' in names)==want,(label,names)
 metadata[label]=names
assert sha(base)==m['baseSHA256']
(o/'receipt.json').write_text(json.dumps({'baseSHA256':sha(base),'patchSHA256':sha(patch),'sourceSHA256':sha(p),'objectSHA256':sha(o/'controller-gate1.o'),'commands':commands,'classProtocols':metadata,'hostOldTyped':False,'hostFixedTyped':True,'linkedApp':False,'device':False},indent=2)+'\n')
print('PASS actual declaration host old/fixed + ARM class protocol metadata gate0/gate1; no App/link/device')
