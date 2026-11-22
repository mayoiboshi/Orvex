#!/usr/bin/env python3
import pathlib,json,hashlib,subprocess
r=pathlib.Path(__file__).resolve().parents[1];d=r/'prototypes/modern-compositor/startup-gate';out=r/'build/ass-startup-gate';old=r/'build/ass-first-failure';sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();m=json.loads((d/'manifest.json').read_text());assert sha(d/'0014-ass-startup-gate.patch')==m['patchSHA256']
for n,h in m['base'].items():
 p=old/n;assert sha(p)==h;q=out/n;q.parent.mkdir(parents=True,exist_ok=True);q.write_bytes(p.read_bytes())
(out/'publisher/OrvexComposedPublisher.h').write_bytes((old/'publisher/OrvexComposedPublisher.h').read_bytes())
subprocess.run(['patch','--batch','-p1','-i',str(d/'0014-ass-startup-gate.patch')],cwd=out,check=True)
for n,h in m['patched'].items():assert sha(out/n)==h
rec=json.loads((old/'receipt.json').read_text());commands=[]
for original in rec['commands']:
 if any('OrvexASSWitness.mm' in x for x in original):continue
 cmd=[x.replace(str(old/'publisher'),str(out/'publisher')).replace(str(old/'modules'),str(out/'modules')) for x in original]
 cmd[cmd.index('-o')+1]=str(out/pathlib.Path(cmd[cmd.index('-o')+1]).name);cmd+=['-I'+str(d),'-DORVEX_ASS_STARTUP_GATE=1'];commands.append(cmd)
 run=subprocess.run(cmd,capture_output=True,text=True);(out/(pathlib.Path(cmd[cmd.index('-o')+1]).stem+'.log')).write_text(run.stderr);run.check_returncode()
 zero=[x for x in cmd if x!='-c'];i=zero.index('-o');del zero[i:i+2];zero+=['-fsyntax-only','-UORVEX_ASS_STARTUP_GATE','-DORVEX_ASS_STARTUP_GATE=0'];subprocess.run(zero,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
source=(out/'modules/video_output/apple/VLCSampleBufferDisplay.m').read_text();prepare=source.split('// ORVEX_STARTUP_PREPARE_BEGIN')[1].split('// ORVEX_STARTUP_PREPARE_END')[0]
frame=source.split('// ORVEX_STARTUP_FRAME_BEGIN')[1].split('// ORVEX_STARTUP_FRAME_END')[0]
host=(d/'StartupHost.m').read_text().replace('// ACTUAL_PREPARE',prepare).replace('// ACTUAL_FRAME',frame);(out/'host.m').write_text(host)
cmd=['xcrun','clang','-fobjc-arc','-Wall','-Wextra','-Werror','-I'+str(d),'-framework','Foundation',str(out/'host.m'),'-o',str(out/'host')];subprocess.run(cmd,check=True);run=subprocess.run([str(out/'host')],capture_output=True,text=True);print(run.stdout+run.stderr);run.check_returncode()
files=list(d.glob('*'))+[r/'scripts/test-ass-startup-gate.py']+[out/n for n in m['patched']]+[out/'publisher/OrvexComposedPublisher.h']
(out/'receipt.json').write_text(json.dumps({'result':run.stdout+run.stderr,'hashes':{str(p.relative_to(r)):sha(p) for p in files},'commands':commands,'objects':{p.name:sha(p) for p in out.glob('*.o')},'priorReceiptSHA256':sha(old/'receipt.json'),'appBuilt':False},indent=2))
