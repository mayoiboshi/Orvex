#!/usr/bin/env python3
import pathlib,json,hashlib,subprocess
r=pathlib.Path(__file__).resolve().parents[1];d=r/'prototypes/modern-compositor/diagnostics';out=r/'build/ass-first-failure';old=r/'build/ass-witness';sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();m=json.loads((d/'manifest.json').read_text());assert sha(d/'0012-first-failure-diagnostics.patch')==m['patchSHA256']
for n,h in m['base'].items():
 p=r/'prototypes/modern-compositor/witness/OrvexASSWitness.mm' if n.startswith('witness/') else old/n
 assert sha(p)==h;nout=out/n;nout.parent.mkdir(parents=True,exist_ok=True);nout.write_bytes(p.read_bytes())

subprocess.run(['patch','--batch','-p1','-i',str(d/'0012-first-failure-diagnostics.patch')],cwd=out,check=True)
for n,h in m['patched'].items():assert sha(out/n)==h
oldrec=json.loads((old/'receipt.json').read_text());commands=[]
for original in oldrec['compileCommands']:
 cmd=[s.replace(str(old/'publisher'),str(out/'publisher')).replace(str(old/'modules'),str(out/'modules')).replace(str(r/'prototypes/modern-compositor/witness/OrvexASSWitness.mm'),str(out/'witness/OrvexASSWitness.mm')) for s in original]
 cmd[cmd.index('-o')+1]=str(out/pathlib.Path(cmd[cmd.index('-o')+1]).name)
 cmd+=['-I'+str(d),'-I'+str(r/'prototypes/modern-compositor/witness'),'-DORVEX_ASS_FIRST_FAILURE=1'];commands.append(cmd)
 run=subprocess.run(cmd,capture_output=True,text=True);(out/(pathlib.Path(cmd[cmd.index('-o')+1]).stem+'.log')).write_text(run.stdout+run.stderr);run.check_returncode()
 cmd0=[x for x in cmd if x!='-c'];i=cmd0.index('-o');del cmd0[i:i+2];cmd0+=['-fsyntax-only','-UORVEX_ASS_FIRST_FAILURE','-DORVEX_ASS_FIRST_FAILURE=0'];subprocess.run(cmd0,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
host=(old/'host.mm').read_text().replace('#import "OrvexASSWitness.h"','#import "OrvexASSWitness.h"\n#import "OrvexASSFirstFailure.inc"')
host=host.replace('Context:NSObject<OrvexASSFixtureContext>','Context:NSObject<OrvexASSFixtureContext,OrvexASSFailureSink>')
host=host.replace('@property BOOL valid,revoked;','@property BOOL valid,revoked;\n@property OrvexASSFirstFailure firstFailure;\n@property BOOL hasFailure;')
host=host.replace('@implementation Context','@implementation Context\n- (void)orvexRecordFirstFailure:(OrvexASSFirstFailure)f {@synchronized(self){if(!_hasFailure){_hasFailure=YES;_firstFailure=f;}}}')
host=host.replace(' CFRelease(empty);',''' 
 Context*missing=[Context new];OrvexComposedPublisher*unbound=[[OrvexComposedPublisher alloc]initWithSession:c.session generation:1 renderer:o layer:l sibling:v preparingController:preparer];unbound.diagnosticContext=missing;
 CMSampleTimingInfo mt={};CMSampleBufferGetSampleTimingInfo(empty,0,&mt);
 check(![unbound submitSample:empty originalTiming:mt pictureTick:1 hasSubpicture:NO spuOrder:0 regionCount:0]&&missing.firstFailure.reason==203,"actual unbound submit rejection records203");
 Context*retired=[Context new];unbound.diagnosticContext=retired;[unbound revoke];
 check(![unbound submitSample:empty originalTiming:mt pictureTick:1 hasSubpicture:NO spuOrder:0 regionCount:0]&&!retired.hasFailure,"ordinary retired publisher produces no failure diagnostic");
 CFRelease(empty);''')
host=host.replace(' CFRelease(empty);','''
 check(c.hasFailure&&c.firstFailure.reason==OrvexASSFailureWitnessPixels,"first wrong-time marker reason precedes generic revoke");
 OrvexASSFirstFailure prior=c.firstFailure;OrvexASSFirstFailure later=OrvexASSSampleFailure(203,empty,1,0);OrvexASSRecord(c,later);check(c.firstFailure.reason==prior.reason,"later events cannot overwrite first cause");
 CVPixelBufferRef px=CMSampleBufferGetImageBuffer(empty);
 CVBufferSetAttachment(px,kCVImageBufferChromaLocationTopFieldKey,kCVImageBufferChromaLocation_Left,kCVAttachmentMode_ShouldPropagate);
 CVBufferSetAttachment(px,kCVImageBufferChromaLocationBottomFieldKey,kCVImageBufferChromaLocation_Left,kCVAttachmentMode_ShouldNotPropagate);
 uint64_t mask=OrvexASSAttachmentBits(px);check((mask&15)==15,"actual both-mode attachment copy observes exact left top and bottom");
 CVBufferSetAttachment(px,CFSTR("orvex-unknown-fixture-key"),CFSTR("ignored"),kCVAttachmentMode_ShouldPropagate);
 check(OrvexASSAttachmentBits(px)&OrvexASSAttachUnknown,"unknown attachment records bit not key/value");
 CVBufferSetAttachment(px,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_709_2,kCVAttachmentMode_ShouldPropagate);
 check(OrvexASSAttachmentBits(px)&OrvexASSAttachPrimaries709,"actual709 equality recorded");
 CFRelease(empty);''')
(out/'host.mm').write_text(host)
incs=[out/'publisher',d,r/'prototypes/modern-compositor/witness',r/'prototypes/modern-compositor/owned-publication',r/'prototypes/modern-compositor/fallback',r/'prototypes/modern-rn-adapter',r/'prototypes/modern-rn-adapter/renderer']
cmd=['xcrun','clang++','-std=c++17','-fobjc-arc','-O2','-Wall','-Wextra','-Werror','-Wno-incomplete-implementation','-DORVEX_PIP_HOST_TEST=1','-DORVEX_PUBLISHER_HOST=1','-DORVEX_FALLBACK_HOST=1','-DORVEX_ASS_FIXTURE_WITNESS=1','-DORVEX_ASS_FIRST_FAILURE=1']+['-I'+str(p) for p in incs]+[str(out/'host.mm'),str(out/'witness/OrvexASSWitness.mm'),str(out/'publisher/OrvexComposedPublisher.mm'),str(r/'prototypes/modern-compositor/owned-publication/OrvexOwnedComposition.mm')]
for f in ['Foundation','CoreFoundation','CoreMedia','CoreVideo','CoreGraphics']:cmd+=['-framework',f]
cmd+=['-o',str(out/'host')];subprocess.run(cmd,check=True);run=subprocess.run([str(out/'host')],capture_output=True,text=True);print(run.stdout+run.stderr);run.check_returncode()
files=list(d.glob('*'))+[r/'scripts/test-ass-first-failure.py']+[out/n for n in m['patched']]+[out/'publisher/OrvexComposedPublisher.h']
(out/'receipt.json').write_text(json.dumps({'result':run.stdout+run.stderr,'hashes':{str(p.relative_to(r)):sha(p) for p in files},'commands':commands,'objects':{p.name:sha(p) for p in out.glob('*.o')},'oldReceiptSHA256':sha(old/'receipt.json'),'appBuilt':False},indent=2))
