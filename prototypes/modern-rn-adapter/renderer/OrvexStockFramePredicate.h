#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#include <vlc_common.h>
#include <vlc_vout_display.h>
#include <vlc_subpicture.h>
#include <math.h>
// No pixel copy, CI graph, decoding, enqueue or presentation operation.
static BOOL OrvexStockFormat(const video_format_t*f,size_t w,size_t h){
 if(!f||f->i_chroma!=VLC_CODEC_CVPX_NV12||f->i_width!=w||f->i_height!=h||f->i_visible_width!=w||f->i_visible_height!=h||f->i_x_offset||f->i_y_offset||
  !f->i_sar_num||f->i_sar_num!=f->i_sar_den||f->orientation!=ORIENT_NORMAL||f->projection_mode!=PROJECTION_MODE_RECTANGULAR||f->multiview_mode!=MULTIVIEW_2D||
  f->primaries!=COLOR_PRIMARIES_BT709||f->transfer!=TRANSFER_FUNC_BT709||f->space!=COLOR_SPACE_BT709||f->color_range!=COLOR_RANGE_LIMITED||
  f->mastering.max_luminance||f->mastering.min_luminance||f->lighting.MaxCLL||f->lighting.MaxFALL||f->dovi.version_major||f->dovi.version_minor||f->dovi.profile||f->dovi.level||f->dovi.rpu_present||f->dovi.el_present||f->dovi.bl_present||f->dovi.bl_signal_compatibility_id||f->dovi.md_compression)return NO;
 for(unsigned i=0;i<6;i++)if(f->mastering.primaries[i])return NO;
 for(unsigned i=0;i<2;i++)if(f->mastering.white_point[i])return NO;return YES;
}
static BOOL OrvexStockTag(CVPixelBufferRef p,CFStringRef key,CFStringRef wanted){CFTypeRef v=CVBufferCopyAttachment(p,key,NULL);BOOL ok=v&&CFGetTypeID(v)==CFStringGetTypeID()&&CFEqual(v,wanted);if(v)CFRelease(v);return ok;}
static BOOL OrvexStockFrameAdmissible(const vout_display_t*vd,const picture_t*pic,const vlc_render_subpicture*spu,CMSampleBufferRef sample,BOOL direct){
 if(!direct||!vd||!pic||!vd->place||!sample||(spu&&spu->regions.size)||!CMSampleBufferDataIsReady(sample)||CMSampleBufferGetNumSamples(sample)!=1)return NO;
 CMSampleTimingInfo timing;if(CMSampleBufferGetSampleTimingInfo(sample,0,&timing)||!CMTIME_IS_NUMERIC(timing.presentationTimeStamp)||timing.presentationTimeStamp.timescale<=0)return NO;
 CFArrayRef sa=CMSampleBufferGetSampleAttachmentsArray(sample,false);if(sa)for(CFIndex i=0;i<CFArrayGetCount(sa);i++){CFTypeRef v=CFArrayGetValueAtIndex(sa,i);if(CFGetTypeID(v)!=CFDictionaryGetTypeID()||CFDictionaryGetCount((CFDictionaryRef)v))return NO;}
 CVPixelBufferRef p=CMSampleBufferGetImageBuffer(sample);if(!p||CVPixelBufferGetPixelFormatType(p)!=kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange||!CVPixelBufferIsPlanar(p)||CVPixelBufferGetPlaneCount(p)!=2)return NO;
 size_t w=CVPixelBufferGetWidth(p),h=CVPixelBufferGetHeight(p);if(!w||!h||w%2||h%2||w>1920||h>1080||CVPixelBufferGetWidthOfPlane(p,0)!=w||CVPixelBufferGetHeightOfPlane(p,0)!=h||CVPixelBufferGetWidthOfPlane(p,1)!=w/2||CVPixelBufferGetHeightOfPlane(p,1)!=h/2||CVPixelBufferGetBytesPerRowOfPlane(p,0)<w||CVPixelBufferGetBytesPerRowOfPlane(p,1)<w)return NO;
 if(!OrvexStockFormat(&pic->format,w,h)||!OrvexStockFormat(vd->source,w,h)||!OrvexStockFormat(vd->fmt,w,h))return NO;
 const vout_display_place_t*v=vd->place;if(!v->width||!v->height||v->width>8192||v->height>8192||v->x<0||v->y<0||v->x>8192||v->y>8192||(uint64_t)v->width*h!=(uint64_t)v->height*w)return NO;
 if(!OrvexStockTag(p,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_709_2)||!OrvexStockTag(p,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_ITU_R_709_2)||!OrvexStockTag(p,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_709_2))return NO;
 CFTypeRef par=CVBufferCopyAttachment(p,kCVImageBufferPixelAspectRatioKey,NULL);BOOL square=NO;
 if(par&&CFGetTypeID(par)==CFDictionaryGetTypeID()&&CFDictionaryGetCount((CFDictionaryRef)par)==2){CFTypeRef x=CFDictionaryGetValue((CFDictionaryRef)par,kCVImageBufferPixelAspectRatioHorizontalSpacingKey),y=CFDictionaryGetValue((CFDictionaryRef)par,kCVImageBufferPixelAspectRatioVerticalSpacingKey);double a=0,b=0;square=x&&y&&CFGetTypeID(x)==CFNumberGetTypeID()&&CFGetTypeID(y)==CFNumberGetTypeID()&&CFNumberGetValue((CFNumberRef)x,kCFNumberDoubleType,&a)&&CFNumberGetValue((CFNumberRef)y,kCFNumberDoubleType,&b)&&isfinite(a)&&a>0&&a<=65536&&a==floor(a)&&a==b;}if(par)CFRelease(par);if(!square)return NO;
 NSSet*allowed=[NSSet setWithArray:@[(id)kCVImageBufferColorPrimariesKey,(id)kCVImageBufferTransferFunctionKey,(id)kCVImageBufferYCbCrMatrixKey,(id)kCVImageBufferPixelAspectRatioKey,(id)kCVImageBufferCGColorSpaceKey]];
 for(NSNumber*mode in @[@(kCVAttachmentMode_ShouldPropagate),@(kCVAttachmentMode_ShouldNotPropagate)]){NSDictionary*d=CFBridgingRelease(CVBufferCopyAttachments(p,(CVAttachmentMode)mode.intValue));if(d.count>5)return NO;for(id key in d)if(![allowed containsObject:key])return NO;}
 CFTypeRef profile=CVBufferCopyAttachment(p,kCVImageBufferCGColorSpaceKey,NULL);if(profile){static CGColorSpaceRef expected;static dispatch_once_t once;dispatch_once(&once,^{expected=CGColorSpaceCreateWithName(kCGColorSpaceITUR_709);});BOOL same=expected&&CFGetTypeID(profile)==CGColorSpaceGetTypeID()&&CFEqual(profile,expected);CFRelease(profile);if(!same)return NO;}
 return YES;
}
