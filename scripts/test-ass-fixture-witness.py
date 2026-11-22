#!/usr/bin/env python3
import pathlib,json,hashlib,subprocess
r=pathlib.Path(__file__).resolve().parents[1];out=r/'build/ass-witness';d=r/'prototypes/modern-compositor/witness';pub=out/'publisher';owned=r/'prototypes/modern-compositor/owned-publication';fallback=r/'prototypes/modern-compositor/fallback';adapter=r/'prototypes/modern-rn-adapter';sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();m=json.loads((d/'manifest.json').read_text());assert sha(d/'0011-ass-fixture-witness.patch')==m['patchSHA256']
for name,h in m['base'].items():
 base=r/'build/visual-fallback'/name if name.startswith('modules/') else r/'prototypes/modern-compositor'/name
 assert sha(base)==h;p=out/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(base.read_bytes())
subprocess.run(['patch','--batch','-p1','-i',str(d/'0011-ass-fixture-witness.patch')],cwd=out,check=True)
for name,h in m['patched'].items():assert sha(out/name)==h
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip();inc=['-I'+str(x) for x in [pub,d,owned,fallback,adapter]]
arm=['xcrun','clang++','-std=c++17','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-O2','-fvisibility=hidden','-g','-Wall','-Wextra','-Werror','-Wno-deprecated-declarations','-DORVEX_ASS_FIXTURE_WITNESS=1']+inc
commands=[]
for s in [d/'OrvexASSWitness.mm',pub/'OrvexComposedPublisher.mm']:
 commands.append(arm+['-c',str(s),'-o',str(out/(s.stem+'.o'))])
 p=subprocess.run(arm+['-c',str(s),'-o',str(out/(s.stem+'.o'))],capture_output=True,text=True);(out/(s.stem+'.log')).write_text(p.stderr);print(p.stderr);p.check_returncode()
old=json.loads((r/'build/stock-evidence/compile-receipt.json').read_text());cmd=next(c for c in old['commands'] if '-fsyntax-only' in c and 'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c);cmd=cmd[:-1]+inc+['-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=1','-DORVEX_OWNED_COMPOSITION_PREPARATION=1','-DORVEX_COMPOSED_PUBLISHER=1','-DORVEX_VISUAL_FALLBACK=1','-DORVEX_ASS_FIXTURE_WITNESS=1',str(out/'modules/video_output/apple/VLCSampleBufferDisplay.m')];p=subprocess.run(cmd,capture_output=True,text=True);(out/'renderer-syntax.log').write_text(p.stderr);print(p.stderr);p.check_returncode();(out/'syntax-command.json').write_text(json.dumps(cmd))
for gate in [0]:
 run=subprocess.run(cmd[:-1]+['-UORVEX_ASS_FIXTURE_WITNESS','-DORVEX_ASS_FIXTURE_WITNESS='+str(gate),cmd[-1]],capture_output=True,text=True);(out/'renderer-gate0.log').write_text(run.stderr);run.check_returncode()
bad=subprocess.run(cmd[:-1]+['-UORVEX_VISUAL_FALLBACK','-DORVEX_VISUAL_FALLBACK=0',cmd[-1]],capture_output=True,text=True);assert bad.returncode and 'ASS fixture witness requires composed publisher and one-way fallback' in bad.stderr
obj=[x for x in cmd if x!='-fsyntax-only'];commands.append(obj[:-1]+['-O2','-fvisibility=hidden','-g','-c',obj[-1],'-o',str(out/'samplebufferdisplay-ass.o')]);subprocess.run(commands[-1],check=True)
source=(out/'modules/video_output/apple/VLCSampleBufferDisplay.m').read_text()
pp=subprocess.check_output(obj[:-1]+['-E',obj[-1]],text=True);(out/'renderer-ios-preprocessed.m').write_text(pp)
impl=pp.split('@implementation VLCSampleBufferDisplay\n',1)[1].split('@end',1)[0]
assert impl.count('_orvexASSContext=fixtureContext')==1
assert impl.index('- (instancetype)initWithVoutDisplay:')<impl.index('_orvexASSContext=fixtureContext')<impl.index('- (void)preparePictureInPicture')
context=source.split('// ORVEX_PUBLISHER_CONTEXT_BEGIN')[1].split('// ORVEX_PUBLISHER_CONTEXT_END')[0]
context=context.replace('var_InheritAddress(vd,"drawable-nsobject")','(__bridge void*)provided')
preroll=source.split('// Only pre-first-output forced preroll')[1].split('#endif',1)[0]
preroll=preroll[preroll.index('    if(composedIntent'):]
host=(d/'WitnessHost.mm').read_text().replace('// ACTUAL_CONTEXT',context).replace('// ACTUAL_PREROLL',preroll)
(out/'host.mm').write_text(host)
cmd=['xcrun','clang++','-std=c++17','-fobjc-arc','-O2','-Wall','-Wextra','-Werror','-Wno-incomplete-implementation','-DORVEX_PIP_HOST_TEST=1','-DORVEX_PUBLISHER_HOST=1','-DORVEX_FALLBACK_HOST=1','-DORVEX_ASS_FIXTURE_WITNESS=1']+inc+['-I'+str(adapter/'renderer')]+[str(x) for x in [out/'host.mm',d/'OrvexASSWitness.mm',pub/'OrvexComposedPublisher.mm',owned/'OrvexOwnedComposition.mm']]
for f in ['Foundation','CoreFoundation','CoreMedia','CoreVideo','CoreGraphics']:cmd+=['-framework',f]
cmd+=['-o',str(out/'host')];subprocess.run(cmd,check=True);run=subprocess.run([str(out/'host')],capture_output=True,text=True);print(run.stdout+run.stderr);run.check_returncode()
fs=list(d.glob('*'))+[r/'scripts/test-ass-fixture-witness.py',owned/'OrvexOwnedComposition.h',owned/'OrvexOwnedComposition.mm',fallback/'FallbackFakeAV.h',adapter/'OrvexPiPAVKitEvents.h',adapter/'OrvexPiPDrainCompletion.h',adapter/'renderer/OrvexPiPDrainBinding.inc']+[out/n for n in m['patched']]
(out/'receipt.json').write_text(json.dumps({'result':run.stdout+run.stderr,'hashes':{str(f.relative_to(r)):sha(f) for f in fs},'objects':{f.name:sha(f) for f in out.glob('*.o')},'compileCommands':commands,'appBuilt':False,'syntheticOnly':True},indent=2))
