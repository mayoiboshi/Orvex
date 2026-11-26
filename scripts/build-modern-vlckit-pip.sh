#!/bin/bash
# Reproducible modern VLCKit 4.x iOS arm64 candidate build for system PiP.
# Never modifies local_pods/MobileVLCKit or the stable 3.7.5 build.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${ORVEX_MODERN_VLCKIT_BUILD_DIR:-"$ROOT/build/ModernVLCKitPiP"}
VLCKIT_REV=3d0f0fa7031eab1a67c817c98a495e1c68fc998c
VLC_REV=f7caf7922478f6cb7f1654b813d0c462d3e86f4a
WRAPPER_PATCH="$ROOT/prototypes/modern-rn-adapter/wrapper/0001-stopping-reason-delegate.patch"
WRAPPER_PATCH_SHA=fb191c235ba67ee12ee5272e3a2ac775b18e6ad6839b54a6287e90fe4c42b6b3
VLC_ASS_PATCH="$ROOT/patches/vlckit4-ass-fallback.patch"
VLC_ASS_PATCH_SHA=cae7a1c8e908648aee57f885b17aa216d736ff6a935a9a78d56a0feaa4625bfe
VLC_PIP_SUB_PATCH="$ROOT/patches/vlckit4-pip-subtitle-compositor.patch"
VLC_PIP_SUB_PATCH_SHA=a4064e79bc447e54db6d68459ba6b24c01358037a265b78a05993f4f99e2185f
VLC_ASS_STYLE_PATCH="$ROOT/patches/vlckit4-ass-style-overrides.patch"
VLC_ASS_STYLE_PATCH_SHA=3c7c89d203fb2d99fdd8faddbd2aa823c937dfffdec362a8d5af103d5ae18152
VLC_SUBTITLE_LIVE_PATCH="$ROOT/patches/vlckit4-subtitle-live-style-and-seek.patch"
VLC_SUBTITLE_LIVE_PATCH_SHA=b1b9a6df80bb0087d2bdd3f7620e215687a46b3204a75059d74fc756c8af5afd

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[[ $(uname -s) == Darwin ]] || fail 'A macOS Xcode host is required.'
[[ "$WORK" = /* ]] || fail 'ORVEX_MODERN_VLCKIT_BUILD_DIR must be absolute.'

avail_kb=$(df -k "$ROOT" | awk 'NR==2 {print $4}')
avail_gb=$((avail_kb / 1024 / 1024))
if (( avail_gb < 35 )); then
  fail "Free disk space ${avail_gb} GiB is below the 35 GiB floor."
fi

[[ -f "$WRAPPER_PATCH" ]] || fail 'Missing reviewed wrapper stopping-reason patch.'
[[ $(shasum -a 256 "$WRAPPER_PATCH" | awk '{print $1}') == "$WRAPPER_PATCH_SHA" ]] || fail 'Wrapper patch checksum mismatch.'
[[ -f "$VLC_ASS_PATCH" ]] || fail 'Missing VLC 4.x ASS fallback patch.'
[[ $(shasum -a 256 "$VLC_ASS_PATCH" | awk '{print $1}') == "$VLC_ASS_PATCH_SHA" ]] || fail 'VLC ASS fallback patch checksum mismatch.'
[[ -f "$VLC_PIP_SUB_PATCH" ]] || fail 'Missing VLC 4.x PiP subtitle compositor patch.'
[[ $(shasum -a 256 "$VLC_PIP_SUB_PATCH" | awk '{print $1}') == "$VLC_PIP_SUB_PATCH_SHA" ]] || fail 'VLC PiP subtitle compositor patch checksum mismatch.'
[[ -f "$VLC_ASS_STYLE_PATCH" ]] || fail 'Missing VLC 4.x ASS style override patch.'
[[ $(shasum -a 256 "$VLC_ASS_STYLE_PATCH" | awk '{print $1}') == "$VLC_ASS_STYLE_PATCH_SHA" ]] || fail 'VLC ASS style override patch checksum mismatch.'
[[ -f "$VLC_SUBTITLE_LIVE_PATCH" ]] || fail 'Missing VLC 4.x live subtitle style & seek patch.'
[[ $(shasum -a 256 "$VLC_SUBTITLE_LIVE_PATCH" | awk '{print $1}') == "$VLC_SUBTITLE_LIVE_PATCH_SHA" ]] || fail 'VLC subtitle live style & seek patch checksum mismatch.'

for tool in git python3 meson cmake ninja xcodebuild xcrun make tar xz shasum; do
  command -v "$tool" >/dev/null || fail "Missing $tool on PATH. Provide existing trusted tools without mutating global packages."
done

ARCHIVE="$WORK/artifacts/VLCKit-modern-pip.xcframework.tar.xz"
[[ ! -e "$ARCHIVE" ]] || fail "Artifact already exists; inspect or clean explicitly before rebuilding: $ARCHIVE"

mkdir -p "$WORK/source" "$WORK/artifacts" "$WORK/evidence"
exec > >(tee "$WORK/evidence/build.log") 2>&1

export VLC_PATH="$PATH"
export MAKE_JOBS=1
export MAKEFLAGS="-j1"
unset MFLAGS

{
  printf 'Modern VLCKit PiP candidate build in %s\n' "$WORK"
  printf 'VLCKit revision: %s\n' "$VLCKIT_REV"
  printf 'VLC revision: %s\n' "$VLC_REV"
  printf 'Wrapper patch SHA256: %s\n' "$WRAPPER_PATCH_SHA"
  printf 'VLC ASS patch SHA256: %s\n' "$VLC_ASS_PATCH_SHA"
  printf 'VLC PiP subtitle patch SHA256: %s\n' "$VLC_PIP_SUB_PATCH_SHA"
  printf 'VLC ASS style patch SHA256: %s\n' "$VLC_ASS_STYLE_PATCH_SHA"
  printf 'VLC subtitle live & seek patch SHA256: %s\n' "$VLC_SUBTITLE_LIVE_PATCH_SHA"
  printf 'Free disk space: %s GiB\n' "$avail_gb"
  printf 'Invocation: /bin/sh compileAndBuildVLCKit.sh -n -a aarch64 -r -v\n'
  printf 'VLC_PATH=%s\n' "$VLC_PATH"
  sw_vers
  xcodebuild -version
  xcrun --sdk iphoneos --show-sdk-version
  xcrun clang --version
} > "$WORK/evidence/manifest.txt"

KIT="$WORK/source/vlckit"
if [[ ! -d "$KIT/.git" ]]; then
  git clone --no-checkout https://github.com/videolan/vlckit.git "$KIT" || \
    git clone --no-checkout https://code.videolan.org/videolan/VLCKit.git "$KIT"
  git -C "$KIT" checkout --detach "$VLCKIT_REV"
fi
[[ $(git -C "$KIT" rev-parse HEAD) == "$VLCKIT_REV" ]] || fail 'VLCKit HEAD does not match pinned revision.'

if ! git -C "$KIT" apply --reverse --check "$WRAPPER_PATCH" >/dev/null 2>&1; then
  git -C "$KIT" apply --check "$WRAPPER_PATCH"
  git -C "$KIT" apply "$WRAPPER_PATCH"
fi
git -C "$KIT" diff --check
git -C "$KIT" diff > "$WORK/evidence/vlckit-wrapper.diff"

mkdir -p "$KIT/libvlc"
VLC="$KIT/libvlc/vlc"
if [[ ! -d "$VLC/.git" ]]; then
  git clone --no-checkout https://github.com/videolan/vlc.git "$VLC" || \
    git clone --no-checkout https://code.videolan.org/videolan/vlc.git "$VLC"
  git -C "$VLC" checkout --detach "$VLC_REV"
fi

if [[ $(git -C "$VLC" rev-parse HEAD) == "$VLC_REV" ]]; then
  if compgen -G "$KIT/libvlc/patches/*.patch" >/dev/null; then
    shasum -a 256 "$KIT"/libvlc/patches/*.patch > "$WORK/evidence/upstream-patches.sha256"
    git -C "$VLC" -c user.name='Orvex dependency build' -c user.email='build@localhost' \
      am "$KIT"/libvlc/patches/*.patch
    git -C "$VLC" log --format=fuller "$VLC_REV"..HEAD > "$WORK/evidence/upstream-applied.log"
  fi
else
  git -C "$VLC" merge-base --is-ancestor "$VLC_REV" HEAD || fail 'Existing VLC checkout does not descend from pinned VLC_REV.'
fi

if ! git -C "$VLC" apply --reverse --check "$VLC_ASS_PATCH" >/dev/null 2>&1; then
  git -C "$VLC" apply --check "$VLC_ASS_PATCH"
  git -C "$VLC" apply "$VLC_ASS_PATCH"
fi
if ! git -C "$VLC" apply --reverse --check "$VLC_PIP_SUB_PATCH" >/dev/null 2>&1; then
  git -C "$VLC" apply --check "$VLC_PIP_SUB_PATCH"
  git -C "$VLC" apply "$VLC_PIP_SUB_PATCH"
fi
if ! git -C "$VLC" apply --reverse --check "$VLC_ASS_STYLE_PATCH" >/dev/null 2>&1; then
  git -C "$VLC" apply --check "$VLC_ASS_STYLE_PATCH"
  git -C "$VLC" apply "$VLC_ASS_STYLE_PATCH"
fi
if ! git -C "$VLC" apply --reverse --check "$VLC_SUBTITLE_LIVE_PATCH" >/dev/null 2>&1; then
  git -C "$VLC" apply --check "$VLC_SUBTITLE_LIVE_PATCH"
  git -C "$VLC" apply "$VLC_SUBTITLE_LIVE_PATCH"
fi
git -C "$VLC" diff --check
git -C "$VLC" diff > "$WORK/evidence/vlc-local-patches.diff"

(cd "$KIT" && /bin/sh compileAndBuildVLCKit.sh -n -a aarch64 -r -v) 2>&1 | tee "$WORK/evidence/upstream-build.log"

FRAMEWORK="$KIT/build/iOS/VLCKit.xcframework"
[[ -f "$FRAMEWORK/Info.plist" ]] || fail 'VLCKit 4.x build did not produce build/iOS/VLCKit.xcframework.'
plutil -lint "$FRAMEWORK/Info.plist"
plutil -p "$FRAMEWORK/Info.plist" > "$WORK/evidence/xcframework-info.txt"

rm -rf "$WORK/artifacts/VLCKit.xcframework"
cp -R "$FRAMEWORK" "$WORK/artifacts/VLCKit.xcframework"
COPYFILE_DISABLE=1 tar -cJf "$ARCHIVE" -C "$KIT/build/iOS" VLCKit.xcframework
(cd "$WORK/artifacts" && shasum -a 256 "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")

printf '\nCompleted modern VLCKit 4.x PiP candidate build.\n'
cat "$ARCHIVE.sha256"
