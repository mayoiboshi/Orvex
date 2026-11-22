#!/usr/bin/env python3
"""Host-only synthetic pixels/throughput; no app, engine, network, or devices."""
import pathlib,subprocess,json,hashlib
r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/fixed-compositor';out.mkdir(parents=True,exist_ok=True)
files=[r/'prototypes/modern-compositor/OrvexFixedCompositor.mm',r/'prototypes/modern-compositor/CompositorHost.mm']
cmd=['xcrun','clang++','-std=c++17','-fobjc-arc','-O2','-Wall','-Wextra','-Werror','-framework','Foundation','-framework','CoreGraphics','-framework','CoreImage','-framework','CoreVideo','-framework','CoreMedia','-framework','Metal','-framework','QuartzCore',*[str(p) for p in files],'-o',str(out/'host')]
subprocess.run(cmd,check=True,timeout=60)
with (out/'stderr.log').open('w') as error:
 result=subprocess.run([str(out/'host')],stdout=subprocess.PIPE,stderr=error,text=True,timeout=90)
if result.returncode:print((out/'stderr.log').read_text());raise SystemExit(result.returncode)
evidence=json.loads(result.stdout);evidence['sourceSHA256']={str(p.relative_to(r)):hashlib.sha256(p.read_bytes()).hexdigest() for p in files};(out/'results.json').write_text(json.dumps(evidence,indent=2));print(json.dumps(evidence,indent=2))
