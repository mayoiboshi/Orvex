#!/bin/bash
# Dedicated source rebuild only. Never edits the app's vendored framework.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${ORVEX_VLCKIT_BUILD_DIR:-"$ROOT/build/VLCKitASSFallback"}
VLCKIT_REV=a213fd113c5c014556b40765966e77d439f0ddf9
VLC_REV=6de05adcbaf2e8b85fe86aad4169393098628119
PATCH="$ROOT/patches/mobilevlckit-ass-fallback.patch"
PATCH_SHA=c2822c2219d481fa0e2415ec0f0489b89ffc09356e54b2a74aa09f1402265290
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }
[[ $(uname -s) == Darwin ]] || fail 'A macOS Xcode host is required.'
[[ "$WORK" = /* ]] || fail 'ORVEX_VLCKIT_BUILD_DIR must be absolute.'
# Refuse all existing directories, including failed builds. No reset/clean/reuse.
[[ ! -e "$WORK" && ! -L "$WORK" ]] || fail "Workspace already exists; inspect it and choose a new dedicated path: $WORK"
[[ -f "$PATCH" ]] || fail 'Missing reviewed fallback patch.'
[[ $(shasum -a 256 "$PATCH" | awk '{print $1}') == "$PATCH_SHA" ]] || fail 'Fallback patch checksum mismatch.'
for tool in git python3 meson cmake ninja xcodebuild xcrun make tar xz shasum; do
  command -v "$tool" >/dev/null || fail "Missing $tool. Provide existing trusted tools on PATH; this script installs no system packages."
done
# Upstream reconstructs PATH. Preserve caller's explicit Python/Meson/CMake/Ninja
# paths via its supported VLC_PATH variable rather than patching build scripts.
export VLC_PATH="$PATH"
export MAKE_JOBS=1
unset MAKEFLAGS MFLAGS
mkdir -p "$WORK/source" "$WORK/artifacts" "$WORK/evidence"
exec > >(tee "$WORK/evidence/build.log") 2>&1
printf 'Building pinned ASS fallback dependency in %s\n' "$WORK"
{
  printf 'VLCKit source: https://github.com/videolan/vlckit.git @ %s\n' "$VLCKIT_REV"
  printf 'VLC source: https://github.com/videolan/vlc.git @ %s\n' "$VLC_REV"
  printf 'Fallback patch SHA256: %s\nMAKE_JOBS=1; MAKEFLAGS/MFLAGS unset\n' "$PATCH_SHA"
  printf 'Invocation: /bin/sh buildMobileVLCKit.sh -n -a aarch64 -v\n'
  printf 'VLC_PATH=%s\n' "$VLC_PATH"
  sw_vers
  xcodebuild -version
  xcrun --sdk iphoneos --show-sdk-version
  xcrun --sdk iphonesimulator --show-sdk-version
  xcrun clang --version
  for tool in python3 meson cmake ninja git make xz; do
    command -v "$tool"
    "$tool" --version
  done
} > "$WORK/evidence/manifest.txt"
cp "$PATCH" "$WORK/evidence/mobilevlckit-ass-fallback.patch"
git clone --no-checkout https://github.com/videolan/vlckit.git "$WORK/source/vlckit"
git -C "$WORK/source/vlckit" checkout --detach "$VLCKIT_REV"
KIT="$WORK/source/vlckit"
mkdir -p "$KIT/libvlc"
git clone --no-checkout https://github.com/videolan/vlc.git "$KIT/libvlc/vlc"
VLC="$KIT/libvlc/vlc"
git -C "$VLC" checkout --detach "$VLC_REV"
[[ $(git -C "$KIT" rev-parse HEAD) == "$VLCKIT_REV" ]] || fail 'VLCKit revision mismatch.'
[[ $(git -C "$VLC" rev-parse HEAD) == "$VLC_REV" ]] || fail 'VLC revision mismatch.'
# Same ordered patch queue as pinned official build script. Identity is local to
# git-am invocation; no global configuration or user's repository is changed.
shasum -a 256 "$KIT"/libvlc/patches/*.patch > "$WORK/evidence/upstream-patches.sha256"
git -C "$VLC" -c user.name='Orvex dependency build' -c user.email='build@localhost' am "$KIT"/libvlc/patches/*.patch
git -C "$VLC" apply --check "$PATCH"
git -C "$VLC" apply "$PATCH"
git -C "$VLC" diff --check
git -C "$VLC" diff --binary > "$WORK/evidence/vlc-local.diff"
git -C "$VLC" log --format=fuller "$VLC_REV"..HEAD > "$WORK/evidence/upstream-applied.log"
# -n is essential: avoids upstream fetching/resetting this prepared checkout.
# Contrib may still download checksum-verified sources; this is not offline mode.
if (cd "$KIT" && /bin/sh buildMobileVLCKit.sh -n -a aarch64 -v) 2>&1 | tee "$WORK/evidence/upstream-build.log"; then
  :
else
  status=$?
  # Retry only the observed final Xcode27.2 archive rejection, never library errors.
  tail -120 "$WORK/evidence/upstream-build.log" > "$WORK/evidence/archive-failure-tail.log"
  failure="$WORK/evidence/archive-failure-tail.log"
  [[ "$status" == 65 ]] || fail "Upstream failed ($status); no automatic recovery."
  grep -Fq 'xcodebuild archive -project MobileVLCKit.xcodeproj -sdk iphoneos' "$failure" || fail 'Failure was not the known final device archive.'
  targetError="The iOS deployment target 'IPHONEOS_DEPLOYMENT_TARGET' is set to 9.0, but the range of supported deployment target versions is 15.0 to"
  grep -Fq "$targetError" "$failure" || fail 'Unknown archive failure; no automatic recovery.'
  if grep ': error:' "$failure" | grep -Fv "$targetError"; then
    fail 'Additional archive error; no automatic recovery.'
  fi
  printf '\nObserved deployment-target rejection: command-local iOS15.0 final archive retry.\n' | tee -a "$WORK/evidence/manifest.txt"
  printf 'xcodebuild archive -project MobileVLCKit.xcodeproj -sdk iphoneos -configuration Release -scheme MobileVLCKit -archivePath build/MobileVLCKit-iphoneos.xcarchive ARCHS=arm64 IPHONEOS_DEPLOYMENT_TARGET=15.0 BITCODE_GENERATION_MODE=none ENABLE_BITCODE=no SKIP_INSTALL=no\n' >> "$WORK/evidence/manifest.txt"
  (cd "$KIT" && xcodebuild archive -project MobileVLCKit.xcodeproj -sdk iphoneos -configuration Release -scheme MobileVLCKit -archivePath build/MobileVLCKit-iphoneos.xcarchive ARCHS=arm64 IPHONEOS_DEPLOYMENT_TARGET=15.0 BITCODE_GENERATION_MODE=none ENABLE_BITCODE=no SKIP_INSTALL=no) 2>&1 | tee "$WORK/evidence/archive-ios15.log"
  deviceArchive="$KIT/build/MobileVLCKit-iphoneos.xcarchive"
  args=(-framework "$deviceArchive/Products/Library/Frameworks/MobileVLCKit.framework")
  if [[ -d "$deviceArchive/dSYMs/MobileVLCKit.framework.dSYM" ]]; then
    args+=(-debug-symbols "$deviceArchive/dSYMs/MobileVLCKit.framework.dSYM")
  fi
  [[ ! -e "$KIT/build/MobileVLCKit.xcframework" ]] || fail 'Unexpected existing XCFramework; refusing replacement.'
  # Same pinned -a aarch64 packaging: device slice only, no simulator execution.
  xcodebuild -create-xcframework "${args[@]}" -output "$KIT/build/MobileVLCKit.xcframework" 2>&1 | tee "$WORK/evidence/create-xcframework.log"
fi
FRAMEWORK="$KIT/build/MobileVLCKit.xcframework"
[[ -f "$FRAMEWORK/Info.plist" ]] || fail 'Upstream build produced no complete XCFramework.'
plutil -lint "$FRAMEWORK/Info.plist"
plutil -p "$FRAMEWORK/Info.plist" > "$WORK/evidence/xcframework-info.txt"
find "$KIT/libvlc/vlc/contrib/tarballs" -type f -print0 | xargs -0 shasum -a 256 > "$WORK/evidence/contrib-tarballs.sha256"
ARCHIVE="$WORK/artifacts/MobileVLCKit-3.7.5-ass-fallback.tar.xz"
COPYFILE_DISABLE=1 tar -cJf "$ARCHIVE" -C "$KIT/build" MobileVLCKit.xcframework
(cd "$WORK/artifacts" && shasum -a 256 "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")
printf '\nCompleted source procedure. Archive checksum (generated only now):\n'
cat "$ARCHIVE.sha256"
printf 'Evidence: %s/evidence\nNo app hookup, signing, installation or launch performed.\n' "$WORK"
