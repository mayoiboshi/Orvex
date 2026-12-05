#pragma once
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>

// Internal immutable copies only. Callers commit only after confirmed selection.
// A process-wide recursive monitor serializes read/replace/cleanup transactions.
static NSObject *OrvexSubtitleMemoryLock(void) {
  static NSObject *lock; static dispatch_once_t once;
  dispatch_once(&once, ^{ lock = [NSObject new]; }); return lock;
}
static void OrvexSubtitleMemoryError(NSError **error, NSString *message) {
  if (error) *error = [NSError errorWithDomain:@"OrvexSubtitleMemory" code:1
                                    userInfo:@{NSLocalizedDescriptionKey:message}];
}
static NSString *OrvexSubtitleMemoryHash(NSString *key) {
  if (![key isKindOfClass:NSString.class] || !key.length || key.length > 16384) return nil;
  NSData *data = [key dataUsingEncoding:NSUTF8StringEncoding];
  if (!data) return nil;
  unsigned char digest[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
  NSMutableString *result = [NSMutableString new];
  for (NSUInteger i=0;i<sizeof(digest);i++) [result appendFormat:@"%02x", digest[i]];
  return result;
}
static NSURL *OrvexSubtitleMemoryRoot(BOOL create, NSError **error) {
  NSFileManager *fm = NSFileManager.defaultManager;
  NSURL *root = [fm URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask
                 appropriateForURL:nil create:create error:error];
  if (!root) return nil;
  // Trust only the system-provided base alias (/var -> /private/var on iOS).
  // Appended app-owned components must still be real directories, not links.
  root = root.URLByResolvingSymlinksInPath.URLByStandardizingPath;
  for (NSString *part in @[@"Orvex", @"SubtitleMemory"]) {
    root = [root URLByAppendingPathComponent:part isDirectory:YES];
    NSDictionary *a = [fm attributesOfItemAtPath:root.path error:nil];
    if (!a && create) {
      if (![fm createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:error]) return nil;
      a = [fm attributesOfItemAtPath:root.path error:error];
    }
    if (![a[NSFileType] isEqual:NSFileTypeDirectory] ||
        ![root.URLByResolvingSymlinksInPath.path isEqual:root.URLByStandardizingPath.path]) {
      OrvexSubtitleMemoryError(error, @"字幕记忆目录不可用或包含符号链接"); return nil;
    }
  }
  return root;
}
static BOOL OrvexSubtitleMemoryFileName(NSString *name) {
  if (![name isKindOfClass:NSString.class] || name.length > 45) return NO;
  NSString *stem = name.stringByDeletingPathExtension, *ext = name.pathExtension;
  return stem.length == 36 && [[NSUUID alloc] initWithUUIDString:stem] != nil &&
      [@[@"ass", @"ssa", @"srt", @"vtt"] containsObject:ext] &&
      [name isEqual:name.lastPathComponent];
}
// Normalize only the OS-supplied Application Support prefix. Never resolve an
// arbitrary caller path into acceptance: all suffix components remain checked.
static NSURL *OrvexSubtitleMemoryCanonicalAppURL(NSURL *url) {
  if (!url.isFileURL) return nil;
  NSURL *base = [NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory
      inDomain:NSUserDomainMask appropriateForURL:nil create:NO error:nil];
  if (!base) return nil;
  NSURL *canonical = base.URLByResolvingSymlinksInPath.URLByStandardizingPath;
  NSString *suffix = nil;
  for (NSString *prefix in @[base.path, canonical.path]) {
    NSString *boundary = [prefix stringByAppendingString:@"/"];
    if ([url.path hasPrefix:boundary]) { suffix = [url.path substringFromIndex:boundary.length]; break; }
  }
  if (!suffix.length) return nil;
  for (NSString *part in [suffix componentsSeparatedByString:@"/"])
    if (!part.length || [part isEqual:@"."] || [part isEqual:@".."]) return nil;
  NSURL *result = [canonical URLByAppendingPathComponent:suffix];
  if (![result.URLByResolvingSymlinksInPath.path isEqual:result.URLByStandardizingPath.path]) return nil;
  return result;
}
static BOOL OrvexSubtitleMemoryRegularFile(NSURL *url, unsigned long long limit) {
  url = OrvexSubtitleMemoryCanonicalAppURL(url);
  if (!url) return NO;
  NSDictionary *a = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil];
  unsigned long long size = [a[NSFileSize] unsignedLongLongValue];
  return [a[NSFileType] isEqual:NSFileTypeRegular] && size > 0 && size <= limit;
}
static NSURL *OrvexSubtitleMemoryFileURL(NSDictionary *record) {
  @synchronized(OrvexSubtitleMemoryLock()) {
    if (![record isKindOfClass:NSDictionary.class] || ![record[@"kind"] isEqual:@"file"] ||
        !OrvexSubtitleMemoryFileName(record[@"file"])) return nil;
    NSURL *root = OrvexSubtitleMemoryRoot(NO, nil);
    if (!root) return nil;
    NSURL *url = [root URLByAppendingPathComponent:record[@"file"] isDirectory:NO];
    return OrvexSubtitleMemoryRegularFile(url, 32ULL*1024*1024) ? url : nil;
  }
}
static BOOL OrvexSubtitleMemoryRecordValid(NSDictionary *record) {
  if (![record isKindOfClass:NSDictionary.class]) return NO;
  NSString *kind = record[@"kind"];
  if (![@[@"off", @"embedded", @"file", @"default"] containsObject:kind ?: @""]) return NO;
  if ([kind isEqual:@"file"] && (!OrvexSubtitleMemoryFileName(record[@"file"]) ||
      ![record[@"name"] isKindOfClass:NSString.class] || [record[@"name"] length] > 1024 ||
      ![record[@"route"] isKindOfClass:NSString.class] || [record[@"route"] length] > 64)) return NO;
  return [NSPropertyListSerialization propertyList:record isValidForFormat:NSPropertyListBinaryFormat_v1_0];
}
static NSDictionary *OrvexSubtitleMemoryRead(NSString *key) {
  @synchronized(OrvexSubtitleMemoryLock()) {
    NSString *hash = OrvexSubtitleMemoryHash(key); NSURL *root = OrvexSubtitleMemoryRoot(NO, nil);
    if (!hash || !root) return nil;
    NSURL *url = [root URLByAppendingPathComponent:[hash stringByAppendingString:@".plist"]];
    if (!OrvexSubtitleMemoryRegularFile(url, 64*1024)) return nil;
    NSData *data = [NSData dataWithContentsOfURL:url];
    NSDictionary *record = data ? [NSPropertyListSerialization propertyListWithData:data
        options:NSPropertyListImmutable format:nil error:nil] : nil;
    return OrvexSubtitleMemoryRecordValid(record) ? record : nil;
  }
}
static BOOL OrvexSubtitleMemoryCommit(NSString *key, NSDictionary *record, BOOL newFile, NSError **error) {
  @synchronized(OrvexSubtitleMemoryLock()) {
    if (error) *error = nil;
    NSString *hash = OrvexSubtitleMemoryHash(key);
    if (!hash || !OrvexSubtitleMemoryRecordValid(record)) {
      OrvexSubtitleMemoryError(error, @"字幕记忆记录无效"); return NO;
    }
    NSDictionary *old = OrvexSubtitleMemoryRead(key);
    if ([record[@"kind"] isEqual:@"file"] &&
        (!OrvexSubtitleMemoryFileURL(record) || (!newFile && ![old[@"file"] isEqual:record[@"file"]]))) {
      OrvexSubtitleMemoryError(error, @"字幕记忆文件未归本记录管理"); return NO;
    }
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:record
        format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    if (!data || data.length > 64*1024) { OrvexSubtitleMemoryError(error, @"字幕记忆记录过大"); return NO; }
    NSURL *root = OrvexSubtitleMemoryRoot(YES, error); if (!root) return NO;
    NSURL *url = [root URLByAppendingPathComponent:[hash stringByAppendingString:@".plist"]];
    NSDictionary *existing = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil];
    if (existing && ![existing[NSFileType] isEqual:NSFileTypeRegular]) {
      OrvexSubtitleMemoryError(error, @"字幕记忆记录路径无效"); return NO;
    }
    if (![data writeToURL:url options:NSDataWritingAtomic error:error]) return NO;
    // Delete only the previous validated internal UUID copy, after publication.
    if (![old[@"file"] isEqual:record[@"file"]]) {
      NSURL *previous = OrvexSubtitleMemoryFileURL(old);
      if (previous) [NSFileManager.defaultManager removeItemAtURL:previous error:nil];
    }
    return YES;
  }
}
static BOOL OrvexSubtitleMemoryWrite(NSString *key, NSDictionary *record, NSError **error) {
  return OrvexSubtitleMemoryCommit(key, record, NO, error);
}
static NSDictionary *OrvexSubtitleMemoryStoreFile(NSString *key, NSURL *source,
    NSString *name, NSString *route, NSError **error) {
  @synchronized(OrvexSubtitleMemoryLock()) {
    if (error) *error = nil;
    source = OrvexSubtitleMemoryCanonicalAppURL(source);
    NSString *ext = source.pathExtension.lowercaseString;
    if (!OrvexSubtitleMemoryHash(key) || !OrvexSubtitleMemoryRegularFile(source, 32ULL*1024*1024) ||
        ![@[@"ass", @"ssa", @"srt", @"vtt"] containsObject:ext ?: @""] ||
        ![name isKindOfClass:NSString.class] || ![route isKindOfClass:NSString.class]) {
      OrvexSubtitleMemoryError(error, @"字幕副本不可读、格式无效或超过32MiB"); return nil;
    }
    NSURL *root = OrvexSubtitleMemoryRoot(YES, error); if (!root) return nil;
    NSString *file = [NSUUID.UUID.UUIDString.lowercaseString stringByAppendingPathExtension:ext];
    NSURL *destination = [root URLByAppendingPathComponent:file];
    NSFileManager *fm = NSFileManager.defaultManager;
    // Source is the caller's already-coordinated immutable session copy, not a provider URL.
    if (![fm linkItemAtURL:source toURL:destination error:nil] &&
        ![fm copyItemAtURL:source toURL:destination error:error]) {
      // A failed copy can leave a partial destination, but never publish its record.
      [fm removeItemAtURL:destination error:nil]; return nil;
    }
    NSDictionary *record = @{@"kind":@"file", @"file":file, @"name":name.lastPathComponent, @"route":route};
    if (!OrvexSubtitleMemoryRegularFile(destination, 32ULL*1024*1024) ||
        !OrvexSubtitleMemoryCommit(key, record, YES, error)) {
      [fm removeItemAtURL:destination error:nil];
      if (error && !*error) OrvexSubtitleMemoryError(error, @"字幕记忆保存失败");
      return nil;
    }
    return record;
  }
}

