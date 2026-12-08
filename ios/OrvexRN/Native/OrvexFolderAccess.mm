#import "OrvexFolderAccess.h"
#import "OrvexNativeCommon.h"
#import <CommonCrypto/CommonDigest.h>
#import <React/UIView+React.h>
#import <Security/Security.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <algorithm>
#include <cstring>

@implementation OrvexFolderScope
- (instancetype)initWithURL:(NSURL *)url
{
  if (self = [super init]) {
    _rootURL = url;
    _accessing = [url startAccessingSecurityScopedResource];
  }
  return self;
}
- (void)dealloc
{
  if (_accessing) [_rootURL stopAccessingSecurityScopedResource];
}
@end

// Versioned file identity shared by single-file selections and fresh folder scans.
// Legacy folder entry identity is unchanged; never substitute a path/hash here.
NSString *OrvexCanonicalFileIdentity(NSURL *url)
{
  NSDictionary *values = [url resourceValuesForKeys:@[NSURLDocumentIdentifierKey, NSURLVolumeUUIDStringKey] error:nil];
  NSNumber *document = values[NSURLDocumentIdentifierKey];
  NSString *volume = values[NSURLVolumeUUIDStringKey];
  if (![document isKindOfClass:NSNumber.class] || ![volume isKindOfClass:NSString.class] || volume.length == 0) return nil;
  return [NSString stringWithFormat:@"v1:document:%@:%@", volume, document.stringValue];
}
NSError *OrvexFileReferenceError(NSInteger code)
{
  return [NSError errorWithDomain:@"OrvexFileReference" code:code
      userInfo:@{NSLocalizedDescriptionKey:@"文件引用不可用，请重新授权原文件"}];
}
NSDictionary *OrvexInspectFileURL(NSURL *url, NSString *expectedIdentity, BOOL createBookmark, NSError **error)
{
  __block NSMutableDictionary *result = nil;
  __block NSError *validationError = nil;
  NSError *coordinationError = nil;
  NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
  [coordinator coordinateReadingItemAtURL:url
      options:NSFileCoordinatorReadingWithoutChanges | NSFileCoordinatorReadingImmediatelyAvailableMetadataOnly
      error:&coordinationError byAccessor:^(NSURL *readURL) {
    // A coordinated provider remap is not proof about the URL VLC will open.
    if(![readURL.URLByStandardizingPath isEqual:url.URLByStandardizingPath]) {
      validationError=OrvexFileReferenceError(5); return;
    }
    NSDictionary *values = [readURL resourceValuesForKeys:@[NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey] error:nil];
    if (![values[NSURLIsRegularFileKey] isEqual:@YES] || ![values[NSURLIsSymbolicLinkKey] isEqual:@NO] ||
        !OrvexIsVideoImportCandidate(readURL)) { validationError=OrvexFileReferenceError(3); return; }
    NSString *identity = OrvexCanonicalFileIdentity(readURL);
    if (expectedIdentity.length > 0 && ![identity isEqualToString:expectedIdentity]) {
      validationError=OrvexFileReferenceError(4); return;
    }
    result=[@{@"name":readURL.lastPathComponent ?: @"Video"} mutableCopy];
    if(identity) result[@"canonicalIdentity"]=identity;
    if(createBookmark) {
      NSData *bookmark=[url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark includingResourceValuesForKeys:nil relativeToURL:nil error:nil];
      if(!bookmark) { result=nil; validationError=OrvexFileReferenceError(1); return; }
      result[@"grant"]=[bookmark base64EncodedStringWithOptions:0];
    }
  }];
  if(coordinationError) result=nil;
  if(!result && error) *error=validationError ?: OrvexFileReferenceError(coordinationError ? 5 : 3);
  return result;
}
NSURL *OrvexURLForFileGrant(NSString *grant, NSString *expectedIdentity, BOOL allowRefresh,
                                  OrvexFolderScope **scopeOut, NSDictionary **inspectionOut, NSError **error)
{
  NSData *bookmark = grant.length <= 2 * 1024 * 1024 ? [[NSData alloc] initWithBase64EncodedString:grant options:0] : nil;
  BOOL stale=NO;
  NSURL *url=bookmark ? [NSURL URLByResolvingBookmarkData:bookmark options:NSURLBookmarkResolutionWithoutUI relativeToURL:nil bookmarkDataIsStale:&stale error:nil] : nil;
  if(!url || !url.isFileURL || (stale && !allowRefresh)) { if(error) *error=OrvexFileReferenceError(1); return nil; }
  OrvexFolderScope *scope=[[OrvexFolderScope alloc] initWithURL:url];
  if(!scope.accessing) { if(error) *error=OrvexFileReferenceError(2); return nil; }
  NSDictionary *inspection=OrvexInspectFileURL(url,expectedIdentity,stale,error);
  if(!inspection) return nil;
  NSMutableDictionary *result=[inspection mutableCopy];
  if(!stale) result[@"grant"]=grant;
  if(scopeOut) *scopeOut=scope;
  if(inspectionOut) *inspectionOut=result;
  return url;
}

