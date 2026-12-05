#import "OrvexDiskTruthStore.h"
#import "OrvexDownloadTypes.h"
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

@implementation OrvexDiskTruthStore

+ (NSString *)managedDownloadsDirectoryPath
{
  NSURL *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
  return [docs.path stringByAppendingPathComponent:@"OrvexDownloads"];
}

+ (NSString *)metadataRootDirectoryPath
{
  NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
  return [support.path stringByAppendingPathComponent:@"OrvexDownloads"];
}

+ (NSString *)tasksManifestPath
{
  return [[self metadataRootDirectoryPath] stringByAppendingPathComponent:@"tasks.json"];
}

+ (NSString *)resumeFilePathForTaskId:(NSString *)taskId
{
  NSString *safeId = OrvexSanitizeDownloadFilename(taskId);
  return [[[self metadataRootDirectoryPath] stringByAppendingPathComponent:@"resume"]
      stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.resume", safeId]];
}

+ (NSString *)partPathForFinalPath:(NSString *)finalPath
{
  return [finalPath stringByAppendingString:@".orvexpart"];
}

+ (BOOL)ensureDirectoriesExist:(NSError * _Nullable * _Nullable)outError
{
  NSFileManager *fm = NSFileManager.defaultManager;
  NSString *downloads = [self managedDownloadsDirectoryPath];
  if (![fm createDirectoryAtPath:downloads withIntermediateDirectories:YES attributes:nil error:outError]) {
    return NO;
  }
  NSString *resumeDir = [[self metadataRootDirectoryPath] stringByAppendingPathComponent:@"resume"];
  if (![fm createDirectoryAtPath:resumeDir withIntermediateDirectories:YES attributes:nil error:outError]) {
    return NO;
  }
  return YES;
}

+ (nullable NSString *)reserveUniqueFilePlaceholderInDirectory:(NSString *)directoryPath
                                                  preferredName:(NSString *)preferredName
                                                       outError:(NSError * _Nullable * _Nullable)outError
{
  if (![self ensureDirectoriesExist:outError]) return nil;
  NSString *sanitized = OrvexSanitizeDownloadFilename(preferredName);
  NSString *ext = sanitized.pathExtension;
  NSString *stem = ext.length > 0 ? [sanitized stringByDeletingPathExtension] : sanitized;

  for (NSInteger attempt = 0; attempt < 500; attempt++) {
    NSString *candidateName = sanitized;
    if (attempt > 0) {
      candidateName = ext.length > 0
          ? [NSString stringWithFormat:@"%@ (%ld).%@", stem, (long)attempt, ext]
          : [NSString stringWithFormat:@"%@ (%ld)", stem, (long)attempt];
    }
    NSString *candidatePath = [directoryPath stringByAppendingPathComponent:candidateName];
    NSString *partPath = [self partPathForFinalPath:candidatePath];
    // Never reuse a path whose part file is actively present from another incomplete task.
    if ([NSFileManager.defaultManager fileExistsAtPath:partPath]) continue;

    int fd = open(candidatePath.fileSystemRepresentation, O_CREAT | O_EXCL | O_WRONLY, 0644);
    if (fd >= 0) {
      close(fd);
      return candidatePath;
    }
    if (errno != EEXIST) {
      if (outError) {
        *outError = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno
                                    userInfo:@{NSLocalizedDescriptionKey: @"无法在下载目录创建文件占位"}];
      }
      return nil;
    }
  }
  if (outError) {
    *outError = [NSError errorWithDomain:@"OrvexDownloads" code:1
                                userInfo:@{NSLocalizedDescriptionKey: @"同名下载文件过多，无法分配新文件名"}];
  }
  return nil;
}

+ (nullable NSString *)reserveUniqueDirectoryPlaceholderInDirectory:(NSString *)directoryPath
                                                       preferredName:(NSString *)preferredName
                                                            outError:(NSError * _Nullable * _Nullable)outError
{
  if (![self ensureDirectoriesExist:outError]) return nil;
  NSString *sanitized = OrvexSanitizeDownloadFilename(preferredName);

  for (NSInteger attempt = 0; attempt < 500; attempt++) {
    NSString *candidateName = attempt == 0
        ? sanitized
        : [NSString stringWithFormat:@"%@ (%ld)", sanitized, (long)attempt];
    NSString *candidatePath = [directoryPath stringByAppendingPathComponent:candidateName];
    if (mkdir(candidatePath.fileSystemRepresentation, 0755) == 0) {
      return candidatePath;
    }
    if (errno != EEXIST) {
      if (outError) {
        *outError = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno
                                    userInfo:@{NSLocalizedDescriptionKey: @"无法在下载目录创建文件夹占位"}];
      }
      return nil;
    }
  }
  if (outError) {
    *outError = [NSError errorWithDomain:@"OrvexDownloads" code:2
                                userInfo:@{NSLocalizedDescriptionKey: @"同名下载目录过多，无法分配新目录"}];
  }
  return nil;
}

