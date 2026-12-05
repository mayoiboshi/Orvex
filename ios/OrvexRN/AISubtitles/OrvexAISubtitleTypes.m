#import "OrvexAISubtitleTypes.h"
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-function"
#import "../OrvexSubtitleMemory.h"
#pragma clang diagnostic pop

@implementation OrvexAISubtitleSegment

- (instancetype)initWithStartMs:(NSInteger)startMs
                          endMs:(NSInteger)endMs
                           text:(NSString *)text
{
  if (self = [super init]) {
    _startMs = MAX(0, startMs);
    _endMs = MAX(_startMs + 100, endMs);
    _text = [text copy] ?: @"";
  }
  return self;
}

@end

@implementation OrvexAISubtitleFormatting

+ (BOOL)isPunctuationOrMusicOnly:(NSString *)text
{
  static NSCharacterSet *stripSet = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    NSMutableCharacterSet *set = [NSMutableCharacterSet punctuationCharacterSet];
    [set formUnionWithCharacterSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [set formUnionWithCharacterSet:NSCharacterSet.symbolCharacterSet];
    [set addCharactersInString:@"♪♫★☆・ー…—~～"];
    stripSet = [set copy];
  });
  NSString *remaining = [text stringByTrimmingCharactersInSet:stripSet];
  return remaining.length == 0;
}

