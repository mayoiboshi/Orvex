#import "OrvexDanmakuOverlayView.h"
#include <algorithm>
#include <cmath>
#include <vector>

@interface OrvexDanmakuActiveLayer : NSObject
@property (nonatomic, strong) CALayer *layer;
@property (nonatomic, strong) OrvexDanmakuComment *comment;
@property (nonatomic, assign) double spawnTimeSec;
@property (nonatomic, assign) double durationSec;
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, assign) CGFloat yOrigin;
@property (nonatomic, assign) NSInteger trackIndex;
@property (nonatomic, assign) double velocity;
@end

@implementation OrvexDanmakuActiveLayer
@end

@implementation OrvexDanmakuOverlayView {
  NSArray<OrvexDanmakuComment *> *_rawComments;
  NSArray<OrvexDanmakuComment *> *_filteredComments;
  OrvexDanmakuPreferences *_prefs;
  BOOL _compactInline;
  double _timeOffsetSec;

  BOOL _isPlaying;
  double _playbackRate;
  double _anchorMediaTimeSec;
  CFTimeInterval _anchorHostTime;
  double _lastEvaluatedTimeSec;
  NSUInteger _nextEmitIndex;

  CADisplayLink *_displayLink;
  NSMutableArray<OrvexDanmakuActiveLayer *> *_activeItems;
  NSMutableArray<CALayer *> *_layerPool;
  NSMutableDictionary<NSNumber *, OrvexDanmakuActiveLayer *> *_scrollTrackTails;
  NSMutableDictionary<NSNumber *, OrvexDanmakuActiveLayer *> *_topTrackSlots;
  NSMutableDictionary<NSNumber *, OrvexDanmakuActiveLayer *> *_bottomTrackSlots;

  NSCache<NSString *, UIImage *> *_bitmapCache;
  dispatch_queue_t _renderQueue;
  NSMutableSet<NSString *> *_warmingKeys;
  CGSize _lastLayoutSize;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    self.userInteractionEnabled = NO;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = YES;
    _rawComments = @[];
    _filteredComments = @[];
    _prefs = [OrvexDanmakuPreferences loadFromDefaults];
    _playbackRate = 1.0;
    _activeItems = [NSMutableArray new];
    _layerPool = [NSMutableArray new];
    _scrollTrackTails = [NSMutableDictionary new];
    _topTrackSlots = [NSMutableDictionary new];
    _bottomTrackSlots = [NSMutableDictionary new];
    _bitmapCache = [NSCache new];
    _bitmapCache.countLimit = 320;
    _renderQueue = dispatch_queue_create("dev.orvex.danmaku.raster", DISPATCH_QUEUE_SERIAL);
    _warmingKeys = [NSMutableSet new];
    _lastLayoutSize = CGSizeZero;
  }
  return self;
}

- (void)dealloc
{
  [_displayLink invalidate];
  _displayLink = nil;
}

- (NSInteger)filteredCount
{
  return (NSInteger)_filteredComments.count;
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  [self updateDisplayLinkState];
}

- (void)setHidden:(BOOL)hidden
{
  [super setHidden:hidden];
  [self updateDisplayLinkState];
}

- (void)setCompactInline:(BOOL)compactInline
{
  if (_compactInline == compactInline) return;
  _compactInline = compactInline;
  [_bitmapCache removeAllObjects];
  [self resetAndResyncAtCurrentTime];
}

- (void)setTimeOffsetSeconds:(double)offsetSeconds
{
  double clamped = std::isfinite(offsetSeconds) ? MIN(600.0, MAX(-600.0, offsetSeconds)) : 0.0;
  if (fabs(clamped - _timeOffsetSec) < 0.001) return;
  _timeOffsetSec = clamped;
  [self resetAndResyncAtCurrentTime];
}

- (void)setRawComments:(NSArray<OrvexDanmakuComment *> *)comments
{
  _rawComments = comments ? [comments copy] : @[];
  [self rebuildFilteredComments];
}

- (void)applyPreferences:(OrvexDanmakuPreferences *)preferences
{
  _prefs = preferences ?: [OrvexDanmakuPreferences loadFromDefaults];
  [_bitmapCache removeAllObjects];
  [self rebuildFilteredComments];
}

