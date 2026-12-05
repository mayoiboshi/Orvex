#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OrvexAISubtitleSegment : NSObject
@property (nonatomic) NSInteger startMs;
@property (nonatomic) NSInteger endMs;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy, nullable) NSString *translatedText;

- (instancetype)initWithStartMs:(NSInteger)startMs
                          endMs:(NSInteger)endMs
                           text:(NSString *)text;
@end

@interface OrvexAISubtitleFormatting : NSObject
+ (NSArray<OrvexAISubtitleSegment *> *)deduplicateHallucinatedSegments:(NSArray<OrvexAISubtitleSegment *> *)segments;
+ (NSArray<OrvexAISubtitleSegment *> *)mergeFragmentedSegments:(NSArray<OrvexAISubtitleSegment *> *)segments;
+ (NSArray<OrvexAISubtitleSegment *> *)sanitizeSegmentTimestamps:(NSArray<OrvexAISubtitleSegment *> *)segments;
+ (NSString *)formatSRTTimeMs:(NSInteger)ms;
+ (NSString *)formatSRTFromSegments:(NSArray<OrvexAISubtitleSegment *> *)segments
                         outputMode:(NSString *)outputMode;
@end

@interface OrvexAISubtitleMemoryBridge : NSObject
+ (NSInteger)clearAISubtitleMemoryRecords;
+ (NSDictionary<NSString *, NSNumber *> *)aiSubtitleMemoryStats;
@end

NS_ASSUME_NONNULL_END