+ (NSArray<OrvexAISubtitleSegment *> *)deduplicateHallucinatedSegments:(NSArray<OrvexAISubtitleSegment *> *)segments
{
  NSMutableArray<OrvexAISubtitleSegment *> *cleaned = [NSMutableArray array];
  for (OrvexAISubtitleSegment *seg in segments) {
    NSString *trimmed = [seg.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0 || [self isPunctuationOrMusicOnly:trimmed]) {
      continue;
    }
    OrvexAISubtitleSegment *copySeg = [[OrvexAISubtitleSegment alloc] initWithStartMs:seg.startMs
                                                                               endMs:MAX(seg.endMs, seg.startMs + 200)
                                                                                text:trimmed];
    copySeg.translatedText = [seg.translatedText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [cleaned addObject:copySeg];
  }

  // Collapse Whisper hallucination runs of 3+ consecutive identical normalized texts to the first occurrence.
  NSMutableArray<OrvexAISubtitleSegment *> *result = [NSMutableArray array];
  NSUInteger i = 0;
  while (i < cleaned.count) {
    OrvexAISubtitleSegment *anchor = cleaned[i];
    NSString *normAnchor = anchor.text.lowercaseString;
    NSUInteger j = i + 1;
    while (j < cleaned.count && [cleaned[j].text.lowercaseString isEqualToString:normAnchor]) {
      j++;
    }
    NSUInteger runLength = j - i;
    if (runLength >= 3) {
      [result addObject:anchor];
    } else {
      for (NSUInteger k = i; k < j; k++) {
        [result addObject:cleaned[k]];
      }
    }
    i = j;
  }
  return result;
}

+ (BOOL)endsWithSentenceTerminal:(NSString *)text
{
  if (text.length == 0) return NO;
  unichar last = [text characterAtIndex:text.length - 1];
  return [[NSCharacterSet characterSetWithCharactersInString:@"。！？.!?…"] characterIsMember:last];
}

+ (BOOL)needsSpaceJoinBetween:(NSString *)left right:(NSString *)right
{
  if (left.length == 0 || right.length == 0) return NO;
  unichar a = [left characterAtIndex:left.length - 1];
  unichar b = [right characterAtIndex:0];
  BOOL asciiA = (a < 128 && !isspace(a));
  BOOL asciiB = (b < 128 && !isspace(b));
  return asciiA && asciiB;
}

+ (NSArray<OrvexAISubtitleSegment *> *)mergeFragmentedSegments:(NSArray<OrvexAISubtitleSegment *> *)segments
{
  NSMutableArray<OrvexAISubtitleSegment *> *merged = [NSMutableArray array];
  for (OrvexAISubtitleSegment *seg in segments) {
    NSString *trimmed = [seg.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) continue;

    OrvexAISubtitleSegment *prev = merged.lastObject;
    if (prev != nil) {
      NSInteger gapMs = seg.startMs - prev.endMs;
      NSInteger combinedDurationMs = seg.endMs - prev.startMs;
      NSInteger combinedLength = prev.text.length + trimmed.length;
      if (gapMs <= 350 &&
          ![self endsWithSentenceTerminal:prev.text] &&
          combinedDurationMs <= 6000 &&
          combinedLength <= 44) {
        NSString *sep = [self needsSpaceJoinBetween:prev.text right:trimmed] ? @" " : @"";
        prev.text = [NSString stringWithFormat:@"%@%@%@", prev.text, sep, trimmed];
        prev.endMs = MAX(prev.endMs, seg.endMs);
        continue;
      }
    }

    OrvexAISubtitleSegment *copySeg = [[OrvexAISubtitleSegment alloc] initWithStartMs:seg.startMs
                                                                               endMs:seg.endMs
                                                                                text:trimmed];
    copySeg.translatedText = [seg.translatedText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [merged addObject:copySeg];
  }
  return merged;
}

+ (NSArray<OrvexAISubtitleSegment *> *)sanitizeSegmentTimestamps:(NSArray<OrvexAISubtitleSegment *> *)segments
{
  NSMutableArray<OrvexAISubtitleSegment *> *items = [NSMutableArray arrayWithCapacity:segments.count];
  for (OrvexAISubtitleSegment *seg in segments) {
    NSString *trimmed = [seg.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) continue;
    NSInteger s = MAX(0, seg.startMs);
    NSInteger e = MAX(s + 400, seg.endMs);
    if (e - s > 8000) {
      e = s + 8000;
    }
    OrvexAISubtitleSegment *copySeg = [[OrvexAISubtitleSegment alloc] initWithStartMs:s endMs:e text:trimmed];
    copySeg.translatedText = [seg.translatedText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [items addObject:copySeg];
  }

  // Sort strictly by startMs ascending; Objective-C sortUsingComparator is merge-sort (stable).
  [items sortUsingComparator:^NSComparisonResult(OrvexAISubtitleSegment *a, OrvexAISubtitleSegment *b) {
    if (a.startMs < b.startMs) return NSOrderedAscending;
    if (a.startMs > b.startMs) return NSOrderedDescending;
    return NSOrderedSame;
  }];

  NSMutableArray<OrvexAISubtitleSegment *> *sanitized = [NSMutableArray arrayWithCapacity:items.count];
  for (OrvexAISubtitleSegment *cur in items) {
    OrvexAISubtitleSegment *prev = sanitized.lastObject;
    if (prev != nil) {
      if (prev.startMs == cur.startMs && [prev.text.lowercaseString isEqualToString:cur.text.lowercaseString]) {
        continue;
      }
      if (prev.endMs > cur.startMs) {
        prev.endMs = MAX(prev.startMs + 200, cur.startMs);
      }
      if (cur.startMs < prev.endMs) {
        cur.startMs = prev.endMs;
      }
      if (cur.endMs - cur.startMs < 400) {
        cur.endMs = cur.startMs + 400;
      }
      if (cur.endMs - cur.startMs > 8000) {
        cur.endMs = cur.startMs + 8000;
      }
    }
    [sanitized addObject:cur];
  }
  return sanitized;
}

+ (NSString *)formatSRTTimeMs:(NSInteger)ms
{
  NSInteger clamped = MAX(0, ms);
  NSInteger hours = clamped / 3600000;
  NSInteger minutes = (clamped % 3600000) / 60000;
  NSInteger seconds = (clamped % 60000) / 1000;
  NSInteger millis = clamped % 1000;
  return [NSString stringWithFormat:@"%02ld:%02ld:%02ld,%03ld",
          (long)hours, (long)minutes, (long)seconds, (long)millis];
}

+ (NSString *)formatSRTFromSegments:(NSArray<OrvexAISubtitleSegment *> *)segments
                         outputMode:(NSString *)outputMode
{
  NSMutableString *srt = [NSMutableString string];
  NSInteger index = 1;
  BOOL wantChineseOnly = [outputMode isEqualToString:@"chinese"];
  BOOL wantBilingual = [outputMode isEqualToString:@"bilingual"];

  for (OrvexAISubtitleSegment *seg in segments) {
    NSString *orig = [seg.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *trans = [seg.translatedText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (orig.length == 0 && trans.length == 0) {
      continue;
    }

    NSString *body = orig;
    if (wantChineseOnly) {
      body = trans.length > 0 ? trans : orig;
    } else if (wantBilingual) {
      if (trans.length > 0 && ![trans isEqualToString:orig]) {
        body = [NSString stringWithFormat:@"%@\n%@", trans, orig];
      } else {
        body = orig;
      }
    }

    [srt appendFormat:@"%ld\n%@ --> %@\n%@\n\n",
     (long)index++,
     [self formatSRTTimeMs:seg.startMs],
     [self formatSRTTimeMs:MAX(seg.endMs, seg.startMs + 200)],
     body];
  }
  return srt;
}

@end

@implementation OrvexAISubtitleMemoryBridge

+ (NSInteger)clearAISubtitleMemoryRecords
{
  return OrvexSubtitleMemoryClearRoute(@"ai");
}

+ (NSDictionary<NSString *, NSNumber *> *)aiSubtitleMemoryStats
{
  return OrvexSubtitleMemoryRouteStats(@"ai");
}

@end
