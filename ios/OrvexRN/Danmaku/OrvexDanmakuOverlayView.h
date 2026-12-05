#pragma once
#import <UIKit/UIKit.h>
#import "OrvexDanmakuTypes.h"

NS_ASSUME_NONNULL_BEGIN

@interface OrvexDanmakuOverlayView : UIView

@property (nonatomic, assign, readonly) NSInteger filteredCount;
@property (nonatomic, copy, readonly) NSArray<OrvexDanmakuComment *> *filteredComments;

- (void)setRawComments:(NSArray<OrvexDanmakuComment *> * _Nullable)comments;
- (void)applyPreferences:(OrvexDanmakuPreferences *)preferences;
- (void)setCompactInline:(BOOL)compactInline;
- (void)setTimeOffsetSeconds:(double)offsetSeconds;
- (void)syncPlaybackTimeSeconds:(double)timeSeconds
                      isPlaying:(BOOL)isPlaying
                           rate:(double)rate
                      forceSeek:(BOOL)forceSeek;
- (void)pauseRendering;
- (void)clearAll;

@end

NS_ASSUME_NONNULL_END
