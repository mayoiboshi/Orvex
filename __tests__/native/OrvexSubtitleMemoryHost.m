// Run from repo root (macOS Foundation, no app/device):
// mkdir -p build/subtitle-memory-host
// xcrun clang -fobjc-arc -framework Foundation __tests__/native/OrvexSubtitleMemoryHost.m -o build/subtitle-memory-host/probe
// build/subtitle-memory-host/probe "$PWD/build/subtitle-memory-host/run-$(uuidgen)"
// Uses a unique caller-provided empty directory; swaps only this process's
// ApplicationSupport lookup. Does not read or write real app support data.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "../../ios/OrvexRN/OrvexSubtitleMemory.h"
#import "../../ios/OrvexRN/OrvexSubtitleSelectionPolicy.h"
static NSURL *testRoot;
@interface NSFileManager (MemoryProbe)
- (NSURL *)probeURLForDirectory:(NSSearchPathDirectory)d inDomain:(NSSearchPathDomainMask)m appropriateForURL:(NSURL *)u create:(BOOL)c error:(NSError **)e;
@end
@implementation NSFileManager (MemoryProbe)
- (NSURL *)probeURLForDirectory:(NSSearchPathDirectory)d inDomain:(NSSearchPathDomainMask)m appropriateForURL:(NSURL *)u create:(BOOL)c error:(NSError **)e { return testRoot; }
@end
#define CHECK(v) do { if (!(v)) { NSLog(@"FAIL line %d",__LINE__); return 1; } } while(0)
int main(int argc, char **argv) { @autoreleasepool {
 // Inventory contract: only genuine nonnegative intrinsic text-track IDs.
 NSDictionary *descriptor=@{@"codec":@123,@"language":@"zh",@"description":@"Chinese"};
 NSArray *tracks=@[@{@"id":@7,@"descriptor":descriptor},@{@"id":@9,@"descriptor":@{@"language":@"en"}}];
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"off"},tracks,7)[@"kind"] isEqual:@"off"]);
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"off"},@[],-1)[@"kind"] isEqual:@"off"]);
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"embedded",@"descriptor":descriptor},tracks,9)[@"id"] isEqual:@7]);
 NSArray *changed=@[@{@"id":@42,@"descriptor":descriptor}];
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"embedded",@"descriptor":descriptor},changed,-1)[@"id"] isEqual:@42]);
 NSArray *ambiguous=@[tracks[0],@{@"id":@11,@"descriptor":descriptor}];
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"embedded",@"descriptor":descriptor},ambiguous,7)[@"kind"] isEqual:@"unavailable"]);
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"embedded",@"descriptor":@{@"language":@"fr"}},tracks,7)[@"kind"] isEqual:@"unavailable"]);
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"embedded",@"descriptor":descriptor},@[],-1)[@"kind"] isEqual:@"unavailable"]);
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"file"},tracks,9)[@"kind"] isEqual:@"file"]);
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"file"},tracks,-1)[@"kind"] isEqual:@"file"]);
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"file"},@[],-1)[@"kind"] isEqual:@"file"]);
 CHECK([OrvexSubtitleFallbackEmbeddedChoice(tracks,9)[@"id"] isEqual:@9]);
 CHECK([OrvexSubtitleFallbackEmbeddedChoice(tracks,-1)[@"id"] isEqual:@7]);
 CHECK([OrvexSubtitleFallbackEmbeddedChoice(@[],-1)[@"kind"] isEqual:@"unavailable"]);
 CHECK([OrvexSubtitleRestoreChoice(nil,@[],-1)[@"kind"] isEqual:@"none"]);
 CHECK([OrvexSubtitleRestoreChoice(@{@"kind":@"none"},@[],-1)[@"kind"] isEqual:@"none"]);
 CHECK(argc == 2);
 testRoot=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]] isDirectory:YES];
 NSFileManager *fm=NSFileManager.defaultManager;
 CHECK(![fm fileExistsAtPath:testRoot.path]);
 CHECK([fm createDirectoryAtURL:testRoot withIntermediateDirectories:YES attributes:nil error:nil]);
 NSURL *container=testRoot;
 NSURL *real=[container URLByAppendingPathComponent:@"real-support" isDirectory:YES];
 CHECK([fm createDirectoryAtURL:real withIntermediateDirectories:YES attributes:nil error:nil]);
 testRoot=[container URLByAppendingPathComponent:@"system-support-alias" isDirectory:YES];
 CHECK([fm createSymbolicLinkAtURL:testRoot withDestinationURL:real error:nil]);
 method_exchangeImplementations(class_getInstanceMethod(NSFileManager.class,@selector(URLForDirectory:inDomain:appropriateForURL:create:error:)),class_getInstanceMethod(NSFileManager.class,@selector(probeURLForDirectory:inDomain:appropriateForURL:create:error:)));
 NSError *error=nil; CHECK(!OrvexSubtitleMemoryRead(@"A"));
 CHECK(OrvexSubtitleMemoryWrite(@"A",@{@"kind":@"off"},&error)); CHECK(!error); CHECK([OrvexSubtitleMemoryRead(@"A")[@"kind"] isEqual:@"off"]);
 CHECK(OrvexSubtitleMemoryWrite(@"A",@{@"kind":@"default"},&error));
 CHECK([OrvexSubtitleMemoryRead(@"A")[@"kind"] isEqual:@"default"]);
 CHECK([OrvexSubtitleRestoreChoice(OrvexSubtitleMemoryRead(@"A"),@[],-1)[@"kind"] isEqual:@"none"]);
 NSURL *source=[testRoot URLByAppendingPathComponent:@"source.srt"]; CHECK([@"1\n00:00:00,000 --> 00:00:01,000\nHello\n" writeToURL:source atomically:YES encoding:NSUTF8StringEncoding error:&error]);
 NSDictionary *r=OrvexSubtitleMemoryStoreFile(@"A",source,@"caption.srt",@"manual",&error); CHECK(r); CHECK(OrvexSubtitleMemoryFileURL(r));
 CHECK([fm removeItemAtURL:source error:&error]); CHECK(OrvexSubtitleMemoryFileURL(r));
 CHECK(!OrvexSubtitleMemoryWrite(@"B",r,&error)); CHECK(error); CHECK(!OrvexSubtitleMemoryRead(@"B")); CHECK(OrvexSubtitleMemoryFileURL(r));
 CHECK(!OrvexSubtitleMemoryFileURL(@{@"kind":@"file",@"file":@"../source.srt"}));
 CHECK(!OrvexSubtitleMemoryStoreFile(@"A",source,@"missing.srt",@"manual",&error)); CHECK([OrvexSubtitleMemoryRead(@"A") isEqual:r]);
 CHECK(OrvexSubtitleMemoryWrite(@"A",@{@"kind":@"embedded",@"track":@3},&error)); CHECK(!OrvexSubtitleMemoryFileURL(r));
 CHECK([OrvexSubtitleMemoryRead(@"A")[@"track"] isEqual:@3]);
 NSString *hash=OrvexSubtitleMemoryHash(@"A"); NSURL *meta=[[testRoot URLByAppendingPathComponent:@"Orvex/SubtitleMemory"] URLByAppendingPathComponent:[hash stringByAppendingString:@".plist"]];
 CHECK([fm removeItemAtURL:meta error:&error]); CHECK([fm createSymbolicLinkAtURL:meta withDestinationURL:[testRoot URLByAppendingPathComponent:@"outside"] error:&error]);
 CHECK(!OrvexSubtitleMemoryWrite(@"A",@{@"kind":@"off"},&error)); CHECK(!OrvexSubtitleMemoryRead(@"A"));
 // Arbitrary link below trusted system base must not be normalized away.
 NSURL *target=[real URLByAppendingPathComponent:@"target.srt"];
 CHECK([@"test" writeToURL:target atomically:YES encoding:NSUTF8StringEncoding error:nil]);
 NSURL *link=[testRoot URLByAppendingPathComponent:@"link.srt"];
 CHECK([fm createSymbolicLinkAtURL:link withDestinationURL:target error:nil]);
 CHECK(!OrvexSubtitleMemoryStoreFile(@"C",link,@"link.srt",@"manual",&error));
 NSURL *linkDir=[testRoot URLByAppendingPathComponent:@"linked-dir"];
 CHECK([fm createSymbolicLinkAtURL:linkDir withDestinationURL:real error:nil]);
 CHECK(!OrvexSubtitleMemoryRegularFile([linkDir URLByAppendingPathComponent:@"target.srt"],1024));
 // Reject a linked app-owned Orvex component even though system base alias is valid.
 NSURL *another=[container URLByAppendingPathComponent:@"another-support"];
 CHECK([fm createDirectoryAtURL:another withIntermediateDirectories:YES attributes:nil error:nil]);
 CHECK([fm createSymbolicLinkAtURL:[another URLByAppendingPathComponent:@"Orvex"] withDestinationURL:[real URLByAppendingPathComponent:@"Orvex"] error:nil]);
 testRoot=another;
 CHECK(!OrvexSubtitleMemoryWrite(@"D",@{@"kind":@"off"},&error));
 NSLog(@"PASS: restore policy (12 checks); missing/read/write, durable hardlink, cross-key guard, failure preservation, cleanup, system-base alias accepted; appended root/file/directory symlinks rejected; traversal guards");
 return 0;
}}
