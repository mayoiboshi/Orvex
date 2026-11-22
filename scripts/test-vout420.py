#!/usr/bin/env python3
import argparse,pathlib,subprocess,hashlib,json
p=argparse.ArgumentParser();p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args();r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/vout-shadow';out.mkdir(parents=True,exist_ok=True)
m=json.loads((r/'prototypes/modern-rn-adapter/renderer/shadow-manifest.json').read_text())
for f,h in m['vlcHeadersSHA256'].items():assert hashlib.sha256((a.vlc/'include'/f).read_bytes()).hexdigest()==h
files=[r/'prototypes/modern-compositor'/f for f in ['OrvexFixedCompositor.mm','OrvexEffective709Bridge.mm','OrvexVoutShadowAdapter.mm','Vout420Host.mm']]
cmd=['xcrun','clang++','-std=c++17','-Drestrict=__restrict','-fobjc-arc','-O2','-Wall','-Wextra','-Werror','-I'+str(a.vlc/'include'),'-I'+str(a.vlc/'build-iphoneos-arm64/build/include')]
for f in ['Foundation','CoreGraphics','CoreImage','CoreVideo','CoreMedia','Metal','QuartzCore']:cmd+=['-framework',f]
cmd += [*[str(f) for f in files],'-o',str(out/'host420')];subprocess.run(cmd,check=True,timeout=45)
run=subprocess.run([str(out/'host420')],capture_output=True,text=True,timeout=60);print(run.stdout);print(run.stderr);run.check_returncode();(out/'host420-receipt.json').write_text(json.dumps({'stdout':run.stdout,'stderr':run.stderr,'sourceSHA256':{str(f.relative_to(r)):hashlib.sha256(f.read_bytes()).hexdigest() for f in files},'evidence':'VLC-effective Rec.709, not source declared','engineLinked':False,'appLinked':False,'device':False},indent=2))
