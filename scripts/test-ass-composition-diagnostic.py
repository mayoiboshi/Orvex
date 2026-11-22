#!/usr/bin/env python3
"""Exact 0047–0053 replay; same adapter behavior with bounded finite rejection reasons."""
from pathlib import Path
from hashlib import sha256
import argparse,json,shlex,shutil,subprocess,tempfile

repo=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--fresh-stage',required=True,type=Path)
p.add_argument('--pixel-host', action='store_true', help='also run real CoreVideo fixtures when host permits IOSurface allocation')
cli=p.parse_args()
stage=cli.fresh_stage.resolve()
vlc=stage/'vlc-source'
cc=stage/'compile-checked'
head=Path('modules/video_output/apple')
renderer=head/'VLCSampleBufferDisplay.m'
adapter=head/'OrvexVoutShadowAdapter.mm'
prov=repo/'prototypes/modern-compositor/provenance'
names=['cold-seek-witness','cold-structural-owner','cold-proof-candidate','cold-hidden-scratch',
       'cold-continuous-typed','pip-render-stage-diagnostic','pip-compositor-failure-detail','ass-pinned-floor-placement']
def h(p): return sha256(p.read_bytes()).hexdigest()
def run(*args,**kwargs): subprocess.run(args,check=True,timeout=50,**kwargs)
with tempfile.TemporaryDirectory(prefix='orvex-compose-detail-test.') as temp:
 d=Path(temp)
 (d/head).mkdir(parents=True)
 for path in (renderer,adapter): shutil.copyfile(vlc/path,d/path)
 for i,name in enumerate(names,47):
  patch,=list(prov.glob(f'{i:04d}-*.patch'))
  m=json.loads((prov/f'{name}-manifest.json').read_text())
  assert h(patch)==m['patchSHA256']
  assert all(h(d/f)==x['baseSHA256'] for f,x in m['files'].items())
  run('patch','--batch','-p1','-i',str(patch),cwd=d)
  assert all(h(d/f)==x['patchedSHA256'] for f,x in m['files'].items())
 relative=d/'modules/codec'
 relative.mkdir()
 (relative/'vt_utils.h').symlink_to(vlc/'modules/codec/vt_utils.h')
 logs=(cc/'make-modules.log').read_text().splitlines()
 for path in (renderer,adapter):
  record=next(x for x in logs if x.startswith('libtool: compile:  ') and path.name in x)
  a=shlex.split(record.removeprefix('libtool: compile:  '))
  a=a[:a.index('-MT') if '-MT' in a else a.index('-c')]
  assert a[a.index('-arch')+1]=='arm64'
  assert not any(x in a for x in ('-c','-o','-MF','-MMD','-MD'))
  for gate in (0,1):
   run(*a,*(('-Drestrict=__restrict',) if path==adapter else ()),'-iquote',str(vlc/head),f'-DORVEX_ASS_COLD_SEEK_WITNESS={gate}',
       f'-DORVEX_ASS_PIP_RENDER_DIAGNOSTICS={gate}',f'-DORVEX_ASS_PINNED_FLOOR_PLACEMENT={gate}','-fsyntax-only',str(d/path),cwd=cc/'build/modules')
 host=d/'host.mm'
 text=(repo/'prototypes/modern-compositor/Vout420Host.mm').read_text()
 text=text.replace('#include <initializer_list>','#include <initializer_list>\n@interface OrvexVoutShadowAdapter (DiagnosticHost)\n- (NSUInteger)orvexLastCompositionDiagnosticStage;\n@end')
 text='\n'.join(text.splitlines()[:-1])+r'''
int main(){@autoreleasepool{
 OrvexVoutShadowAdapter *a=[[OrvexVoutShadowAdapter alloc]initWithSoftware:YES];
 CMSampleBufferRef s=sample(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);
 picture_t p={}; p.format=fmt(); p.date=VLC_TICK_0+100;
 video_format_t src=fmt(), dst=fmt(); vout_display_place_t place={.width=16,.height=16};
 vout_display_t vd={}; vd.source=&src; vd.fmt=&dst; vd.place=&place;
 OrvexComposeStatus status;
 auto get=[&](BOOL direct,const vlc_render_subpicture *spu=nullptr){
  return [a copyCandidateForDisplay:&vd picture:&p subpicture:spu original:s directCVPX:direct status:&status];
 };
 auto expect=[&](NSUInteger code){check(status==OrvexComposeUnsupported&&[a orvexLastCompositionDiagnosticStage]==code,"exact rejected stage");};
 check(!get(NO),"indirect baseline rejected"); expect(16);
 src.primaries=COLOR_PRIMARIES_BT601_625; src.space=COLOR_SPACE_BT601;
 check(!get(YES),"untagged 540 fallback tuple stays rejected"); expect(17); src=fmt();
 dst.i_height=16;
 check(!get(YES),"aligned backing not silently cropped"); expect(18); dst=fmt();
 place.height=15;
 check(!get(YES),"rounded or distorted viewport still rejected"); expect(19); place.height=16;
 vlc_render_subpicture bad={}; bad.regions.size=17;
 check(!get(YES,&bad),"oversized regions"); expect(20);
 p.b_force=true;
 check(!get(YES),"forced frame"); expect(15); p.b_force=false;
 par(CMSampleBufferGetImageBuffer(s),2);
 check(!get(YES),"attachment mismatch"); expect(21);
 par(CMSampleBufferGetImageBuffer(s),1);
 CMSampleBufferRef output=get(YES);
 check(output && status==OrvexComposeOK && [a orvexLastCompositionDiagnosticStage]==0,"actual matching 709 output unchanged and scalar reset");
 CFRelease(output); CFRelease(s); printf("PASS %d real adapter fixture/stage assertions\n",checks);
}}
'''
 host.write_text(text)
 args=['xcrun','clang++','-std=c++17','-fobjc-arc','-Drestrict=__restrict','-DORVEX_ASS_PIP_RENDER_DIAGNOSTICS=1',
       '-fsanitize=address,undefined','-I'+str(vlc/'include'),'-I'+str(cc/'build/include'),'-I'+str(vlc/head)]
 for fw in ('Foundation','CoreGraphics','CoreImage','CoreVideo','CoreMedia','Metal','QuartzCore'): args+=['-framework',fw]
 if cli.pixel_host:
  run(*args,str(d/adapter),str(vlc/head/'OrvexFixedCompositor.mm'),str(vlc/head/'OrvexEffective709Bridge.mm'),str(host),'-o',str(d/'host'))
  run(str(d/'host'))
 pure=d/'geometry.mm'
 adapter_source=(d/adapter).read_text()
 upstream=(vlc/'src/video_output/display.c').read_text()
 placement=upstream[upstream.index('static void vout_display_PlaceRotatedPicture('):upstream.index('/** Translates window coordinates')]
 geom=adapter_source[adapter_source.index('static BOOL SupportedColor('):adapter_source.index('@implementation OrvexVoutShadowAdapter')]
 pure.write_text(r'''
#import "OrvexVoutShadowAdapter.h"
#include <cassert>
#include <initializer_list>
void vout_display_GetDefaultDisplaySize(unsigned *,unsigned *,
       const video_format_t *,const struct vout_display_placement *) {
 assert(false); // FIT_NONE is purposely forbidden by the adapter.
}
void video_format_ApplyRotation(video_format_t *out,const video_format_t *source) {
 assert(source->orientation==ORIENT_NORMAL); *out=*source;
}
'''+placement+geom+r'''
static video_format_t format(unsigned w,unsigned h){
 video_format_t f={}; f.i_chroma=VLC_CODEC_CVPX_NV12; f.i_width=f.i_visible_width=w;
 f.i_height=f.i_visible_height=h; f.i_sar_num=f.i_sar_den=1;
 f.primaries=COLOR_PRIMARIES_BT709; f.transfer=TRANSFER_FUNC_BT709;
 f.space=COLOR_SPACE_BT709; f.color_range=COLOR_RANGE_LIMITED; return f;
}
int main() {
 video_format_t src=format(1280,720);
 assert(SupportedColor(&src,YES) && BoundedGeometry(&src,1280,720));
 auto sd=format(960,540); sd.primaries=COLOR_PRIMARIES_BT601_625; sd.transfer=TRANSFER_FUNC_SRGB;
 sd.space=COLOR_SPACE_BT601; sd.i_height=544;
 assert(!SupportedColor(&sd,YES) && !BoundedGeometry(&sd,960,540));
 vout_display_cfg_t cfg={}; cfg.display.sar.num=cfg.display.sar.den=1;
 cfg.display.fitting=VLC_VIDEO_FIT_SMALLER;
 vout_display_t vd={}; vd.cfg=&cfg; vd.source=&src;
 for (auto width : {1319u,1320u}) {
  cfg.display.width=width; cfg.display.height=2000;
  vout_display_place_t p={}; vout_display_PlacePicture(&p,&src,&cfg.display); vd.place=&p;
  assert(p.width==width && p.height==width*720/1280 && (uint64_t)p.width*720!=(uint64_t)p.height*1280);
  CGRect mapped={}; assert(!MapRegion(1280,720,&p,&p,&mapped,NO));
  assert(PinnedRoundedPlacement(&vd,1280,720));
  assert(MapRegion(1280,720,&p,&p,&mapped,YES) && mapped.size.width==1280 && mapped.size.height==720);
  auto wrong=p; wrong.height++; vd.place=&wrong;
  assert(!PinnedRoundedPlacement(&vd,1280,720)); // even ±1 isn't automatically okay
  wrong=p; wrong.y++; assert(!PinnedRoundedPlacement(&vd,1280,720));
  wrong=p; wrong.x=-1; assert(!PinnedRoundedPlacement(&vd,1280,720));
  vd.place=&p; cfg.display.sar.den=2; assert(!PinnedRoundedPlacement(&vd,1280,720)); cfg.display.sar.den=1;
  cfg.display.fitting=VLC_VIDEO_FIT_LARGER; assert(!PinnedRoundedPlacement(&vd,1280,720)); cfg.display.fitting=VLC_VIDEO_FIT_SMALLER;
 }
 cfg.display.width=1320;
 for (auto viewHeight : {742u,743u}) {
  cfg.display.height=viewHeight;
  vout_display_place_t p={}; vout_display_PlacePicture(&p,&src,&cfg.display); vd.place=&p;
  assert(p.width==(viewHeight==742 ? 1319 : 1320) && p.height==viewHeight);
  assert(PinnedRoundedPlacement(&vd,1280,720));
  CGRect mapped={};
  assert(MapRegion(1280,720,&p,&p,&mapped,YES) && mapped.size.width==1280 && mapped.size.height==720);
 }
 cfg.display.width=2800; cfg.display.height=1320;
 vout_display_place_t p={}; vout_display_PlacePicture(&p,&src,&cfg.display); vd.place=&p;
 assert(p.width==2346 && p.height==1320 && PinnedRoundedPlacement(&vd,1280,720));
 CGRect out={};
 vout_display_place_t outside=p; outside.x++; assert(!MapRegion(1280,720,&p,&outside,&out,YES));
 puts("PASS exact upstream viewport (1319 x 741, 1320 x 742, 2346 x 1320), real 1320 x {742,743} canonical cfg, mismatch, crop and SD-color cases");
}
''')
 run(*args,'-DORVEX_ASS_PINNED_FLOOR_PLACEMENT=1',str(pure),'-o',str(d/'geometry'))
 run(str(d/'geometry'))
print('Exact 0047–0054 replay and both actual iPhoneOS arm64 units with gates 0/1 passed.')
