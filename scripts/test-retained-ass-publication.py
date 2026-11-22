#!/usr/bin/env python3
"""Actual retained ASS renderer/publisher/mailbox splice at gate 0 / 1."""
import argparse, hashlib, json, pathlib, subprocess, sys
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--vlc',required=True,type=pathlib.Path);vlc=p.parse_args().vlc.resolve()
r=pathlib.Path(__file__).resolve().parents[1];d=r/'prototypes/modern-compositor/provenance'
out=r/'build/retained-ass-publication';out.mkdir(parents=True,exist_ok=True)
render='modules/video_output/apple/VLCSampleBufferDisplay.m'
pub='prototypes/modern-compositor/publisher'
owned='prototypes/modern-compositor/owned-publication'
adapter=r/'prototypes/modern-rn-adapter'
patch=d/'0022-retained-ass-publication.patch'
m=json.loads((d/'publication-manifest.json').read_text())
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
assert sha(patch)==m['patchSHA256']
subprocess.run([sys.executable,str(r/'scripts/test-live-selected-ass-lease.py'),'--vlc',str(vlc)],check=True,timeout=80)
subprocess.run([sys.executable,str(r/'scripts/test-composed-publisher.py'),'--vlc',str(vlc)],check=True,timeout=80)
for path,h in m['baseSHA256'].items():
    base=r/('build/composed-publisher' if path==render else 'build/ass-live-selected-lease' if path.startswith('src') else '')/path
    assert sha(base)==h, path
    (out/path).parent.mkdir(parents=True,exist_ok=True)
    (out/path).write_bytes(base.read_bytes())