NSURL *OrvexURLForFolderPath(NSString *grant, NSString *relativePath, OrvexFolderScope **scopeOut, NSError **error)
{
  if (grant.length == 0 || relativePath.length == 0 || relativePath.length > 4096 ||
      [relativePath hasPrefix:@"/"] || [relativePath containsString:@"\\"] ||
      [relativePath rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"无效的文件夹相对路径"}];
    return nil;
  }
  NSArray<NSString *> *parts = [relativePath componentsSeparatedByString:@"/"];
  for (NSString *part in parts) {
    if (part.length == 0 || [part isEqualToString:@"."] || [part isEqualToString:@".."] ) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"文件夹路径包含无效部分"}];
      return nil;
    }
  }
  NSData *bookmark = [[NSData alloc] initWithBase64EncodedString:grant options:0];
  if (bookmark == nil) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"文件夹书签无效"}];
    return nil;
  }
  BOOL stale = NO;
  NSURL *root = [NSURL URLByResolvingBookmarkData:bookmark options:NSURLBookmarkResolutionWithoutUI
                                   relativeToURL:nil bookmarkDataIsStale:&stale error:error];
  if (root == nil) return nil;
  OrvexFolderScope *scope = [[OrvexFolderScope alloc] initWithURL:root];
  NSString *containerPath = [[NSHomeDirectory() stringByResolvingSymlinksInPath] stringByStandardizingPath];
  NSString *rootPath = root.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  BOOL isAppContainer = rootPath.length > containerPath.length &&
      [rootPath hasPrefix:[containerPath stringByAppendingString:@"/"]];
  if (!scope.accessing && !isAppContainer) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"文件夹授权已失效"}];
    return nil;
  }
  NSNumber *rootIsLink = nil;
  NSError *resourceError = nil;
  if (![root getResourceValue:&rootIsLink forKey:NSURLIsSymbolicLinkKey error:&resourceError] || rootIsLink == nil) {
    if (error != nil) *error = resourceError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取根目录符号链接元数据"}];
    return nil;
  }
  if (rootIsLink.boolValue) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"根目录是符号链接"}];
    return nil;
  }
  NSNumber *isDirectory = nil;
  resourceError = nil;
  if (![root getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&resourceError] || isDirectory == nil) {
    if (error != nil) *error = resourceError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取根目录类型元数据"}];
    return nil;
  }
  if (!isDirectory.boolValue) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"授权目标不是目录"}];
    return nil;
  }
  NSURL *target = root;
  for (NSString *part in parts) {
    target = [target URLByAppendingPathComponent:part isDirectory:NO];
    NSNumber *isLink = nil;
    resourceError = nil;
    if (![target getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&resourceError] || isLink == nil) {
      if (error != nil) *error = resourceError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取路径组件符号链接元数据"}];
      return nil;
    }
    if (isLink.boolValue) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"路径包含符号链接"}];
      return nil;
    }
  }
  NSString *targetPath = target.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  if (rootPath.length == 0 || targetPath.length == 0 ||
      ![targetPath hasPrefix:[rootPath stringByAppendingString:@"/"]] ||
      ![[NSFileManager defaultManager] isReadableFileAtPath:targetPath]) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"文件夹文件不可读取或已移除"}];
    return nil;
  }
  if (scopeOut != NULL) *scopeOut = scope;
  return target;
}

// Both consumers use the same fail-closed alternate-source policy. A folder
// locator may replace a failed file grant only with a known matching identity.
NSURL *OrvexURLForAuthorizedReference(NSString *fileGrant, NSString *identity,
    NSString *folderGrant, NSString *folderPath, OrvexFolderScope **scopeOut, NSError **error)
{
  if(fileGrant.length) {
    NSURL *file=OrvexURLForFileGrant(fileGrant,identity,NO,scopeOut,NULL,error);
    if(file) return file;
    if(!identity.length || !folderGrant.length || !folderPath.length) return nil;
  }
  if(!folderGrant.length) return nil;
  OrvexFolderScope *scope=nil;
  NSURL *folderFile=OrvexURLForFolderPath(folderGrant,folderPath,&scope,error);
  if(!folderFile || (identity.length && !OrvexInspectFileURL(folderFile,identity,NO,error))) return nil;
  if(scopeOut) *scopeOut=scope;
  if(error) *error=nil;
  return folderFile;
}

