#!/usr/bin/env python3
"""Replay 0027/0030/0033 and verify the exact pending-only App receipt lane."""
import argparse, hashlib, json, shlex, subprocess, tempfile
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--vlc', type=Path, required=True)
parser.add_argument('--reference-build', type=Path, required=True)
args = parser.parse_args()
vlc, ref = args.vlc.resolve(), args.reference_build.resolve()
root = Path(__file__).resolve().parents[1]
provenance = root/'prototypes/modern-compositor/provenance'
adapter = root/'prototypes/modern-rn-adapter'
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
def run(args, **kw):
    return subprocess.run(args, check=True, timeout=90, **kw)
def replay(out, names, patch):
    assert sha(provenance/patch['name']) == patch['sha']
    for name, (src, pre, _) in names.items():
        assert sha(src) == pre
        dst = out/name
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(src.read_bytes())
    run(['patch','--batch','-p1','-i',str(provenance/patch['name'])], cwd=out)
    for name, (_, _, post) in names.items():
        assert sha(out/name) == post

with tempfile.TemporaryDirectory(prefix='orvex-retained-app-seek.') as temp:
    out = Path(temp)
    previous = json.loads((provenance/'tracked-bridge-manifest.json').read_text())
    for lane, d in json.loads((provenance/'retained-app-seek-manifest.json').read_text()).items():
        p = previous[lane]
        name = d['file']
        assert name == p['file'] and p['patched'] == d['base']
        replay(out/'prev'/lane, {name: ((vlc if lane=='core' else ref/'wrapper')/name, p['base'], p['patched'])},
               {'name':p['patch'], 'sha':p['patchSHA256']})
        replay(out/lane, {name: (out/'prev'/lane/name, d['base'], d['patched'])},
               {'name':d['patch'], 'sha':d['patchSHA256']})
        if lane=='core':
            core = out/lane/name
        else:
            wrapper = out/lane/name

    # Reuse the verified tracked-input predecessor and independently replay 0030.
    run(['python3',str(root/'scripts/test-ass-tracked-seek.py'),'--vlc',str(vlc)])
    m = json.loads((provenance/'opaque-seek-receipt-manifest.json').read_text())
    replay(out/'core', {n:(root/'build/ass-tracked-seek-check'/n,v['base'],v['patched'])
                        for n,v in m['files'].items()},
           {'name':'0030-core-opaque-seek-receipt.patch','sha':m['patch']})
    player_h = out/'core/src/player/player.h'
    player_h.parent.mkdir(parents=True,exist_ok=True)
    player_h.write_bytes((vlc/'src/player/player.h').read_bytes())

    # Use the existing isolated host's exact prior lock/media/FIFO checks for
    # the newly extracted opaque route, comparing pointer identity instead.
    prior = (root/'scripts/test-ass-tracked-seek-bridge.py').read_text()
    prefix = prior.split("test.write_text('''",1)[1].split("'''+body+'''",1)[0]
    main = prior.split("'''+body+'''",1)[1].split("''')",1)[0]
    prefix = prefix.replace('static uint64_t input_OrvexQueueTrackedSeek(', '''
struct orvex_seek_receipt { int value; };
static struct orvex_seek_receipt opaque;
static struct orvex_seek_receipt *input_OrvexQueueTrackedSeekReceipt(''')
    prefix = prefix.replace('accepts ? 17 : 0','accepts ? &opaque : NULL')
    main = main.replace('orvex_libvlc_queue_tracked_seek','orvex_libvlc_copy_tracked_seek_receipt').replace('==17','==&opaque')
    source = core.read_text()
    start = source.index('struct orvex_seek_receipt *\norvex_libvlc_copy')
    end = source.index('\n#endif',start)
    host = out/'core-host.c'
    host.write_text(prefix+source[start:end]+main)
    run(['xcrun','clang','-std=gnu11','-Wall','-Wextra','-Werror','-fsanitize=address,undefined',
         str(host),'-o',str(out/'core-host')])
    run([str(out/'core-host')])

    # Run the actual ARC receipt box + selector and real session on the host.
    app = (adapter/'SessionHost.mm').read_text().split('static int checks;')[0]
    app = app.replace('@implementation VLCMediaPlayer\n', '''typedef void libvlc_media_player_t, libvlc_media_t;
typedef int64_t libvlc_time_t;
@interface VLCMedia (MockDescriptor)
@property(readonly) libvlc_media_t *libVLCMediaDescriptor;
@end
@implementation VLCMedia (MockDescriptor)
- (libvlc_media_t *)libVLCMediaDescriptor { return (__bridge void *)self; }
@end
static unsigned admissions, releases;
static BOOL rejectFIFO;
static void *wantMedia;
static dispatch_block_t beforeReceipt;
struct orvex_seek_receipt { int unique; };
struct orvex_seek_receipt *orvex_libvlc_copy_tracked_seek_receipt(
 libvlc_media_player_t *p,libvlc_media_t *m,libvlc_time_t t) {
 assert(!p && m==wantMedia && t==1250000);
 admissions++; if(beforeReceipt)beforeReceipt();
 if(rejectFIFO)return nullptr;
 return new orvex_seek_receipt{(int)admissions};
}
void orvex_SeekReceiptRelease(struct orvex_seek_receipt *r) {
 if(r){assert(r->unique);releases++;delete r;}
}
@BOX@
@implementation VLCMediaPlayer { libvlc_media_player_t *_playerInstance; }''')
    wrapped = wrapper.read_text()
    box = wrapped[wrapped.index('@interface OrvexRetainedSeekReceipt'):
                  wrapped.index('\n#endif',wrapped.index('@implementation OrvexRetainedSeekReceipt'))]
    method = wrapped[wrapped.index('- (id)orvexPendingTrackedSeekToMilliseconds'):
                      wrapped.index('\n#endif',wrapped.index('- (id)orvexPendingTrackedSeekToMilliseconds'))]
    app = app.replace('@BOX@',box)
    app = app.replace('- (void)deselectAllTextTracks {}',method+'\n- (void)deselectAllTextTracks {}')
    app += '''
@interface NoReceipt : VLCMediaPlayer @end
@implementation NoReceipt
- (BOOL)respondsToSelector:(SEL)selector {
 if(selector==@selector(orvexPendingTrackedSeekToMilliseconds:expectedMedia:))return NO;
 return [super respondsToSelector:selector];
}
@end
static void drain(void){CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.05,false);}
int main(void){@autoreleasepool{
 for(int scenario=0;scenario<7;scenario++){@autoreleasepool{
  VLCMediaPlayer *p=scenario==4 ? [NoReceipt new]:[VLCMediaPlayer new];
  p.media=[VLCMedia new];p.time=[VLCTime new];p.time.value=@1000;p.seekable=YES;p.acceptsSeek=YES;
  wantMedia=(__bridge void *)p.media;
  rejectFIFO=scenario==1;unsigned received=admissions,freed=releases;
  OrvexModernSession *s=[[OrvexModernSession alloc] initWithPlayer:p session:@"owner" generation:1 releaseLease:^{}];
  __block unsigned done=0;
  __weak OrvexModernSession *weakSession=s;
  s.liveASSSeekDiscontinuity=^{assert(weakSession.isLiveASSCommandRevoked);if(scenario==5)[weakSession retire];};
  beforeReceipt=^{assert(weakSession.isLiveASSCommandRevoked);if(scenario==6)[weakSession retire];};
  if(scenario==3)p.media=[VLCMedia new];
  @autoreleasepool{[s seekBy:250 completion:^{done++;}];}
  drain();
  assert(done==1 && s.isLiveASSCommandRevoked && !p.seekOffset && !p.seekDone);
  assert(admissions-received==(unsigned)(scenario<=2 || scenario==6));
  const BOOL held=scenario==0 || scenario==2;
  assert(releases-freed==(unsigned)(scenario==6));
  if(scenario==2){ // accepted replacement drops the old box; rejection drops it too
   @autoreleasepool{[s seekBy:250 completion:^{done++;}];}
   drain(); assert(done==2 && releases-freed==1 && admissions-received==2);
   rejectFIFO=YES;
   @autoreleasepool{[s seekBy:250 completion:^{done++;}];}
   drain(); assert(done==3 && releases-freed==2 && admissions-received==3);
  }
  if(scenario==0) { [s mediaPlayerStateChanged:VLCMediaPlayerStateStopped]; drain(); }
  else [s retire];
  beforeReceipt=nil;
  assert(releases-freed==(unsigned)(held ? (scenario==2 ? 2 : 1) : (scenario==6)));
 }}
 puts("PASS exact ARC box/selector and session pending ownership, failure, supersession and retirement");
}}
'''
    app_file = out/'app-host.mm'
    app_file.write_text(app)
    run(['xcrun','clang++','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror',
         '-DORVEX_ASS_RETAINED_SEEK=1','-DORVEX_ASS_TRACKED_SEEK=1',
         '-DORVEX_LIVE_ASS_PUBLICATION=1','-I'+str(adapter),'-framework','Foundation','-framework','CoreFoundation',
         str(app_file),'-o',str(out/'app-host')])
    run([str(out/'app-host')])
    def syntax(log, needle, cwd, path, flags):
        cmd = next(shlex.split(l) for l in log.read_text().splitlines()
                   if l.lstrip().startswith('/Applications/') and needle in l and ' -MMD ' in l)
        run(cmd[:cmd.index('-MMD')]+flags+['-fsyntax-only',str(path)],cwd=cwd)
    sdk = subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    cfg = vlc/'build-iphoneos-arm64/build'
    incs = [out/'core/lib',out/'core/src',cfg,cfg/'include',vlc/'include',vlc/'src',vlc/'src/input',
            vlc/'lib',vlc/'compat/stdbit',vlc/'contrib/arm64-iphoneos27.2/include']
    for tracked, retained in ((0,0),(1,0),(1,1)):
        flags = [f'-DORVEX_ASS_TRACKED_SEEK={tracked}',f'-DORVEX_ASS_RETAINED_SEEK={retained}']
        run(['xcrun','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-std=gnu11',
             '-DHAVE_CONFIG_H',*flags,'-fsyntax-only',*('-I'+str(p) for p in incs),str(core)])
        syntax(ref/'wrapper-build.log','/Sources/Playback/VLCMediaPlayer.m',ref/'wrapper',wrapper,flags)
        syntax(ref/'rn-build.log',str(adapter/'OrvexModernSession.mm'),ref,adapter/'OrvexModernSession.mm',
               [*flags,f'-DORVEX_LIVE_ASS_PUBLICATION={tracked}'])
print('PASS retained pending receipt: pinned replay, host ownership and iPhoneOS arm64 0/0, 1/0, 1/1; no link or device')