static NSInteger OrvexSubtitleMemoryClearRoute(NSString *route) {
  if (![route isKindOfClass:NSString.class] || !route.length) return 0;
  @synchronized(OrvexSubtitleMemoryLock()) {
    NSURL *root = OrvexSubtitleMemoryRoot(NO, nil);
    if (!root) return 0;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray<NSURL *> *entries = [fm contentsOfDirectoryAtURL:root
                                  includingPropertiesForKeys:@[NSURLIsRegularFileKey]
                                                     options:NSDirectoryEnumerationSkipsHiddenFiles
                                                       error:nil];
    NSInteger cleared = 0;
    for (NSURL *entry in entries ?: @[]) {
      if (![entry.pathExtension.lowercaseString isEqualToString:@"plist"]) continue;
      if (!OrvexSubtitleMemoryRegularFile(entry, 64 * 1024)) continue;
      NSData *data = [NSData dataWithContentsOfURL:entry];
      NSDictionary *record = data ? [NSPropertyListSerialization propertyListWithData:data
          options:NSPropertyListImmutable format:nil error:nil] : nil;
      if (!OrvexSubtitleMemoryRecordValid(record)) continue;
      if ([record[@"kind"] isEqual:@"file"] && [record[@"route"] isEqual:route]) {
        NSURL *copyURL = OrvexSubtitleMemoryFileURL(record);
        if (copyURL) [fm removeItemAtURL:copyURL error:nil];
        if ([fm removeItemAtURL:entry error:nil]) cleared++;
      }
    }
    return cleared;
  }
}

