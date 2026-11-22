#import "OrvexASSFirstFailure.h"
#import <CoreVideo/CoreVideo.h>
#import <CoreMedia/CoreMedia.h>
static uint64_t OrvexASSAttachmentBits(CVPixelBufferRef pixel) {
 if(!pixel)return 0;uint64_t bits=0;
 for(int m=0;m<2;m++) {
  CFDictionaryRef cf=CVBufferCopyAttachments(pixel,m?kCVAttachmentMode_ShouldNotPropagate:kCVAttachmentMode_ShouldPropagate);
  if(!cf)continue;
  NSDictionary *dict=CFBridgingRelease(cf);
  for(id key in dict){id value=dict[key];
   if([key isEqual:(id)kCVImageBufferChromaLocationTopFieldKey]){bits|=OrvexASSAttachTopPresent;if([value isEqual:(id)kCVImageBufferChromaLocation_Left])bits|=OrvexASSAttachTopLeft;else if(![value isKindOfClass:NSString.class])bits|=OrvexASSAttachWrongType;}
   else if([key isEqual:(id)kCVImageBufferChromaLocationBottomFieldKey]){bits|=OrvexASSAttachBottomPresent;if([value isEqual:(id)kCVImageBufferChromaLocation_Left])bits|=OrvexASSAttachBottomLeft;else if(![value isKindOfClass:NSString.class])bits|=OrvexASSAttachWrongType;}
   else if([key isEqual:(id)kCVImageBufferCleanApertureKey])bits|=OrvexASSAttachCleanAperture;
   else if([key isEqual:(id)kCVImageBufferPreferredCleanApertureKey])bits|=OrvexASSAttachPreferredCleanAperture;
   else if([key isEqual:(id)kCVImageBufferFieldCountKey])bits|=OrvexASSAttachFieldCount;
   else if([key isEqual:(id)kCVImageBufferGammaLevelKey])bits|=OrvexASSAttachGamma;
   else if([key isEqual:(id)kCVImageBufferCGColorSpaceKey])bits|=OrvexASSAttachCGColorSpace;
   else if([key isEqual:(id)kCVImageBufferColorPrimariesKey]){bits|=OrvexASSAttachPrimariesPresent;if([value isEqual:(id)kCVImageBufferColorPrimaries_ITU_R_709_2])bits|=OrvexASSAttachPrimaries709;else if(![value isKindOfClass:NSString.class])bits|=OrvexASSAttachWrongType;}
   else if([key isEqual:(id)kCVImageBufferTransferFunctionKey]){bits|=OrvexASSAttachTransferPresent;if([value isEqual:(id)kCVImageBufferTransferFunction_ITU_R_709_2])bits|=OrvexASSAttachTransfer709;else if(![value isKindOfClass:NSString.class])bits|=OrvexASSAttachWrongType;}
   else if([key isEqual:(id)kCVImageBufferYCbCrMatrixKey]){bits|=OrvexASSAttachMatrixPresent;if([value isEqual:(id)kCVImageBufferYCbCrMatrix_ITU_R_709_2])bits|=OrvexASSAttachMatrix709;else if(![value isKindOfClass:NSString.class])bits|=OrvexASSAttachWrongType;}
   else if([key isEqual:(id)kCVImageBufferPixelAspectRatioKey]){
    bits|=OrvexASSAttachPARPresent;
    if([value isKindOfClass:NSDictionary.class]){id h=value[(id)kCVImageBufferPixelAspectRatioHorizontalSpacingKey],v=value[(id)kCVImageBufferPixelAspectRatioVerticalSpacingKey];
     if([h isKindOfClass:NSNumber.class]&&[v isKindOfClass:NSNumber.class]){double x=[h doubleValue],y=[v doubleValue];if(x>0&&x==y)bits|=OrvexASSAttachPARSquare;}else bits|=OrvexASSAttachWrongType;
    }else bits|=OrvexASSAttachWrongType;
   }else bits|=OrvexASSAttachUnknown;
  }
 }
 return bits;
}
static OrvexASSFirstFailure OrvexASSSampleFailure(uint32_t reason,CMSampleBufferRef sample,int64_t tick,uint32_t count) {
 OrvexASSFirstFailure f={};f.reason=reason;f.mediaTick=tick;f.regionCount=count;
 CVPixelBufferRef p=sample?CMSampleBufferGetImageBuffer(sample):NULL;
 if(p){f.fourcc=CVPixelBufferGetPixelFormatType(p);f.width=(uint32_t)CVPixelBufferGetWidth(p);f.height=(uint32_t)CVPixelBufferGetHeight(p);f.attachmentMask=OrvexASSAttachmentBits(p);}
 return f;
}
static void OrvexASSRecord(id context,OrvexASSFirstFailure failure) {
 @try {if([context conformsToProtocol:@protocol(OrvexASSFailureSink)])[(id<OrvexASSFailureSink>)context orvexRecordFirstFailure:failure];}
 @catch(NSException *e){(void)e;} // Diagnostics cannot change qualification/control flow.
}
