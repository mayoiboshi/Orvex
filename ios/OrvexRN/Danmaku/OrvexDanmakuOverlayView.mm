#import "OrvexDanmakuOverlayView.h"
#include <algorithm>
#include <cmath>
#include <vector>

namespace {

struct OrvexDanmakuScheduledSlot {
  NSUInteger commentIndex;
  double startTime;
  double endTime;
  double maxEndTimeSoFar;
  double duration;
  double velocity;
  CGFloat estimatedWidth;
  CGFloat height;
  CGFloat yOrigin;
  NSInteger trackIndex;
  OrvexDanmakuMode effectiveMode;
};

struct OrvexDanmakuLayoutKey {
  NSUInteger revision = 0;
  CGFloat width = 0;
  CGFloat height = 0;
  CGFloat fontSize = 0;
  double areaRatio = 0;
  double speedScale = 0;
  BOOL bottomToScroll = YES;
  BOOL compactInline = NO;

  bool operator==(const OrvexDanmakuLayoutKey &other) const {
    return revision == other.revision &&
        fabs(width - other.width) < 0.5 &&
        fabs(height - other.height) < 0.5 &&
        fabs(fontSize - other.fontSize) < 0.1 &&
        fabs(areaRatio - other.areaRatio) < 0.005 &&
        fabs(speedScale - other.speedScale) < 0.005 &&
        bottomToScroll == other.bottomToScroll &&
        compactInline == other.compactInline;
  }
};

CGFloat EstimateDanmakuTextWidth(NSString *text, CGFloat fontSize)
{
  if (text.length == 0 || fontSize <= 0) return 0.0;
  double units = 0.0;
  const NSUInteger len = text.length;
  for (NSUInteger i = 0; i < len; i++) {
    unichar ch = [text characterAtIndex:i];
    if (ch <= 0x007F) {
      units += (ch >= 'A' && ch <= 'Z') ? 0.68 : 0.58;
    } else {
      units += 1.04;
    }
  }
  return ceil((CGFloat)units * fontSize) + 10.0;
}

} // namespace

@interface OrvexDanmakuActiveLayer : NSObject
@property (nonatomic, strong) CALayer *layer;
@property (nonatomic, strong) OrvexDanmakuComment *comment;
@property (nonatomic, assign) NSUInteger slotIndex;
@property (nonatomic, assign) OrvexDanmakuMode effectiveMode;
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
  NSUInteger _filteredRevision;
  OrvexDanmakuPreferences *_prefs;
  BOOL _compactInline;
  double _timeOffsetSec;

  BOOL _isPlaying;
  double _playbackRate;
  double _anchorMediaTimeSec;
  CFTimeInterval _anchorHostTime;
  double _lastEvaluatedTimeSec;

  CADisplayLink *_displayLink;
  std::vector<OrvexDanmakuScheduledSlot> _scheduledSlots;
  OrvexDanmakuLayoutKey _layoutKey;
  BOOL _layoutValid;

  NSMutableArray<OrvexDanmakuActiveLayer *> *_activeItems;
  NSMutableDictionary<NSNumber *, OrvexDanmakuActiveLayer *> *_activeBySlot;
  NSMutableArray<CALayer *> *_layerPool;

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
    _filteredRevision = 1;
    _prefs = [OrvexDanmakuPreferences loadFromDefaults];
    _playbackRate = 1.0;
    _activeItems = [NSMutableArray new];
    _activeBySlot = [NSMutableDictionary new];
    _layerPool = [NSMutableArray new];
    _bitmapCache = [NSCache new];
    _bitmapCache.countLimit = 320;
    _renderQueue = dispatch_queue_create("dev.orvex.danmaku.raster", DISPATCH_QUEUE_SERIAL);
    _warmingKeys = [NSMutableSet new];
    _lastLayoutSize = CGSizeZero;
    _layoutValid = NO;
  }
  return self;
}

- (void)dealloc
{
  [_displayLink invalidate];
  _displayLink = nil;
}

- (NSArray<OrvexDanmakuComment *> *)filteredComments
{
  return [_filteredComments copy] ?: @[];
}

- (NSInteger)filteredCount
{
  return (NSInteger)_filteredComments.count;
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  if (self.window == nil && _displayLink != nil) {
    [_displayLink invalidate];
    _displayLink = nil;
  }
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
  _layoutValid = NO;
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
  _layoutValid = NO;
  [self rebuildFilteredComments];
}