- (void)rebuildFilteredComments
{
  _filteredComments = OrvexDanmakuFilterComments(_rawComments, _prefs);
  if (!_prefs.enabled || _filteredComments.count == 0) {
    [self clearActiveLayers];
    [self updateDisplayLinkState];
    return;
  }
  [self resetAndResyncAtCurrentTime];
  [self updateDisplayLinkState];
}

- (double)currentEffectiveMediaTime
{
  double mediaBase = _anchorMediaTimeSec;
  if (_isPlaying && _anchorHostTime > 0) {
    mediaBase += (CACurrentMediaTime() - _anchorHostTime) * _playbackRate;
  }
  return MAX(0.0, mediaBase + _timeOffsetSec);
}

- (void)syncPlaybackTimeSeconds:(double)timeSeconds
                      isPlaying:(BOOL)isPlaying
                           rate:(double)rate
                      forceSeek:(BOOL)forceSeek
{
  double safeTime = std::isfinite(timeSeconds) && timeSeconds >= 0 ? timeSeconds : 0.0;
  double safeRate = std::isfinite(rate) && rate > 0.1 ? MIN(4.0, MAX(0.25, rate)) : 1.0;

  double previousEffective = [self currentEffectiveMediaTime];
  _anchorMediaTimeSec = safeTime;
  _anchorHostTime = CACurrentMediaTime();
  _isPlaying = isPlaying;
  _playbackRate = safeRate;

  double nextEffective = MAX(0.0, safeTime + _timeOffsetSec);
  if (forceSeek || fabs(nextEffective - previousEffective) > 1.8) {
    [self resetScanToTime:nextEffective];
    [self stepFrameAtEffectiveTime:nextEffective];
  } else {
    [self updateDisplayLinkState];
    if (!_isPlaying) {
      [self stepFrameAtEffectiveTime:nextEffective];
    }
  }
}

- (void)pauseRendering
{
  _isPlaying = NO;
  [self updateDisplayLinkState];
}

- (void)clearAll
{
  _rawComments = @[];
  _filteredComments = @[];
  _anchorMediaTimeSec = 0;
  _anchorHostTime = 0;
  _nextEmitIndex = 0;
  [self clearActiveLayers];
  [self updateDisplayLinkState];
}

- (void)resetAndResyncAtCurrentTime
{
  double t = [self currentEffectiveMediaTime];
  [self resetScanToTime:t];
  [self stepFrameAtEffectiveTime:t];
  [self updateDisplayLinkState];
}

- (void)clearActiveLayers
{
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (OrvexDanmakuActiveLayer *item in _activeItems) {
    [item.layer removeFromSuperlayer];
    item.layer.contents = nil;
    if (_layerPool.count < 110) [_layerPool addObject:item.layer];
  }
  [CATransaction commit];
  [_activeItems removeAllObjects];
  [_scrollTrackTails removeAllObjects];
  [_topTrackSlots removeAllObjects];
  [_bottomTrackSlots removeAllObjects];
}

