#!/usr/bin/env python3
"""Exact splice + real compositor host, SDK syntax/object only; no app output."""
import argparse,pathlib,hashlib,json,subprocess
p=argparse.ArgumentParser();p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args();r=pathlib.Path(__file__).resolve().parents[1];d=r/'prototypes/modern-compositor/owned-publication';out=r/'build/owned-composition';out.mkdir(parents=True,exist_ok=True)
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();m=json.loads((d/'manifest.json').read_text());rel='modules/video_output/apple/VLCSampleBufferDisplay.m';base=r/'build/stock-evidence'/rel;assert sha(base)==m['baseSHA256'];assert sha(d/'0006-owned-composition-preparation.patch')==m['patchSHA256']
for f,h in m['helpers'].items():assert sha(d/f)==h
for f,h in m['dependenciesSHA256'].items():assert sha(r/f)==h
for f,h in m['vlcHeadersSHA256'].items():assert sha(a.vlc/'include'/f)==h
s=out/rel;s.parent.mkdir(parents=True,exist_ok=True);s.write_bytes(base.read_bytes());subprocess.run(['patch','--batch','-p1','-i',str(d/'0006-owned-composition-preparation.patch')],cwd=out,check=True);assert sha(s)==m['patchedSHA256']
old=json.loads((r/'build/stock-evidence/compile-receipt.json').read_text());cmd=next(c for c in old['commands'] if '-fsyntax-only' in c and 'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c);cmd=cmd[:-1]+['-I'+str(d),'-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=1','-DORVEX_OWNED_COMPOSITION_PREPARATION=1',str(s)];run=subprocess.run(cmd,capture_output=True,text=True);(out/'ios-renderer.log').write_text(run.stdout+run.stderr);run.check_returncode()
defaultCmd=[x.replace('-DORVEX_OWNED_COMPOSITION_PREPARATION=1','-DORVEX_OWNED_COMPOSITION_PREPARATION=0') for x in cmd]
run=subprocess.run(defaultCmd,capture_output=True,text=True);(out/'ios-renderer-default.log').write_text(run.stdout+run.stderr);run.check_returncode()
bad=cmd[:-1]+['-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=0',cmd[-1]]
run=subprocess.run(bad,capture_output=True,text=True);assert run.returncode and 'Owned preparation requires shadow only' in run.stderr
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip();subprocess.run(['xcrun','clang++','-std=c++17','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-Wall','-Wextra','-Werror','-c',str(d/'OrvexOwnedComposition.mm'),'-o',str(out/'owned.o')],check=True)
def extract(s,anchor):
 start=s.index(anchor);i=s.index('{',start)+1;depth=1
 while depth:
  if s[i]=='{':depth+=1
  elif s[i]=='}':depth-=1
  i+=1
 return s[start:i]
f=(r/'prototypes/modern-compositor/Vout420Host.mm').read_text();fixtures='\n'.join(extract(f,x) for x in ['static void par(', 'static CMSampleBufferRef sample(', 'static video_format_t fmt(', 'static void pixel(', 'static BOOL same(']);splice=s.read_text().split('// ORVEX_OWNED_SPLICE_BEGIN')[1].split('// ORVEX_OWNED_SPLICE_END')[0];host=out/'host.mm';host.write_text((d/'OwnedCompositionHost.template.mm').read_text().replace('// FIXTURES',fixtures).replace('// ACTUAL_SPLICE',splice))
cmd=['xcrun','clang++','-std=c++17','-Drestrict=__restrict','-fobjc-arc','-O2','-Wall','-Wextra','-Werror','-I'+str(d),'-I'+str(r/'prototypes/modern-compositor'),'-I'+str(a.vlc/'include'),'-I'+str(a.vlc/'build-iphoneos-arm64/build/include'),str(host),str(d/'OrvexOwnedComposition.mm')]
for f in ['OrvexVoutShadowAdapter.mm','OrvexEffective709Bridge.mm','OrvexFixedCompositor.mm']:cmd.append(str(r/'prototypes/modern-compositor'/f))
for f in ['Foundation','CoreFoundation','CoreMedia','CoreVideo','CoreGraphics','CoreImage','Metal']:cmd+=['-framework',f]
cmd+=['-o',str(out/'host')];subprocess.run(cmd,check=True);run=subprocess.run([str(out/'host')],capture_output=True,text=True);print(run.stdout+run.stderr);run.check_returncode();fs=list(d.glob('*'))+[r/f for f in m['dependenciesSHA256']]+[r/'scripts/test-owned-composition.py',s];(out/'receipt.json').write_text(json.dumps({'results':run.stdout+run.stderr,'hashes':{str(f.relative_to(r)):sha(f) for f in fs},'appBound':False,'outputPublished':False,'rendererSyntax':True,'iosObject':sha(out/'owned.o')},indent=2))
