#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp=$(mktemp -d /tmp/orvex-production-media-parse.XXXXXX)
trap 'rm -rf "$temp"' EXIT
modern="${1:-build/modern-rn-stock-dev/WrapperDerivedData/Build/Products/Release-iphoneos}"
test -r "$modern/VLCKit.framework/Headers/VLCMediaParser.h"
mkdir -p "$temp/VLCKit"
cat > "$temp/VLCKit/VLCKit.h" <<'HEADER'
#import <Foundation/Foundation.h>
typedef NS_ENUM(unsigned,VLCMediaParsedStatus) {
    VLCMediaParsedStatusNone, VLCMediaParsedStatusPending, VLCMediaParsedStatusSkipped,
    VLCMediaParsedStatusFailed, VLCMediaParsedStatusTimeout, VLCMediaParsedStatusCancelled,
    VLCMediaParsedStatusDone
};
typedef NS_OPTIONS(int,VLCMediaParsingOptions) { VLCMediaParse = 1 };
@interface VLCMedia : NSObject
@property(nonatomic,strong) NSURL *url;
@end
@protocol VLCMediaParserDelegate <NSObject>
- (void)mediaFinishedParsing:(VLCMedia *)media withStatus:(VLCMediaParsedStatus)status;
@end
@interface VLCLibrary:NSObject
+ (instancetype)sharedLibrary;
@end
@interface VLCMediaParser : NSObject
@property(nonatomic,weak) id<VLCMediaParserDelegate> delegate;
- (instancetype)initWithLibrary:(VLCLibrary *)library timeout:(int)timeout;
- (int)queueMedia:(VLCMedia *)media options:(VLCMediaParsingOptions)options;
- (void)cancelParsingForMedia:(VLCMedia *)media;
@end
HEADER
common=(-std=c++17 -fobjc-arc -Wall -Wextra -Werror)
sources=ios/OrvexRN
xcrun --sdk macosx clang++ "${common[@]}" -I"$temp" -I"$sources" -fsanitize=address,undefined -framework Foundation \
  "prototypes/modern-rn-adapter/ProductionMediaParseHost.mm" "$sources/OrvexModernProductionMediaParse.mm" -o "$temp/host"
"$temp/host"
xcrun --sdk iphoneos clang++ "${common[@]}" -arch arm64 -miphoneos-version-min=26.0 \
  -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -F "$modern" -fsyntax-only \
  "$sources/OrvexModernProductionMediaParse.mm"
