#!/usr/bin/env python3
"""Replay the renderer fence and verify actual Session/Drawable code; no link/device."""
import hashlib
import json
from pathlib import Path
import shlex
import subprocess

root = Path(__file__).resolve().parents[1]
adapter = root / 'prototypes/modern-rn-adapter'
patch_dir = root / 'prototypes/modern-compositor/provenance'
out = root / 'build/ass-command-fence-check'
name = 'modules/video_output/apple/VLCSampleBufferDisplay.m'
renderer = out / name
renderer.parent.mkdir(parents=True, exist_ok=True)
base = root / 'build/direct-vout-ass-supplier' / name
patch = patch_dir / '0024-ass-command-fence.patch'
sha = lambda f: hashlib.sha256(f.read_bytes()).hexdigest()
receipt = json.loads((patch_dir / 'command-fence-manifest.json').read_text())
assert sha(base) == receipt['baseSHA256'] and sha(patch) == receipt['patchSHA256']
renderer.write_bytes(base.read_bytes())
subprocess.run(['patch', '--batch', '-p1', '-i', str(patch)], cwd=out, check=True)
assert sha(renderer) == receipt['patchedSHA256']

native = root / 'prototypes/modern-rn-dev/ModernNativePlayer.mm'
source = native.read_text()
proof = source[source.index('- (BOOL (^)(void))orvexLiveASSCommandProof {'):]
proof = proof[:proof.index('\n}\n') + 2]
render = renderer.read_text()
predicate = render[render.index('                BOOL (^liveProof)(void)=nil;'):]
predicate = predicate[:predicate.index('\n                if(!liveProof)')]
assert render.index('if (_orvexASSCommandProof && _orvexASSCommandProof())') < render.index('_orvexCompositionContext=@')
assert 'liveAssProof:liveProof' in render
source_host = out / 'drawable-host.mm'
source_host.write_text('''
#import <Foundation/Foundation.h>
@interface OrvexModernSession:NSObject
@property(atomic, getter=isLiveASSCommandRevoked) BOOL liveASSCommandRevoked;
@end
@implementation OrvexModernSession @end
@interface OrvexDevDrawable:NSObject
@property(atomic,weak) OrvexModernSession *sessionOwner;
@end
@implementation OrvexDevDrawable
''' + proof + '''
@end
static BOOL (^combine(BOOL (^commandProof)(void),BOOL (^ownerProof)(void)))(void) {
''' + predicate + '''
 return liveProof;
}
int main(void) {@autoreleasepool{
 OrvexDevDrawable *drawable=[OrvexDevDrawable new];
 OrvexModernSession *a=[OrvexModernSession new], *b=[OrvexModernSession new];
 assert(![drawable orvexLiveASSCommandProof]);
 drawable.sessionOwner=a;
 BOOL (^aProof)(void)=[drawable orvexLiveASSCommandProof];
 __block BOOL ownerOK=YES;
 BOOL (^first)(void)=combine(aProof,^BOOL{return ownerOK;});
 assert(aProof && first && first());
 assert(!combine(nil,^BOOL{return YES;}));
 assert(!combine(aProof,nil));
 ownerOK=NO;assert(!first());ownerOK=YES;
 drawable.sessionOwner=b;assert(!first());
 BOOL (^second)(void)=combine([drawable orvexLiveASSCommandProof],^BOOL{return YES;});
 assert(second && second() && !first());
 b.liveASSCommandRevoked=YES;assert(!second());
 assert(![drawable orvexLiveASSCommandProof]);
 drawable.sessionOwner=a;assert(first());
 a.liveASSCommandRevoked=YES;assert(!aProof() && !first());
 drawable=nil;assert(!aProof() && !second());
 NSLog(@"PASS exact drawable and renderer combined proof; nil, track proof revocation, replacement, seek/retirement latch");
}}
''')
host_flags = ['xcrun','clang++','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror','-framework','Foundation']
def run(args, **kw): subprocess.run(args, check=True, timeout=45, **kw)
run(host_flags + [str(source_host), '-o', str(out/'drawable-host')])
run([str(out/'drawable-host')])
for gate in (0, 1):
    run(host_flags + ['-framework','CoreFoundation',f'-DORVEX_LIVE_ASS_PUBLICATION={gate}',
        str(adapter/'SessionHost.mm'), '-o',str(out/'session-host')])
    run([str(out/'session-host')])

compiled = json.loads((root/'build/stock-evidence/compile-receipt.json').read_text())
cmd = next(c for c in compiled['commands'] if '-fsyntax-only' in c and 'VLCSampleBufferDisplay.m' in c[-1] and '-DORVEX_STOCK_FRAME_EVIDENCE=0' in c)
replay = root/'build/retained-ass-publication/prototypes/modern-compositor'
incs = [replay/'publisher', replay/'owned-publication', root/'build/direct-vout-ass-supplier/src',
        adapter, adapter/'renderer', root/'prototypes/modern-compositor']
app_build = root/'build/modern-rn-ass-dev-b10'
log = (app_build/'rn-build.log').read_text()
for gate in (0,1):
    flag=f'-DORVEX_LIVE_ASS_PUBLICATION={gate}'
    run(cmd[:-1] + ['-I'+str(x) for x in incs] + ['-UORVEX_FORMAL_VOUT_SHADOW',
        '-DORVEX_FORMAL_VOUT_SHADOW=1','-DORVEX_OWNED_COMPOSITION_PREPARATION=1',
        '-DORVEX_COMPOSED_PUBLISHER=1','-DORVEX_ASS_SPU_PROVENANCE=1', flag,str(renderer)])
    for path in (native, adapter/'OrvexModernSession.mm'):
        line = next(l for l in log.splitlines() if l.lstrip().startswith('/Applications/') and str(path) in l)
        native_cmd=shlex.split(line)
        # Use the real arm64 compile settings while stripping all build outputs.
        run(native_cmd[:native_cmd.index('-MMD')] + [flag,'-fsyntax-only',str(path)], cwd=app_build)
print('PASS exact replay, host ordering/proofs, and real iOS arm64 renderer/session/drawable syntax gates 0/1')