@implementation OrvexFolderAccessModule {
  dispatch_queue_t _folderQueue;
  NSMutableDictionary<NSString *, OrvexFolderScope *> *_scopes;
  UIDocumentPickerViewController *_picker;
  BOOL _pickingFileReference;
  RCTPromiseResolveBlock _pendingResolve;
  RCTPromiseRejectBlock _pendingReject;
}

RCT_EXPORT_MODULE(OrvexFolderAccess)

- (instancetype)init
{
  if (self = [super init]) {
    _folderQueue = dispatch_queue_create("dev.orvex.rn.folder-access", DISPATCH_QUEUE_SERIAL);
    _scopes = [NSMutableDictionary new];
  }
  return self;
}

- (void)invalidate
{
  if (_folderQueue != nil) {
    dispatch_async(_folderQueue, ^{
      [self->_scopes removeAllObjects];
    });
  }
  dispatch_async(dispatch_get_main_queue(), ^{
    self->_picker.delegate = nil;
    self->_picker = nil;
    self->_pendingResolve = nil;
    self->_pendingReject = nil;
  });
}

- (dispatch_queue_t)methodQueue { return _folderQueue; }
+ (BOOL)requiresMainQueueSetup { return NO; }

- (UIViewController *)topPresenter
{
  for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
    if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
    UIWindow *window = nil;
    for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
      if (candidate.isKeyWindow) { window = candidate; break; }
    }
    if (window == nil) window = ((UIWindowScene *)scene).windows.firstObject;
    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController != nil) controller = controller.presentedViewController;
    if ([controller isKindOfClass:UINavigationController.class]) {
      controller = ((UINavigationController *)controller).visibleViewController ?: controller;
    }
    if ([controller isKindOfClass:UITabBarController.class]) {
      controller = ((UITabBarController *)controller).selectedViewController ?: controller;
    }
    return controller;
  }
  return nil;
}

- (NSString *)identityForURL:(NSURL *)url
{
  NSArray<NSURLResourceKey> *keys = @[NSURLDocumentIdentifierKey, NSURLVolumeUUIDStringKey];
  NSDictionary<NSURLResourceKey, id> *values = [url resourceValuesForKeys:keys error:nil];
  id document = values[NSURLDocumentIdentifierKey];
  NSString *volume = [values[NSURLVolumeUUIDStringKey] isKindOfClass:NSString.class]
      ? values[NSURLVolumeUUIDStringKey] : nil;
  if (document == nil || volume.length == 0) return nil;
  return [NSString stringWithFormat:@"%@:%@", volume, [document description]];
}

- (NSString *)locationIdentityForURL:(NSURL *)url
{
  NSString *path = url.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  if (path.length == 0) return nil;
  NSString *containerPath = [[NSHomeDirectory() stringByResolvingSymlinksInPath] stringByStandardizingPath];
  NSString *identitySource = path;
  if (containerPath.length > 0 &&
      ([path isEqualToString:containerPath] || [path hasPrefix:[containerPath stringByAppendingString:@"/"]])) {
    NSString *relative = [path isEqualToString:containerPath]
        ? @""
        : [path substringFromIndex:containerPath.length + 1];
    identitySource = [@"app-container:" stringByAppendingString:relative];
  }
  NSData *data = [identitySource dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
  NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
  for (NSUInteger index = 0; index < CC_SHA256_DIGEST_LENGTH; index++) {
    [hex appendFormat:@"%02x", digest[index]];
  }
  return [NSString stringWithFormat:@"location:%@", hex];
}

- (NSDictionary *)selectionForURL:(NSURL *)url error:(NSError **)error
{
  BOOL accessing = [url startAccessingSecurityScopedResource];
  @try {
    NSString *containerPath = [[NSHomeDirectory() stringByResolvingSymlinksInPath] stringByStandardizingPath];
    NSString *urlPath = url.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
    BOOL isAppContainer = urlPath.length > containerPath.length &&
        [urlPath hasPrefix:[containerPath stringByAppendingString:@"/"]];
    if (!accessing && !isAppContainer) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"无法启动文件夹安全授权"}];
      return nil;
    }

    NSError *metadataError = nil;
    NSNumber *isDirectory = nil;
    if (![url getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&metadataError] || isDirectory == nil) {
      if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取文件夹类型元数据"}];
      return nil;
    }
    if (!isDirectory.boolValue) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"请选择文件夹"}];
      return nil;
    }
    NSNumber *isLink = nil;
    metadataError = nil;
    if (![url getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&metadataError] || isLink == nil) {
      if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取符号链接元数据"}];
      return nil;
    }
    if (isLink.boolValue) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"不能选择符号链接"}];
      return nil;
    }

    NSData *bookmark = [url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark
                       includingResourceValuesForKeys:nil relativeToURL:nil error:error];
    if (bookmark == nil) return nil;
    NSString *localizedName = nil;
    [url getResourceValue:&localizedName forKey:NSURLLocalizedNameKey error:nil];
    NSString *displayName = localizedName.length > 0 ? localizedName : (url.lastPathComponent ?: @"Videos");
    NSMutableDictionary *result = [@{
      @"name": displayName,
      @"grant": [bookmark base64EncodedStringWithOptions:0],
    } mutableCopy];
    NSString *identity = [self identityForURL:url] ?: [self locationIdentityForURL:url];
    if (identity != nil) result[@"identity"] = identity;
    return result;
  } @finally {
    if (accessing) [url stopAccessingSecurityScopedResource];
  }
}

