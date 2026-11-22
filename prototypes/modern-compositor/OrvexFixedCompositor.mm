#import "OrvexFixedCompositor.h"
#import <Metal/Metal.h>
#include <cmath>
#include <stdint.h>
CIImage *OrvexOwnedARGBRegion(const uint8_t *bytes,size_t count,size_t pitch,size_t rows,
 size_t xo,size_t yo,size_t w,size_t h,unsigned opacity,CGRect rect,size_t canvasH) {
 if(!bytes||!w||!h||!pitch||pitch%4||!rows||rows>SIZE_MAX/pitch||count<rows*pitch||
    xo>pitch/4||w>pitch/4-xo||yo>rows||h>rows-yo||w>SIZE_MAX/4||h>SIZE_MAX/(w*4)||
    w*h*4>8*1024*1024||opacity>255||!canvasH||
    !std::isfinite(rect.origin.x)||!std::isfinite(rect.origin.y)||
    !std::isfinite(rect.size.width)||!std::isfinite(rect.size.height)||
    rect.origin.x<0||rect.origin.y<0||rect.size.width<=0||rect.size.height<=0||
    !std::isfinite(rect.origin.x+rect.size.width)||
    !std::isfinite(rect.origin.y+rect.size.height)||rect.origin.y+rect.size.height>canvasH)return nil;
 NSMutableData *data=[NSMutableData dataWithLength:w*h*4];if(!data)return nil;
 uint8_t *dst=(uint8_t*)data.mutableBytes;
 for(size_t y=0;y<h;y++)for(size_t x=0;x<w;x++){
  const uint8_t *p=bytes+(yo+y)*pitch+(xo+x)*4;uint8_t *q=dst+(y*w+x)*4;
  unsigned a=(p[0]*opacity+127)/255;
  q[0]=(p[3]*a+127)/255;q[1]=(p[2]*a+127)/255;q[2]=(p[1]*a+127)/255;q[3]=a;
 }
 CGColorSpaceRef srgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 CIImage *image=[CIImage imageWithBitmapData:data bytesPerRow:w*4 size:CGSizeMake(w,h) format:kCIFormatBGRA8 colorSpace:srgb];
 CGColorSpaceRelease(srgb);
 image=[[image imageByClampingToExtent] imageByApplyingTransform:CGAffineTransformMakeScale(rect.size.width/w,rect.size.height/h)];
 CGRect target=CGRectMake(rect.origin.x,canvasH-rect.origin.y-rect.size.height,rect.size.width,rect.size.height);
 image=[image imageByApplyingTransform:CGAffineTransformMakeTranslation(target.origin.x,target.origin.y)];
 return [image imageByCroppingToRect:target];
}
@implementation OrvexFixedCompositor {
 size_t _width,_height;
 NSThread *_thread;
 CIContext *_context;
 CVPixelBufferPoolRef _pool;
 CGColorSpaceRef _srgb;
 NSDictionary *_allocation;
}
- (instancetype)initWithWidth:(size_t)w height:(size_t)h software:(BOOL)software {
 if(!w||!h||w>1920||h>1080)return nil;
 if((self=[super init])){
  _width=w;_height=h;_thread=NSThread.currentThread;_software=software;
  _srgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGColorSpaceRef linear=CGColorSpaceCreateWithName(kCGColorSpaceExtendedLinearSRGB);
  if(!_srgb||!linear){if(linear)CGColorSpaceRelease(linear);return nil;}
  NSDictionary *options=@{kCIContextWorkingColorSpace:(__bridge id)linear,kCIContextCacheIntermediates:@NO};
  if(software){NSMutableDictionary *o=[options mutableCopy];o[kCIContextUseSoftwareRenderer]=@YES;_context=[CIContext contextWithOptions:o];}
  else {id<MTLDevice> device=MTLCreateSystemDefaultDevice();if(device)_context=[CIContext contextWithMTLDevice:device options:options];}
  CGColorSpaceRelease(linear);if(!_context)return nil;_contextCreations=1;
  NSDictionary *attrs=@{(id)kCVPixelBufferWidthKey:@(w),(id)kCVPixelBufferHeightKey:@(h),
   (id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),
   (id)kCVPixelBufferIOSurfacePropertiesKey:@{},(id)kCVPixelBufferMetalCompatibilityKey:@YES};
  if(CVPixelBufferPoolCreate(NULL,NULL,(__bridge CFDictionaryRef)attrs,&_pool)!=kCVReturnSuccess)return nil;
  _allocation=@{(id)kCVPixelBufferPoolAllocationThresholdKey:@3};
 }
 return self;
}
- (void)dealloc {if(_pool)CVPixelBufferPoolRelease(_pool);if(_srgb)CGColorSpaceRelease(_srgb);}
- (CVPixelBufferRef)copyOutputForInput:(CVPixelBufferRef)input regions:(NSArray<CIImage *>*)regions status:(OrvexComposeStatus*)status {
 *status=OrvexComposeUnsupported;
 if(NSThread.currentThread!=_thread||!input||CVPixelBufferGetWidth(input)!=_width||CVPixelBufferGetHeight(input)!=_height||CVPixelBufferGetPixelFormatType(input)!=kCVPixelFormatType_32BGRA||regions.count>16)return NULL;
 CFTypeRef color=CVBufferCopyAttachment(input,kCVImageBufferCGColorSpaceKey,NULL);
 BOOL valid=color&&CFEqual(color,_srgb);if(color)CFRelease(color);
 if(!valid)return NULL;
 for(NSString *key in @[(id)kCVImageBufferMasteringDisplayColorVolumeKey,(id)kCVImageBufferContentLightLevelInfoKey,(id)kCVImageBufferCleanApertureKey,(id)kCVImageBufferYCbCrMatrixKey,(id)kCVImageBufferColorPrimariesKey,(id)kCVImageBufferTransferFunctionKey,(id)kCVImageBufferPixelAspectRatioKey]){
  CFTypeRef value=CVBufferCopyAttachment(input,(__bridge CFStringRef)key,NULL);if(value){CFRelease(value);return NULL;}
 }
 CGRect bounds=CGRectMake(0,0,_width,_height);double total=0;
 for(CIImage *region in regions){CGRect rect=region.extent;if(!std::isfinite(rect.origin.x)||!std::isfinite(rect.origin.y)||!std::isfinite(rect.size.width)||!std::isfinite(rect.size.height)||CGRectIsEmpty(rect)||!CGRectContainsRect(bounds,rect))return NULL;total+=rect.size.width*rect.size.height;if(total>1920.*1080.)return NULL;}
 CVPixelBufferRef output=NULL;
 CVReturn code=CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(NULL,_pool,(__bridge CFDictionaryRef)_allocation,&output);
 if(code!=kCVReturnSuccess){*status=code==kCVReturnWouldExceedAllocationThreshold?OrvexComposePoolBusy:OrvexComposeRenderFailed;return NULL;}
 *status=OrvexComposeRenderFailed;BOOL success=NO;
 @try {
  CIImage *frame=[CIImage imageWithCVPixelBuffer:input options:@{kCIImageColorSpace:(__bridge id)_srgb}];
  for(CIImage *region in regions)frame=[region imageByCompositingOverImage:frame];
  CIRenderDestination *dest=[[CIRenderDestination alloc]initWithPixelBuffer:output];dest.colorSpace=_srgb;dest.flipped=YES;
  NSError *error=nil;CIRenderTask *task=[_context startTaskToRender:[frame imageByCroppingToRect:bounds] toDestination:dest error:&error];
  CIRenderInfo *info=task?[task waitUntilCompletedAndReturnError:&error]:nil;success=task&&info&&!error;
 } @catch(NSException *exception){(void)exception;success=NO;}
 if(!success){CVPixelBufferRelease(output);return NULL;}
 CVBufferRemoveAllAttachments(output);CVBufferSetAttachment(output,kCVImageBufferCGColorSpaceKey,_srgb,kCVAttachmentMode_ShouldPropagate);
 *status=OrvexComposeOK;return output;
}
@end
