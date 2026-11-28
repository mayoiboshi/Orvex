#pragma once
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface OrvexDanmakuHeatmapView : UIView

- (void)setDensityBuckets:(NSArray<NSNumber *> * _Nullable)buckets;
- (void)setProgress:(CGFloat)progress;
- (void)setAccentColor:(UIColor *)color;

@end

NS_ASSUME_NONNULL_END
