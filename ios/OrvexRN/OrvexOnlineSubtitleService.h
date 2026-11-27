#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

extern NSString *const OrvexOnlineSubtitleAssrtTokenKey;

NSString *OrvexOnlineSubtitleReadAssrtToken(void);
void OrvexOnlineSubtitleWriteAssrtToken(NSString * _Nullable token);
NSString *OrvexOnlineSubtitleDefaultQuery(NSString * _Nullable displayTitle,
                                          NSString * _Nullable mediaName);
BOOL OrvexOnlineSubtitleSupportedExtension(NSString * _Nullable ext);
NSURL * _Nullable OrvexOnlineSubtitleSecureURL(NSString * _Nullable raw);
BOOL OrvexOnlineSubtitleHTTPResponseValid(NSURLResponse * _Nullable response);
void OrvexOnlineSubtitleSearch(
    NSString *query,
    void (^completion)(NSArray<NSDictionary *> *items, NSString * _Nullable error));
void OrvexOnlineSubtitleDownloadDirect(
    NSURL *url,
    NSString *itemId,
    NSString *ext,
    void (^completion)(NSURL * _Nullable fileURL, NSString * _Nullable error));
void OrvexOnlineSubtitleDownload(
    NSDictionary *item,
    void (^completion)(NSURL * _Nullable fileURL, NSString * _Nullable error));

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
