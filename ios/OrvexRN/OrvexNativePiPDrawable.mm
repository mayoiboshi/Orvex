#import "OrvexNativePiPDrawable.h"
#if ORVEX_NATIVE_PIP_DRAWABLE
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#include <limits.h>

static NSString *const OrvexDrawableAutoMiniKey = @"orvex.player.autoMiniWindowEnabled";
static NSString *const OrvexDrawableAutoMiniNotification = @"OrvexAutoMiniWindowChangedNotification";

static inline BOOL OrvexAutoMiniWindowEnabled(void)
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  if ([defaults objectForKey:OrvexDrawableAutoMiniKey] == nil) return YES;
  return [defaults boolForKey:OrvexDrawableAutoMiniKey];
}

@implementation OrvexNativePiPDrawable {
  id<VLCPictureInPictureWindowControlling> _pipController;
  id _autoMiniObserver;
  id _resignActiveObserver;
  NSTimeInterval _manualPiPRequestedUntil;
  NSUInteger _bindingGeneration;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    _autoStartPictureInPictureFromInline = OrvexAutoMiniWindowEnabled();
    __weak OrvexNativePiPDrawable *weakSelf = self;
    _autoMiniObserver = [NSNotificationCenter.defaultCenter
        addObserverForName:OrvexDrawableAutoMiniNotification
                    object:nil
                     queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
      OrvexNativePiPDrawable *owner = weakSelf;
      if (owner == nil) return;
      owner.autoStartPictureInPictureFromInline = OrvexAutoMiniWindowEnabled();
    }];
    _resignActiveObserver = [NSNotificationCenter.defaultCenter
        addObserverForName:UIApplicationWillResignActiveNotification
                    object:nil
                     queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
      OrvexNativePiPDrawable *owner = weakSelf;
      if (owner == nil) return;
      if (!owner->_autoStartPictureInPictureFromInline && !owner->_pipActive &&
          CACurrentMediaTime() > owner->_manualPiPRequestedUntil) {
        [owner syncAutoStartToController];
      }
    }];
  }
  return self;
}

- (void)setAutoStartPictureInPictureFromInline:(BOOL)enabled
{
  _autoStartPictureInPictureFromInline = enabled;
  [self syncAutoStartToController];
}

- (BOOL)canStartPictureInPictureAutomaticallyFromInline
{
  return _autoStartPictureInPictureFromInline;
}

- (void)syncAutoStartToController
{
  if (_pipController == nil || !NSThread.isMainThread) return;
  SEL sel = NSSelectorFromString(@"avPipController");
  if ([_pipController respondsToSelector:sel]) {
    id avPip = ((id (*)(id, SEL))objc_msgSend)(_pipController, sel);
    if ([avPip isKindOfClass:AVPictureInPictureController.class]) {
      ((AVPictureInPictureController *)avPip).canStartPictureInPictureAutomaticallyFromInline = _autoStartPictureInPictureFromInline;
    }
  }
  [_pipController invalidatePlaybackState];
}

- (void)didAddSubview:(UIView *)subview
{
  [super didAddSubview:subview];
  if (subview.translatesAutoresizingMaskIntoConstraints) {
    subview.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    if (!CGRectIsEmpty(self.bounds)) {
      subview.frame = self.bounds;
    }
  }
  [self setNeedsLayout];
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  CGRect bounds = self.bounds;
  if (CGRectIsEmpty(bounds)) {
    return;
  }
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (UIView *subview in self.subviews) {
    if (subview.translatesAutoresizingMaskIntoConstraints && !CGRectEqualToRect(subview.frame, bounds)) {
      subview.frame = bounds;
    }
    [subview setNeedsLayout];
    [subview layoutIfNeeded];
    for (CALayer *layer in subview.layer.sublayers) {
      if ([layer isKindOfClass:AVSampleBufferDisplayLayer.class] && !CGRectEqualToRect(layer.frame, subview.bounds)) {
        layer.frame = subview.bounds;
      }
    }
  }
  for (CALayer *layer in self.layer.sublayers) {
    if ([layer isKindOfClass:AVSampleBufferDisplayLayer.class] && !CGRectEqualToRect(layer.frame, bounds)) {
      layer.frame = bounds;
    }
  }
  [CATransaction commit];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
  if (self.hidden || !self.userInteractionEnabled || self.alpha < 0.01) {
    return nil;
  }
  return [self pointInside:point withEvent:event] ? self : nil;
}

+ (void)ensurePlaybackAudioSessionActive
{
  AVAudioSession *session = AVAudioSession.sharedInstance;
  NSError *error = nil;
  [session setCategory:AVAudioSessionCategoryPlayback
                  mode:AVAudioSessionModeMoviePlayback
               options:0
                 error:&error];
  [session setActive:YES error:&error];
}

- (void)notifyStateChanged
{
  if (_onPiPStateChanged) {
    _onPiPStateChanged(_pipReady, _pipActive);
  }
}

- (void)bindPlayer:(nullable VLCMediaPlayer *)player
{
  if (_player != player) {
    _bindingGeneration += 1;
    if (_pipActive) {
      [_pipController stopPictureInPicture];
    }
    _pipController.stateChangeEventHandler = nil;
    _pipController = nil;
    _pipReady = NO;
    _pipActive = NO;
    _manualPiPRequestedUntil = 0;
    _player = player;
    if (player != nil) {
      [OrvexNativePiPDrawable ensurePlaybackAudioSessionActive];
    }
    [self notifyStateChanged];
  }
}

