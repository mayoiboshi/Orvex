#!/usr/bin/env bash
# Build reproducible whisper.cpp iOS arm64 static XCFramework with embedded Metal shaders.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${ORVEX_WHISPER_BUILD_DIR:-"$ROOT/build/WhisperCpp"}
SRC="$WORK/source/whisper.cpp"
CMAKE_BUILD="$WORK/cmake-iphoneos-arm64"
STAGE="$WORK/stage-iphoneos"
FW_DIR="$STAGE/whisper.framework"
ARTIFACTS="$WORK/artifacts"
EVIDENCE="$WORK/evidence"
POD_DIR="$ROOT/local_pods/WhisperCpp"
XCFRAMEWORK="$POD_DIR/whisper.xcframework"
ARCHIVE="$ARTIFACTS/whisper-ios-arm64.xcframework.tar.xz"

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[[ $(uname -s) == Darwin ]] || fail 'A macOS Xcode host is required.'
for tool in git cmake xcodebuild xcrun libtool plutil tar xz shasum; do
  command -v "$tool" >/dev/null || fail "Missing required tool: $tool"
done

mkdir -p "$WORK/source" "$ARTIFACTS" "$EVIDENCE" "$POD_DIR"

WHISPER_REV=5eaee0cc9024eb9e9a99469199920c8b7f5cb9ec
if [[ ! -d "$SRC/.git" ]]; then
  git clone --no-checkout https://github.com/ggml-org/whisper.cpp.git "$SRC"
  git -C "$SRC" checkout --detach "$WHISPER_REV"
fi

[[ $(git -C "$SRC" rev-parse HEAD) == "$WHISPER_REV" ]] || fail 'whisper.cpp HEAD does not match pinned revision.'
IOS_SYSROOT=$(xcrun --sdk iphoneos --show-sdk-path)
NCPU=$(sysctl -n hw.ncpu 2>/dev/null || echo 4)

{
  printf 'whisper.cpp iOS arm64 static build\n'
  printf 'Revision: %s\n' "$WHISPER_REV"
  printf 'SDK: %s\n' "$IOS_SYSROOT"
  sw_vers
  xcodebuild -version
  cmake --version | head -n 1
} > "$EVIDENCE/manifest.txt"

rm -rf "$CMAKE_BUILD" "$STAGE"
cmake -S "$SRC" -B "$CMAKE_BUILD" \
  -DCMAKE_SYSTEM_NAME=iOS \
  -DCMAKE_OSX_SYSROOT="$IOS_SYSROOT" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF \
  -DWHISPER_BUILD_EXAMPLES=OFF \
  -DWHISPER_BUILD_TESTS=OFF \
  -DWHISPER_BUILD_SERVER=OFF \
  -DWHISPER_COREML=OFF \
  -DGGML_METAL=ON \
  -DGGML_METAL_EMBED_LIBRARY=ON \
  -DGGML_ACCELERATE=ON \
  -DGGML_BLAS=ON \
  -DGGML_OPENMP=OFF

cmake --build "$CMAKE_BUILD" --config Release -j"$NCPU"

STATIC_LIBS=()
while IFS= read -r lib; do
  STATIC_LIBS+=("$lib")
done < <(find "$CMAKE_BUILD" -name '*.a' ! -path '*/CMakeFiles/*' | sort)

[[ ${#STATIC_LIBS[@]} -gt 0 ]] || fail 'No static libraries produced by whisper.cpp CMake build.'
printf 'Linking static libs:\n'
printf '  %s\n' "${STATIC_LIBS[@]}"

mkdir -p "$FW_DIR/Headers" "$FW_DIR/Modules"
xcrun libtool -static -o "$FW_DIR/whisper" "${STATIC_LIBS[@]}"

cp "$SRC/include/whisper.h" "$FW_DIR/Headers/"
cp "$SRC"/ggml/include/*.h "$FW_DIR/Headers/"

{
  printf 'framework module whisper {\n'
  printf '    header "whisper.h"\n'
  printf '    header "ggml.h"\n'
  [[ -f "$FW_DIR/Headers/ggml-alloc.h" ]] && printf '    header "ggml-alloc.h"\n'
  [[ -f "$FW_DIR/Headers/ggml-backend.h" ]] && printf '    header "ggml-backend.h"\n'
  [[ -f "$FW_DIR/Headers/ggml-metal.h" ]] && printf '    header "ggml-metal.h"\n'
  printf '    export *\n'
  printf '}\n'
} > "$FW_DIR/Modules/module.modulemap"

cat > "$FW_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>whisper</string>
	<key>CFBundleIdentifier</key>
	<string>org.ggml.whisper</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>whisper</string>
	<key>CFBundlePackageType</key>
	<string>FMWK</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>MinimumOSVersion</key>
	<string>26.0</string>
	<key>CFBundleSupportedPlatforms</key>
	<array>
		<string>iPhoneOS</string>
	</array>
</dict>
</plist>
PLIST
plutil -lint "$FW_DIR/Info.plist"

rm -rf "$XCFRAMEWORK" "$ARCHIVE" "$ARCHIVE.sha256"
xcodebuild -create-xcframework \
  -framework "$FW_DIR" \
  -output "$XCFRAMEWORK"

plutil -lint "$XCFRAMEWORK/Info.plist"
COPYFILE_DISABLE=1 tar -cJf "$ARCHIVE" -C "$POD_DIR" whisper.xcframework
(cd "$ARTIFACTS" && shasum -a 256 "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")

printf 'Built whisper.xcframework at %s\n' "$XCFRAMEWORK"
cat "$ARCHIVE.sha256"
