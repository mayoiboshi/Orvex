#import "OrvexDanmakuHeatmapView.h"
#include <algorithm>
#include <cmath>

@implementation OrvexDanmakuHeatmapView {
  NSArray<NSNumber *> *_buckets;
  CGFloat _progress;
  UIColor *_accentColor;
  CAShapeLayer *_unplayedLayer;
  CAShapeLayer *_playedLayer;
  CALayer *_playedMaskLayer;
  CGSize _lastSize;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    self.userInteractionEnabled = NO;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = YES;
    _accentColor = [UIColor colorWithWhite:1.0 alpha:0.65];

    _unplayedLayer = [CAShapeLayer layer];
    _unplayedLayer.fillColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
    [self.layer addSublayer:_unplayedLayer];

    _playedLayer = [CAShapeLayer layer];
    _playedLayer.fillColor = [UIColor colorWithWhite:1.0 alpha:0.58].CGColor;
    _playedMaskLayer = [CALayer layer];
    _playedMaskLayer.backgroundColor = UIColor.whiteColor.CGColor;
    _playedLayer.mask = _playedMaskLayer;
    [self.layer addSublayer:_playedLayer];
  }
  return self;
}

- (void)setDensityBuckets:(NSArray<NSNumber *> *)buckets
{
  _buckets = buckets ? [buckets copy] : @[];
  _lastSize = CGSizeZero;
  [self setNeedsLayout];
}

- (void)setProgress:(CGFloat)progress
{
  CGFloat clamped = std::isfinite(progress) ? MIN(1.0, MAX(0.0, progress)) : 0.0;
  if (fabs(clamped - _progress) < 0.002) return;
  _progress = clamped;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  _playedMaskLayer.frame = CGRectMake(0, 0, CGRectGetWidth(self.bounds) * _progress, CGRectGetHeight(self.bounds));
  [CATransaction commit];
}

- (void)setAccentColor:(UIColor *)color
{
  if (color == nil) return;
  _accentColor = color;
  _playedLayer.fillColor = [color colorWithAlphaComponent:0.68].CGColor;
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  CGRect bounds = self.bounds;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  _unplayedLayer.frame = bounds;
  _playedLayer.frame = bounds;
  _playedMaskLayer.frame = CGRectMake(0, 0, CGRectGetWidth(bounds) * _progress, CGRectGetHeight(bounds));

  if (_buckets.count < 2 || CGRectGetWidth(bounds) <= 4 || CGRectGetHeight(bounds) <= 4) {
    _unplayedLayer.path = NULL;
    _playedLayer.path = NULL;
    [CATransaction commit];
    return;
  }
  if (!CGSizeEqualToSize(_lastSize, bounds.size)) {
    _lastSize = bounds.size;
    CGFloat w = CGRectGetWidth(bounds);
    CGFloat h = CGRectGetHeight(bounds);
    NSUInteger count = _buckets.count;
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, h)];

    CGPoint prev = CGPointMake(0, h);
    for (NSUInteger i = 0; i < count; i++) {
      CGFloat val = MIN(1.0, MAX(0.0, (CGFloat)_buckets[i].doubleValue));
      CGFloat x = count > 1 ? w * ((CGFloat)i / (CGFloat)(count - 1)) : 0;
      CGFloat y = h - (h - 2.0) * val;
      CGPoint cur = CGPointMake(x, y);
      if (i == 0) {
        [path addLineToPoint:cur];
      } else {
        CGFloat midX = (prev.x + cur.x) * 0.5;
        [path addCurveToPoint:cur
                controlPoint1:CGPointMake(midX, prev.y)
                controlPoint2:CGPointMake(midX, cur.y)];
      }
      prev = cur;
    }
    [path addLineToPoint:CGPointMake(w, h)];
    [path closePath];
    _unplayedLayer.path = path.CGPath;
    _playedLayer.path = path.CGPath;
  }
  [CATransaction commit];
}

@end
