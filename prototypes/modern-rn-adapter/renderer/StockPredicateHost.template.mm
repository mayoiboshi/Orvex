#import "OrvexStockFramePredicate.h"
#include <initializer_list>
static int checks;
static void check(BOOL ok,const char*why){checks++;if(!ok){fprintf(stderr,"FAIL %s\n",why);exit(2);}}
// ACTUAL_FIXTURES
int main(){@autoreleasepool{
 CMSampleBufferRef original=sample(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);video_format_t source=fmt(),display=fmt();picture_t pic={};pic.format=fmt();vout_display_place_t vp={.x=0,.y=0,.width=8,.height=8};vout_display_t vd={};vd.source=&source;vd.fmt=&display;vd.place=&vp;vlc_render_subpicture spu={};
 auto good=[&](){return OrvexStockFrameAdmissible(&vd,&pic,&spu,original,YES);};check(good(),"actual stock420v predicate");pic.b_force=true;check(good(),"forced flag alone is not format failure");pic.b_force=false;check(!OrvexStockFrameAdmissible(&vd,&pic,&spu,original,NO),"converter rejected");spu.regions.size=1;check(!good(),"any current SPU including transparent rejected");spu.regions.size=0;
 for(video_format_t*f:{&source,&display,&pic.format}){auto old=*f;f->color_range=COLOR_RANGE_FULL;check(!good(),"descriptor range conflict");*f=old;f->transfer=TRANSFER_FUNC_UNDEF;check(!good(),"descriptor transfer missing");*f=old;f->i_chroma=VLC_CODEC_NV12;check(!good(),"raw vs CVPX");*f=old;f->i_x_offset=1;check(!good(),"cropped descriptor");*f=old;}
 vp.width=7;check(!good(),"viewport aspect");vp.width=8;source.dovi.bl_signal_compatibility_id=1;check(!good(),"Dolby metadata");source.dovi.bl_signal_compatibility_id=0;
 CVPixelBufferRef p=CMSampleBufferGetImageBuffer(original);CVBufferSetAttachment(p,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ,kCVAttachmentMode_ShouldPropagate);check(!good(),"PQ tag");CVBufferSetAttachment(p,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_ITU_R_709_2,kCVAttachmentMode_ShouldPropagate);par(p,2);check(!good(),"non-squarePAR");par(p,1);CVBufferSetAttachment(p,kCVImageBufferCleanApertureKey,(__bridge CFDictionaryRef)@{},kCVAttachmentMode_ShouldNotPropagate);check(!good(),"crop metadata");CVBufferRemoveAttachment(p,kCVImageBufferCleanApertureKey);check(good(),"predicate stateless after repair; token supplies sticky revoke");
 CMSampleBufferRef full=sample(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange);check(!OrvexStockFrameAdmissible(&vd,&pic,NULL,full,YES),"actual420f");CFRelease(full);
 CFArrayRef attachments=CMSampleBufferGetSampleAttachmentsArray(original,true);CFMutableDictionaryRef entry=(CFMutableDictionaryRef)CFArrayGetValueAtIndex(attachments,0);CFDictionarySetValue(entry,kCMSampleAttachmentKey_DisplayImmediately,kCFBooleanTrue);check(!good(),"special presentation attachment");CFDictionaryRemoveAllValues(entry);check(good(),"original retained sample usable");CFRelease(original);
 NSLog(@"PASS %d actual stock metadata predicate assertions; no CI or pixel copy",checks);
}}