- (void)invalidatePlaybackState
{
  if (_pipController == nil) return;
  id<VLCPictureInPictureWindowControlling> controller = _pipController;
  if (NSThread.isMainThread) {
    [controller invalidatePlaybackState];
  } else {
    dispatch_async(dispatch_get_main_queue(), ^{
      [controller invalidatePlaybackState];
    });
  }
}

- (BOOL)beginNativePictureInPicture
{
  if (!NSThread.isMainThread || _pipController == nil || _pipActive || _castActive) {
    return NO;
  }
  _manualPiPRequestedUntil = CACurrentMediaTime() + 3.0;
  [OrvexNativePiPDrawable ensurePlaybackAudioSessionActive];
  [_pipController invalidatePlaybackState];
  [_pipController startPictureInPicture];
  return YES;
}

- (void)endNativePictureInPicture
{
  if (!NSThread.isMainThread || _pipController == nil || !_pipActive) {
    return;
  }
  [_pipController stopPictureInPicture];
}

- (void)retire
{
  _bindingGeneration += 1;
  if (_pipController != nil) {
    if (_pipActive) {
      [_pipController stopPictureInPicture];
    }
    _pipController.stateChangeEventHandler = nil;
    _pipController = nil;
  }
  _player = nil;
  _pipReady = NO;
  _pipActive = NO;
  _manualPiPRequestedUntil = 0;
  [self notifyStateChanged];
}

- (void)dealloc
{
  if (_autoMiniObserver != nil) {
    [NSNotificationCenter.defaultCenter removeObserver:_autoMiniObserver];
    _autoMiniObserver = nil;
  }
  if (_resignActiveObserver != nil) {
    [NSNotificationCenter.defaultCenter removeObserver:_resignActiveObserver];
    _resignActiveObserver = nil;
  }
  _pipController.stateChangeEventHandler = nil;
  _pipController = nil;
}

#pragma mark - VLCPictureInPictureDrawable

- (id<VLCPictureInPictureMediaControlling>)mediaController
{
  return self;
}

- (void (^)(id<VLCPictureInPictureWindowControlling>))pictureInPictureReady
{
  __weak OrvexNativePiPDrawable *weakSelf = self;
  NSUInteger expectedGeneration = _bindingGeneration;
  return ^(id<VLCPictureInPictureWindowControlling> controller) {
    dispatch_async(dispatch_get_main_queue(), ^{
      OrvexNativePiPDrawable *strongSelf = weakSelf;
      if (strongSelf == nil || strongSelf->_bindingGeneration != expectedGeneration) return;
      strongSelf->_pipController.stateChangeEventHandler = nil;
      strongSelf->_pipController = controller;
      [strongSelf syncAutoStartToController];
      if (controller != nil) {
        __weak id<VLCPictureInPictureWindowControlling> weakController = controller;
        controller.stateChangeEventHandler = ^(BOOL isStarted) {
          dispatch_async(dispatch_get_main_queue(), ^{
            OrvexNativePiPDrawable *owner = weakSelf;
            id<VLCPictureInPictureWindowControlling> currentController = weakController;
            if (owner == nil || owner->_bindingGeneration != expectedGeneration ||
                currentController == nil || owner->_pipController != currentController) {
              return;
            }
            if (isStarted && !owner->_autoStartPictureInPictureFromInline &&
                CACurrentMediaTime() > owner->_manualPiPRequestedUntil) {
              owner->_pipActive = NO;
              [currentController stopPictureInPicture];
              [owner notifyStateChanged];
              return;
            }
            owner->_pipActive = isStarted;
            [owner notifyStateChanged];
          });
        };
        strongSelf->_pipReady = YES;
      } else {
        strongSelf->_pipReady = NO;
        strongSelf->_pipActive = NO;
      }
      [strongSelf notifyStateChanged];
    });
  };
}

#pragma mark - VLCPictureInPictureMediaControlling

- (void)play
{
  if (_castActive) return;
  VLCMediaPlayer *player = _player;
  if (player == nil) return;
  [player play];
  [self invalidatePlaybackState];
}

- (void)pause
{
  if (_castActive) return;
  VLCMediaPlayer *player = _player;
  if (player == nil) return;
  [player pause];
  [self invalidatePlaybackState];
}

- (void)seekBy:(int64_t)offset completion:(dispatch_block_t)completion
{
  VLCMediaPlayer *player = _player;
  if (player != nil && player.media != nil) {
    int64_t length = [self mediaLength];
    int64_t current = [self mediaTime];
    int64_t target = current + offset;
    if (target < 0) target = 0;
    if (length > 0 && target > length) target = length;
    if (target > INT_MAX) target = INT_MAX;
    player.time = [VLCTime timeWithInt:(int)target];
    [self invalidatePlaybackState];
  }
  if (completion) {
    if (NSThread.isMainThread) {
      completion();
    } else {
      dispatch_async(dispatch_get_main_queue(), completion);
    }
  }
}

- (int64_t)mediaLength
{
  VLCMediaPlayer *player = _player;
  if (player == nil || player.media == nil) return 0;
  return MAX((int64_t)0, (int64_t)player.media.length.intValue);
}

- (int64_t)mediaTime
{
  VLCMediaPlayer *player = _player;
  if (player == nil || player.media == nil) return 0;
  return MAX((int64_t)0, (int64_t)player.time.intValue);
}

- (BOOL)isMediaSeekable
{
  VLCMediaPlayer *player = _player;
  return player != nil && player.isSeekable;
}

- (BOOL)isMediaPlaying
{
  if (!_autoStartPictureInPictureFromInline && !_pipActive &&
      CACurrentMediaTime() > _manualPiPRequestedUntil) {
    return NO;
  }
  VLCMediaPlayer *player = _player;
  return player != nil && player.isPlaying;
}

@end
#endif