- (NSUInteger)binarySearchIndexForTime:(double)timeSec
{
  NSUInteger lo = 0;
  NSUInteger hi = _filteredComments.count;
  while (lo < hi) {
    NSUInteger mid = lo + (hi - lo) / 2;
    if (_filteredComments[mid].timeSec < timeSec) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return lo;
}

- (void)resetScanToTime:(double)effectiveTimeSec
{
  [self clearActiveLayers];
  _lastEvaluatedTimeSec = effectiveTimeSec;
  _nextEmitIndex = [self binarySearchIndexForTime:MAX(0.0, effectiveTimeSec - 0.15)];
}

- (void)updateDisplayLinkState
{
  BOOL shouldRun = _prefs.enabled && !self.hidden && self.window != nil &&
      _isPlaying && _filteredComments.count > 0;
  if (shouldRun) {
    if (_displayLink == nil) {
      _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(displayLinkTick:)];
      if (@available(iOS 15.0, *)) {
        _displayLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
      }
      [_displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    _displayLink.paused = NO;
  } else if (_displayLink != nil) {
    _displayLink.paused = YES;
  }
}

- (CGFloat)effectiveFontSize
{
  CGFloat base = _compactInline ? 14.0 : (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad ? 22.0 : 19.0);
  return round(base * (CGFloat)_prefs.fontScale);
}

- (CGFloat)currentRenderScale
{
  CGFloat scale = self.traitCollection.displayScale;
  if (scale <= 0 && self.window.windowScene.screen.scale > 0) {
    scale = self.window.windowScene.screen.scale;
  }
  return scale > 0 ? scale : 3.0;
}

- (NSString *)bitmapKeyForComment:(OrvexDanmakuComment *)comment fontSize:(CGFloat)fontSize
{
  return [NSString stringWithFormat:@"%u|%.1f|%@", comment.colorRGB, fontSize, comment.text];
}

- (UIImage *)renderBitmapForComment:(OrvexDanmakuComment *)comment fontSize:(CGFloat)fontSize scale:(CGFloat)scale
{
  uint32_t rgb = comment.colorRGB;
  UIColor *fillColor = [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                                       green:((rgb >> 8) & 0xFF) / 255.0
                                        blue:(rgb & 0xFF) / 255.0
                                       alpha:1.0];
  UIFont *font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightSemibold];
  NSDictionary *attrs = @{
    NSFontAttributeName: font,
    NSForegroundColorAttributeName: fillColor,
    NSStrokeColorAttributeName: [UIColor colorWithWhite:0.0 alpha:0.92],
    NSStrokeWidthAttributeName: @(-3.5),
  };
  NSAttributedString *attr = [[NSAttributedString alloc] initWithString:comment.text attributes:attrs];
  CGSize rawSize = [attr size];
  CGSize imageSize = CGSizeMake(ceil(rawSize.width) + 6.0, ceil(rawSize.height) + 4.0);
  if (imageSize.width <= 1 || imageSize.height <= 1) return nil;

  UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
  fmt.opaque = NO;
  fmt.scale = scale > 0 ? scale : 3.0;
  UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:imageSize format:fmt];
  return [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
    [attr drawAtPoint:CGPointMake(3.0, 2.0)];
  }];
}

- (void)prewarmUpcomingFromIndex:(NSUInteger)startIdx effectiveTime:(double)t fontSize:(CGFloat)fontSize
{
  if (_filteredComments.count == 0) return;
  NSMutableArray<OrvexDanmakuComment *> *toWarm = [NSMutableArray new];
  NSUInteger limit = MIN(_filteredComments.count, startIdx + 24);
  for (NSUInteger i = startIdx; i < limit; i++) {
    OrvexDanmakuComment *c = _filteredComments[i];
    if (c.timeSec > t + 2.0) break;
    NSString *key = [self bitmapKeyForComment:c fontSize:fontSize];
    if ([_bitmapCache objectForKey:key] != nil || [_warmingKeys containsObject:key]) continue;
    [_warmingKeys addObject:key];
    [toWarm addObject:c];
  }
  if (toWarm.count == 0) return;
  CGFloat scale = [self currentRenderScale];
  __weak OrvexDanmakuOverlayView *weakSelf = self;
  dispatch_async(_renderQueue, ^{
    for (OrvexDanmakuComment *c in toWarm) {
      OrvexDanmakuOverlayView *owner = weakSelf;
      if (!owner) return;
      NSString *key = [owner bitmapKeyForComment:c fontSize:fontSize];
      if ([owner->_bitmapCache objectForKey:key] == nil) {
        UIImage *img = [owner renderBitmapForComment:c fontSize:fontSize scale:scale];
        if (img != nil) {
          [owner->_bitmapCache setObject:img forKey:key];
        }
      }
      dispatch_async(dispatch_get_main_queue(), ^{
        OrvexDanmakuOverlayView *mainOwner = weakSelf;
        if (mainOwner) {
          [mainOwner->_warmingKeys removeObject:key];
        }
      });
    }
  });
}

- (CALayer *)dequeueLayer
{
  CALayer *layer = _layerPool.lastObject;
  if (layer != nil) {
    [_layerPool removeLastObject];
    return layer;
  }
  layer = [CALayer layer];
  layer.contentsGravity = kCAGravityResize;
  return layer;
}

