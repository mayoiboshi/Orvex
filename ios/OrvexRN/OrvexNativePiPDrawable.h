#pragma once
#if ORVEX_NATIVE_PIP_DRAWABLE
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import <VLCKit/VLCKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Single-session VLCDrawable that bridges VLCKit 4.x's native AVKit PiP controller
/// directly to the active RCTOrvexVLCPlayer media session.
@interface OrvexNativePiPDrawable
    : UIView <VLCDrawable, VLCPictureInPictureDrawable, VLCPictureInPictureMediaControlling>

@property (nonatomic, weak, nullable) VLCMediaPlayer *player;
@property (nonatomic, readonly) BOOL pipReady;
@property (nonatomic, readonly) BOOL pipActive;
@property (nonatomic, assign) BOOL castActive;
@property (nonatomic, assign) BOOL autoStartPictureInPictureFromInline;
@property (nonatomic, copy, nullable) void (^onPiPStateChanged)(BOOL ready, BOOL active);

- (void)bindPlayer:(nullable VLCMediaPlayer *)player;
- (void)invalidatePlaybackState;
- (BOOL)beginNativePictureInPicture;
- (void)endNativePictureInPicture;
- (BOOL)canStartPictureInPictureAutomaticallyFromInline;
- (void)retire;

@end

NS_ASSUME_NONNULL_END
#endif
