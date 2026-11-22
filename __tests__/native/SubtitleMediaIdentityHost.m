#import <Foundation/Foundation.h>
#import "OrvexSubtitleMediaIdentity.h"
#define CHECK(v) NSCAssert((v),@"identity regression line %d",__LINE__)
int main(void) { @autoreleasepool {
 NSString *media=@"11111111-1111-4111-8111-111111111111", *root=@"22222222-2222-4222-8222-222222222222", *entry=@"33333333-3333-4333-8333-333333333333";
 NSDictionary *scope=@{@"root":root,@"entry":entry,@"path":@"Season 1/615.mkv",@"grant":@"exact-authorized-bookmark"};
 NSNumber *size=@31947;NSDate *date=[NSDate dateWithTimeIntervalSince1970:1000.25];
 NSString *(^key)(NSString*,NSDictionary*,NSNumber*,NSDate*)=^NSString*(NSString *id,NSDictionary *locator,NSNumber *length,NSDate *modified){return OrvexSubtitleMediaMemoryKey(id,@"",@"Folders/root/entry",YES,locator,length,modified);};
 NSString *first=key(media,scope,size,date);CHECK(first.length);CHECK([first isEqual:key(media,scope,size,date)]);
 CHECK(![first containsString:@"exact-authorized-bookmark"]);
 for (NSString *field in @[@"root",@"entry",@"path",@"grant"]) {
   NSMutableDictionary *changed=[scope mutableCopy];changed[field]=[field isEqual:@"root"] || [field isEqual:@"entry"] ? NSUUID.UUID.UUIDString : [changed[field] stringByAppendingString:@"changed"];
   CHECK(![first isEqual:key(media,changed,size,date)]);
   [changed removeObjectForKey:field];CHECK(key(media,changed,size,date)==nil);
 }
 CHECK(![first isEqual:key(NSUUID.UUID.UUIDString,scope,size,date)]);
 CHECK(![first isEqual:key(media,scope,@31948,date)]);
 CHECK(![first isEqual:key(media,scope,size,[NSDate dateWithTimeIntervalSince1970:1001])]);
 CHECK(!key(media,scope,nil,date));CHECK(!key(media,scope,size,nil));CHECK(!key(media,nil,size,date));
 for (NSString *path in @[@"../615.mkv",@"Season//615.mkv",@"/Season/615.mkv",@"Season/./615.mkv",@"Season\\615.mkv"]) {
   NSMutableDictionary *bad=[scope mutableCopy];bad[@"path"]=path;CHECK(!key(media,bad,size,date));
 }
 NSString *canonical=OrvexSubtitleMediaMemoryKey(media,@"v1:document:verified",@"ignored",YES,scope,size,date);
 NSString *expected=[@[ @"v1",media,@"v1:document:verified",@"31947",@"1000.250000"] componentsJoinedByString:@"\n"];
 CHECK([canonical isEqual:expected]);
 CHECK([canonical isEqual:OrvexSubtitleMediaMemoryKey(media,@"v1:document:verified",@"different",YES,nil,size,date)]);
 CHECK([OrvexSubtitleMediaMemoryKey(media,@"",@"Imports/uuid/file.mkv",NO,nil,size,date) hasPrefix:@"v1\n"]);
 NSLog(@"PASS identity: same authorized locator stable; media/root/entry/grant/path/size/mtime isolation; invalid paths/unknown scope rejected; canonical v1 unchanged");
}}