- (void)recycleActiveItemAtIndex:(NSUInteger)idx
{
  OrvexDanmakuActiveLayer *item = _activeItems[idx];
  [item.layer removeFromSuperlayer];
  item.layer.contents = nil;
  if (_layerPool.count < 110) [_layerPool addObject:item.layer];
  NSNumber *key = @(item.trackIndex);
  if (item.comment.mode == OrvexDanmakuModeScroll && _scrollTrackTails[key] == item) {
    [_scrollTrackTails removeObjectForKey:key];
  } else if (item.comment.mode == OrvexDanmakuModeTop && _topTrackSlots[key] == item) {
    [_topTrackSlots removeObjectForKey:key];
  } else if (item.comment.mode == OrvexDanmakuModeBottom && _bottomTrackSlots[key] == item) {
    [_bottomTrackSlots removeObjectForKey:key];
  }
  [_activeItems removeObjectAtIndex:idx];
}

- (NSInteger)findScrollTrackForWidth:(CGFloat)itemWidth
                           duration:(double)duration
                          viewportW:(CGFloat)viewportW
                         trackCount:(NSInteger)trackCount
                      effectiveTime:(double)t
{
  const CGFloat minGap = 24.0;
  const double vNew = (viewportW + itemWidth) / MAX(0.5, duration);
  for (NSInteger lane = 0; lane < trackCount; lane++) {
    OrvexDanmakuActiveLayer *tail = _scrollTrackTails[@(lane)];
    if (tail == nil) return lane;
    double elapsedTail = MAX(0.0, t - tail.spawnTimeSec);
    CGFloat tailLeft = viewportW - (CGFloat)(tail.velocity * elapsedTail);
    CGFloat tailRight = tailLeft + tail.width;
    if (tailRight > viewportW - minGap) continue;
    double tailExitTime = tailRight / MAX(1.0, tail.velocity);
    double newReachLeftTime = viewportW / MAX(1.0, vNew);
    if (vNew <= tail.velocity || newReachLeftTime >= tailExitTime) {
      return lane;
    }
  }
  return -1;
}

- (NSInteger)findStaticTrackInMap:(NSMutableDictionary<NSNumber *, OrvexDanmakuActiveLayer *> *)map
                       trackCount:(NSInteger)trackCount
{
  for (NSInteger lane = 0; lane < trackCount; lane++) {
    if (map[@(lane)] == nil) return lane;
  }
  return -1;
}

- (void)displayLinkTick:(__unused CADisplayLink *)link
{
  if (!_prefs.enabled || self.hidden || _filteredComments.count == 0) {
    [self updateDisplayLinkState];
    return;
  }
  double t = [self currentEffectiveMediaTime];
  [self stepFrameAtEffectiveTime:t];
}

