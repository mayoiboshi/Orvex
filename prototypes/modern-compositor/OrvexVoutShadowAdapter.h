#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import "OrvexFixedCompositor.h"
#include <vlc_common.h>
#include <vlc_vout_display.h>
#include <vlc_subpicture.h>
// Shadow-only bridge. Called synchronously within RenderPicture with live VLC
// borrows. No raw VLC pointers or subtitle regions escape the method.
@interface OrvexVoutShadowAdapter:NSObject
- (instancetype)initWithSoftware:(BOOL)software;
- (CMSampleBufferRef)copyCandidateForDisplay:(const vout_display_t *)display
 picture:(const picture_t *)picture subpicture:(const vlc_render_subpicture *)subpicture
 original:(CMSampleBufferRef)original status:(OrvexComposeStatus *)status CF_RETURNS_RETAINED;
// directCVPX must be captured from the live RenderPicture converter==NULL path,
// never inferred from a filename or from already-normalized color tags.
- (CMSampleBufferRef)copyCandidateForDisplay:(const vout_display_t *)display
 picture:(const picture_t *)picture subpicture:(const vlc_render_subpicture *)subpicture
 original:(CMSampleBufferRef)original directCVPX:(BOOL)directCVPX
 status:(OrvexComposeStatus *)status CF_RETURNS_RETAINED;
@end
