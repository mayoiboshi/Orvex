#!/usr/bin/env python3
"""Replay 0018 against fixed B9 objects and run a focused host, without full app build."""
import argparse,hashlib,json,pathlib,subprocess
pa=argparse.ArgumentParser();pa.add_argument('--compile',action='store_true');args=pa.parse_args()
r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/ass-pool-pressure'
base=r/'prototypes/modern-compositor'; d=base/'pool-pressure';patch=d/'0018-ass-pool-pressure.patch';mani=d/'manifest.json'
trace=r/'build/ass-fixture-trace';startup=r/'build/ass-startup-gate';left=r/'build/ass-chroma-left-pair';mux=r/'build/ass-mux-timeline'
ss={'modules/video_output/apple/VLCSampleBufferDisplay.m':trace,'witness/OrvexASSWitness.mm':mux,'publisher/OrvexComposedPublisher.mm':startup,'OrvexVoutShadowAdapter.h':left,'OrvexVoutShadowAdapter.mm':left}
m=json.loads(mani.read_text()); sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(patch)==m['patchSHA256']
for n,b in ss.items():
 src=b/n;assert sha(src)==m['base'][n];dst=out/n;dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(src.read_bytes())
subprocess.run(['patch','--batch','--fuzz=0','-p1','-i',str(patch)],cwd=out,check=True)
for n,h in m['patched'].items():assert sha(out/n)==h
renderer,witness,publisher,_,adapter=ss
rd=(out/renderer).read_text()
assert rd.count('&& !composedSoftSkip')==3 and rd.count('composedSoftSkip=')==2
assert 'status==OrvexComposePoolBusy' in rd
assert 'poolSource:NULL' in (out/adapter).read_text()
print('PASS pinned B9 source replay and pressure source/terminal branch contracts')
if not args.compile:raise SystemExit(0)
def rec(d):return json.loads((d/'receipt.json').read_text())
cmds=[]
for n,d0,o,command in (
 (renderer,trace,'samplebufferdisplay-ass.o',next(c for c in rec(trace)['commands'] if str(trace/renderer) in c)),
 (witness,mux,'OrvexASSWitness.o',rec(mux)['command']),
 (publisher,startup,'OrvexComposedPublisher.o',next(c for c in rec(startup)['commands'] if str(startup/publisher) in c)),
 (adapter,left,'OrvexVoutShadowAdapter.o',next(c for c in rec(left)['commands'] if str(left/adapter) in c))):
 cmd=[str(out/n) if a==str(d0/n) else a for a in command];cmd[cmd.index('-o')+1]=str(out/o)
 cmd[cmd.index('-fobjc-arc')+1:cmd.index('-fobjc-arc')+1]=['-I'+str(out)]
 cmd+=['-I'+str(d)]
 on=cmd+['-DORVEX_ASS_POOL_PRESSURE=1'];run=subprocess.run(on,capture_output=True,text=True,timeout=90)
 (out/(o+'.log')).write_text(run.stdout+run.stderr)
 if run.returncode: print(run.stderr);run.check_returncode()
 off=[a for a in cmd if a!='-c'];i=off.index('-o');del off[i:i+2]
 subprocess.run(off+['-DORVEX_ASS_POOL_PRESSURE=0','-fsyntax-only'],check=True,capture_output=True,timeout=90)
 cmds.append(on)
hostInput=d/'PressureHost.inc'
hostSource=out/'host.mm';hostSource.write_text((mux/'host.mm').read_text().split('int main()')[0]+hostInput.read_text())
hostCmd=rec(mux)['hostCommand'];hostCmd=[str(hostSource) if a==str(mux/'host.mm') else str(out/witness) if a==str(mux/witness) else str(out/publisher) if a==str(startup/publisher) else str(out/'host') if a==str(mux/'host') else a for a in hostCmd]
hostCmd+=['-I'+str(d),'-DORVEX_ASS_POOL_PRESSURE=1']
subprocess.run(hostCmd,check=True,timeout=90)
run=subprocess.run([str(out/'host')],text=True,capture_output=True,timeout=20);print(run.stdout+run.stderr,end='');run.check_returncode()
files=[patch,mani,*d.glob('*.h'),hostInput,hostSource,*[out/n for n in ss],*[b/'receipt.json' for b in (trace,mux,startup,left)],pathlib.Path(__file__)]
(out/'receipt.json').write_text(json.dumps({'result':run.stdout,'commands':cmds,'hostCommand':hostCmd,'hashes':{str(p.relative_to(r)):sha(p) for p in files},'objects':{p.name:sha(p) for p in out.glob('*.o')},'appBuilt':False,'installed':False},indent=2)+'\n')
