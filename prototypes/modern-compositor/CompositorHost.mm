#import "OrvexFixedCompositor.h"
#import <QuartzCore/QuartzCore.h>
#include <vector>
#include <algorithm>
#include <cmath>
static int checks;
static void check(BOOL value,const char*name){checks++;if(!value){fprintf(stderr,"FAIL %s\n",name);exit(2);}}
static CVPixelBufferRef makeInput(size_t w,size_t h){
 CVPixelBufferRef p=NULL;NSDictionary *attrs=@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{},(id)kCVPixelBufferMetalCompatibilityKey:@YES};
 check(CVPixelBufferCreate(NULL,w,h,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)attrs,&p)==0,"make input");
 CVPixelBufferLockBaseAddress(p,0);size_t pitch=CVPixelBufferGetBytesPerRow(p);uint8_t*b=(uint8_t*)CVPixelBufferGetBaseAddress(p);
 for(size_t y=0;y<h;y++)for(size_t x=0;x<w;x++){uint8_t*q=b+y*pitch+x*4;BOOL top=y<h/2,left=x<w/2;q[0]=top&&left?255:(!top&&!left?255:0);q[1]=(top&&!left)||(!top&&!left)?255:0;q[2]=!top?255:0;q[3]=255;}
 CVPixelBufferUnlockBaseAddress(p,0);CGColorSpaceRef s=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);CVBufferSetAttachment(p,kCVImageBufferCGColorSpaceKey,s,kCVAttachmentMode_ShouldPropagate);CGColorSpaceRelease(s);return p;
}
static void pixel(CVPixelBufferRef p,size_t x,size_t y,int b,int g,int r,int tolerance,const char*name){
 CVPixelBufferLockBaseAddress(p,kCVPixelBufferLock_ReadOnly);uint8_t*q=(uint8_t*)CVPixelBufferGetBaseAddress(p)+y*CVPixelBufferGetBytesPerRow(p)+x*4;
 BOOL good=abs((int)q[0]-b)<=tolerance&&abs((int)q[1]-g)<=tolerance&&abs((int)q[2]-r)<=tolerance&&q[3]==255;
 if(!good)fprintf(stderr,"pixel %s got %u,%u,%u,%u wanted %d,%d,%d\n",name,q[0],q[1],q[2],q[3],b,g,r);
 CVPixelBufferUnlockBaseAddress(p,kCVPixelBufferLock_ReadOnly);check(good,name);
}
static NSDictionary* run(BOOL software){
 OrvexFixedCompositor*c=[[OrvexFixedCompositor alloc]initWithWidth:8 height:8 software:software];check(c!=nil,"context available");CVPixelBufferRef input=makeInput(8,8);OrvexComposeStatus status;
 CVPixelBufferRef no=[c copyOutputForInput:input regions:@[] status:&status];check(no&&status==OrvexComposeOK,"no cue always output");
 pixel(no,1,1,255,0,0,1,"top left");pixel(no,6,1,0,255,0,1,"top right");pixel(no,1,6,0,0,255,1,"bottom left");pixel(no,6,6,255,255,255,1,"bottom right");CVPixelBufferRelease(no);
 uint8_t argb[]={255,255,0,0};CIImage*cue=OrvexOwnedARGBRegion(argb,4,4,1,0,0,1,1,128,CGRectMake(0,0,4,4),8);check(cue!=nil,"owned alpha cue");argb[1]=0;
 CVPixelBufferRef mixed=[c copyOutputForInput:input regions:@[cue] status:&status];check(mixed&&status==OrvexComposeOK,"cue composite");pixel(mixed,1,1,187,0,188,3,"linear half alpha once");pixel(mixed,1,6,0,0,255,1,"top-left placement not bottom");CVPixelBufferRelease(mixed);
 no=[c copyOutputForInput:input regions:@[] status:&status];pixel(no,1,1,255,0,0,1,"cue gap clears");check(CVPixelBufferGetPixelFormatType(no)==kCVPixelFormatType_32BGRA,"fixed BGRA on gap");CVPixelBufferRelease(no);
 uint8_t padded[64];memset(padded,0xee,sizeof(padded));
 const uint8_t corners[4][4]={{128,255,0,0},{255,0,255,0},{255,0,0,255},{255,255,255,255}};
 for(int y=0;y<2;y++)for(int x=0;x<2;x++)memcpy(padded+(y+1)*16+(x+1)*4,corners[y*2+x],4);
 CIImage*pattern=OrvexOwnedARGBRegion(padded,sizeof(padded),16,4,1,1,2,2,255,CGRectMake(0,0,2,2),8);
 check(pattern!=nil,"padded offset multirow cue");memset(padded,0,sizeof(padded));
 CVPixelBufferRef tiled=[c copyOutputForInput:input regions:@[pattern] status:&status];check(tiled!=NULL,"multirow output");
 pixel(tiled,0,0,187,0,188,3,"ARGB top left half red");pixel(tiled,1,0,0,255,0,1,"ARGB top right green");
 pixel(tiled,0,1,255,0,0,1,"ARGB bottom left blue");pixel(tiled,1,1,255,255,255,1,"ARGB bottom right white");CVPixelBufferRelease(tiled);
 CVPixelBufferRef held[3];for(int i=0;i<3;i++){held[i]=[c copyOutputForInput:input regions:@[] status:&status];check(held[i]!=NULL,"pool slot");}
 CVPixelBufferRef exhausted=[c copyOutputForInput:input regions:@[] status:&status];check(!exhausted&&status==OrvexComposePoolBusy,"fourth outstanding rejected");CVPixelBufferRelease(held[0]);held[0]=[c copyOutputForInput:input regions:@[] status:&status];check(held[0]!=NULL,"pool slot recovers");for(auto p:held)CVPixelBufferRelease(p);
 check(c.contextCreations==1,"single cached context");
 CVBufferSetAttachment(input,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_709_2,kCVAttachmentMode_ShouldPropagate);
 check(![c copyOutputForInput:input regions:@[] status:&status]&&status==OrvexComposeUnsupported,"conflicting metadata rejected");CVBufferRemoveAttachment(input,kCVImageBufferYCbCrMatrixKey);
 check(!OrvexOwnedARGBRegion(argb,3,4,1,0,0,1,1,255,CGRectMake(0,0,1,1),8),"short bytes rejected");
 check(!OrvexOwnedARGBRegion(argb,4,4,1,0,0,1,1,256,CGRectMake(0,0,1,1),8),"invalid alpha rejected");
 check(![c copyOutputForInput:input regions:@[[CIImage imageWithColor:CIColor.redColor]] status:&status],"infinite region rejected");
 uint8_t transparent[]={0,255,0,0};CIImage*empty=OrvexOwnedARGBRegion(transparent,4,4,1,0,0,1,1,255,CGRectMake(0,0,4,4),8);
 no=[c copyOutputForInput:input regions:@[empty] status:&status];check(no!=NULL,"transparent cue output");pixel(no,1,1,255,0,0,1,"transparent cue unchanged");CVPixelBufferRelease(no);
 CVPixelBufferRef wrong=makeInput(4,4);check(![c copyOutputForInput:wrong regions:@[] status:&status]&&status==OrvexComposeUnsupported,"resolution switch rejected");CVPixelBufferRelease(wrong);
 CVBufferRemoveAttachment(input,kCVImageBufferCGColorSpaceKey);check(![c copyOutputForInput:input regions:@[] status:&status],"missing color rejected");CGColorSpaceRef srgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);CVBufferSetAttachment(input,kCVImageBufferCGColorSpaceKey,srgb,kCVAttachmentMode_ShouldPropagate);CGColorSpaceRelease(srgb);
 CVBufferSetAttachment(input,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ,kCVAttachmentMode_ShouldPropagate);check(![c copyOutputForInput:input regions:@[] status:&status],"contradictory PQ rejected");CVBufferRemoveAttachment(input,kCVImageBufferTransferFunctionKey);
 pixel(input,1,1,255,0,0,0,"input untouched");CVPixelBufferRelease(input);
 NSMutableArray*bench=[NSMutableArray new];
 for(NSValue*size in @[[NSValue valueWithSize:NSMakeSize(640,360)],[NSValue valueWithSize:NSMakeSize(1920,1080)]]){@autoreleasepool{
  size_t w=size.sizeValue.width,h=size.sizeValue.height;OrvexFixedCompositor*b=[[OrvexFixedCompositor alloc]initWithWidth:w height:h software:software];CVPixelBufferRef src=makeInput(w,h);uint8_t solid[]={255,255,255,255};CIImage*line=OrvexOwnedARGBRegion(solid,4,4,1,0,0,1,1,220,CGRectMake(w/4,h*3/4,w/2,40),h);std::vector<double>times;
  for(int i=0;i<35;i++){@autoreleasepool{
   CVPixelBufferLockBaseAddress(src,0);uint8_t*changed=(uint8_t*)CVPixelBufferGetBaseAddress(src);changed[0]=(i*7)%256;CVPixelBufferUnlockBaseAddress(src,0);
   double t=CACurrentMediaTime();CVPixelBufferRef out=[b copyOutputForInput:src regions:i%2?@[line]:@[] status:&status];check(out!=NULL,"throughput frame");check(CVPixelBufferGetPixelFormatType(out)==kCVPixelFormatType_32BGRA,"fixed output across cue/gap");double ms=(CACurrentMediaTime()-t)*1000;if(i>=5)times.push_back(ms);pixel(out,0,0,(i*7)%256,0,0,1,"fresh input frame observed");CVPixelBufferRelease(out);}}
  std::sort(times.begin(),times.end());[bench addObject:@{@"width":@(w),@"height":@(h),@"measuredFrames":@30,@"p50ms":@(times[15]),@"p95ms":@(times[28]),@"maxms":@(times.back()),@"contextCreations":@(b.contextCreations)}];CVPixelBufferRelease(src);
 }}
 return @{@"backend":software?@"software":@"Metal",@"outputPoolLimit":@3,@"benchmarks":bench};
}
int main(){@autoreleasepool{NSArray*results=@[run(YES),run(NO)];NSData*j=[NSJSONSerialization dataWithJSONObject:@{@"assertions":@(checks),@"results":results,@"syntheticOnly":@YES,@"deviceTest":@NO} options:NSJSONWritingPrettyPrinted error:nil];fwrite(j.bytes,1,j.length,stdout);puts("");}}
