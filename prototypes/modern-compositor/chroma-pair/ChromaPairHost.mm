#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>
#include <cmath>
@protocol OrvexASSFixtureContext <NSObject> @end
@interface Context:NSObject<OrvexASSFixtureContext> @end
@implementation Context @end
@interface OrvexASSWitness:NSObject
@property(strong) id<OrvexASSFixtureContext> context;
@property(getter=isRevoked) BOOL revoked;
@end
@implementation OrvexASSWitness @end
// ACTUAL_SCOPE
// ACTUAL_TAG_TYPES

static CVPixelBufferRef admitted(CVPixelBufferRef input, BOOL fixedASSLeftPair) {
// ACTUAL_FILTER
 return input;
}
static unsigned checks;
static void check(BOOL condition,const char *name) {
 checks++;
 if(!condition){fprintf(stderr,"FAIL %s\n",name);exit(2);}
}
static void tags(CVPixelBufferRef p) {
 CVBufferSetAttachment(p,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_709_2,kCVAttachmentMode_ShouldPropagate);
 CVBufferSetAttachment(p,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_ITU_R_709_2,kCVAttachmentMode_ShouldPropagate);
 CVBufferSetAttachment(p,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_709_2,kCVAttachmentMode_ShouldPropagate);
 NSDictionary *par=@{(id)kCVImageBufferPixelAspectRatioHorizontalSpacingKey:@1,
                      (id)kCVImageBufferPixelAspectRatioVerticalSpacingKey:@1};
 CVBufferSetAttachment(p,kCVImageBufferPixelAspectRatioKey,(__bridge CFDictionaryRef)par,kCVAttachmentMode_ShouldPropagate);
}
static void pair(CVPixelBufferRef p,CVAttachmentMode mode) {
 CVBufferSetAttachment(p,kCVImageBufferChromaLocationTopFieldKey,kCVImageBufferChromaLocation_Left,mode);
 CVBufferSetAttachment(p,kCVImageBufferChromaLocationBottomFieldKey,kCVImageBufferChromaLocation_Left,mode);
}
static NSDictionary *metadata(CVPixelBufferRef p,CVAttachmentMode mode) {
 return CFBridgingRelease(CVBufferCopyAttachments(p,mode)) ?: @{};
}
static NSArray *payload(CVPixelBufferRef p) {
 check(!CVPixelBufferLockBaseAddress(p,kCVPixelBufferLock_ReadOnly),"read only input lock");
 NSMutableArray *bytes=[NSMutableArray new];
 for(size_t i=0;i<CVPixelBufferGetPlaneCount(p);i++){
  size_t stride=CVPixelBufferGetBytesPerRowOfPlane(p,i),rows=CVPixelBufferGetHeightOfPlane(p,i);
  [bytes addObject:[NSData dataWithBytes:CVPixelBufferGetBaseAddressOfPlane(p,i) length:stride*rows]];
 }
 CVPixelBufferUnlockBaseAddress(p,kCVPixelBufferLock_ReadOnly);return bytes;
}
int main(){@autoreleasepool{
 Context *fixture=[Context new],*unrelated=[Context new];
 OrvexASSWitness *w=[OrvexASSWitness new];w.context=fixture;
 check(OrvexASSAllowsLeftPair(w,fixture,YES),"same witness and bound only");
 check(!OrvexASSAllowsLeftPair(w,fixture,NO),"not bound");
 check(!OrvexASSAllowsLeftPair(nil,fixture,YES),"no witness");
 check(!OrvexASSAllowsLeftPair(w,nil,YES),"nil mount");
 check(!OrvexASSAllowsLeftPair(w,unrelated,YES),"other context");
 w.revoked=YES;check(!OrvexASSAllowsLeftPair(w,fixture,YES),"revoked");

 CVPixelBufferRef p=NULL;
 check(CVPixelBufferCreate(NULL,512,288,kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,NULL,&p)==0,"420v buffer");
 check(!CVPixelBufferLockBaseAddress(p,0),"initialize 420v");
 for(size_t i=0;i<2;i++){
  size_t stride=CVPixelBufferGetBytesPerRowOfPlane(p,i),rows=CVPixelBufferGetHeightOfPlane(p,i);
  uint8_t *bytes=(uint8_t*)CVPixelBufferGetBaseAddressOfPlane(p,i);
  for(size_t y=0;y<rows;y++)for(size_t x=0;x<stride;x++)bytes[y*stride+x]=(uint8_t)(16+(x+3*y)%220);
 }
 CVPixelBufferUnlockBaseAddress(p,0);
 NSArray *initial=payload(p);
 tags(p);
 check(admitted(p,NO)&&admitted(p,YES),"prior no-tag behavior in both policies");
 for(NSNumber *mode in @[@(kCVAttachmentMode_ShouldPropagate),@(kCVAttachmentMode_ShouldNotPropagate)]){
  CVAttachmentMode where=(CVAttachmentMode)mode.intValue;
  pair(p,where);
  NSDictionary *a=metadata(p,kCVAttachmentMode_ShouldPropagate),*b=metadata(p,kCVAttachmentMode_ShouldNotPropagate);
  check([metadata(p,where)[(id)kCVImageBufferChromaLocationTopFieldKey] isEqual:(id)kCVImageBufferChromaLocation_Left]&&
        [metadata(p,where)[(id)kCVImageBufferChromaLocationBottomFieldKey] isEqual:(id)kCVImageBufferChromaLocation_Left],"exact real pair installed");
  check(!admitted(p,NO)&&admitted(p,YES),"only explicit fixture can admit left pair");
  check([a isEqual:metadata(p,kCVAttachmentMode_ShouldPropagate)]&&[b isEqual:metadata(p,kCVAttachmentMode_ShouldNotPropagate)]&&[initial isEqual:payload(p)],"input attachment modes/planes untouched");
  CVBufferRemoveAttachment(p,kCVImageBufferChromaLocationTopFieldKey);
  check(!admitted(p,YES),"bottom without top");
  CVBufferRemoveAttachment(p,kCVImageBufferChromaLocationBottomFieldKey);
  CVBufferSetAttachment(p,kCVImageBufferChromaLocationTopFieldKey,kCVImageBufferChromaLocation_Left,where);
  check(!admitted(p,YES),"top without bottom");
  pair(p,where);
  CVBufferSetAttachment(p,kCVImageBufferChromaLocationBottomFieldKey,kCVImageBufferChromaLocation_Center,where);
  check([metadata(p,where)[(id)kCVImageBufferChromaLocationBottomFieldKey] isEqual:(id)kCVImageBufferChromaLocation_Center],"conflicting bottom readback");
  check(!admitted(p,YES),"Left/Center mismatched");
  CVBufferSetAttachment(p,kCVImageBufferChromaLocationTopFieldKey,kCVImageBufferChromaLocation_DV420,where);
  CVBufferSetAttachment(p,kCVImageBufferChromaLocationBottomFieldKey,kCVImageBufferChromaLocation_DV420,where);
  check(!admitted(p,YES),"other matching pair");
  pair(p,where);
  CVBufferSetAttachment(p,CFSTR("OrvexHostUnknownAttachment"),CFSTR("test"),where);
  check(metadata(p,where)[@"OrvexHostUnknownAttachment"]!=nil&&!admitted(p,YES),"unknown still rejected");
  CVBufferRemoveAttachment(p,CFSTR("OrvexHostUnknownAttachment"));
  NSDictionary *crop=@{(id)kCVImageBufferCleanApertureWidthKey:@510,
                       (id)kCVImageBufferCleanApertureHeightKey:@288,
                       (id)kCVImageBufferCleanApertureHorizontalOffsetKey:@0,
                       (id)kCVImageBufferCleanApertureVerticalOffsetKey:@0};
  CVBufferSetAttachment(p,kCVImageBufferCleanApertureKey,(__bridge CFDictionaryRef)crop,where);
  check(metadata(p,where)[(id)kCVImageBufferCleanApertureKey]!=nil&&!admitted(p,YES),"clean aperture still rejected");
  CVBufferRemoveAttachment(p,kCVImageBufferCleanApertureKey);
  CVBufferRemoveAttachment(p,kCVImageBufferChromaLocationBottomFieldKey);
  CVBufferSetAttachment(p,kCVImageBufferChromaLocationBottomFieldKey,kCFBooleanTrue,where);
  id malformed=metadata(p,where)[(id)kCVImageBufferChromaLocationBottomFieldKey];
  if(malformed)check(CFGetTypeID((__bridge CFTypeRef)malformed)==CFBooleanGetTypeID(),"malformed value stored exactly");
  printf("malformed-value %d mode %u\n",malformed!=nil,(unsigned)where);
  check(!admitted(p,YES),"malformed or resulting half pair rejected");
  CVBufferRemoveAttachment(p,kCVImageBufferChromaLocationTopFieldKey);
  CVBufferRemoveAttachment(p,kCVImageBufferChromaLocationBottomFieldKey);
 }
 CVBufferSetAttachment(p,kCVImageBufferChromaLocationTopFieldKey,kCVImageBufferChromaLocation_Left,kCVAttachmentMode_ShouldPropagate);
 CVBufferSetAttachment(p,kCVImageBufferChromaLocationBottomFieldKey,kCVImageBufferChromaLocation_Left,kCVAttachmentMode_ShouldNotPropagate);
 check(admitted(p,YES)&&!admitted(p,NO),"complete pair inspected across propagation dictionaries");
 CVBufferSetAttachment(p,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_601_4,kCVAttachmentMode_ShouldPropagate);
 check(!admitted(p,YES),"known pair does not waive conflicting matrix");
 tags(p);CVBufferRemoveAttachment(p,kCVImageBufferColorPrimariesKey);
 check(!admitted(p,YES),"known pair does not waive missing primaries");
 tags(p);CVBufferSetAttachment(p,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ,kCVAttachmentMode_ShouldPropagate);
 check(!admitted(p,YES),"known pair does not waive mismatched transfer");
 tags(p);CVBufferRemoveAttachment(p,kCVImageBufferPixelAspectRatioKey);
 check(!admitted(p,YES),"known pair does not waive missing square PAR");
 tags(p);
 CVBufferSetAttachment(p,kCVImageBufferChromaLocationBottomFieldKey,kCVImageBufferChromaLocation_TopLeft,kCVAttachmentMode_ShouldNotPropagate);
 check(!admitted(p,YES),"conflict across modes rejected");
 CVPixelBufferRelease(p);
 printf("PASS %u exact scope/filter checks with real CoreVideo metadata; no pixel rendering in this host\n",checks);
}}