+ (void)cleanupForCompletionAtFinalPath:(NSString *)finalPath
                                 taskId:(NSString *)taskId
                         preserveResume:(BOOL)preserveResume
{
  NSFileManager *fm = NSFileManager.defaultManager;
  if (finalPath.length > 0) {
    NSString *partPath = [self partPathForFinalPath:finalPath];
    [fm removeItemAtPath:partPath error:nil];
  }
  if (!preserveResume && taskId.length > 0) {
    [fm removeItemAtPath:[self resumeFilePathForTaskId:taskId] error:nil];
  }
}

+ (NSString *)relativizeManagedPath:(NSString *)absolutePath
{
  if (absolutePath.length == 0) return @"";
  NSString *root = [self managedDownloadsDirectoryPath];
  NSString *prefix = [root hasSuffix:@"/"] ? root : [root stringByAppendingString:@"/"];
  if ([absolutePath hasPrefix:prefix]) {
    return [absolutePath substringFromIndex:prefix.length];
  }
  NSRange marker = [absolutePath rangeOfString:@"/Documents/OrvexDownloads/"];
  if (marker.location != NSNotFound) {
    return [absolutePath substringFromIndex:(marker.location + marker.length)];
  }
  return absolutePath;
}

+ (NSString *)resolveManagedPath:(NSString *)storedOrLegacyPath
{
  if (storedOrLegacyPath.length == 0) return @"";
  if (![storedOrLegacyPath hasPrefix:@"/"]) {
    return [[self managedDownloadsDirectoryPath] stringByAppendingPathComponent:storedOrLegacyPath];
  }
  NSRange marker = [storedOrLegacyPath rangeOfString:@"/Documents/OrvexDownloads/"];
  if (marker.location != NSNotFound) {
    NSString *rel = [storedOrLegacyPath substringFromIndex:(marker.location + marker.length)];
    return [[self managedDownloadsDirectoryPath] stringByAppendingPathComponent:rel];
  }
  return storedOrLegacyPath;
}

+ (void)cleanupForRemovalAtFinalPath:(NSString * _Nullable)finalPath
                              taskId:(NSString *)taskId
                 deleteCompletedFiles:(BOOL)deleteCompletedFiles
{
  [self cleanupForRemovalAtFinalPath:finalPath
                              taskId:taskId
                deleteCompletedFiles:deleteCompletedFiles
                       taskCompleted:NO];
}

+ (void)cleanupForRemovalAtFinalPath:(NSString * _Nullable)finalPath
                              taskId:(NSString *)taskId
                deleteCompletedFiles:(BOOL)deleteCompletedFiles
                       taskCompleted:(BOOL)taskCompleted
{
  NSFileManager *fm = NSFileManager.defaultManager;
  if (taskId.length > 0) {
    [fm removeItemAtPath:[self resumeFilePathForTaskId:taskId] error:nil];
  }
  if (finalPath.length == 0) return;

  NSString *partPath = [self partPathForFinalPath:finalPath];
  BOOL hadPart = [fm fileExistsAtPath:partPath];
  [fm removeItemAtPath:partPath error:nil];

  BOOL isDir = NO;
  if ([fm fileExistsAtPath:finalPath isDirectory:&isDir]) {
    if (deleteCompletedFiles || (!taskCompleted && hadPart)) {
      [fm removeItemAtPath:finalPath error:nil];
    } else if (!isDir) {
      NSDictionary *attrs = [fm attributesOfItemAtPath:finalPath error:nil];
      unsigned long long size = [attrs[NSFileSize] unsignedLongLongValue];
      if (size == 0) [fm removeItemAtPath:finalPath error:nil];
    } else {
      NSArray<NSString *> *children = [fm contentsOfDirectoryAtPath:finalPath error:nil];
      if (children.count == 0) [fm removeItemAtPath:finalPath error:nil];
    }
  }
}

@end
