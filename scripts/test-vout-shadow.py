#!/usr/bin/env python3
"""Compile/run actual adapter against exact local VLC headers, no VLC engine."""
import argparse,pathlib,subprocess,hashlib,json
p=argparse.ArgumentParser();p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args();r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/vout-shadow';out.mkdir(parents=True,exist_ok=True)
manifest=json.loads((r/'prototypes/modern-rn-adapter/renderer/shadow-manifest.json').read_text())
for f,h in manifest['vlcHeadersSHA256'].items():assert hashlib.sha256((a.vlc/'include'/f).read_bytes()).hexdigest()==h,'Unreviewed VLC header: '+f
files=[r/'prototypes/modern-compositor'/f for f in ['OrvexFixedCompositor.mm','OrvexEffective709Bridge.mm','OrvexVoutShadowAdapter.mm','VoutShadowHost.mm']]
cmd=['xcrun','clang++','-std=c++17','-Drestrict=__restrict','-fobjc-arc','-O2','-Wall','-Wextra','-Werror','-I'+str(a.vlc/'include'),'-I'+str(a.vlc/'build-iphoneos-arm64/build/include')]
for framework in ['Foundation','CoreGraphics','CoreImage','CoreVideo','CoreMedia','Metal','QuartzCore']:cmd+=['-framework',framework]
cmd += [*[str(f) for f in files],'-o',str(out/'host')];subprocess.run(cmd,check=True,timeout=45)
run=subprocess.run([str(out/'host')],capture_output=True,text=True,timeout=45);print(run.stdout);print(run.stderr);run.check_returncode()
receipt={'command':cmd,'stdout':run.stdout,'stderr':run.stderr,'sourceSHA256':{str(f.relative_to(r)):hashlib.sha256(f.read_bytes()).hexdigest() for f in files},'headersSHA256':{f:hashlib.sha256((a.vlc/'include'/f).read_bytes()).hexdigest() for f in ['vlc_es.h','vlc_picture.h','vlc_subpicture.h','vlc_vout_display.h']},'engineLinked':False,'device':False};(out/'host-receipt.json').write_text(json.dumps(receipt,indent=2))
