#!/usr/bin/env python3
"""Replay private renderer/App receipt observation; host fixtures and iOS syntax only."""
import argparse, hashlib, json, shlex, subprocess, tempfile
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--repo', type=Path, default=Path(__file__).resolve().parents[1])
args = parser.parse_args()
repo = args.repo.resolve()
prov = repo/'prototypes/modern-compositor/provenance'
adapter = repo/'prototypes/modern-rn-adapter'
ref = repo/'build/modern-rn-ass-dev-b10'
renderer = 'modules/video_output/apple/VLCSampleBufferDisplay.m'
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
def run(cmd, **kw):
    subprocess.run(cmd, check=True, timeout=90, **kw)
def read(n):
    return json.loads((prov/n).read_text())
def apply(out, n, h):
    assert sha(prov/n)==h,n
    run(['patch','--batch','-p1','-i',str(prov/n)],cwd=out)
def extract(s, start, end):
    return s.split(start,1)[1].split(end,1)[0]
def syntax(log, needle, cwd, path, flags):
    cmd = next(shlex.split(l) for l in log.read_text().splitlines()
               if l.lstrip().startswith('/Applications/') and needle in l and ' -MMD ' in l)
    run(cmd[:cmd.index('-MMD')]+flags+['-fsyntax-only',str(path)],cwd=cwd)

