#!/usr/bin/env python3
"""Offline exact renderer replay and four isolated iOS objects; no link or app."""
import pathlib,hashlib,json,subprocess,argparse,shutil
p=argparse.ArgumentParser();p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args()
r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/vout-shadow';out.mkdir(parents=True,exist_ok=True)
assert shutil.disk_usage(r).free>35*1024**3,'Disk floor'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();d=r/'prototypes/modern-rn-adapter/renderer';m=json.loads((d/'shadow-manifest.json').read_text());patch=d/'0003-formal-vout-shadow.patch';base=r/'build/formal-pip-controller'/m['sourceFile']
for f,h in m['vlcHeadersSHA256'].items():assert sha(a.vlc/'include'/f)==h,'Unreviewed VLC header: '+f
assert sha(base)==m['basePatchedSourceSHA256'] and sha(patch)==m['patchSHA256'],'Unreviewed replay input'
dest=out/m['sourceFile'];dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(base.read_bytes());subprocess.run(['patch','--batch','--forward','-p1','-i',str(patch)],cwd=out,check=True,timeout=10);assert sha(dest)==m['patchedSourceSHA256']
extra=json.loads((d/'effective709-shadow-manifest.json').read_text());extraPatch=d/'0004-effective709-shadow.patch'
assert sha(dest)==extra['basePatchedSourceSHA256'] and sha(extraPatch)==extra['patchSHA256'],'Unreviewed 420v splice input'
subprocess.run(['patch','--batch','--forward','-p1','-i',str(extraPatch)],cwd=out,check=True,timeout=10);assert sha(dest)==extra['patchedSourceSHA256']
source=dest.read_text();assert source.count('const BOOL orvexDirectCVPX = sys->converter == NULL;')==1
assert source.index('const BOOL orvexDirectCVPX')<source.index('picture_t *dst = pic;')<source.index('picture_Release(dst);')<source.index('directCVPX:orvexDirectCVPX status:&status]')
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip();build=a.vlc/'build-iphoneos-arm64/build'
basecmd=['xcrun','--sdk','iphoneos','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-DHAVE_CONFIG_H','-DORVEX_VISIBLE_FIXTURE_TEST=0','-DORVEX_CONTINUOUS_SYNTHETIC_FIXTURE=0','-DORVEX_FORMAL_PIP_OBSERVER=1','-DMODULE_NAME=video_output_apple_libsamplebufferdisplay','-DMODULE_STRING="samplebufferdisplay"','-D_INTL_REDIRECT_MACROS']
for path in [build,build/'include',a.vlc/'include',a.vlc/'modules',a.vlc/'modules/video_output/apple',r/'prototypes/modern-rn-adapter',r/'prototypes/modern-compositor',a.vlc/'contrib/arm64-iphoneos27.2/include',a.vlc/'modules/codec',a.vlc/'compat/stdbit']:basecmd+=['-I',str(path)]
commands=[]
for gate in [0,1]:
 cmd=basecmd+['-DORVEX_FORMAL_VOUT_SHADOW='+str(gate),'-fsyntax-only',str(dest)];commands.append(cmd)
 with (out/('renderer-gate'+str(gate)+'.log')).open('w') as log:subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=45)
cmd=basecmd+['-DORVEX_FORMAL_VOUT_SHADOW=1','-O2','-c',str(dest),'-o',str(out/'renderer.o')];commands.append(cmd)
with (out/'renderer-object.log').open('w') as log:subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=45)
for name in ['OrvexFixedCompositor','OrvexEffective709Bridge','OrvexVoutShadowAdapter']:
 cmd=['xcrun','--sdk','iphoneos','clang++','-std=c++17','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-Drestrict=__restrict','-O2','-c','-I'+str(a.vlc/'include'),'-I'+str(build/'include'),str(r/'prototypes/modern-compositor'/(name+'.mm')),'-o',str(out/(name+'.o'))];commands.append(cmd);subprocess.run(cmd,check=True,timeout=30)
symbols=subprocess.check_output(['nm',str(out/'renderer.o')],text=True);assert '_OBJC_CLASS_$_OrvexVoutShadowAdapter' in symbols,'Renderer does not consume adapter'
adapterSymbols=subprocess.check_output(['nm',str(out/'OrvexVoutShadowAdapter.o')],text=True);assert '_OBJC_CLASS_$_OrvexEffective709Bridge' in adapterSymbols
receipt={'commands':commands,'objects':{p.name:sha(p) for p in out.glob('*.o')},'patchedRendererSHA256':sha(dest),'linked':False,'appRebuilt':False,'publishesComposite':False};(out/'compile-receipt.json').write_text(json.dumps(receipt,indent=2));print('PASS exact renderer gate0/1, consumed shadow adapter and 4 arm64 iOS objects; no link/package')