RCT_EXPORT_METHOD(pickFolder:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_pendingResolve != nil) {
      reject(@"busy", @"目录选择器已打开", nil);
      return;
    }
    UIViewController *presenter = [self topPresenter];
    if (presenter == nil || presenter.presentedViewController != nil) {
      reject(@"no_window", @"无法打开目录选择器", nil);
      return;
    }
    self->_pickingFileReference = NO;
    self->_pendingResolve = [resolve copy];
    self->_pendingReject = [reject copy];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    self->_picker = picker;
    [presenter presentViewController:picker animated:YES completion:nil];
  });
}

RCT_EXPORT_METHOD(pickFileReference:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_main_queue(), ^{
    if(self->_pendingResolve) { reject(@"busy", @"文件选择器已打开", nil); return; }
    UIViewController *presenter=[self topPresenter];
    if(!presenter || presenter.presentedViewController) { reject(@"no_window", @"无法打开文件选择器", nil); return; }
    self->_pickingFileReference=YES;
    self->_pendingResolve=[resolve copy]; self->_pendingReject=[reject copy];
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc] initForOpeningContentTypes:OrvexVideoPickerTypes() asCopy:NO];
    picker.delegate=self; picker.allowsMultipleSelection=NO; self->_picker=picker;
    [presenter presentViewController:picker animated:YES completion:nil];
  });
}

RCT_EXPORT_METHOD(inspectFileReference:(NSString *)grant expectedIdentity:(NSString *)expectedIdentity
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  __attribute__((objc_precise_lifetime)) OrvexFolderScope *scope=nil; NSDictionary *inspection=nil; NSError *error=nil;
  NSURL *url=OrvexURLForFileGrant(grant,expectedIdentity,YES,&scope,&inspection,&error);
  if(url) resolve(inspection);
  else reject(error.code==4 ? @"identity_changed" : @"reference_unavailable", @"文件引用不可用，请重新授权原文件", nil);
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller
{
  if (controller != _picker) return;
  RCTPromiseResolveBlock resolve = _pendingResolve;
  _pendingResolve = nil;
  _pendingReject = nil;
  _picker = nil;
  if (resolve != nil) resolve(nil);
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls
{
  if (controller != _picker) return;
  RCTPromiseResolveBlock resolve = _pendingResolve;
  RCTPromiseRejectBlock reject = _pendingReject;
  _pendingResolve = nil;
  _pendingReject = nil;
  _picker = nil;
  NSURL *url = urls.firstObject;
  if (url == nil) { if (resolve != nil) resolve(nil); return; }
  BOOL fileReference=_pickingFileReference;
  if(fileReference) {
    dispatch_async(_folderQueue, ^{
      __attribute__((objc_precise_lifetime)) OrvexFolderScope *scope=[[OrvexFolderScope alloc] initWithURL:url];
      NSError *error=nil;
      NSDictionary *selection=scope.accessing ? OrvexInspectFileURL(url,@"",YES,&error) : nil;
      if(selection) { if(resolve) resolve(selection); }
      else if(reject) reject(@"reference_unavailable", @"无法保存所选视频授权", nil);
    });
    return;
  }
  __weak __typeof__(self) weakSelf = self;
  dispatch_async(_folderQueue, ^{
    __strong __typeof__(weakSelf) strongSelf = weakSelf;
    if (strongSelf == nil) {
      if (reject != nil) reject(@"invalidated", @"目录模块已释放", nil);
      return;
    }
    NSError *error = nil;
    NSDictionary *selection = [strongSelf selectionForURL:url error:&error];
    if (selection != nil) { if (resolve != nil) resolve(selection); }
    else if (reject != nil) reject(@"folder_bookmark", error.localizedDescription ?: @"无法保存文件夹授权", error);
  });
}

- (NSURL *)resolveFolderPath:(NSString *)path scope:(OrvexFolderScope *)scope error:(NSError **)error
{
  if (path.length > 4096 || [path hasPrefix:@"/"] || [path containsString:@"\\"] ||
      [path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"无效的目录相对路径"}];
    return nil;
  }
  if (path.length > 0) {
    NSArray<NSString *> *parts = [path componentsSeparatedByString:@"/"];
    for (NSString *part in parts) {
      if (part.length == 0 || [part isEqualToString:@"."] || [part isEqualToString:@".."] ) {
        if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"无效的目录相对路径"}];
        return nil;
      }
    }
  }
  NSURL *target = path.length == 0 ? scope.rootURL : [scope.rootURL URLByAppendingPathComponent:path isDirectory:NO];
  NSURL *component = scope.rootURL;
  for (NSString *part in [path componentsSeparatedByString:@"/"]) {
    if (part.length == 0) continue;
    component = [component URLByAppendingPathComponent:part isDirectory:NO];
    NSNumber *isLink = nil;
    NSError *metadataError = nil;
    if (![component getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&metadataError] || isLink == nil) {
      if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取子项符号链接元数据"}];
      return nil;
    }
    if (isLink.boolValue) {
      if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"目录包含符号链接，已拒绝访问"}];
      return nil;
    }
  }
  NSString *rootPath = scope.rootURL.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  NSString *targetPath = target.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  if (rootPath.length == 0 || targetPath.length == 0 ||
      !([targetPath isEqualToString:rootPath] || [targetPath hasPrefix:[rootPath stringByAppendingString:@"/"]])) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"文件超出授权目录"}];
    return nil;
  }
  return target;
}

