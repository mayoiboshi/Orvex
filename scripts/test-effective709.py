#!/usr/bin/env python3
import pathlib,subprocess,json,hashlib
r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/effective709';out.mkdir(parents=True,exist_ok=True);files=[r/'prototypes/modern-compositor'/f for f in ['OrvexEffective709Bridge.mm','OrvexFixedCompositor.mm','Effective709Host.mm']]
cmd=['xcrun','clang++','-std=c++17','-fobjc-arc','-O2','-Wall','-Wextra','-Werror']
for f in ['Foundation','CoreGraphics','CoreImage','CoreVideo','CoreMedia','Metal','QuartzCore']:cmd+=['-framework',f]
cmd += [*[str(f) for f in files],'-o',str(out/'host')];subprocess.run(cmd,check=True,timeout=45)
run=subprocess.run([str(out/'host')],capture_output=True,text=True,timeout=60);(out/'stderr.log').write_text(run.stderr)
if run.returncode:print(run.stderr);raise SystemExit(run.returncode)
result=json.loads(run.stdout);result['sourceSHA256']={str(f.relative_to(r)):hashlib.sha256(f.read_bytes()).hexdigest() for f in files};(out/'results.json').write_text(json.dumps(result,indent=2));print(json.dumps({'assertions':result['assertions'],'maxErrors':[x['maxRGBError'] for x in result['results']]},indent=2))
