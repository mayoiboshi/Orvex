#!/usr/bin/env python3
import argparse,pathlib,json,hashlib,subprocess
p=argparse.ArgumentParser();p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args();r=pathlib.Path(__file__).resolve().parents[1];d=r/'prototypes/modern-compositor/publisher';owned=r/'prototypes/modern-compositor/owned-publication';adapter=r/'prototypes/modern-rn-adapter';out=r/'build/composed-publisher';out.mkdir(parents=True,exist_ok=True);sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();m=json.loads((d/'manifest.json').read_text());rel='modules/video_output/apple/VLCSampleBufferDisplay.m';base=r/'build/owned-composition'/rel;assert sha(base)==m['baseSHA256'];assert sha(d/'0008-composed-publisher.patch')==m['patchSHA256'];s=out/rel;s.parent.mkdir(parents=True,exist_ok=True);s.write_bytes(base.read_bytes());subprocess.run(['patch','--batch','-p1','-i',str(d/'0008-composed-publisher.patch')],cwd=out,check=True);assert sha(s)==m['patchedSHA256']
for f,h in m['inputSHA256'].items():assert sha(r/f)==h
for f,h in m['vlcHeadersSHA256'].items():assert sha(a.vlc/'include'/f)==h
old=json.loads((r/'build/stock-evidence/compile-receipt.json').read_text());cmd=next(c for c in old['commands'] if '-fsyntax-only' in c and 'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c)
cmd=cmd[:-1]+['-I'+str(d),'-I'+str(owned),'-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=1','-DORVEX_OWNED_COMPOSITION_PREPARATION=1',str(s)]
for gate in [0,1]:
 run=subprocess.run(cmd[:-1]+['-DORVEX_COMPOSED_PUBLISHER='+str(gate),cmd[-1]],capture_output=True,text=True);(out/('renderer-gate'+str(gate)+'.log')).write_text(run.stdout+run.stderr);run.check_returncode()
objCmd=[x for x in cmd if x!='-fsyntax-only'];objCmd=objCmd[:-1]+['-DORVEX_COMPOSED_PUBLISHER=1','-fvisibility=hidden','-O2','-g','-c',objCmd[-1],'-o',str(out/'samplebufferdisplay-publisher.o')]
run=subprocess.run(objCmd,capture_output=True,text=True);(out/'renderer-object.log').write_text(run.stdout+run.stderr);run.check_returncode()
bad=cmd[:-1]+['-DORVEX_COMPOSED_PUBLISHER=1','-UORVEX_OWNED_COMPOSITION_PREPARATION','-DORVEX_OWNED_COMPOSITION_PREPARATION=0',cmd[-1]]
run=subprocess.run(bad,capture_output=True,text=True);assert run.returncode and 'Composed publisher requires owned preparation' in run.stderr
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip();arm=['xcrun','clang++','-std=c++17','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-Wall','-Wextra','-Werror','-Wno-deprecated-declarations','-I'+str(owned),'-I'+str(adapter)]
for source in [d/'OrvexComposedPublisher.mm',owned/'OrvexOwnedComposition.mm']:subprocess.run(arm+['-c',str(source),'-o',str(out/(source.stem+'.o'))],check=True)
def extract(src,anchor):
 start=src.index(anchor);i=src.index('{',start)+1;depth=1
 while depth:
  if src[i]=='{':depth+=1
  elif src[i]=='}':depth-=1
  i+=1
 return src[start:i]
ppCmd=[x for x in cmd if x!='-fsyntax-only'];ppCmd=ppCmd[:-1]+['-DORVEX_COMPOSED_PUBLISHER=1','-E',ppCmd[-1]]
pp=subprocess.check_output(ppCmd,text=True);(out/'renderer-ios-preprocessed.m').write_text(pp)
impl=pp.split('@implementation VLCSampleBufferDisplay\n',1)[1].split('@end',1)[0]
init=extract(impl,'- (instancetype)initWithVoutDisplay:')
assert init.count('_orvexCompositionContext=@{')==1
assert pp.count('_orvexCompositionContext=@{')==1
assert init.index('_orvexCompositionContext=@{')<init.index('_pipcontroller = CreatePipController')
source=s.read_text();f=(r/'prototypes/modern-compositor/Vout420Host.mm').read_text();fixtures='\n'.join(extract(f,x) for x in ['static void par(', 'static CMSampleBufferRef sample(', 'static video_format_t fmt(', 'static void pixel(', 'static BOOL same(']);host=(d/'PublisherHost.template.mm').read_text().replace('// FIXTURES',fixtures).replace('// ACTUAL_OWNS',extract(source,'- (BOOL)orvexOwnsComposedPublisher:')).replace('// ACTUAL_RENDER_SUBPICTURE',extract(source,'static void RenderSubpicture('))
for name,mark in [('PREPARE','PREPARE'),('SUBMIT','SUBMIT'),('CONTEXT','CONTEXT')]:host=host.replace('// ACTUAL_'+name,source.split('// ORVEX_PUBLISHER_'+mark+'_BEGIN')[1].split('// ORVEX_PUBLISHER_'+mark+'_END')[0])
(out/'host.mm').write_text(host)
cmd=['xcrun','clang++','-std=c++17','-Drestrict=__restrict','-DORVEX_PIP_HOST_TEST=1','-DORVEX_PUBLISHER_HOST=1','-fobjc-arc','-O2','-Wall','-Wextra','-Werror']
for inc in [d,owned,adapter,adapter/'renderer',r/'prototypes/modern-compositor',a.vlc/'include',a.vlc/'build-iphoneos-arm64/build/include']:cmd+=['-I'+str(inc)]
cmd += [str(out/'host.mm'),str(d/'OrvexComposedPublisher.mm'),str(owned/'OrvexOwnedComposition.mm')]
for f in ['OrvexVoutShadowAdapter.mm','OrvexEffective709Bridge.mm','OrvexFixedCompositor.mm']:cmd+=[str(r/'prototypes/modern-compositor'/f)]
for f in ['Foundation','CoreFoundation','CoreMedia','CoreVideo','CoreGraphics','CoreImage','Metal']:cmd+=['-framework',f]
cmd+=['-o',str(out/'host')];subprocess.run(cmd,check=True);run=subprocess.run([str(out/'host')],capture_output=True,text=True);print(run.stdout+run.stderr);run.check_returncode()
fs=list(d.glob('*'))+[r/f for f in m['inputSHA256']]+[owned/'OrvexOwnedComposition.h',owned/'OrvexOwnedComposition.mm',adapter/'OrvexPiPDrainCompletion.h',adapter/'renderer/OrvexPiPDrainBinding.inc',r/'scripts/test-composed-publisher.py',s]
(out/'receipt.json').write_text(json.dumps({'result':run.stdout+run.stderr,'hashes':{str(f.relative_to(r)):sha(f) for f in fs},'objects':{f.name:sha(f) for f in out.glob('*.o')},'fakeAVKit':True,'actualSplice':True,'iosReachableContextAssignment':True,'appBuilt':False,'device':False},indent=2))
