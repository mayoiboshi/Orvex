#import "OrvexEffective709Bridge.h"
#import <Metal/Metal.h>
#include <cmath>
static BOOL ExactString(CVPixelBufferRef input,CFStringRef key,CFStringRef expected){
 CFTypeRef v=CVBufferCopyAttachment(input,key,NULL);BOOL ok=v&&CFGetTypeID(v)==CFStringGetTypeID()&&CFEqual(v,expected);if(v)CFRelease(v);return ok;
}
static BOOL SquarePAR(CVPixelBufferRef input){
 CFTypeRef v=CVBufferCopyAttachment(input,kCVImageBufferPixelAspectRatioKey,NULL);BOOL ok=NO;
 if(v&&CFGetTypeID(v)==CFDictionaryGetTypeID()&&CFDictionaryGetCount((CFDictionaryRef)v)==2){
  CFTypeRef a=CFDictionaryGetValue((CFDictionaryRef)v,kCVImageBufferPixelAspectRatioHorizontalSpacingKey),b=CFDictionaryGetValue((CFDictionaryRef)v,kCVImageBufferPixelAspectRatioVerticalSpacingKey);double x=0,y=0;
  ok=a&&b&&CFGetTypeID(a)==CFNumberGetTypeID()&&CFGetTypeID(b)==CFNumberGetTypeID()&&
   CFNumberGetValue((CFNumberRef)a,kCFNumberDoubleType,&x)&&CFNumberGetValue((CFNumberRef)b,kCFNumberDoubleType,&y)&&std::isfinite(x)&&x>0&&x<=65536&&x==floor(x)&&x==y;
 }
 if(v)CFRelease(v);return ok;
}
@implementation OrvexEffective709Bridge {
 size_t _width,_height;
 NSThread *_thread;
 CIContext *_context;
 CGColorSpaceRef _source709,_srgb;
 CVPixelBufferPoolRef _pool;
 NSDictionary *_allocation;
}
- (instancetype)initWithWidth:(size_t)w height:(size_t)h software:(BOOL)software {
 if(!w||!h||(w%2)||(h%2)||w>1920||h>1080)return nil;
 if((self=[super init])){
  _width=w;_height=h;_thread=NSThread.currentThread;
  _source709=CGColorSpaceCreateWithName(kCGColorSpaceITUR_709);_srgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGColorSpaceRef linear=CGColorSpaceCreateWithName(kCGColorSpaceExtendedLinearSRGB);
  if(!_source709||!_srgb||!linear){if(linear)CGColorSpaceRelease(linear);return nil;}
  NSDictionary*opts=@{kCIContextWorkingColorSpace:(__bridge id)linear,kCIContextCacheIntermediates:@NO};
  if(software){NSMutableDictionary*o=[opts mutableCopy];o[kCIContextUseSoftwareRenderer]=@YES;_context=[CIContext contextWithOptions:o];}
  else {id<MTLDevice>device=MTLCreateSystemDefaultDevice();if(device)_context=[CIContext contextWithMTLDevice:device options:opts];}
  CGColorSpaceRelease(linear);if(!_context)return nil;
  NSDictionary*attrs=@{(id)kCVPixelBufferWidthKey:@(w),(id)kCVPixelBufferHeightKey:@(h),(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),(id)kCVPixelBufferIOSurfacePropertiesKey:@{},(id)kCVPixelBufferMetalCompatibilityKey:@YES};
  if(CVPixelBufferPoolCreate(NULL,NULL,(__bridge CFDictionaryRef)attrs,&_pool))return nil;
  _allocation=@{(id)kCVPixelBufferPoolAllocationThresholdKey:@3};
 }return self;
}
- (void)dealloc {if(_source709)CGColorSpaceRelease(_source709);if(_srgb)CGColorSpaceRelease(_srgb);if(_pool)CVPixelBufferPoolRelease(_pool);}
- (CVPixelBufferRef)copySRGBFor420v:(CVPixelBufferRef)input status:(OrvexComposeStatus*)status {
 *status=OrvexComposeUnsupported;
 if(NSThread.currentThread!=_thread||!input||CVPixelBufferGetPixelFormatType(input)!=kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange||
  CVPixelBufferGetWidth(input)!=_width||CVPixelBufferGetHeight(input)!=_height||!CVPixelBufferIsPlanar(input)||CVPixelBufferGetPlaneCount(input)!=2||
  CVPixelBufferGetWidthOfPlane(input,0)!=_width||CVPixelBufferGetHeightOfPlane(input,0)!=_height||
  CVPixelBufferGetWidthOfPlane(input,1)!=_width/2||CVPixelBufferGetHeightOfPlane(input,1)!=_height/2||
  CVPixelBufferGetBytesPerRowOfPlane(input,0)<_width||CVPixelBufferGetBytesPerRowOfPlane(input,1)<_width)return NULL;
 if(!ExactString(input,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_709_2)||
  !ExactString(input,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_ITU_R_709_2)||
  !ExactString(input,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_709_2)||!SquarePAR(input))return NULL;
 NSSet*allowed=[NSSet setWithArray:@[(id)kCVImageBufferColorPrimariesKey,(id)kCVImageBufferTransferFunctionKey,(id)kCVImageBufferYCbCrMatrixKey,(id)kCVImageBufferPixelAspectRatioKey,(id)kCVImageBufferCGColorSpaceKey]];
 for(NSNumber*mode in @[@(kCVAttachmentMode_ShouldPropagate),@(kCVAttachmentMode_ShouldNotPropagate)]){
  NSDictionary*d=CFBridgingRelease(CVBufferCopyAttachments(input,(CVAttachmentMode)mode.intValue));
  for(id key in d)if(![allowed containsObject:key])return NULL;
 }
 CFTypeRef attached=CVBufferCopyAttachment(input,kCVImageBufferCGColorSpaceKey,NULL);
 if(attached){BOOL equal=CFGetTypeID(attached)==CGColorSpaceGetTypeID()&&CFEqual(attached,_source709);CFRelease(attached);if(!equal)return NULL;}
 CVPixelBufferRef output=NULL;CVReturn code=CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(NULL,_pool,(__bridge CFDictionaryRef)_allocation,&output);
 if(code){*status=code==kCVReturnWouldExceedAllocationThreshold?OrvexComposePoolBusy:OrvexComposeRenderFailed;return NULL;}
 BOOL success=NO;*status=OrvexComposeRenderFailed;
 @try {
  // CI interprets actual 420v matrix/range ONCE. This is only its RGB profile;
  // never manually matrix-transform the CIImage again or call it sRGB input.
  CIImage*image=[CIImage imageWithCVPixelBuffer:input options:@{kCIImageColorSpace:(__bridge id)_source709,kCIImageApplyCleanAperture:@NO}];
  CIRenderDestination*dest=[[CIRenderDestination alloc]initWithPixelBuffer:output];dest.colorSpace=_srgb;dest.flipped=YES;
  NSError*error=nil;CIRenderTask*task=[_context startTaskToRender:[image imageByCroppingToRect:CGRectMake(0,0,_width,_height)] toDestination:dest error:&error];
  CIRenderInfo*info=task?[task waitUntilCompletedAndReturnError:&error]:nil;success=task&&info&&!error;
 }@catch(NSException*exception){(void)exception;success=NO;}
 if(!success){CVPixelBufferRelease(output);return NULL;}
 CVBufferRemoveAllAttachments(output);CVBufferSetAttachment(output,kCVImageBufferCGColorSpaceKey,_srgb,kCVAttachmentMode_ShouldPropagate);
 *status=OrvexComposeOK;return output;
}
@end