static NSDictionary<NSString *, NSNumber *> *OrvexSubtitleMemoryRouteStats(NSString *route) {
  if (![route isKindOfClass:NSString.class] || !route.length) return @{@"count":@0, @"bytes":@0};
  @synchronized(OrvexSubtitleMemoryLock()) {
    NSURL *root = OrvexSubtitleMemoryRoot(NO, nil);
    if (!root) return @{@"count":@0, @"bytes":@0};
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray<NSURL *> *entries = [fm contentsOfDirectoryAtURL:root
                                  includingPropertiesForKeys:@[NSURLIsRegularFileKey]
                                                     options:NSDirectoryEnumerationSkipsHiddenFiles
                                                       error:nil];
    NSInteger count = 0;
    unsigned long long totalBytes = 0;
    for (NSURL *entry in entries ?: @[]) {
      if (![entry.pathExtension.lowercaseString isEqualToString:@"plist"]) continue;
      if (!OrvexSubtitleMemoryRegularFile(entry, 64 * 1024)) continue;
      NSData *data = [NSData dataWithContentsOfURL:entry];
      NSDictionary *record = data ? [NSPropertyListSerialization propertyListWithData:data
          options:NSPropertyListImmutable format:nil error:nil] : nil;
      if (!OrvexSubtitleMemoryRecordValid(record)) continue;
      if ([record[@"kind"] isEqual:@"file"] && [record[@"route"] isEqual:route]) {
        count++;
        NSURL *copyURL = OrvexSubtitleMemoryFileURL(record);
        if (copyURL) {
          NSDictionary *attrs = [fm attributesOfItemAtPath:copyURL.path error:nil];
          totalBytes += [attrs[NSFileSize] unsignedLongLongValue];
        }
        NSDictionary *metaAttrs = [fm attributesOfItemAtPath:entry.path error:nil];
        totalBytes += [metaAttrs[NSFileSize] unsignedLongLongValue];
      }
    }
    return @{@"count":@(count), @"bytes":@(totalBytes)};
  }
}
