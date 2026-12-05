#pragma once

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Disk-as-single-source-of-truth placeholder & sidecar .orvexpart/.resume store.
@interface OrvexDiskTruthStore : NSObject

+ (NSString *)managedDownloadsDirectoryPath;
+ (NSString *)metadataRootDirectoryPath;
+ (NSString *)tasksManifestPath;
+ (NSString *)resumeFilePathForTaskId:(NSString *)taskId;
+ (NSString *)partPathForFinalPath:(NSString *)finalPath;

+ (BOOL)ensureDirectoriesExist:(NSError * _Nullable * _Nullable)outError;

// Atomically creates an empty O_EXCL file placeholder on disk, disambiguating APFS name collisions.
+ (nullable NSString *)reserveUniqueFilePlaceholderInDirectory:(NSString *)directoryPath
                                                  preferredName:(NSString *)preferredName
                                                       outError:(NSError * _Nullable * _Nullable)outError;

// Atomically creates an empty directory placeholder via mkdir(O_EXCL semantics), disambiguating collisions.
+ (nullable NSString *)reserveUniqueDirectoryPlaceholderInDirectory:(NSString *)directoryPath
                                                       preferredName:(NSString *)preferredName
                                                            outError:(NSError * _Nullable * _Nullable)outError;

+ (void)cleanupForCompletionAtFinalPath:(NSString *)finalPath
                                 taskId:(NSString *)taskId
                         preserveResume:(BOOL)preserveResume;

+ (NSString *)resolveManagedPath:(NSString *)storedOrLegacyPath;
+ (NSString *)relativizeManagedPath:(NSString *)absolutePath;

+ (void)cleanupForRemovalAtFinalPath:(NSString * _Nullable)finalPath
                              taskId:(NSString *)taskId
                deleteCompletedFiles:(BOOL)deleteCompletedFiles
                       taskCompleted:(BOOL)taskCompleted;

+ (void)cleanupForRemovalAtFinalPath:(NSString * _Nullable)finalPath
                              taskId:(NSString *)taskId
                 deleteCompletedFiles:(BOOL)deleteCompletedFiles;

@end

NS_ASSUME_NONNULL_END
