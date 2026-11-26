#!/usr/bin/env bash
# Build reproducible llama.cpp iOS arm64 dynamic XCFramework with embedded Metal shaders.
# Exporting only _llama_* prevents ggml symbol collisions with static whisper.xcframework.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${ORVEX_LLAMA_BUILD_DIR:-"$ROOT/build/LlamaCpp"}
SRC="$WORK/source/llama.cpp"
CMAKE_BUILD="$WORK/cmake-iphoneos-arm64"
STAGE="$WORK/stage-iphoneos"
FW_DIR="$STAGE/llama.framework"
ARTIFACTS="$WORK/artifacts"
EVIDENCE="$WORK/evidence"
POD_DIR="$ROOT/local_pods/LlamaCpp"
XCFRAMEWORK="$POD_DIR/llama.xcframework"
ARCHIVE="$ARTIFACTS/llama-ios-arm64.xcframework.tar.xz"

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[[ $(uname -s) == Darwin ]] || fail 'A macOS Xcode host is required.'
for tool in git cmake xcodebuild xcrun clang++ nm plutil tar xz shasum; do
  command -v "$tool" >/dev/null || fail "Missing required tool: $tool"
done

mkdir -p "$WORK/source" "$ARTIFACTS" "$EVIDENCE" "$POD_DIR"

LLAMA_REV=7d9b931df9bb7c689f067a7fed23e7f5253951f6
if [[ ! -d "$SRC/.git" ]]; then
  git clone --no-checkout https://github.com/ggml-org/llama.cpp.git "$SRC"
  git -C "$SRC" checkout --detach "$LLAMA_REV"
fi

[[ $(git -C "$SRC" rev-parse HEAD) == "$LLAMA_REV" ]] || fail 'llama.cpp HEAD does not match pinned revision.'
IOS_SYSROOT=$(xcrun --sdk iphoneos --show-sdk-path)
NCPU=$(sysctl -n hw.ncpu 2>/dev/null || echo 4)

{
  printf 'llama.cpp iOS arm64 dynamic framework build\n'
  printf 'Revision: %s\n' "$LLAMA_REV"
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
  -DLLAMA_BUILD_COMMON=OFF \
  -DLLAMA_BUILD_EXAMPLES=OFF \
  -DLLAMA_BUILD_TESTS=OFF \
  -DLLAMA_BUILD_SERVER=OFF \
  -DLLAMA_BUILD_TOOLS=OFF \
  -DLLAMA_BUILD_APP=OFF \
  -DLLAMA_OPENSSL=OFF \
  -DGGML_METAL=ON \
  -DGGML_METAL_EMBED_LIBRARY=ON \
  -DGGML_ACCELERATE=ON \
  -DGGML_BLAS=ON \
  -DGGML_OPENMP=OFF

cmake --build "$CMAKE_BUILD" --config Release --target llama -j"$NCPU"

STATIC_LIBS=()
while IFS= read -r lib; do
  STATIC_LIBS+=("$lib")
done < <(find "$CMAKE_BUILD" -name '*.a' ! -path '*/CMakeFiles/*' | sort)

[[ ${#STATIC_LIBS[@]} -gt 0 ]] || fail 'No static libraries produced by llama.cpp CMake build.'
printf 'Linking static archives into dynamic llama.framework:\n'
printf '  %s\n' "${STATIC_LIBS[@]}"

mkdir -p "$FW_DIR/Headers" "$FW_DIR/Modules"

xcrun clang++ -dynamiclib \
  -arch arm64 \
  -isysroot "$IOS_SYSROOT" \
  -miphoneos-version-min=26.0 \
  -install_name @rpath/llama.framework/llama \
  -Wl,-all_load "${STATIC_LIBS[@]}" \
  -Wl,-exported_symbol,'_llama_*' \
  -framework Foundation \
  -framework Accelerate \
  -framework Metal \
  -framework MetalKit \
  -o "$FW_DIR/llama"

cp "$SRC/include/llama.h" "$FW_DIR/Headers/"
[[ -f "$SRC/include/llama-cpp.h" ]] && cp "$SRC/include/llama-cpp.h" "$FW_DIR/Headers/"
cp "$SRC"/ggml/include/*.h "$FW_DIR/Headers/"

{
  printf 'framework module llama {\n'
  printf '    header "llama.h"\n'
  printf '    header "ggml.h"\n'
  [[ -f "$FW_DIR/Headers/ggml-alloc.h" ]] && printf '    header "ggml-alloc.h"\n'
  [[ -f "$FW_DIR/Headers/ggml-backend.h" ]] && printf '    header "ggml-backend.h"\n'
  [[ -f "$FW_DIR/Headers/ggml-cpu.h" ]] && printf '    header "ggml-cpu.h"\n'
  [[ -f "$FW_DIR/Headers/ggml-metal.h" ]] && printf '    header "ggml-metal.h"\n'
  [[ -f "$FW_DIR/Headers/ggml-opt.h" ]] && printf '    header "ggml-opt.h"\n'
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
	<string>llama</string>
	<key>CFBundleIdentifier</key>
	<string>org.ggml.llama</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>llama</string>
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

nm -gU "$FW_DIR/llama" | grep -q '_llama_model_load_from_file' || fail 'Missing exported _llama_model_load_from_file.'
nm -gU "$FW_DIR/llama" | grep -q '_llama_decode' || fail 'Missing exported _llama_decode.'
if nm -gU "$FW_DIR/llama" | grep -q ' _ggml_'; then
  fail 'Unexpected exported _ggml_* symbol leaked from llama.framework.'
fi

rm -rf "$XCFRAMEWORK" "$ARCHIVE" "$ARCHIVE.sha256"
xcodebuild -create-xcframework \
  -framework "$FW_DIR" \
  -output "$XCFRAMEWORK"

plutil -lint "$XCFRAMEWORK/Info.plist"
COPYFILE_DISABLE=1 tar -cJf "$ARCHIVE" -C "$POD_DIR" llama.xcframework
(cd "$ARTIFACTS" && shasum -a 256 "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")

printf 'Built dynamic llama.xcframework at %s\n' "$XCFRAMEWORK"
cat "$ARCHIVE.sha256"
