// Called only within live RenderPicture. Own immutable CGImage bytes, never
// retain VLC subpicture/picture pointers or refer to later sys.subpicture.
static VLCSampleBufferSubpicture *OrvexCopyFallbackCue(vout_display_t *vd,
 const vlc_render_subpicture *spu,BOOL *supported) {
 *supported=NO;
 if(!vd||!vd->cfg)return nil;
 if(!spu||!spu->regions.size){*supported=YES;return nil;}
 if(spu->regions.size>16||spu->regions.size>spu->regions.cap||!spu->regions.data)return nil;
 VLCSampleBufferSubpicture *copy=[VLCSampleBufferSubpicture new];copy.order=spu->i_order;
 NSMutableArray *regions=[NSMutableArray new];size_t total=0;
 CGColorSpaceRef color=CGColorSpaceCreateDeviceRGB();if(!color)return nil;
 @try {
  for(size_t i=0;i<spu->regions.size;i++) {
   const struct subpicture_region_rendered *r=spu->regions.data[i];if(!r||!r->p_picture)return nil;
   const picture_t *p=r->p_picture;
   if(p->format.i_chroma!=VLC_CODEC_ARGB||p->i_planes!=1||!p->p[0].p_pixels||p->p[0].i_pitch<=0||p->p[0].i_lines<=0||p->p[0].i_pixel_pitch!=4||r->i_alpha<0||r->i_alpha>255)return nil;
   size_t w=p->format.i_visible_width,h=p->format.i_visible_height,x=p->format.i_x_offset,y=p->format.i_y_offset;
   size_t pitch=p->p[0].i_pitch,lines=p->p[0].i_lines;
   if(!w||!h||w>8192||h>8192||x>pitch/4||w>pitch/4-x||y>lines||h>lines-y||lines>SIZE_MAX/pitch)return nil;
   size_t bytes=w*h*4;if(bytes>32*1024*1024-total)return nil;total+=bytes;
   NSMutableData *data=[NSMutableData dataWithLength:bytes];if(!data)return nil;
   for(size_t row=0;row<h;row++)memcpy((uint8_t*)data.mutableBytes+row*w*4,p->p[0].p_pixels+(y+row)*pitch+x*4,w*4);
   CGDataProviderRef provider=CGDataProviderCreateWithCFData((__bridge CFDataRef)data);if(!provider)return nil;
   CGImageRef image=CGImageCreate(w,h,8,32,w*4,color,kCGBitmapByteOrderDefault|kCGImageAlphaFirst,provider,NULL,true,kCGRenderingIntentDefault);CGDataProviderRelease(provider);if(!image)return nil;
   VLCSampleBufferSubpictureRegion *region=[VLCSampleBufferSubpictureRegion new];region.subpicture=copy;region.image=image;region.alpha=r->i_alpha/255.f;
   region.backingFrame=CGRectMake(r->place.x,(int64_t)vd->cfg->display.height-r->place.height-r->place.y,r->place.width,r->place.height);
   [regions addObject:region];
  }
  copy.regions=[regions copy];*supported=YES;return copy;
 }@finally{CGColorSpaceRelease(color);}
}