- (void)stepFrameAtEffectiveTime:(double)t
{
  CGRect bounds = self.bounds;
  CGFloat w = CGRectGetWidth(bounds);
  CGFloat h = CGRectGetHeight(bounds);
  if (w <= 20 || h <= 20) return;

  _lastEvaluatedTimeSec = t;
  CGFloat fontSize = [self effectiveFontSize];
  CGFloat lineHeight = ceil(fontSize * 1.38);
  CGFloat usableTop = _compactInline ? 8.0 : 12.0;
  CGFloat bottomMargin = _compactInline ? MAX(22.0, h * 0.14) : MAX(44.0, h * 0.14);
  CGFloat areaHeight = MAX(lineHeight, (h - usableTop) * (CGFloat)_prefs.areaRatio);
  NSInteger scrollTracks = MAX(1, (NSInteger)floor(areaHeight / lineHeight));
  NSInteger staticTracks = MAX(1, MIN(8, (NSInteger)floor((h - usableTop - bottomMargin) / lineHeight)));

  double scrollBaseDuration = (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad ? 9.0 : 7.6) / MAX(0.3, _prefs.speedScale);
  double staticHoldDuration = 4.0;

  [CATransaction begin];
  [CATransaction setDisableActions:YES];

  // 1. Advance and recycle active layers.
  for (NSInteger i = (NSInteger)_activeItems.count - 1; i >= 0; i--) {
    OrvexDanmakuActiveLayer *item = _activeItems[(NSUInteger)i];
    double elapsed = t - item.spawnTimeSec;
    if (elapsed < -0.2 || elapsed >= item.durationSec) {
      [self recycleActiveItemAtIndex:(NSUInteger)i];
      continue;
    }
    item.layer.opacity = (float)_prefs.opacity;
    if (item.comment.mode == OrvexDanmakuModeScroll) {
      CGFloat x = w - (CGFloat)(item.velocity * elapsed);
      item.layer.frame = CGRectMake(x, item.yOrigin, item.width, item.height);
    } else {
      CGFloat x = round((w - item.width) * 0.5);
      item.layer.frame = CGRectMake(x, item.yOrigin, item.width, item.height);
    }
  }

  // 2. Spawn comments scheduled up to current time `t`.
  if (_prefs.enabled && !self.hidden) {
    while (_nextEmitIndex < _filteredComments.count) {
      OrvexDanmakuComment *c = _filteredComments[_nextEmitIndex];
      if (c.timeSec > t) break;
      _nextEmitIndex += 1;
      if (t - c.timeSec > 1.2) continue;
      if ((NSInteger)_activeItems.count >= _prefs.maxOnScreen) continue;

      NSString *key = [self bitmapKeyForComment:c fontSize:fontSize];
      UIImage *img = [_bitmapCache objectForKey:key];
      if (img == nil) {
        img = [self renderBitmapForComment:c fontSize:fontSize scale:[self currentRenderScale]];
        if (img != nil) [_bitmapCache setObject:img forKey:key];
      }
      if (img == nil) continue;

      CGSize imgSize = img.size;
      double dur = c.mode == OrvexDanmakuModeScroll
          ? (scrollBaseDuration * ((w + imgSize.width) / MAX(1.0, w)))
          : staticHoldDuration;
      NSInteger lane = -1;
      CGFloat y = usableTop;
      if (c.mode == OrvexDanmakuModeScroll) {
        lane = [self findScrollTrackForWidth:imgSize.width
                                    duration:dur
                                   viewportW:w
                                  trackCount:scrollTracks
                               effectiveTime:t];
        if (lane < 0) continue;
        y = usableTop + lane * lineHeight;
      } else if (c.mode == OrvexDanmakuModeTop) {
        lane = [self findStaticTrackInMap:_topTrackSlots trackCount:staticTracks];
        if (lane < 0) continue;
        y = usableTop + lane * lineHeight;
      } else {
        lane = [self findStaticTrackInMap:_bottomTrackSlots trackCount:staticTracks];
        if (lane < 0) continue;
        y = MAX(usableTop, h - bottomMargin - (lane + 1) * lineHeight);
      }

      CALayer *layer = [self dequeueLayer];
      layer.contents = (__bridge id)img.CGImage;
      layer.contentsScale = img.scale;
      layer.opacity = (float)_prefs.opacity;
      double velocity = c.mode == OrvexDanmakuModeScroll ? ((w + imgSize.width) / MAX(0.5, dur)) : 0.0;
      double spawnTime = c.timeSec;
      double elapsed = MAX(0.0, t - spawnTime);
      CGFloat x = c.mode == OrvexDanmakuModeScroll
          ? (w - (CGFloat)(velocity * elapsed))
          : round((w - imgSize.width) * 0.5);
      layer.frame = CGRectMake(x, y, imgSize.width, imgSize.height);
      [self.layer addSublayer:layer];

      OrvexDanmakuActiveLayer *active = [OrvexDanmakuActiveLayer new];
      active.layer = layer;
      active.comment = c;
      active.spawnTimeSec = spawnTime;
      active.durationSec = dur;
      active.width = imgSize.width;
      active.height = imgSize.height;
      active.yOrigin = y;
      active.trackIndex = lane;
      active.velocity = velocity;
      [_activeItems addObject:active];

      if (c.mode == OrvexDanmakuModeScroll) _scrollTrackTails[@(lane)] = active;
      else if (c.mode == OrvexDanmakuModeTop) _topTrackSlots[@(lane)] = active;
      else _bottomTrackSlots[@(lane)] = active;
    }

    [self prewarmUpcomingFromIndex:_nextEmitIndex effectiveTime:t fontSize:fontSize];
  }

  [CATransaction commit];
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  if (!CGSizeEqualToSize(_lastLayoutSize, self.bounds.size)) {
    _lastLayoutSize = self.bounds.size;
    if (_filteredComments.count > 0 && _prefs.enabled) {
      [self resetAndResyncAtCurrentTime];
    }
  }
}

@end
