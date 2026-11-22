#pragma once
#import <Foundation/Foundation.h>
#import <math.h>
#import "OrvexSubtitleMemory.h"

// Identity only: callers supply this scope from the exact successfully-resolved
// folder grant, never a display name or an unvalidated alternative source.
static NSString *OrvexSubtitleMediaMemoryKey(NSString *mediaId, NSString *identity,
    NSString *relativePath, BOOL externalSource, NSDictionary *folderScope,
    NSNumber *size, NSDate *modified)
{
  if (!mediaId.length || ![size isKindOfClass:NSNumber.class] || size.longLongValue <= 0 ||
      ![modified isKindOfClass:NSDate.class] || !isfinite(modified.timeIntervalSince1970) ||
      modified.timeIntervalSince1970 <= 0) return nil;
  NSString *revision = [NSString stringWithFormat:@"%.6f", modified.timeIntervalSince1970];
  // Retain exact v1 keys for existing canonical identities and private Imports.
  if (identity.length || (!externalSource && relativePath.length))
    return [@[@"v1", mediaId, identity.length ? identity : relativePath, size.stringValue, revision] componentsJoinedByString:@"\n"];
  NSString *root = folderScope[@"root"], *entry = folderScope[@"entry"], *path = folderScope[@"path"], *grant = folderScope[@"grant"];
  if (![[NSUUID alloc] initWithUUIDString:mediaId] || ![[NSUUID alloc] initWithUUIDString:root] ||
      ![[NSUUID alloc] initWithUUIDString:entry] || !grant.length || !path.length || path.length > 4096 ||
      [path hasPrefix:@"/"] || [path containsString:@"\\"] ||
      [path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return nil;
  for (NSString *part in [path componentsSeparatedByString:@"/"])
    if (!part.length || [part isEqual:@"."] || [part isEqual:@".."]) return nil;
  if (grant.length > 2 * 1024 * 1024) return nil;
  NSData *bytes = [grant dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(bytes.bytes, (CC_LONG)bytes.length, digest);
  NSMutableString *grantHash = [NSMutableString new];
  for (NSUInteger i = 0; i < sizeof(digest); i++) [grantHash appendFormat:@"%02x", digest[i]];
  // Bookmark refresh deliberately creates a different scope; one fresh choice
  // may be required. No cross-root fallback after a canonical identity mismatch.
  return [@[@"folder-grant-v1", mediaId, root, entry, path.precomposedStringWithCanonicalMapping,
      grantHash, size.stringValue, revision] componentsJoinedByString:@"\n"];
}
