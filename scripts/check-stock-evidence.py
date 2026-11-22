#!/usr/bin/env python3
"""Replay only to new stock-evidence output; object/syntax only, no package edit."""
import argparse,pathlib,hashlib,json,subprocess,shutil
p=argparse.ArgumentParser();p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args();r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/stock-evidence';out.mkdir(parents=True,exist_ok=True);assert shutil.disk_usage(r).free>35*1024**3
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();d=r/'prototypes/modern-rn-adapter/renderer';m=json.loads((d/'stock-evidence-manifest.json').read_text());patch=d/'0005-stock-frame-evidence.patch';assert sha(patch)==m['patchSHA256']
for f,h in m['helpersSHA256'].items():assert sha(d/f)==h
assert sha(r/'prototypes/modern-rn-adapter/OrvexPiPAVKitEvents.h')==m['sharedHeaderSHA256']
headers=json.loads((d/'shadow-manifest.json').read_text())['vlcHeadersSHA256']
for f,h in headers.items():assert sha(a.vlc/'include'/f)==h
for rel,entry in m['sources'].items():
 base=r/('build/formal-pip-controller' if 'PictureInPicture' in rel else 'build/vout-shadow')/rel;assert sha(base)==entry['baseSHA256'];dest=out/rel;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(base.read_bytes())
subprocess.run(['patch','--batch','--forward','-p1','-i',str(patch)],cwd=out,check=True,timeout=10)
for rel,entry in m['sources'].items():assert sha(out/rel)==entry['patchedSHA256']
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip();build=a.vlc/'build-iphoneos-arm64/build';base=['xcrun','--sdk','iphoneos','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-DHAVE_CONFIG_H','-DORVEX_FORMAL_PIP_OBSERVER=1','-DORVEX_FORMAL_VOUT_SHADOW=0','-DORVEX_VISIBLE_FIXTURE_TEST=0','-DORVEX_CONTINUOUS_SYNTHETIC_FIXTURE=0','-D_INTL_REDIRECT_MACROS']
for path in [build,build/'include',a.vlc/'include',a.vlc/'modules',a.vlc/'modules/video_output/apple',r/'prototypes/modern-rn-adapter',d,r/'prototypes/modern-compositor',a.vlc/'contrib/arm64-iphoneos27.2/include',a.vlc/'modules/codec',a.vlc/'compat/stdbit']:base+=['-I',str(path)]
commands=[]
objects=[]
for rel in m['sources']:
 stem='pictureinpicturecontroller' if 'PictureInPicture' in rel else 'samplebufferdisplay'
 prefix=base+['-DMODULE_NAME=video_output_apple_lib'+stem,'-DMODULE_STRING="'+stem+'"']
 for gate in [0,1]:
  cmd=prefix+['-DORVEX_STOCK_FRAME_EVIDENCE='+str(gate),'-fsyntax-only',str(out/rel)];commands.append(cmd)
  with (out/(stem+'-gate'+str(gate)+'.log')).open('w') as log:subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=45)
 obj=out/(stem+'.o');objects.append(obj)
 cmd=prefix+['-DORVEX_STOCK_FRAME_EVIDENCE=1','-fvisibility=hidden','-O2','-g','-c',str(out/rel),'-o',str(obj)];commands.append(cmd)
 with (out/(stem+'-object.log')).open('w') as log:subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=45)
negativeGates=[]
for badFlag in ['ORVEX_FORMAL_VOUT_SHADOW','ORVEX_FORMAL_PIP_OBSERVER']:
 bad=prefix+['-DORVEX_STOCK_FRAME_EVIDENCE=1','-U'+badFlag,'-D'+badFlag+'='+('1' if 'SHADOW' in badFlag else '0'),'-fsyntax-only',str(out/rel)]
 run=subprocess.run(bad,capture_output=True,text=True,timeout=45)
 assert run.returncode!=0 and 'Stock evidence requires formal observer' in run.stderr
 negativeGates.append(badFlag)
symbols=subprocess.check_output(['nm',str(objects[1])],text=True);assert 'OrvexVoutShadowAdapter' not in symbols and 'OrvexFixedCompositor' not in symbols,'Stock route accidentally composes'
receipt={'negativeGates':negativeGates,'commands':commands,'objects':{p.name:sha(p) for p in objects},'sources':{rel:sha(out/rel) for rel in m['sources']},'helpers':{f:sha(d/f) for f in ['OrvexStockEvidenceToken.inc','OrvexStockFramePredicate.h']},'sharedHeaderSHA256':sha(r/'prototypes/modern-rn-adapter/OrvexPiPAVKitEvents.h'),'manifestSHA256':sha(d/'stock-evidence-manifest.json'),'linked':False,'appBuilt':False,'controlledPackageTouched':False};(out/'compile-receipt.json').write_text(json.dumps(receipt,indent=2));print('PASS actual controller+sample renderer gate0/1 and 2 stock objects; no shadow compositor/link/package')