with tempfile.TemporaryDirectory(prefix='orvex-renderer-seek-match.') as td:
    out=Path(td)
    m=read('live-gap-publication-manifest.json')
    for name,row in m['files'].items():
        src=repo/row['base']; dst=out/name
        assert sha(src)==row['baseSHA256'],name
        dst.parent.mkdir(parents=True,exist_ok=True); dst.write_bytes(src.read_bytes())
    apply(out,'0029-live-ass-gap-publication.patch',m['patchSHA256'])
    assert all(sha(out/n)==r['patchedSHA256'] for n,r in m['files'].items())
    m=read('gap-witness-manifest.json')
    for name,digest in m['baseSHA256'].items():
        src=repo/'build/direct-vout-ass-supplier'/name; dst=out/name
        assert sha(src)==digest,name
        dst.parent.mkdir(parents=True,exist_ok=True); dst.write_bytes(src.read_bytes())
    apply(out,'0028-ass-direct-gap-witness.patch',m['patchSHA256'])
    assert all(sha(out/n)==d for n,d in m['patchedSHA256'].items())
    for n,manifest in [('0034-dormant-ass-warm-probe.patch','dormant-warm-probe-manifest.json'),
                       ('0036-private-ass-warm-layer.patch','private-warm-layer-manifest.json')]:
        m=read(manifest); assert sha(out/renderer)==m['baseSHA256']
        apply(out,n,m['patchSHA256']); assert sha(out/renderer)==m['patchedSHA256']
    previous_renderer=(out/renderer).read_text()
    a=read('tracked-bridge-manifest.json')['wrapper']; b=read('retained-app-seek-manifest.json')['wrapper']
    wrapper=a['file']; src=ref/'wrapper'/wrapper; dst=out/wrapper
    assert sha(src)==a['base']
    dst.parent.mkdir(parents=True,exist_ok=True); dst.write_bytes(src.read_bytes())
    for step in (a,b):
        assert sha(dst)==step['base']; apply(out,step['patch'],step['patchSHA256'])
        assert sha(dst)==step['patched']
    for row in read('renderer-seek-match-manifest.json').values():
        name=row['file']; assert sha(out/name)==row['baseSHA256']
        apply(out,row['patch'],row['patchSHA256']); assert sha(out/name)==row['patchedSHA256']

    patched=(out/renderer).read_text()
    # No change to the actual publish/fallback decision or stock/SPU path.
    assert patched.split('                if (commandProof && commandProof() && ownerProof) {',1)[1] == previous_renderer.split('                if (commandProof && commandProof() && ownerProof) {',1)[1]
    assert 'orvex_AssAppliedSeekForDisplay(vd,pic,owned->lease,owned->expected,r)' in patched
    assert 'publisher.acceptedBinding!=bound' in patched
    helper=extract(patched,'// ORVEX_RENDERER_SEEK_MATCH_HELPER_BEGIN','// ORVEX_RENDERER_SEEK_MATCH_HELPER_END')
    app=(repo/'prototypes/modern-rn-dev/ModernNativePlayer.mm').read_text()
    supplier='- (OrvexPendingASSSeekSupplier)'+extract(app,'- (OrvexPendingASSSeekSupplier)','\n#endif')
    wrapped=(out/wrapper).read_text()
    box='@interface OrvexRetainedSeekReceipt'+extract(wrapped,'@interface OrvexRetainedSeekReceipt','\n#endif\n\n@interface')
    # Limit extraction to actual class, irrespective of following declarations.
    box=box[:box.index('@end',box.index('@implementation'))+len('@end')]
    owner=(adapter/'OrvexModernSession.mm').read_text()
    match='- (BOOL)ownsASSRendererSession:'+extract(owner,'- (BOOL)ownsASSRendererSession:','\n#endif')
    host=out/'host.m'
    host.write_text('''
#import "OrvexPendingASSSeekReceipt.h"
#include <assert.h>
struct orvex_seek_receipt { unsigned identity; };
static unsigned releases;
void orvex_SeekReceiptRelease(struct orvex_seek_receipt *p) { if(p)++releases; }
'''+box+'''
@interface OrvexModernSession : NSObject {
 @public NSString *_session; NSUInteger _generation;
}
@property(atomic, getter=isLiveASSCommandRevoked) BOOL liveASSCommandRevoked;
@property(atomic, strong) id<OrvexPendingASSSeekReceipt> pendingASSSeekSnapshot;
@end
@implementation OrvexModernSession
'''+match+'''
@end
@interface OrvexDevDrawable : NSObject
@property(atomic, weak) OrvexModernSession *sessionOwner;
@end
@implementation OrvexDevDrawable
'''+supplier+'''
@end
'''+helper+'''
int main(void) { @autoreleasepool {
 @autoreleasepool {
 OrvexModernSession *a=[OrvexModernSession new], *b=[OrvexModernSession new];
 a->_session=b->_session=@"exact"; a->_generation=b->_generation=14;
 OrvexDevDrawable *d=[OrvexDevDrawable new];
 assert(![d orvexPendingASSSeekSupplierForSession:@"exact" generation:14]);
 d.sessionOwner=a;
 assert(![d orvexPendingASSSeekSupplierForSession:@"wrong" generation:14]);
 assert(![d orvexPendingASSSeekSupplierForSession:@"exact" generation:15]);
 OrvexPendingASSSeekSupplier supply=[d orvexPendingASSSeekSupplierForSession:@"exact" generation:14];
 assert(supply && !supply());
 struct orvex_seek_receipt first={11}, second={12};
 const struct orvex_seek_receipt *firstID=&first;
 OrvexRetainedSeekReceipt *r=[OrvexRetainedSeekReceipt new], *r2=[OrvexRetainedSeekReceipt new];
 r->_receipt=&first;r2->_receipt=&second;
 a.pendingASSSeekSnapshot=r; assert(!supply()); a.liveASSCommandRevoked=YES;
 assert(supply()==r);
 __block BOOL bound=YES, applied=YES, rightFrame=YES;
 __block NSUInteger directQueries=0;
 BOOL (^binding)(void)=^BOOL{return bound;};
 BOOL (^direct)(const struct orvex_seek_receipt *)=^BOOL(const struct orvex_seek_receipt *x){
   ++directQueries;return rightFrame && x==firstID;
 };
 BOOL (^live)(const struct orvex_seek_receipt *)=^BOOL(const struct orvex_seek_receipt *x){return applied && x==firstID;};
 BOOL (^witness)(void)=OrvexRendererSeekMatch(supply,binding,direct,live);
 assert(witness && witness() && directQueries==1);
 dispatch_semaphore_t done=dispatch_semaphore_create(0);
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{
   @autoreleasepool { assert(!NSThread.isMainThread && supply() && !witness()); }
   dispatch_semaphore_signal(done);
 });
 assert(!dispatch_semaphore_wait(done,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC*2)));
 bound=NO; assert(!witness() && !OrvexRendererSeekMatch(supply,binding,direct,live)); bound=YES;
 applied=NO; assert(!witness()); applied=YES;
 rightFrame=NO; assert(!OrvexRendererSeekMatch(supply,binding,direct,live)); rightFrame=YES;
 d.sessionOwner=b; b.liveASSCommandRevoked=YES; b.pendingASSSeekSnapshot=r;
 assert(!supply() && !witness()); d.sessionOwner=a;
 a.pendingASSSeekSnapshot=r2; assert(!witness() && !OrvexRendererSeekMatch(supply,binding,direct,live));
 a.pendingASSSeekSnapshot=r;
 assert(!OrvexRendererSeekMatch(supply,binding,^BOOL(const struct orvex_seek_receipt *x){
   a.pendingASSSeekSnapshot=r2;return x==firstID;
 }, live)); assert(!witness());
 a.pendingASSSeekSnapshot=nil; a=nil; b.pendingASSSeekSnapshot=nil; r=nil;
 assert(releases==0 && !witness()); // held across retirement by witness
 witness=nil;r2=nil;
 }
 assert(releases==2);
 puts("PASS real owner supplier + ARC receipt + exact per-frame and retained witness checks");
}}
''')
    flags=['-DORVEX_LIVE_ASS_PUBLICATION=1','-DORVEX_ASS_TRACKED_SEEK=1','-DORVEX_ASS_RETAINED_SEEK=1','-DORVEX_ASS_RENDERER_SEEK_MATCH=1']
    run(['xcrun','clang','-fobjc-arc','-Wall','-Wextra','-Werror','-I'+str(adapter),*flags,
         '-framework','Foundation',str(host),'-o',str(out/'host')])
    run([str(out/'host')])
    compile_receipt=json.loads((repo/'build/stock-evidence/compile-receipt.json').read_text())
    cmd=next(c for c in compile_receipt['commands'] if '-fsyntax-only' in c and
             'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c)
    paths=(out/'prototypes/modern-compositor/publisher',out/'prototypes/modern-compositor/owned-publication',
           out/'src',adapter,adapter/'renderer',repo/'prototypes/modern-compositor')
    for live,tracked,retained,observe in ((0,0,0,0),(1,1,1,0),(1,1,1,1)):
        flags=[f'-D{k}={v}' for k,v in zip(
          ('ORVEX_LIVE_ASS_PUBLICATION','ORVEX_ASS_TRACKED_SEEK','ORVEX_ASS_RETAINED_SEEK','ORVEX_ASS_RENDERER_SEEK_MATCH'),
          (live,tracked,retained,observe))]
        extra=['-I'+str(adapter),'-fmodules-cache-path='+str(out/'module-cache'),*flags]
        syntax(ref/'wrapper-build.log','/Sources/Playback/VLCMediaPlayer.m',ref/'wrapper',out/wrapper,extra)
        syntax(ref/'rn-build.log','/OrvexModernSession.mm',ref,adapter/'OrvexModernSession.mm',extra)
        syntax(ref/'rn-build.log','/ModernNativePlayer.mm',ref,repo/'prototypes/modern-rn-dev/ModernNativePlayer.mm',extra)
        run(cmd[:-1]+['-I'+str(p) for p in paths]+[
            '-UORVEX_FORMAL_VOUT_SHADOW','-DORVEX_FORMAL_VOUT_SHADOW=1',
            '-DORVEX_OWNED_COMPOSITION_PREPARATION=1','-DORVEX_COMPOSED_PUBLISHER=1',
            '-DORVEX_ASS_SPU_PROVENANCE=1',f'-DORVEX_PREPARED_ASS_OWNER_INTENT={live}',
            f'-DORVEX_DORMANT_ASS_WARM_PROBE={live}',f'-DORVEX_PRIVATE_ASS_WARM_LAYER={live}',
            *flags,str(out/renderer)])
print('PASS pinned actual renderer/wrapper/App iPhoneOS arm64 syntax, no link or device')
