#import <Foundation/Foundation.h>
#import <React/RCTBridgeModule.h>
#import <React/RCTInvalidating.h>
#import <UIKit/UIKit.h>

@interface OrvexFolderScope : NSObject
@property(nonatomic, strong) NSURL *rootURL;
@property(nonatomic, assign) BOOL accessing;
- (instancetype)initWithURL:(NSURL *)url;
- (instancetype)initWithURL:(NSURL *)url securityScoped:(BOOL)securityScoped;
@end

NSString *OrvexCanonicalFileIdentity(NSURL *url);
NSError *OrvexFileReferenceError(NSInteger code);
NSDictionary *OrvexInspectFileURL(NSURL *url, NSString *expectedIdentity, BOOL createBookmark, NSError **error);
NSURL *OrvexURLForFileGrant(NSString *grant, NSString *expectedIdentity, BOOL allowRefresh,
                            NSDictionary **refreshed, NSError **error);
NSURL *OrvexURLForFolderPath(NSString *grant, NSString *relativePath, OrvexFolderScope **scopeOut, NSError **error);
NSURL *OrvexURLForAuthorizedReference(NSString *fileGrant, NSString *identity,
                                      NSString *folderGrant, NSString *folderPath,
                                      OrvexFolderScope **scopeOut, NSError **error);
extern NSString *_Nullable OrvexSecureStoreCopySecretForKey(NSString *_Nullable key);

@interface OrvexFolderAccessModule : NSObject <RCTBridgeModule, RCTInvalidating, UIDocumentPickerDelegate>
@end
