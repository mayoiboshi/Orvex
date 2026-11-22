#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp=$(mktemp -d /tmp/orvex-production-tracks.XXXXXX)
trap 'rm -rf "$temp"' EXIT
modern="${1:-build/modern-rn-stock-dev/WrapperDerivedData/Build/Products/Release-iphoneos}"
test -r "$modern/VLCKit.framework/Headers/VLCMediaPlayer.h"
common=(-std=c++17 -fobjc-arc -Wall -Wextra -Werror)
for gate in 0 1; do
  xcrun --sdk macosx clang++ "${common[@]}" "-DORVEX_MODERN_PRODUCTION_TRACK_COMMANDS=$gate" -fsanitize=address,undefined -framework Foundation \
    prototypes/modern-rn-adapter/ProductionTracksHost.mm -o "$temp/host"
  "$temp/host"
  xcrun --sdk iphoneos clang++ "${common[@]}" "-DORVEX_MODERN_PRODUCTION_TRACK_COMMANDS=$gate" -arch arm64 -miphoneos-version-min=26.0 \
    -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -F "$modern" -fsyntax-only \
    prototypes/modern-rn-adapter/OrvexModernProductionTracks.mm \
    prototypes/modern-rn-adapter/OrvexModernProductionTrackCommands.mm
done