- (NSDictionary *)scopeForGrant:(NSString *)grant error:(NSError **)error
{
  NSData *data = [[NSData alloc] initWithBase64EncodedString:grant options:0];
  if (data == nil) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:@"目录书签无效，请重新授权"}];
    return nil;
  }
  BOOL stale = NO;
  NSError *resolveError = nil;
  NSURL *root = [NSURL URLByResolvingBookmarkData:data options:NSURLBookmarkResolutionWithoutUI
                  relativeToURL:nil bookmarkDataIsStale:&stale error:&resolveError];
  if (root == nil) {
    if (error != nil) {
      BOOL notFound = [resolveError.domain isEqualToString:NSCocoaErrorDomain] &&
          (resolveError.code == NSFileNoSuchFileError || resolveError.code == NSFileReadNoSuchFileError);
      *error = notFound
          ? [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"原文件夹不存在或已被移动，请重新授权或移除"}]
          : resolveError;
    }
    return nil;
  }
  OrvexFolderScope *scope = [[OrvexFolderScope alloc] initWithURL:root];
  NSString *containerPath = [[NSHomeDirectory() stringByResolvingSymlinksInPath] stringByStandardizingPath];
  NSString *rootPath = root.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
  BOOL isAppContainer = rootPath.length > containerPath.length &&
      [rootPath hasPrefix:[containerPath stringByAppendingString:@"/"]];
  if (!scope.accessing && !isAppContainer) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"文件夹授权已失效，请重新授权"}];
    return nil;
  }
  NSError *metadataError = nil;
  NSNumber *rootIsLink = nil;
  if (![root getResourceValue:&rootIsLink forKey:NSURLIsSymbolicLinkKey error:&metadataError] || rootIsLink == nil) {
    if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取符号链接元数据"}];
    return nil;
  }
  if (rootIsLink.boolValue) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"目录授权指向符号链接"}];
    return nil;
  }
  NSNumber *directory = nil;
  metadataError = nil;
  if (![root getResourceValue:&directory forKey:NSURLIsDirectoryKey error:&metadataError] || directory == nil) {
    if (error != nil) *error = metadataError ?: [NSError errorWithDomain:@"OrvexFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:@"无法读取文件夹类型元数据"}];
    return nil;
  }
  if (!directory.boolValue) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:@"授权目标不是文件夹"}];
    return nil;
  }
  if (![[NSFileManager defaultManager] isReadableFileAtPath:root.path]) {
    if (error != nil) *error = [NSError errorWithDomain:@"OrvexFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:@"目录无法读取，请重新授权"}];
    return nil;
  }
  NSMutableDictionary *result = [@{@"scope": scope, @"isAppContainer": @(isAppContainer)} mutableCopy];
  if (stale) {
    NSData *fresh = [root bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark includingResourceValuesForKeys:nil relativeToURL:nil error:nil];
    if (fresh != nil) result[@"grant"] = [fresh base64EncodedStringWithOptions:0];
  }
  NSString *identity = [self identityForURL:root] ?: [self locationIdentityForURL:root];
  if (identity != nil) result[@"identity"] = identity;
  return result;
}

