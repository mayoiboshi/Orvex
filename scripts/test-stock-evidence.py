#!/usr/bin/env python3
import argparse,pathlib,subprocess,json,hashlib
p=argparse.ArgumentParser();p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args();r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/stock-evidence';d=r/'prototypes/modern-rn-adapter/renderer'
def extract(s,anchor):
 start=s.index(anchor);i=s.index('{',start)+1;depth=1
 while depth:
  if s[i]=='{':depth+=1
  elif s[i]=='}':depth-=1
  i+=1
 return s[start:i]
s=(out/'modules/video_output/apple/VLCPictureInPictureController.m').read_text();methods='\n'.join(extract(s,x) for x in ['- (BOOL)formalAccepts:', '- (void)formalObserveStockFrame:', '- (void)deliverStockEvidence:', '- (void)formalPrepare:', '- (void)formalClose'])
vout=(out/'modules/video_output/apple/VLCSampleBufferDisplay.m').read_text();enqueue=vout.split('// ORVEX_STOCK_ENQUEUE_BEGIN')[1].split('// ORVEX_STOCK_ENQUEUE_END')[0]
(out/'controller-host.mm').write_text((d/'StockControllerHost.template.mm').read_text().replace('// ACTUAL_METHODS',methods).replace('// ACTUAL_ENQUEUE',enqueue))
f=(r/'prototypes/modern-compositor/Vout420Host.mm').read_text();fixtures='\n'.join(extract(f,x) for x in ['static void par(', 'static CMSampleBufferRef sample(', 'static video_format_t fmt(']);(out/'predicate-host.mm').write_text((d/'StockPredicateHost.template.mm').read_text().replace('// ACTUAL_FIXTURES',fixtures))
results={}
for name in ['controller','predicate']:
 cmd=['xcrun','clang++','-std=c++17','-Drestrict=__restrict','-fobjc-arc','-O2','-Wall','-Wextra','-Werror','-I'+str(d),'-I'+str(r/'prototypes/modern-rn-adapter'),'-I'+str(a.vlc/'include'),'-I'+str(a.vlc/'build-iphoneos-arm64/build/include')]
 for framework in ['Foundation','CoreFoundation','CoreGraphics','CoreMedia','CoreVideo']:cmd+=['-framework',framework]
 cmd += [str(out/(name+'-host.mm')),'-o',str(out/(name+'-host'))];subprocess.run(cmd,check=True,timeout=45);run=subprocess.run([str(out/(name+'-host'))],capture_output=True,text=True,timeout=15);print(run.stdout+run.stderr);run.check_returncode();results[name]=run.stdout+run.stderr
files=[d/'OrvexStockEvidenceToken.inc',d/'OrvexStockFramePredicate.h',d/'StockControllerHost.template.mm',d/'StockPredicateHost.template.mm',r/'prototypes/modern-rn-adapter/OrvexPiPAVKitEvents.h',out/'modules/video_output/apple/VLCPictureInPictureController.m',out/'modules/video_output/apple/VLCSampleBufferDisplay.m'];(out/'host-receipt.json').write_text(json.dumps({'results':results,'sha256':{str(f.relative_to(r)):hashlib.sha256(f.read_bytes()).hexdigest() for f in files},'fakeAVKit':True,'realMainDispatch':True,'engineLinked':False,'device':False},indent=2))
