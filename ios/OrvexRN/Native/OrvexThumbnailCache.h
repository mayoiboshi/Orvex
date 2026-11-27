#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface OrvexThumbnailCache : NSObject
+ (instancetype)sharedCache;
- (void)requestMediaId:(NSString *)mediaId
          relativePath:(NSString *)relativePath
           folderGrant:(NSString *)folderGrant
            folderPath:(NSString *)folderPath
             fileGrant:(NSString *)fileGrant
          fileIdentity:(NSString *)fileIdentity
            completion:(void (^)(UIImage *image))completion;
@end
