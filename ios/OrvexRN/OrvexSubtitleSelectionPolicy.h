#pragma once
#import <Foundation/Foundation.h>

// Pure policy over a completed, pre-slave intrinsic track inventory.
// No numeric VLC ID is ever persisted. Duplicate descriptors fail closed.
static NSDictionary *OrvexSubtitleRestoreChoice(NSDictionary *record, NSArray<NSDictionary *> *embedded, int selected)
{
  NSString *kind = record[@"kind"];
  if ([kind isEqual:@"off"]) return @{@"kind":@"off"};
  if ([kind isEqual:@"file"] && [record[@"route"] isEqual:@"ai"]) return @{@"kind":@"file"};
  if (embedded.count) {
    if ([kind isEqual:@"embedded"]) {
      NSMutableArray *matches = [NSMutableArray new];
      for (NSDictionary *row in embedded) if ([row[@"descriptor"] isEqual:record[@"descriptor"]]) [matches addObject:row];
      return matches.count == 1 ? @{@"kind":@"embedded", @"id":matches.firstObject[@"id"]} : @{@"kind":@"unavailable"};
    }
    // Source presence wins over external memory; choose genuine selected first.
    for (NSDictionary *row in embedded) if ([row[@"id"] intValue] == selected) return @{@"kind":@"embedded", @"id":row[@"id"]};
    return @{@"kind":@"embedded", @"id":embedded.firstObject[@"id"]};
  }
  if ([kind isEqual:@"file"]) return @{@"kind":@"file"};
  if ([kind isEqual:@"embedded"]) return @{@"kind":@"unavailable"};
  return @{@"kind":@"none"};
}
