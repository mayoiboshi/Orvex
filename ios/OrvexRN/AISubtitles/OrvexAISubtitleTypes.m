#import "OrvexAISubtitleTypes.h"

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
