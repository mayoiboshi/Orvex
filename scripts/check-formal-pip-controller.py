#!/usr/bin/env python3
"""Replay formal controller patch in ignored output; SDK syntax only, gate0/1.
Requires the exact existing configured P0 source; never alters or builds it.
"""
import argparse,hashlib,json,pathlib,subprocess
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--vlc',type=pathlib.Path,required=True)
a=p.parse_args(); root=pathlib.Path(__file__).resolve().parents[1]
d=root/'prototypes/modern-rn-adapter/renderer'; manifest=json.loads((d/'manifest.json').read_text())
patch=d/'0001-formal-avkit-observer.patch'; source=a.vlc/manifest['sourceFile']
for path,sha in [(patch,manifest['patchSHA256']),(source,manifest['sourceSHA256'])]:
    if hashlib.sha256(path.read_bytes()).hexdigest()!=sha: raise SystemExit('Unreviewed input: '+str(path))
out=root/'build/formal-pip-controller'; dest=out/manifest['sourceFile']
dest.parent.mkdir(parents=True,exist_ok=True); dest.write_bytes(source.read_bytes())
subprocess.run(['patch','--batch','--forward','-p1','-i',str(patch)],cwd=out,check=True)
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
build=a.vlc/'build-iphoneos-arm64/build'
base=['xcrun','--sdk','iphoneos','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-fsyntax-only','-DHAVE_CONFIG_H','-DMODULE_STRING="pip"','-DMODULE_NAME=pip','-DORVEX_CONTINUOUS_SYNTHETIC_FIXTURE=0','-DORVEX_VISIBLE_FIXTURE_TEST=0']
for path in [build,build/'include',a.vlc/'include',a.vlc/'modules',a.vlc/'modules/video_output/apple',root/'prototypes/modern-rn-adapter']:
    base+=['-I',str(path)]
sources=[dest]
sm=json.loads((d/'sample-manifest.json').read_text());sp=d/'0002-formal-layer-lifetime.patch';ss=a.vlc/sm['sourceFile']
for path,sha in [(sp,sm['patchSHA256']),(ss,sm['sourceSHA256'])]:
    if hashlib.sha256(path.read_bytes()).hexdigest()!=sha:raise SystemExit('Unreviewed sample input')
sd=out/sm['sourceFile'];sd.parent.mkdir(parents=True,exist_ok=True);sd.write_bytes(ss.read_bytes())
subprocess.run(['patch','--batch','--forward','-p1','-i',str(sp)],cwd=out,check=True);sources.append(sd)
base+=['-I',str(a.vlc/'contrib/arm64-iphoneos27.2/include'),'-I',str(a.vlc/'modules/codec'),'-I',str(a.vlc/'compat/stdbit')]
for gate in [0,1]:
    for source in sources:subprocess.run(base+['-DORVEX_FORMAL_PIP_OBSERVER='+str(gate),str(source)],check=True)
print('PASS actual patched controller + samplebuffer Apple SDK syntax, formal gate 0/1; no object/framework/App build')
