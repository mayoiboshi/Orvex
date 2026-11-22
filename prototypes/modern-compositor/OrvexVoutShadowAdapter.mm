#import "OrvexVoutShadowAdapter.h"
#import "OrvexEffective709Bridge.h"
#include <cmath>
static BOOL SupportedFormat(const video_format_t *f,size_t w,size_t h,BOOL effective709) {
 if(!f||f->mastering.max_luminance||f->mastering.min_luminance||f->lighting.MaxCLL||f->lighting.MaxFALL||
  f->dovi.version_major||f->dovi.version_minor||f->dovi.profile||f->dovi.level||f->dovi.rpu_present||f->dovi.el_present||f->dovi.bl_present)return NO;
 for(auto value:f->mastering.primaries)if(value)return NO;
 for(auto value:f->mastering.white_point)if(value)return NO;
 BOOL color=effective709 ? (f->i_chroma==VLC_CODEC_CVPX_NV12 && f->primaries==COLOR_PRIMARIES_BT709 && f->transfer==TRANSFER_FUNC_BT709 && f->space==COLOR_SPACE_BT709 && f->color_range==COLOR_RANGE_LIMITED) :
  (f->i_chroma==VLC_CODEC_BGRA && f->primaries==COLOR_PRIMARIES_SRGB && f->transfer==TRANSFER_FUNC_SRGB && f->space==COLOR_SPACE_SRGB && f->color_range==COLOR_RANGE_FULL);
 return color && f->i_width==w && f->i_height==h &&
  f->i_visible_width==w && f->i_visible_height==h && !f->i_x_offset && !f->i_y_offset &&
  f->i_sar_num && f->i_sar_num==f->i_sar_den && f->orientation==ORIENT_NORMAL &&
  f->projection_mode==PROJECTION_MODE_RECTANGULAR && f->multiview_mode==MULTIVIEW_2D;
}
static BOOL MapRegion(size_t w,size_t h,const vout_display_place_t *vp,const vout_display_place_t *r,CGRect *out) {
 // Same bounded equal-aspect mapping as reviewed B12, now top-left output.
 if(!vp||!r||!out||!w||!h||w>1920||h>1080||!vp->width||!vp->height||
  vp->width>8192||vp->height>8192||vp->x<0||vp->y<0||vp->x>8192||vp->y>8192||
  !r->width||!r->height||r->width>vp->width||r->height>vp->height||
  r->x<vp->x||r->y<vp->y||r->x>vp->x+(int64_t)vp->width||r->y>vp->y+(int64_t)vp->height||
  (uint64_t)vp->width*h!=(uint64_t)vp->height*w)return NO;
 uint64_t x=r->x-vp->x,y=r->y-vp->y;
 if(x>vp->width-r->width||y>vp->height-r->height)return NO;
 *out=CGRectMake((double)x*w/vp->width,(double)y*h/vp->height,(double)r->width*w/vp->width,(double)r->height*h/vp->height);return YES;
}
@implementation OrvexVoutShadowAdapter {
 BOOL _software;
 NSThread *_thread;
 OrvexFixedCompositor *_compositor;
 OrvexEffective709Bridge *_effective709;
}
- (instancetype)initWithSoftware:(BOOL)software {
 if((self=[super init])){_software=software;_thread=NSThread.currentThread;}return self;
}
- (CMSampleBufferRef)copyCandidateForDisplay:(const vout_display_t *)vd picture:(const picture_t *)pic
 subpicture:(const vlc_render_subpicture *)spu original:(CMSampleBufferRef)sample status:(OrvexComposeStatus *)status {
 return [self copyCandidateForDisplay:vd picture:pic subpicture:spu original:sample directCVPX:NO status:status];
}
- (CMSampleBufferRef)copyCandidateForDisplay:(const vout_display_t *)vd picture:(const picture_t *)pic
 subpicture:(const vlc_render_subpicture *)spu original:(CMSampleBufferRef)sample directCVPX:(BOOL)directCVPX status:(OrvexComposeStatus *)status {
 *status=OrvexComposeUnsupported;
 if(NSThread.currentThread!=_thread||!vd||!pic||!sample||!vd->place||pic->b_force||pic->date<VLC_TICK_0||
  !CMSampleBufferDataIsReady(sample)||CMSampleBufferGetNumSamples(sample)!=1||
  (spu&&(spu->regions.size>16||spu->regions.size>spu->regions.cap||(spu->regions.size&&!spu->regions.data))))return NULL;
 CVPixelBufferRef input=CMSampleBufferGetImageBuffer(sample);if(!input)return NULL;
 size_t w=CVPixelBufferGetWidth(input),h=CVPixelBufferGetHeight(input);
 BOOL effective709=pic->format.i_chroma==VLC_CODEC_CVPX_NV12;
 // No converter output is interpreted using original-picture metadata.
 if(effective709 && (!directCVPX || CVPixelBufferGetPixelFormatType(input)!=kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange))return NULL;
 if(!w||!h||w>1920||h>1080||!SupportedFormat(&pic->format,w,h,effective709)||!SupportedFormat(vd->fmt,w,h,effective709)||!SupportedFormat(vd->source,w,h,effective709))return NULL;
 CGRect whole; if(!MapRegion(w,h,vd->place,vd->place,&whole))return NULL;
 CMSampleTimingInfo timing;
 if(CMSampleBufferGetSampleTimingInfo(sample,0,&timing)||!CMTIME_IS_NUMERIC(timing.presentationTimeStamp)||timing.presentationTimeStamp.timescale<=0||
  (CMTIME_IS_VALID(timing.duration)&&(!CMTIME_IS_NUMERIC(timing.duration)||timing.duration.value<0))||
  (CMTIME_IS_VALID(timing.decodeTimeStamp)&&!CMTIME_IS_NUMERIC(timing.decodeTimeStamp)))return NULL;
 CFArrayRef attachments=CMSampleBufferGetSampleAttachmentsArray(sample,false);
 if(attachments)for(CFIndex i=0;i<CFArrayGetCount(attachments);i++){
  CFTypeRef value=CFArrayGetValueAtIndex(attachments,i);
  if(CFGetTypeID(value)!=CFDictionaryGetTypeID()||CFDictionaryGetCount((CFDictionaryRef)value))return NULL;
 }
 NSMutableArray<CIImage*>*regions=[NSMutableArray new];size_t bytes=0;
 if(spu)for(size_t i=0;i<spu->regions.size;i++){
  const subpicture_region_rendered *r=spu->regions.data[i];if(!r||!r->p_picture)return NULL;
  const picture_t *p=r->p_picture;CGRect rect;
  if(p->format.i_chroma!=VLC_CODEC_ARGB||p->i_planes!=1||p->p[0].i_pitch<=0||p->p[0].i_lines<=0||p->p[0].i_pixel_pitch!=4||
   r->i_alpha<0||r->i_alpha>255||!MapRegion(w,h,vd->place,&r->place,&rect))return NULL;
  size_t pitch=p->p[0].i_pitch,rows=p->p[0].i_lines;
  if(rows>SIZE_MAX/pitch||rows*pitch>32*1024*1024-bytes)return NULL;bytes+=rows*pitch;
  CIImage *region=OrvexOwnedARGBRegion(p->p[0].p_pixels,rows*pitch,pitch,rows,p->format.i_x_offset,p->format.i_y_offset,
    p->format.i_visible_width,p->format.i_visible_height,r->i_alpha,rect,h);
  if(!region)return NULL;[regions addObject:region];
 }
 if(!_compositor)_compositor=[[OrvexFixedCompositor alloc]initWithWidth:w height:h software:_software];
 if(!_compositor){*status=OrvexComposeRenderFailed;return NULL;}
 CVPixelBufferRef normalized=NULL,output=NULL;
 @try {
  if(effective709){
   if(!_effective709)_effective709=[[OrvexEffective709Bridge alloc]initWithWidth:w height:h software:_software];
   if(!_effective709){*status=OrvexComposeRenderFailed;return NULL;}
   normalized=[_effective709 copySRGBFor420v:input status:status];if(!normalized)return NULL;
  }
  output=[_compositor copyOutputForInput:normalized?normalized:input regions:regions status:status];
 }@finally{if(normalized)CVPixelBufferRelease(normalized);}
 if(!output)return NULL;
 CMVideoFormatDescriptionRef description=NULL;CMSampleBufferRef candidate=NULL;
 OSStatus code=CMVideoFormatDescriptionCreateForImageBuffer(NULL,output,&description);
 if(!code)code=CMSampleBufferCreateReadyWithImageBuffer(NULL,output,description,&timing,&candidate);
 if(description)CFRelease(description);CVPixelBufferRelease(output);
 if(code){if(candidate)CFRelease(candidate);*status=OrvexComposeRenderFailed;return NULL;}
 *status=OrvexComposeOK;return candidate;
}
@end