RCT_EXPORT_METHOD(acquireFolder:(NSString *)grant resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  NSError *error = nil;
  NSDictionary *result = [self scopeForGrant:grant error:&error];
  if (result == nil) { reject(@"folder_access", error.localizedDescription ?: @"目录无法访问", error); return; }
  NSString *handle = NSUUID.UUID.UUIDString.lowercaseString;
  _scopes[handle] = result[@"scope"];
  NSMutableDictionary *reply = [@{@"handle": handle} mutableCopy];
  if (result[@"grant"] != nil) reply[@"grant"] = result[@"grant"];
  if (result[@"identity"] != nil) reply[@"identity"] = result[@"identity"];
  if (result[@"isAppContainer"] != nil) reply[@"isAppContainer"] = result[@"isAppContainer"];
  resolve(reply);
}

RCT_EXPORT_METHOD(listFolder:(NSString *)handle path:(NSString *)path resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  if (![handle isKindOfClass:NSString.class] || handle.length == 0) {
    if (reject != nil) reject(@"folder_handle", @"目录授权已失效，请重新授权", nil);
    return;
  }
  OrvexFolderScope *scope = _scopes[handle];
  if (scope == nil) { reject(@"folder_handle", @"目录授权已失效，请重新授权", nil); return; }
  NSString *safePath = [path isKindOfClass:NSString.class] ? path : @"";
  NSError *error = nil;
  NSURL *directory = [self resolveFolderPath:safePath scope:scope error:&error];
  if (directory == nil) { reject(@"folder_path", error.localizedDescription ?: @"目录位置无效", error); return; }
  NSSet<NSURLResourceKey> *keys = [NSSet setWithObjects:NSURLIsDirectoryKey, NSURLIsRegularFileKey,
      NSURLIsSymbolicLinkKey, NSURLIsPackageKey, NSURLFileSizeKey, NSURLContentModificationDateKey,
      NSURLDocumentIdentifierKey, NSURLVolumeUUIDStringKey, nil];
  NSError *coordinationError = nil;
  __block NSError *readError = nil;
  __block NSMutableArray<NSDictionary *> *output = [NSMutableArray new];
  NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
  [coordinator coordinateReadingItemAtURL:directory options:0 error:&coordinationError byAccessor:^(NSURL *readable) {
    NSArray<NSURL *> *children = [[NSFileManager defaultManager] contentsOfDirectoryAtURL:readable
        includingPropertiesForKeys:keys.allObjects options:NSDirectoryEnumerationSkipsHiddenFiles error:&readError];
    for (NSURL *child in children ?: @[]) {
      NSError *childError = nil;
      NSNumber *isDirectory = nil;
      NSNumber *isRegular = nil;
      NSNumber *isLink = nil;
      NSNumber *isPackage = nil;
      NSNumber *size = nil;
      NSDate *modified = nil;
      [child getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&childError];
      [child getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:&childError];
      [child getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&childError];
      [child getResourceValue:&isPackage forKey:NSURLIsPackageKey error:&childError];
      if (childError != nil) {
        [output addObject:@{@"name": child.lastPathComponent ?: @"", @"error": childError.localizedDescription ?: @"读取失败"}];
        continue;
      }
      if (isLink.boolValue || isPackage.boolValue || (!isDirectory.boolValue && !isRegular.boolValue)) continue;
      [child getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
      [child getResourceValue:&modified forKey:NSURLContentModificationDateKey error:nil];
      NSString *identity = [self identityForURL:child];
      NSMutableDictionary *entry = [@{
        @"name": child.lastPathComponent ?: @"",
        @"directory": @(isDirectory.boolValue),
        @"size": @(MAX(0, size.longLongValue)),
        @"modifiedAtMs": @((long long)llround(MAX(0, modified.timeIntervalSince1970) * 1000.0)),
      } mutableCopy];
      if (identity != nil) entry[@"identity"] = identity;
      NSString *canonicalIdentity=OrvexCanonicalFileIdentity(child);
      if(canonicalIdentity && isRegular.boolValue) entry[@"canonicalIdentity"]=canonicalIdentity;
      [output addObject:entry];
    }
  }];
  if (coordinationError != nil || readError != nil) {
    NSError *failure = coordinationError ?: readError;
    reject(@"folder_read", failure.localizedDescription ?: @"无法读取目录", failure);
    return;
  }
  resolve(output);
}

RCT_EXPORT_METHOD(listSubtitleDirectory:(NSString *)handle
                  path:(NSString *)path
                  videoName:(NSString *)videoName
                  limit:(nonnull NSNumber *)limit
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  if (![handle isKindOfClass:NSString.class] || handle.length == 0) {
    reject(@"folder_handle", @"目录授权无效", nil);
    return;
  }
  OrvexFolderScope *scope = _scopes[handle];
  if (scope == nil) { reject(@"folder_handle", @"目录授权已失效，请重新授权", nil); return; }
  NSString *safePath = [path isKindOfClass:NSString.class] ? path : @"";
  NSString *targetVideo = [videoName isKindOfClass:NSString.class] ? videoName : @"";
  NSInteger maxCandidates = MIN((NSInteger)1000, MAX((NSInteger)1, limit.integerValue));
  NSError *error = nil;
  NSURL *directory = [self resolveFolderPath:safePath scope:scope error:&error];
  if (directory == nil) { reject(@"folder_path", error.localizedDescription ?: @"目录位置无效", error); return; }

  NSArray<NSURLResourceKey> *keys = @[NSURLIsDirectoryKey, NSURLIsRegularFileKey,
      NSURLIsSymbolicLinkKey, NSURLIsPackageKey];
  NSSet<NSString *> *subtitleExts = [NSSet setWithArray:@[@"srt", @"ass", @"ssa", @"vtt"]];
  NSError *coordinationError = nil;
  __block NSError *readError = nil;
  __block NSMutableArray<NSDictionary *> *videoRows = [NSMutableArray new];
  __block NSMutableArray<NSDictionary *> *candidates = [NSMutableArray new];
  __block BOOL truncated = NO;
  __block BOOL hasEntryError = NO;

  NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
  [coordinator coordinateReadingItemAtURL:directory options:0 error:&coordinationError byAccessor:^(NSURL *readable) {
    NSDirectoryEnumerator<NSURL *> *enumerator = [[NSFileManager defaultManager]
        enumeratorAtURL:readable
        includingPropertiesForKeys:keys
        options:(NSDirectoryEnumerationSkipsSubdirectoryDescendants | NSDirectoryEnumerationSkipsHiddenFiles)
        errorHandler:^BOOL(NSURL * _Nonnull failedURL, NSError * _Nonnull entryError) {
          (void)failedURL;
          (void)entryError;
          hasEntryError = YES;
          return YES;
        }];
    if (enumerator == nil) {
      readError = [NSError errorWithDomain:@"OrvexFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey: @"无法读取目录"}];
      return;
    }
    for (NSURL *child in enumerator) {
      NSString *name = child.lastPathComponent ?: @"";
      BOOL isTargetVideo = (targetVideo.length > 0 && [name isEqualToString:targetVideo]);
      NSString *ext = name.pathExtension.lowercaseString;
      BOOL isSubtitleExt = [subtitleExts containsObject:ext];
      if (!isTargetVideo && !isSubtitleExt) continue;

      NSError *childError = nil;
      NSNumber *isDirectory = nil, *isRegular = nil, *isLink = nil, *isPackage = nil;
      [child getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&childError];
      [child getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:&childError];
      [child getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:&childError];
      [child getResourceValue:&isPackage forKey:NSURLIsPackageKey error:&childError];
      if (childError != nil) {
        hasEntryError = YES;
        continue;
      }
      if (isLink.boolValue || isPackage.boolValue || isDirectory.boolValue || !isRegular.boolValue) continue;
      if (isTargetVideo) {
        NSMutableDictionary *row = [@{@"name": name} mutableCopy];
        NSString *canonicalIdentity = OrvexCanonicalFileIdentity(child);
        if (canonicalIdentity.length > 0) row[@"canonicalIdentity"] = canonicalIdentity;
        [videoRows addObject:row];
      }
      if (isSubtitleExt) {
        if ((NSInteger)candidates.count < maxCandidates) {
          [candidates addObject:@{@"name": name}];
        } else {
          truncated = YES;
          if (videoRows.count > 0 || targetVideo.length == 0) {
            break;
          }
        }
      }
    }
  }];
  if (coordinationError != nil || readError != nil) {
    NSError *failure = coordinationError ?: readError;
    reject(@"folder_read", failure.localizedDescription ?: @"无法读取目录", failure);
    return;
  }
  resolve(@{
    @"videoRows": videoRows,
    @"candidates": candidates,
    @"truncated": @(truncated),
    @"hasError": @(hasEntryError),
  });
}

RCT_EXPORT_METHOD(releaseFolder:(NSString *)handle resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject)
{
  if ([handle isKindOfClass:NSString.class] && handle.length > 0) {
    [_scopes removeObjectForKey:handle];
  }
  if (resolve != nil) resolve(nil);
}

@end

static NSString *const OrvexSecureStoreService = @"dev.orvex.orvex.rn.secrets";

NSString *_Nullable OrvexSecureStoreCopySecretForKey(NSString *_Nullable key)
{
  if (![key isKindOfClass:NSString.class] || key.length == 0) {
    return nil;
  }
  NSDictionary *query = @{
    (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
    (__bridge id)kSecAttrService: OrvexSecureStoreService,
    (__bridge id)kSecAttrAccount: key,
    (__bridge id)kSecReturnData: @YES,
    (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne,
  };
  CFTypeRef result = NULL;
  OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
  if (status != errSecSuccess || result == NULL) {
    return nil;
  }
  NSData *data = (__bridge_transfer NSData *)result;
  return data.length > 0 ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
}

@interface OrvexSecureStore : NSObject <RCTBridgeModule>
@end

@implementation OrvexSecureStore

RCT_EXPORT_MODULE(OrvexSecureStore)

+ (BOOL)requiresMainQueueSetup
{
  return NO;
}

- (NSMutableDictionary *)baseQueryForKey:(NSString *)key
{
  return [@{
    (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
    (__bridge id)kSecAttrService: OrvexSecureStoreService,
    (__bridge id)kSecAttrAccount: key,
  } mutableCopy];
}

RCT_EXPORT_METHOD(getSecret:(NSString *)key
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  if (![key isKindOfClass:NSString.class] || key.length == 0) {
    resolve(NSNull.null);
    return;
  }
  NSMutableDictionary *query = [self baseQueryForKey:key];
  query[(__bridge id)kSecReturnData] = @YES;
  query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;

  CFTypeRef result = NULL;
  OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
  if (status == errSecItemNotFound) {
    resolve(NSNull.null);
    return;
  }
  if (status != errSecSuccess) {
    reject(@"keychain_read_failed",
           [NSString stringWithFormat:@"Keychain read failed (%d)", (int)status],
           nil);
    return;
  }
  NSData *data = (__bridge_transfer NSData *)result;
  NSString *value = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
  resolve(value ?: NSNull.null);
}

RCT_EXPORT_METHOD(setSecret:(NSString *)key
                  value:(NSString *)value
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  if (![key isKindOfClass:NSString.class] || key.length == 0) {
    reject(@"keychain_invalid_key", @"Secret key cannot be empty", nil);
    return;
  }
  if (![value isKindOfClass:NSString.class] || value.length == 0) {
    OSStatus delStatus = SecItemDelete((__bridge CFDictionaryRef)[self baseQueryForKey:key]);
    if (delStatus == errSecSuccess || delStatus == errSecItemNotFound) {
      resolve(nil);
    } else {
      reject(@"keychain_delete_failed",
             [NSString stringWithFormat:@"Keychain delete failed (%d)", (int)delStatus],
             nil);
    }
    return;
  }

  NSData *encoded = [value dataUsingEncoding:NSUTF8StringEncoding];
  if (!encoded) {
    reject(@"keychain_encode_failed", @"Failed to encode secret", nil);
    return;
  }

  NSMutableDictionary *query = [self baseQueryForKey:key];
  NSDictionary *update = @{
    (__bridge id)kSecValueData: encoded,
    (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
  };
  OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)update);
  if (status == errSecItemNotFound) {
    NSMutableDictionary *addQuery = [query mutableCopy];
    [addQuery addEntriesFromDictionary:update];
    status = SecItemAdd((__bridge CFDictionaryRef)addQuery, NULL);
  }
  if (status == errSecSuccess) {
    resolve(nil);
  } else {
    reject(@"keychain_write_failed",
           [NSString stringWithFormat:@"Keychain write failed (%d)", (int)status],
           nil);
  }
}

RCT_EXPORT_METHOD(deleteSecret:(NSString *)key
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  if (![key isKindOfClass:NSString.class] || key.length == 0) {
    resolve(nil);
    return;
  }
  OSStatus status = SecItemDelete((__bridge CFDictionaryRef)[self baseQueryForKey:key]);
  if (status == errSecSuccess || status == errSecItemNotFound) {
    resolve(nil);
  } else {
    reject(@"keychain_delete_failed",
           [NSString stringWithFormat:@"Keychain delete failed (%d)", (int)status],
           nil);
  }
}

@end