subprocess.run(['patch','--batch','-p1','-i',str(patch)],cwd=out,check=True,timeout=15)
for path,h in m['patchedSHA256'].items():assert sha(out/path)==h,path
old=json.loads((r/'build/stock-evidence/compile-receipt.json').read_text())
cmd=next(c for c in old['commands'] if '-fsyntax-only' in c and 'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c)
incs=['-I'+str(x) for x in [out/pub,out/owned,out/'src',adapter,adapter/'renderer',r/'prototypes/modern-compositor']]
cmd=cmd[:-1]+incs+['-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=1','-DORVEX_OWNED_COMPOSITION_PREPARATION=1','-DORVEX_COMPOSED_PUBLISHER=1','-DORVEX_ASS_SPU_PROVENANCE=1']
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
for gate in (0,1):
    flag=f'-DORVEX_LIVE_ASS_PUBLICATION={gate}'
    subprocess.run(cmd+[flag,str(out/render)],check=True,timeout=40)
    for path in [out/pub/'OrvexComposedPublisher.mm',out/owned/'OrvexOwnedComposition.mm']:
        subprocess.run(['xcrun','clang++','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=c++17','-fobjc-arc','-fsyntax-only',flag,*incs,str(path)],check=True,timeout=40)
subprocess.run(['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11','-fsyntax-only','-DHAVE_CONFIG_H','-DORVEX_ASS_SPU_PROVENANCE=1',
                '-I'+str(vlc/'include'),'-I'+str(vlc/'build-iphoneos-arm64/build'),'-I'+str(vlc/'build-iphoneos-arm64/build/include'),
                '-I'+str(vlc/'src'),'-I'+str(vlc/'contrib/arm64-iphoneos27.2/include'),str(out/'src/misc/subpicture.c')],check=True,timeout=40)
# Exercise actual C proof-retention functions against the real lease fragment.
live=(r/'build/ass-live-selected-lease/host.c').read_text()
core_src=(out/'src/misc/subpicture.c').read_text()
proof_core=core_src[core_src.index('struct orvex_ass_lease *orvex_AssProofHold('):
                    core_src.index('#endif',core_src.index('bool orvex_AssProofMatches('))]
anchor='\n#endif\n\nvlc_render_subpicture *vlc_render_subpicture_New'
assert live.count(anchor)==1
live=live.replace(anchor,'\n'+proof_core+anchor)
anchor=' expect(orvex_AssRenderedOwner(live),4,2);'
live=live.replace(anchor,anchor+'''
 struct orvex_ass_lease *proof=orvex_AssProofHold(live,(struct orvex_ass_owner){4,2});
 assert(proof && !orvex_AssProofHold(live,(struct orvex_ass_owner){5,2}));
 assert(!orvex_AssProofHold(live,(struct orvex_ass_owner){4,1}));
 assert(orvex_AssProofMatches(proof,(struct orvex_ass_owner){4,2}));''')
anchor=' vlc_render_subpicture_Delete(live);'
live=live.replace(anchor,anchor+'''
 assert(!orvex_AssProofMatches(proof,(struct orvex_ass_owner){4,2}));
 orvex_AssLeaseRelease(proof);''')
(out/'core-host.c').write_text(live)
subprocess.run(['xcrun','clang','-std=gnu11','-Wall','-Wextra','-Werror','-fsanitize=address',
                str(out/'core-host.c'),'-o',str(out/'core-host')],check=True,timeout=45)
subprocess.run([str(out/'core-host')],check=True,timeout=15)
print('PASS exact patched iOS renderer, publisher, mailbox and proof core syntax')
src=(out/render).read_text()
capture=src[src.index('@interface OrvexAssProofBox'):src.index('#endif',src.index('@interface OrvexAssProofBox'))]
submit=src.split('// ORVEX_PUBLISHER_SUBMIT_BEGIN')[1].split('// ORVEX_PUBLISHER_SUBMIT_END')[0]
previous=(r/'build/composed-publisher/host.mm').read_text()
fixtures=previous[previous.index('static void par('):previous.index('@interface Formal')]
fake=previous[previous.index('@implementation UIView'):previous.index('static int checks;')]
host='''#import "OrvexComposedPublisher.h"
#import "OrvexPiPDrainBinding.inc"
#import <CoreVideo/CoreVideo.h>
#include <atomic>
#include <vlc_common.h>
#include <vlc_subpicture.h>
#include <vlc_vout_display.h>
#include "misc/subpicture.h"
'''+fake+fixtures+'''
static int checks;
static void check(BOOL ok,const char *why){++checks;if(!ok){fprintf(stderr,"%s\\n",why);exit(2);}}
struct orvex_ass_lease {std::atomic<unsigned> refs{1}; std::atomic<uint64_t> eligible{1}; uint64_t decoder=6;};
static orvex_ass_lease core;
struct orvex_ass_lease *orvex_AssProofHold(const vlc_render_subpicture *spu,struct orvex_ass_owner expected){
 if(!spu || expected.decoder!=core.decoder || expected.applied_epoch!=core.eligible.load())return nullptr;
 ++core.refs;return &core;
}
bool orvex_AssProofMatches(const orvex_ass_lease *lease,struct orvex_ass_owner expected){
 return lease && expected.decoder==lease->decoder && expected.applied_epoch==lease->eligible.load() && expected.applied_epoch;
}
void orvex_AssLeaseRelease(orvex_ass_lease *lease){if(lease)--lease->refs;}
'''+capture+'''
@interface HostRenderer:NSObject<OrvexComposedPublisherRenderer>{
@public struct orvex_ass_owner _orvexExpectedAss;
}
@property BOOL owns;
@end
@implementation HostRenderer
- (BOOL)orvexOwnsComposedPublisher:(OrvexComposedPublisher *)p{(void)p;return self.owns;}
@end
@interface ProofSibling:UIView
@property BOOL revokeOnHide;
@end
@implementation ProofSibling
- (void)setHidden:(BOOL)value{[super setHidden:value];if(value && self.revokeOnHide)core.eligible=0;}
@end
enum { OrvexComposeOK=0 };
static void submit(HostRenderer *sys,OrvexComposedPublisher *framePublisher,
 const picture_t *pic,const vlc_render_subpicture *fixtureSpu,CMSampleBufferRef sampleBuffer){
 BOOL composedIntent=YES,composedSubmitted=NO;
 CMSampleBufferRef candidate=sampleBuffer;
 int status=OrvexComposeOK;
'''+submit+'''
 if(!composedSubmitted)[framePublisher revoke];
}
int main(){@autoreleasepool{
 for(int mode=0;mode<5;mode++){@autoreleasepool{
  core.eligible=1;
  HostRenderer *r=[HostRenderer new];r.owns=YES;
  r->_orvexExpectedAss={mode==2?8u:6u,1};
  ProofSibling *sibling=[ProofSibling new];sibling.revokeOnHide=mode==4;NSObject *preparing=[NSObject new];
  AVSampleBufferDisplayLayer *layer=[AVSampleBufferDisplayLayer new];
  AVPictureInPictureController *controller=[AVPictureInPictureController new];
  controller.contentSource=[AVPictureInPictureControllerContentSource new];
  controller.contentSource.sampleBufferDisplayLayer=layer;
  OrvexComposedPublisher *p=[[OrvexComposedPublisher alloc]initWithSession:@"s" generation:1 renderer:r layer:layer sibling:sibling preparingController:preparing];
  OrvexPiPDrainBinding *binding=[[OrvexPiPDrainBinding alloc]initWithSession:@"s" generation:1 rendererEpoch:p.rendererEpoch controller:controller layer:layer];
  check([p pipDrainWillBindBinding:binding],"bind");
  CMSampleBufferRef frame=sample(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);
  picture_t pic={};vlc_render_subpicture spu={};spu.regions.size=1;
  @autoreleasepool{submit(r,p,&pic,mode==3?NULL:&spu,frame);}
  check(layer.enqueues==0,"no producer enqueue");
  check(core.refs==(mode<2||mode==4?2:1),"retained only for live matching proof");
  if(mode==1)core.eligible=0; // revoked between actual renderer and actual main commit.
  CFRunLoopRunInMode(kCFRunLoopDefaultMode,.03,false);
  check(layer.enqueues==(mode==0?1:0),"only real current proof can enqueue");
  check(p.revoked==(mode!=0),"invalid proof revokes without grant");
  CFRelease(frame);
 }
 check(core.refs==1,"release after claim/revoke");
 }
 printf("PASS %d actual retained renderer/publisher/mailbox host assertions\\n",checks);
}}
'''
# Only the imported sample function is needed in this harness.
a=host.index('static void par(');b=host.index('static CMSampleBufferRef sample(',a); c=host.index('static video_format_t fmt(',b); e=host.index('static int checks;',c)
host=host[:a]+"static void check(BOOL,const char *);\n"+host[a:c]+host[e:]
(out/'host.mm').write_text(host)
hostincs=incs+['-I'+str(r/pub),'-I'+str(vlc/'include'),'-I'+str(vlc/'build-iphoneos-arm64/build/include')]
subprocess.run(['xcrun','clang++','-std=c++17','-Drestrict=__restrict','-DORVEX_PIP_HOST_TEST=1','-DORVEX_PUBLISHER_HOST=1','-DORVEX_LIVE_ASS_PUBLICATION=1','-DORVEX_ASS_SPU_PROVENANCE=1','-fobjc-arc',*hostincs,
                str(out/'host.mm'),str(out/pub/'OrvexComposedPublisher.mm'),str(out/owned/'OrvexOwnedComposition.mm'),
                '-framework','Foundation','-framework','CoreFoundation','-framework','CoreMedia','-framework','CoreVideo','-o',str(out/'host')],check=True,timeout=45)
subprocess.run([str(out/'host')],check=True,timeout=15)
