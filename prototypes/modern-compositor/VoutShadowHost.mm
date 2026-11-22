#import "OrvexVoutShadowAdapter.h"
static int checks;
static void check(BOOL ok,const char*why){checks++;if(!ok){fprintf(stderr,"FAIL %s\n",why);exit(2);}}
static CMSampleBufferRef sample(void){
 CVPixelBufferRef p=NULL;NSDictionary*attrs=@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{},(id)kCVPixelBufferMetalCompatibilityKey:@YES};check(CVPixelBufferCreate(NULL,8,8,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)attrs,&p)==0,"input buffer");
 CVPixelBufferLockBaseAddress(p,0);uint8_t*b=(uint8_t*)CVPixelBufferGetBaseAddress(p);for(int y=0;y<8;y++)for(int x=0;x<8;x++){uint8_t*q=b+y*CVPixelBufferGetBytesPerRow(p)+x*4;q[0]=255;q[1]=0;q[2]=0;q[3]=255;}CVPixelBufferUnlockBaseAddress(p,0);
 CGColorSpaceRef s=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);CVBufferSetAttachment(p,kCVImageBufferCGColorSpaceKey,s,kCVAttachmentMode_ShouldPropagate);CGColorSpaceRelease(s);
 CMVideoFormatDescriptionRef desc=NULL;check(CMVideoFormatDescriptionCreateForImageBuffer(NULL,p,&desc)==0,"input description");
 CMSampleTimingInfo timing={CMTimeMake(1,24),{1001,24000,kCMTimeFlags_Valid,7},kCMTimeInvalid};CMSampleBufferRef sample=NULL;
 check(CMSampleBufferCreateReadyWithImageBuffer(NULL,p,desc,&timing,&sample)==0,"input sample");CFRelease(desc);CVPixelBufferRelease(p);return sample;
}
static video_format_t format(void){video_format_t f={};f.i_chroma=VLC_CODEC_BGRA;f.i_width=f.i_visible_width=f.i_height=f.i_visible_height=8;f.i_sar_num=f.i_sar_den=1;f.orientation=ORIENT_NORMAL;f.projection_mode=PROJECTION_MODE_RECTANGULAR;f.primaries=COLOR_PRIMARIES_SRGB;f.transfer=TRANSFER_FUNC_SRGB;f.space=COLOR_SPACE_SRGB;f.color_range=COLOR_RANGE_FULL;return f;}
static void pixel(CMSampleBufferRef sample,int x,int y,int b,int g,int r,const char*why){
 CVPixelBufferRef p=CMSampleBufferGetImageBuffer(sample);CVPixelBufferLockBaseAddress(p,kCVPixelBufferLock_ReadOnly);uint8_t*q=(uint8_t*)CVPixelBufferGetBaseAddress(p)+y*CVPixelBufferGetBytesPerRow(p)+x*4;
 BOOL ok=abs(q[0]-b)<=3&&abs(q[1]-g)<=3&&abs(q[2]-r)<=3&&q[3]==255;CVPixelBufferUnlockBaseAddress(p,kCVPixelBufferLock_ReadOnly);check(ok,why);
}
static BOOL same(CMTime a,CMTime b){return a.value==b.value&&a.timescale==b.timescale&&a.flags==b.flags&&a.epoch==b.epoch;}
static void run(BOOL software){@autoreleasepool{
 OrvexVoutShadowAdapter*a=[[OrvexVoutShadowAdapter alloc]initWithSoftware:software];CMSampleBufferRef original=sample();video_format_t f=format();vout_display_place_t vp={.x=10,.y=20,.width=16,.height=16};vout_display_t vd={};vd.source=&f;vd.fmt=&f;vd.place=&vp;picture_t pic={};pic.format=f;pic.date=VLC_TICK_0+1000000;OrvexComposeStatus status;
 uint8_t data[64]={};const uint8_t corners[4][4]={{128,255,0,0},{255,0,255,0},{255,0,0,255},{255,255,255,255}};for(int y=0;y<2;y++)for(int x=0;x<2;x++)memcpy(data+(y+1)*16+(x+1)*4,corners[y*2+x],4);
 picture_t cue={};cue.format.i_chroma=VLC_CODEC_ARGB;cue.format.i_x_offset=cue.format.i_y_offset=1;cue.format.i_visible_width=cue.format.i_visible_height=2;cue.i_planes=1;cue.p[0].p_pixels=data;cue.p[0].i_pitch=16;cue.p[0].i_lines=4;cue.p[0].i_pixel_pitch=4;
 subpicture_region_rendered region={.p_picture=&cue,.place={.x=10,.y=20,.width=4,.height=4},.i_alpha=255};subpicture_region_rendered*ptr=&region;vlc_render_subpicture spu={};spu.regions.data=&ptr;spu.regions.size=spu.regions.cap=1;spu.i_order=1;
 CMSampleBufferRef out=[a copyCandidateForDisplay:&vd picture:&pic subpicture:&spu original:original status:&status];if(!out)fprintf(stderr,"candidate status=%lu software=%d\n",(unsigned long)status,software);check(out&&status==OrvexComposeOK,"real VLC region candidate");
 pixel(out,0,0,187,0,188,"viewport offset+half alpha");pixel(out,1,0,0,255,0,"current top right");pixel(out,0,1,255,0,0,"current bottom left");pixel(out,1,1,255,255,255,"current bottom right");
 CMSampleTimingInfo before,after;CMSampleBufferGetSampleTimingInfo(original,0,&before);CMSampleBufferGetSampleTimingInfo(out,0,&after);check(same(before.duration,after.duration)&&same(before.presentationTimeStamp,after.presentationTimeStamp)&&same(before.decodeTimeStamp,after.decodeTimeStamp),"exact timing/epoch/invalid DTS preserved");
 memset(data,0,sizeof(data));pixel(out,1,0,0,255,0,"output does not borrow old subtitle memory");CFRelease(out);
 out=[a copyCandidateForDisplay:&vd picture:&pic subpicture:&spu original:original status:&status];check(out!=NULL,"new current transparent SPU");pixel(out,0,0,255,0,0,"no cached prior cue");CFRelease(out);
 out=[a copyCandidateForDisplay:&vd picture:&pic subpicture:NULL original:original status:&status];check(out!=NULL,"no selected SPU gap");pixel(out,0,0,255,0,0,"gap original pixels");check(CVPixelBufferGetPixelFormatType(CMSampleBufferGetImageBuffer(out))==kCVPixelFormatType_32BGRA,"gap fixed BGRA");CFRelease(out);
 auto rejected=[&](const char*why){CMSampleBufferRef bad=[a copyCandidateForDisplay:&vd picture:&pic subpicture:&spu original:original status:&status];check(!bad&&status==OrvexComposeUnsupported,why);};
 pic.b_force=true;rejected("forced frame");pic.b_force=false;pic.date=VLC_TICK_INVALID;rejected("invalid media tick");pic.date=VLC_TICK_0;
 region.place.x=9;rejected("clipped region");region.place.x=10;vp.width=17;rejected("nonuniform viewport");check(![a copyCandidateForDisplay:&vd picture:&pic subpicture:NULL original:original status:&status],"gap also validates viewport");vp.width=16;
 cue.p[0].i_pitch=-16;rejected("negative pitch");cue.p[0].i_pitch=16;cue.format.i_chroma=VLC_CODEC_BGRA;rejected("wrong subtitle packing");cue.format.i_chroma=VLC_CODEC_RGBA;rejected("raw libass RGBA not ARGB");cue.format.i_chroma=VLC_CODEC_ARGB;
 spu.regions.cap=0;rejected("invalid vector capacity");spu.regions.cap=1;ptr=NULL;rejected("null region");ptr=&region;
 f.transfer=TRANSFER_FUNC_SMPTE_ST2084;rejected("source PQ");f.transfer=TRANSFER_FUNC_SRGB;f.color_range=COLOR_RANGE_LIMITED;rejected("source limited range");f.color_range=COLOR_RANGE_FULL;f.mastering.max_luminance=1000;rejected("source contradictory HDR");f.mastering.max_luminance=0;
 pic.format.i_x_offset=1;rejected("picture aperture");pic.format.i_x_offset=0;f.orientation=ORIENT_ROTATED_90;rejected("source rotation");f.orientation=ORIENT_NORMAL;
 CFArrayRef attachments=CMSampleBufferGetSampleAttachmentsArray(original,true);CFMutableDictionaryRef dict=(CFMutableDictionaryRef)CFArrayGetValueAtIndex(attachments,0);CFDictionarySetValue(dict,kCMSampleAttachmentKey_DisplayImmediately,kCFBooleanTrue);rejected("unsupported sample timing attachment");CFDictionaryRemoveAllValues(dict);
 pixel(original,0,0,255,0,0,"original inline sample never mutated");out=[a copyCandidateForDisplay:&vd picture:&pic subpicture:NULL original:original status:&status];check(out!=NULL,"recovers after unsupported without terminal");CFRelease(out);CFRelease(original);
}}
int main(){run(YES);run(NO);printf("PASS %d assertions with actual VLC headers + CoreImage/CoreMedia, software/Metal; no engine or device\n",checks);}
