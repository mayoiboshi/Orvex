#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp=$(mktemp -d /tmp/orvex-canonical-ass-seek.XXXXXX)
trap 'rm -rf "$temp"' EXIT
gates=(-DORVEX_CANONICAL_ASS_DRAWABLE=1 -DORVEX_ASS_RENDERER_SEEK_MATCH=1 -DORVEX_LIVE_ASS_PUBLICATION=1
  -DORVEX_ASS_TRACKED_SEEK=1 -DORVEX_ASS_RETAINED_SEEK=1 -DORVEX_ASS_SEEK_RESERVATION=1
  -DORVEX_ASS_SEEK_RECOVERY=1 -DORVEX_PREPARED_ASS_OWNER_INTENT=1 -DORVEX_ASS_WARM_OWNER_EXPORT=1
  -DORVEX_ASS_WARM_HIDDEN_ADOPTION=1 -DORVEX_ASS_WARM_TYPED_BIND=1 -DORVEX_ASS_WARM_MANUAL_START=1
  -DORVEX_ASS_WARM_ACTIVE_SEEK=1)
src=(ios/OrvexRN/OrvexCanonicalASSSeek.mm ios/OrvexRN/OrvexCanonicalASSDrawable.mm)
for mode in 0 1 2 3 4 5 6 7; do
  binder=$((mode > 0))
  manual=$((mode == 2 || mode == 3 || mode == 5 || mode == 7))
  diagnostics=$((mode == 7))
  cold=$((mode >= 3))
  continuous=$((mode >= 5))
  xcrun --sdk macosx clang++ -std=c++17 -fobjc-arc -Wall -Wextra -Werror "${gates[@]}" \
    "-DORVEX_CANONICAL_ASS_BINDER=$binder" "-DORVEX_CANONICAL_ASS_MANUAL=$manual" "-DORVEX_CANONICAL_ASS_DIAGNOSTICS=$diagnostics" "-DORVEX_CANONICAL_ASS_COLD_STAGING=$cold" "-DORVEX_CANONICAL_ASS_COLD_CONTINUOUS=$continuous" -DORVEX_FORMAL_PIP_SCENE_RESTORE=1 -DORVEX_PIP_HOST_TEST=1 \
    -fsanitize=address,undefined -framework Foundation -framework CoreGraphics -I ios/OrvexRN -I __tests__/native/canonical-ass-seek-mock \
    "${src[@]}" __tests__/native/CanonicalASSSeekHost.mm -o "$temp/host"
  "$temp/host"
done
if [ "$#" -eq 1 ]; then
  xcrun --sdk iphoneos clang++ -std=c++17 -fobjc-arc -Wall -Wextra -Werror "${gates[@]}" \
    -DORVEX_CANONICAL_ASS_BINDER=1 -DORVEX_CANONICAL_ASS_MANUAL=1 -DORVEX_CANONICAL_ASS_DIAGNOSTICS=1 -DORVEX_CANONICAL_ASS_COLD_STAGING=1 -DORVEX_CANONICAL_ASS_COLD_CONTINUOUS=1 -DORVEX_FORMAL_PIP_SCENE_RESTORE=1 -arch arm64 -miphoneos-version-min=26.0 \
    -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -F "$1" -fsyntax-only "${src[@]}"
fi
