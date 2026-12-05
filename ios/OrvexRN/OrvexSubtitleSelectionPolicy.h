#pragma once
#import <Foundation/Foundation.h>

// Pure policy over a completed, pre-slave intrinsic track inventory.
// No numeric VLC ID is ever persisted. Duplicate descriptors fail closed.
static NSDictionary *OrvexSubtitleRestoreChoice(NSDictionary *record, NSArray<NSDictionary *> *embedded, int selected)
{
  NSString *kind = record[@"kind"];
  if ([kind isEqual:@"off"]) return @{@"kind":@"off"};
  // Explicit user external/AI file choices win over embedded defaults when valid;
  // callers fall back to embedded tracks only if the stored copy is missing.
  if ([kind isEqual:@"file"]) return @{@"kind":@"file"};
  if (embedded.count) {
    if ([kind isEqual:@"embedded"]) {
      NSMutableArray *matches = [NSMutableArray new];
      for (NSDictionary *row in embedded) if ([row[@"descriptor"] isEqual:record[@"descriptor"]]) [matches addObject:row];
      return matches.count == 1 ? @{@"kind":@"embedded", @"id":matches.firstObject[@"id"]} : @{@"kind":@"unavailable"};
    }
    for (NSDictionary *row in embedded) if ([row[@"id"] intValue] == selected) return @{@"kind":@"embedded", @"id":row[@"id"]};
    return @{@"kind":@"embedded", @"id":embedded.firstObject[@"id"]};
  }
  if ([kind isEqual:@"embedded"]) return @{@"kind":@"unavailable"};
  return @{@"kind":@"none"};
}

static NSDictionary *OrvexSubtitleFallbackEmbeddedChoice(NSArray<NSDictionary *> *embedded, int selected)
{
  if (!embedded.count) return @{@"kind":@"unavailable"};
  for (NSDictionary *row in embedded) if ([row[@"id"] intValue] == selected) return @{@"kind":@"embedded", @"id":row[@"id"]};
  return @{@"kind":@"embedded", @"id":embedded.firstObject[@"id"]};
}
