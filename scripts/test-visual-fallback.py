#!/usr/bin/env python3
import argparse,pathlib,json,hashlib,subprocess
p=argparse.ArgumentParser();p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args();r=pathlib.Path(__file__).resolve().parents[1];d=r/'prototypes/modern-compositor/fallback';pub=r/'prototypes/modern-compositor/publisher';owned=r/'prototypes/modern-compositor/owned-publication';adapter=r/'prototypes/modern-rn-adapter';out=r/'build/visual-fallback';out.mkdir(parents=True,exist_ok=True);sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();m=json.loads((d/'manifest.json').read_text());rel='modules/video_output/apple/VLCSampleBufferDisplay.m';base=r/'build/composed-publisher'/rel;assert sha(base)==m['baseSHA256'];assert sha(d/'0010-one-way-visual-fallback.patch')==m['patchSHA256'];s=out/rel;s.parent.mkdir(parents=True,exist_ok=True);s.write_bytes(base.read_bytes());subprocess.run(['patch','--batch','-p1','-i',str(d/'0010-one-way-visual-fallback.patch')],cwd=out,check=True);assert sha(s)==m['patchedSHA256']
for f,h in m['inputSHA256'].items():assert sha(r/f)==h
for f,h in m['frozenVlcSHA256'].items():assert sha(a.vlc/f)==h
for f,h in m['vlcHeadersSHA256'].items():assert sha(a.vlc/'include'/f)==h
old=json.loads((r/'build/stock-evidence/compile-receipt.json').read_text());cmd=next(c for c in old['commands'] if '-fsyntax-only' in c and 'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c);cmd=cmd[:-1]+['-I'+str(d),'-I'+str(pub),'-I'+str(owned),'-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=1','-DORVEX_OWNED_COMPOSITION_PREPARATION=1','-DORVEX_COMPOSED_PUBLISHER=1',str(s)]
for gate in [0,1]:
 run=subprocess.run(cmd[:-1]+['-DORVEX_VISUAL_FALLBACK='+str(gate),cmd[-1]],capture_output=True,text=True);(out/('renderer-gate'+str(gate)+'.log')).write_text(run.stdout+run.stderr);run.check_returncode()
bad=cmd[:-1]+['-DORVEX_VISUAL_FALLBACK=1','-UORVEX_COMPOSED_PUBLISHER','-DORVEX_COMPOSED_PUBLISHER=0',cmd[-1]]
run=subprocess.run(bad,capture_output=True,text=True);assert run.returncode and 'Visual fallback requires the isolated composed publisher' in run.stderr
obj=[x for x in cmd if x!='-fsyntax-only'];run=subprocess.run(obj[:-1]+['-DORVEX_VISUAL_FALLBACK=1','-O2','-fvisibility=hidden','-g','-c',obj[-1],'-o',str(out/'samplebufferdisplay-fallback.o')],capture_output=True,text=True);(out/'renderer-object.log').write_text(run.stdout+run.stderr);run.check_returncode()
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip();arm=['xcrun','clang++','-std=c++17','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-Wall','-Wextra','-Werror','-Wno-deprecated-declarations','-I'+str(d),'-I'+str(pub),'-I'+str(owned),'-I'+str(adapter)]
for source in [d/'OrvexVisualFallback.mm',pub/'OrvexComposedPublisher.mm',owned/'OrvexOwnedComposition.mm']:subprocess.run(arm+['-c',str(source),'-o',str(out/(source.stem+'.o'))],check=True)
def extract(src,anchor):
 start=src.index(anchor);i=src.index('{',start)+1;depth=1
 while depth:
  if src[i]=='{':depth+=1
  elif src[i]=='}':depth-=1
  i+=1
 return src[start:i]
source=s.read_text();pp=subprocess.check_output(obj[:-1]+['-DORVEX_VISUAL_FALLBACK=1','-E',obj[-1]],text=True);(out/'renderer-ios-preprocessed.m').write_text(pp);impl=pp.split('@implementation VLCSampleBufferDisplay\n',1)[1].split('@end',1)[0];assert 'orvexCreateStockHostForFallback:' in impl;assert '_orvexFallback=fallback' in extract(impl,'- (void)prepareDisplay');assert 'offerSample:sampleBuffer' in extract(pp,'static void RenderPicture(')
clockStart='    vlc_tick_t now = vlc_tick_now();';clockEnd='    err = CMSampleBufferCreateReadyWithImageBuffer';assert source.split(clockStart)[1].split(clockEnd)[0]==base.read_text().split(clockStart)[1].split(clockEnd)[0]
f=(r/'prototypes/modern-compositor/Vout420Host.mm').read_text();fixtures='\n'.join(extract(f,x) for x in ['static void par(', 'static CMSampleBufferRef sample(', 'static video_format_t fmt(', 'static BOOL same(']);host=(d/'FallbackHost.template.mm').read_text().replace('// FIXTURES',fixtures)
for key,anchor in [('ACTUAL_CLOSE','- (void)close {\n#if ORVEX_VISUAL_FALLBACK'),('ACTUAL_OWNS','- (BOOL)orvexOwnsComposedPublisher:'),('ACTUAL_RENDER_SUBPICTURE','static void RenderSubpicture('),('ACTUAL_CREATE_HOST','- (OrvexStockVisualHost *)orvexCreateStockHostForFallback:'),('ACTUAL_OWNS_HOST','- (BOOL)orvexOwnsStockHost:')]:host=host.replace('// '+key+'\n',extract(source,anchor)+'\n')
core=(a.vlc/'src/video_output/video_output.c').read_text();stop=extract(core,'void vout_Stop(vout_thread_t *vout)');assert stop.index('vout_StopDisplay(vout)')<stop.index('vout_DisableWindow(sys)');assert 'vout_CloseWrapper' in extract(core,'static void vout_ReleaseDisplay(')
window=(a.vlc/'modules/video_output/apple/VLCVideoUIView.m').read_text()
for key,anchor in [('ACTUAL_WINDOW_ADD','- (void)didAddSubview:'),('ACTUAL_WINDOW_REMOVE','- (void)willRemoveSubview:'),('ACTUAL_WINDOW_ENABLE','- (void)enable\n'),('ACTUAL_WINDOW_DISABLE','- (void)disable\n'),('ACTUAL_DISABLE_WRAPPER','static void Disable(')]:host=host.replace('// '+key+'\n',extract(window,anchor)+'\n')
for name,mark in [('PREPARE','ORVEX_PUBLISHER_PREPARE'),('SUBMIT','ORVEX_PUBLISHER_SUBMIT'),('CONTEXT','ORVEX_PUBLISHER_CONTEXT'),('OFFER','ORVEX_FALLBACK_OFFER')]:host=host.replace('// ACTUAL_'+name,source.split('// '+mark+'_BEGIN')[1].split('// '+mark+'_END')[0])
(out/'host.mm').write_text(host)
cmd=['xcrun','clang++','-std=c++17','-Drestrict=__restrict','-DORVEX_PIP_HOST_TEST=1','-DORVEX_PUBLISHER_HOST=1','-DORVEX_FALLBACK_HOST=1','-fobjc-arc','-O2','-Wall','-Wextra','-Werror']
for inc in [d,pub,owned,adapter,adapter/'renderer',r/'prototypes/modern-compositor',a.vlc/'include',a.vlc/'build-iphoneos-arm64/build/include']:cmd+=['-I'+str(inc)]
cmd += [str(out/'host.mm'),str(d/'OrvexVisualFallback.mm'),str(pub/'OrvexComposedPublisher.mm'),str(owned/'OrvexOwnedComposition.mm')]
for f in ['Foundation','CoreFoundation','CoreMedia','CoreVideo','CoreGraphics','CoreImage','Metal']:cmd+=['-framework',f]
cmd+=['-o',str(out/'host')];subprocess.run(cmd,check=True);run=subprocess.run([str(out/'host')],capture_output=True,text=True);print(run.stdout+run.stderr);run.check_returncode()
fs=list(d.glob('*'))+[r/f for f in m['inputSHA256']]+[pub/'OrvexComposedPublisher.h',pub/'OrvexComposedPublisher.mm',r/'scripts/test-visual-fallback.py',s]
(out/'receipt.json').write_text(json.dumps({'result':run.stdout+run.stderr,'hashes':{str(f.relative_to(r)):sha(f) for f in fs},'objects':{f.name:sha(f) for f in out.glob('*.o')},'frozenVlcSHA256':m['frozenVlcSHA256'],'actualWindowLifecycleExtracted':True,'actualClockUnchanged':True,'actualIOSCallsites':True,'fakeAVKit':True,'appBuilt':False,'device':False},indent=2))
