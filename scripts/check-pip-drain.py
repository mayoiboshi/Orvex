#!/usr/bin/env python3
"""Pinned 0005 -> disabled 0007; exact inherited flags, object only."""
import pathlib,hashlib,json,subprocess
r=pathlib.Path(__file__).resolve().parents[1];d=r/'prototypes/modern-rn-adapter/renderer';out=r/'build/pip-drain';out.mkdir(exist_ok=True,parents=True)
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();m=json.loads((d/'drain-manifest.json').read_text());rel=pathlib.Path(m['source']);base=r/'build/stock-evidence'/rel;assert sha(base)==m['baseSHA256'];assert sha(d/'0007-formal-pip-drain.patch')==m['patchSHA256']
for f,h in m['helpers'].items():assert sha(r/f)==h
p=out/rel;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(base.read_bytes());subprocess.run(['patch','--batch','-p1','-i',str(d/'0007-formal-pip-drain.patch')],cwd=out,check=True,timeout=10);assert sha(p)==m['patchedSHA256']
receipt=json.loads((r/'build/stock-evidence/compile-receipt.json').read_text());c=next(c for c in receipt['commands'] if '-c' in c and c[-1].endswith('pictureinpicturecontroller.o'));prefix=c[:c.index('-c')];commands=[]
for gate in [0,1]:
 a=prefix+['-DORVEX_FORMAL_PIP_DRAIN='+str(gate),'-fsyntax-only',str(p)];commands.append(a)
 with (out/f'gate{gate}.log').open('w') as log:subprocess.run(a,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=45)
a=prefix+['-DORVEX_FORMAL_PIP_DRAIN=1','-c',str(p),'-o',str(out/'controller.o')];commands.append(a)
with (out/'object.log').open('w') as log:subprocess.run(a,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=45)
(out/'compile-receipt.json').write_text(json.dumps(dict(commands=commands,sourceSHA256=sha(p),objectSHA256=sha(out/'controller.o'),manifestSHA256=sha(d/'drain-manifest.json'),linked=False),indent=2));print('PASS drain controller gate0/1 syntax + actual arm64 object; no link')