- (void)rebuildFilteredComments
{
  _filteredComments = OrvexDanmakuFilterComments(_rawComments, _prefs);
  _filteredRevision += 1;
  _layoutValid = NO;
  if (!_prefs.enabled || _filteredComments.count == 0) {
    _scheduledSlots.clear();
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
  _filteredRevision += 1;
  _scheduledSlots.clear();
  _layoutValid = NO;
  _timeOffsetSec = 0;
  _anchorMediaTimeSec = 0;
  _anchorHostTime = 0;
  _lastEvaluatedTimeSec = 0;
  [self clearActiveLayers];
  if (_displayLink != nil) {
    [_displayLink invalidate];
    _displayLink = nil;
  }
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
    if (_layerPool.count < 140) [_layerPool addObject:item.layer];
  }
  [CATransaction commit];
  [_activeItems removeAllObjects];
  [_activeBySlot removeAllObjects];
}

- (void)resetScanToTime:(double)effectiveTimeSec
{
  [self clearActiveLayers];
  _lastEvaluatedTimeSec = effectiveTimeSec;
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

- (void)prewarmUpcomingFromSlotIndex:(NSUInteger)startIdx effectiveTime:(double)t fontSize:(CGFloat)fontSize
{
  if (_scheduledSlots.empty()) return;
  NSMutableArray<OrvexDanmakuComment *> *toWarm = [NSMutableArray new];
  NSUInteger limit = MIN((NSUInteger)_scheduledSlots.size(), startIdx + 24);
  for (NSUInteger i = startIdx; i < limit; i++) {
    const OrvexDanmakuScheduledSlot &slot = _scheduledSlots[i];
    if (slot.startTime > t + 2.0) break;
    if (slot.commentIndex >= _filteredComments.count) continue;
    OrvexDanmakuComment *c = _filteredComments[slot.commentIndex];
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
  if (_layerPool.count < 140) [_layerPool addObject:item.layer];
  [_activeBySlot removeObjectForKey:@(item.slotIndex)];
  [_activeItems removeObjectAtIndex:idx];
}

- (void)ensureStaticLayoutForWidth:(CGFloat)w height:(CGFloat)h fontSize:(CGFloat)fontSize
{
  OrvexDanmakuLayoutKey nextKey;
  nextKey.revision = _filteredRevision;
  nextKey.width = w;
  nextKey.height = h;
  nextKey.fontSize = fontSize;
  nextKey.areaRatio = _prefs.areaRatio;
  nextKey.speedScale = _prefs.speedScale;
  nextKey.bottomToScroll = _prefs.bottomToScroll;
  nextKey.compactInline = _compactInline;

  if (_layoutValid && nextKey == _layoutKey) {
    return;
  }
  _layoutKey = nextKey;
  _layoutValid = YES;
  _scheduledSlots.clear();
  [self clearActiveLayers];

  if (_filteredComments.count == 0 || w <= 20 || h <= 20) return;

  CGFloat lineHeight = ceil(fontSize * 1.38);
  CGFloat usableTop = _compactInline ? 8.0 : 12.0;
  CGFloat bottomMargin = _compactInline ? MAX(22.0, h * 0.14) : MAX(44.0, h * 0.14);
  CGFloat areaHeight = MAX(lineHeight, (h - usableTop) * (CGFloat)_prefs.areaRatio);
  NSInteger scrollTracks = MAX(1, (NSInteger)floor(areaHeight / lineHeight));
  NSInteger staticTracks = MAX(1, MIN(8, (NSInteger)floor((h - usableTop - bottomMargin) / lineHeight)));

  double scrollBaseDuration = (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad ? 9.0 : 7.6) / MAX(0.3, _prefs.speedScale);
  const double staticHoldDuration = 4.0;
  const CGFloat minScrollGap = 20.0;

  std::vector<NSInteger> lastScrollSlot(scrollTracks, -1);
  std::vector<NSInteger> lastTopSlot(staticTracks, -1);
  std::vector<NSInteger> lastBottomSlot(staticTracks, -1);

  _scheduledSlots.reserve(_filteredComments.count);
  double runningMaxEnd = 0.0;

  for (NSUInteger idx = 0; idx < _filteredComments.count; idx++) {
    OrvexDanmakuComment *c = _filteredComments[idx];
    OrvexDanmakuMode effectiveMode = c.mode;
    if (effectiveMode == OrvexDanmakuModeBottom && _prefs.bottomToScroll) {
      effectiveMode = OrvexDanmakuModeScroll;
    }

    CGFloat estWidth = EstimateDanmakuTextWidth(c.text, fontSize);
    if (estWidth <= 4.0) continue;

    double startTime = MAX(0.0, c.timeSec);
    double dur = effectiveMode == OrvexDanmakuModeScroll
        ? (scrollBaseDuration * ((w + estWidth) / MAX(1.0, w)))
        : staticHoldDuration;
    double velocity = effectiveMode == OrvexDanmakuModeScroll
        ? ((w + estWidth) / MAX(0.5, dur))
        : 0.0;

    NSInteger assignedLane = -1;
    CGFloat yOrigin = usableTop;

    if (effectiveMode == OrvexDanmakuModeScroll) {
      for (NSInteger lane = 0; lane < scrollTracks; lane++) {
        NSInteger prevIdx = lastScrollSlot[lane];
        if (prevIdx < 0) {
          assignedLane = lane;
          break;
        }
        const OrvexDanmakuScheduledSlot &prev = _scheduledSlots[(size_t)prevIdx];
        double dt = startTime - prev.startTime;
        // 1) Head-tail clearance on entry
        if (dt * prev.velocity < prev.estimatedWidth + minScrollGap) {
          continue;
        }
        // 2) Catch-up clearance before previous comment exits viewport left
        if (velocity > prev.velocity) {
          double remainingPrev = prev.endTime - startTime;
          if (remainingPrev > 0.0 && remainingPrev * velocity > w - minScrollGap) {
            continue;
          }
        }
        assignedLane = lane;
        break;
      }
      if (assignedLane < 0) continue;
      yOrigin = usableTop + assignedLane * lineHeight;
      lastScrollSlot[assignedLane] = (NSInteger)_scheduledSlots.size();
    } else if (effectiveMode == OrvexDanmakuModeTop) {
      for (NSInteger lane = 0; lane < staticTracks; lane++) {
        NSInteger prevIdx = lastTopSlot[lane];
        if (prevIdx < 0 || startTime >= _scheduledSlots[(size_t)prevIdx].endTime) {
          assignedLane = lane;
          break;
        }
      }
      if (assignedLane < 0) continue;
      yOrigin = usableTop + assignedLane * lineHeight;
      lastTopSlot[assignedLane] = (NSInteger)_scheduledSlots.size();
    } else {
      for (NSInteger lane = 0; lane < staticTracks; lane++) {
        NSInteger prevIdx = lastBottomSlot[lane];
        if (prevIdx < 0 || startTime >= _scheduledSlots[(size_t)prevIdx].endTime) {
          assignedLane = lane;
          break;
        }
      }
      if (assignedLane < 0) continue;
      yOrigin = MAX(usableTop, h - bottomMargin - (assignedLane + 1) * lineHeight);
      lastBottomSlot[assignedLane] = (NSInteger)_scheduledSlots.size();
    }

    OrvexDanmakuScheduledSlot slot;
    slot.commentIndex = idx;
    slot.startTime = startTime;
    slot.duration = dur;
    slot.endTime = startTime + dur;
    runningMaxEnd = std::max(runningMaxEnd, slot.endTime);
    slot.maxEndTimeSoFar = runningMaxEnd;
    slot.velocity = velocity;
    slot.estimatedWidth = estWidth;
    slot.height = lineHeight;
    slot.yOrigin = yOrigin;
    slot.trackIndex = assignedLane;
    slot.effectiveMode = effectiveMode;
    _scheduledSlots.push_back(slot);
  }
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
  [self ensureStaticLayoutForWidth:w height:h fontSize:fontSize];

  [CATransaction begin];
  [CATransaction setDisableActions:YES];

  // 1. Recycle expired or out-of-window layers and update positions for still-visible active layers.
  for (NSInteger i = (NSInteger)_activeItems.count - 1; i >= 0; i--) {
    OrvexDanmakuActiveLayer *item = _activeItems[(NSUInteger)i];
    double elapsed = t - item.spawnTimeSec;
    if (elapsed < -0.05 || elapsed >= item.durationSec) {
      [self recycleActiveItemAtIndex:(NSUInteger)i];
      continue;
    }
    item.layer.opacity = (float)_prefs.opacity;
    if (item.effectiveMode == OrvexDanmakuModeScroll) {
      CGFloat x = w - (CGFloat)(item.velocity * elapsed);
      item.layer.frame = CGRectMake(x, item.yOrigin, item.width, item.height);
    } else {
      CGFloat x = round((w - item.width) * 0.5);
      item.layer.frame = CGRectMake(x, item.yOrigin, item.width, item.height);
    }
  }

  // 2. Binary search static schedule for slots covering `t` (`startTime <= t < endTime`).
  if (_prefs.enabled && !self.hidden && !_scheduledSlots.empty()) {
    auto upperIt = std::upper_bound(
        _scheduledSlots.begin(),
        _scheduledSlots.end(),
        t,
        [](double timeVal, const OrvexDanmakuScheduledSlot &slot) {
          return timeVal < slot.startTime;
        });
    NSUInteger upperIdx = (NSUInteger)std::distance(_scheduledSlots.begin(), upperIt);

    std::vector<NSUInteger> candidates;
    for (NSInteger i = (NSInteger)upperIdx - 1; i >= 0; i--) {
      const OrvexDanmakuScheduledSlot &slot = _scheduledSlots[(size_t)i];
      if (slot.maxEndTimeSoFar <= t) break;
      if (t >= slot.startTime && t < slot.endTime) {
        candidates.push_back((NSUInteger)i);
      }
    }

    for (auto it = candidates.rbegin(); it != candidates.rend(); ++it) {
      if ((NSInteger)_activeItems.count >= _prefs.maxOnScreen) break;
      NSUInteger slotIdx = *it;
      if (_activeBySlot[@(slotIdx)] != nil) continue;
      const OrvexDanmakuScheduledSlot &slot = _scheduledSlots[slotIdx];
      if (slot.commentIndex >= _filteredComments.count) continue;
      OrvexDanmakuComment *c = _filteredComments[slot.commentIndex];

      NSString *key = [self bitmapKeyForComment:c fontSize:fontSize];
      UIImage *img = [_bitmapCache objectForKey:key];
      if (img == nil) {
        img = [self renderBitmapForComment:c fontSize:fontSize scale:[self currentRenderScale]];
        if (img != nil) [_bitmapCache setObject:img forKey:key];
      }
      if (img == nil) continue;

      CGSize imgSize = img.size;
      CALayer *layer = [self dequeueLayer];
      layer.contents = (__bridge id)img.CGImage;
      layer.contentsScale = img.scale;
      layer.opacity = (float)_prefs.opacity;
      double elapsed = MAX(0.0, t - slot.startTime);
      CGFloat x = slot.effectiveMode == OrvexDanmakuModeScroll
          ? (w - (CGFloat)(slot.velocity * elapsed))
          : round((w - imgSize.width) * 0.5);
      layer.frame = CGRectMake(x, slot.yOrigin, imgSize.width, imgSize.height);
      [self.layer addSublayer:layer];

      OrvexDanmakuActiveLayer *active = [OrvexDanmakuActiveLayer new];
      active.layer = layer;
      active.comment = c;
      active.slotIndex = slotIdx;
      active.effectiveMode = slot.effectiveMode;
      active.spawnTimeSec = slot.startTime;
      active.durationSec = slot.duration;
      active.width = imgSize.width;
      active.height = imgSize.height;
      active.yOrigin = slot.yOrigin;
      active.trackIndex = slot.trackIndex;
      active.velocity = slot.velocity;
      [_activeItems addObject:active];
      _activeBySlot[@(slotIdx)] = active;
    }

    [self prewarmUpcomingFromSlotIndex:upperIdx effectiveTime:t fontSize:fontSize];
  }

  [CATransaction commit];
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  if (!CGSizeEqualToSize(_lastLayoutSize, self.bounds.size)) {
    _lastLayoutSize = self.bounds.size;
    _layoutValid = NO;
    if (_filteredComments.count > 0 && _prefs.enabled) {
      [self resetAndResyncAtCurrentTime];
    }
  }
}

@end
