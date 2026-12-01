#!/usr/bin/env bash
# Build reproducible libtorrent-rasterbar 2.0.11 + OpenSSL 3 iOS arm64 dynamic XCFramework.
# Exporting only _orvex_lt_* prevents Boost/OpenSSL/C++ symbol collisions with RN Pods or VLCKit.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${ORVEX_LIBTORRENT_BUILD_DIR:-"$ROOT/build/LibTorrent"}
SRC="$WORK/source"
OPENSSL_TAR="$SRC/openssl-3.4.0.tar.gz"
OPENSSL_SRC="$SRC/openssl-3.4.0"
OPENSSL_PREFIX="$WORK/openssl-iphoneos-arm64"
LT_TAR="$SRC/libtorrent-rasterbar-2.0.11.tar.gz"
LT_SRC="$SRC/libtorrent-rasterbar-2.0.11"
LT_BUILD="$WORK/cmake-iphoneos-arm64"
STAGE="$WORK/stage-iphoneos"
FW_DIR="$STAGE/orvex_libtorrent.framework"
BRIDGE_DIR="$ROOT/local_pods/LibTorrent/bridge"
POD_DIR="$ROOT/local_pods/LibTorrent"
XCFRAMEWORK="$POD_DIR/orvex_libtorrent.xcframework"
ARTIFACTS="$WORK/artifacts"
ARCHIVE="$ARTIFACTS/orvex_libtorrent-ios-arm64.xcframework.tar.xz"

OPENSSL_VERSION="3.4.0"
OPENSSL_URL="https://github.com/openssl/openssl/releases/download/openssl-3.4.0/openssl-3.4.0.tar.gz"
OPENSSL_MIRROR="https://www.openssl.org/source/openssl-3.4.0.tar.gz"
LT_VERSION="2.0.11"
LT_URL="https://github.com/arvidn/libtorrent/releases/download/v2.0.11/libtorrent-rasterbar-2.0.11.tar.gz"
LT_GIT="https://github.com/arvidn/libtorrent.git"

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[[ $(uname -s) == Darwin ]] || fail 'A macOS Xcode host is required.'
for tool in git curl cmake ninja xcodebuild xcrun clang++ nm plutil tar xz shasum perl; do
  command -v "$tool" >/dev/null || fail "Missing required tool: $tool"
done

BOOST_INC=""
for candidate in /opt/homebrew/opt/boost/include /usr/local/opt/boost/include; do
  if [[ -d "$candidate/boost" ]]; then
    BOOST_INC="$candidate"
    break
  fi
done
[[ -n "$BOOST_INC" ]] || fail 'Boost headers not found. Run: brew install boost'

IOS_SYSROOT=$(xcrun --sdk iphoneos --show-sdk-path)
CC_IOS=$(xcrun --sdk iphoneos --find clang)
CXX_IOS=$(xcrun --sdk iphoneos --find clang++)
NCPU=$(sysctl -n hw.ncpu 2>/dev/null || echo 4)

mkdir -p "$SRC" "$ARTIFACTS" "$POD_DIR"

if [[ ! -f "$OPENSSL_TAR" ]]; then
  printf 'Downloading OpenSSL %s...\n' "$OPENSSL_VERSION"
  curl -fL --retry 5 --retry-all-errors "$OPENSSL_MIRROR" -o "$OPENSSL_TAR" || \
    curl -fL --retry 5 --retry-all-errors "$OPENSSL_URL" -o "$OPENSSL_TAR" || \
    git clone --depth 1 --branch openssl-3.4.0 https://github.com/openssl/openssl.git "$OPENSSL_SRC"
fi
if [[ ! -d "$OPENSSL_SRC" && -f "$OPENSSL_TAR" ]]; then
  tar -xzf "$OPENSSL_TAR" -C "$SRC"
fi

if [[ ! -d "$LT_SRC" ]]; then
  printf 'Fetching libtorrent-rasterbar %s...\n' "$LT_VERSION"
  if curl -fL --retry 5 --retry-all-errors "$LT_URL" -o "$LT_TAR"; then
    tar -xzf "$LT_TAR" -C "$SRC"
  else
    rm -f "$LT_TAR"
    git clone --depth 1 --branch "v${LT_VERSION}" --recurse-submodules "$LT_GIT" "$LT_SRC"
  fi
fi

# 1. Build OpenSSL 3 static arm64 for iPhoneOS if missing
if [[ ! -f "$OPENSSL_PREFIX/lib/libssl.a" || ! -f "$OPENSSL_PREFIX/lib/libcrypto.a" ]]; then
  printf 'Building static OpenSSL %s for iPhoneOS arm64...\n' "$OPENSSL_VERSION"
  rm -rf "$WORK/openssl-build" "$OPENSSL_PREFIX"
  cp -R "$OPENSSL_SRC" "$WORK/openssl-build"
  pushd "$WORK/openssl-build" >/dev/null
  CROSS_TOP="$(xcode-select -p)/Platforms/iPhoneOS.platform/Developer"
  CROSS_SDK="$(basename "$IOS_SYSROOT")"
  export CROSS_TOP CROSS_SDK
  CC="$CC_IOS -arch arm64 -isysroot $IOS_SYSROOT -miphoneos-version-min=26.0 -fvisibility=hidden" \
  ./Configure ios64-xcrun \
    no-shared no-tests no-apps no-docs no-dso no-ui-console no-async \
    --prefix="$OPENSSL_PREFIX" \
    --openssldir="$OPENSSL_PREFIX/ssl"
  make -j"$NCPU" build_libs
  make install_sw
  popd >/dev/null
  unset CROSS_TOP CROSS_SDK
fi

# 2. Build static libtorrent-rasterbar 2.0.11 for iPhoneOS arm64
if [[ ! -f "$LT_BUILD/libtorrent-rasterbar.a" ]]; then
  printf 'Building static libtorrent-rasterbar %s for iPhoneOS arm64...\n' "$LT_VERSION"
  rm -rf "$LT_BUILD"
  cmake -G Ninja -S "$LT_SRC" -B "$LT_BUILD" \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$IOS_SYSROOT" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_CXX_STANDARD=17 \
    -DCMAKE_CXX_VISIBILITY_PRESET=hidden \
    -DCMAKE_C_VISIBILITY_PRESET=hidden \
    -DCMAKE_VISIBILITY_INLINES_HIDDEN=ON \
    -DBUILD_SHARED_LIBS=OFF \
    -Dstatic_runtime=OFF \
    -Dencryption=ON \
    -Dgnutls=OFF \
    -Ddeprecated-functions=OFF \
    -Dbuild_tests=OFF \
    -Dbuild_examples=OFF \
    -Dbuild_tools=OFF \
    -Dpython-bindings=OFF \
    -DOPENSSL_ROOT_DIR="$OPENSSL_PREFIX" \
    -DOPENSSL_INCLUDE_DIR="$OPENSSL_PREFIX/include" \
    -DOPENSSL_SSL_LIBRARY="$OPENSSL_PREFIX/lib/libssl.a" \
    -DOPENSSL_CRYPTO_LIBRARY="$OPENSSL_PREFIX/lib/libcrypto.a" \
    -DOPENSSL_USE_STATIC_LIBS=ON \
    -DBoost_INCLUDE_DIR="$BOOST_INC"
  cmake --build "$LT_BUILD" --config Release -j"$NCPU"
fi

# 3. Compile pure-C ABI bridge and link dynamic framework exporting only _orvex_lt_*
rm -rf "$STAGE"
mkdir -p "$FW_DIR/Headers" "$FW_DIR/Modules"

"$CXX_IOS" -std=c++17 -O2 -fPIC -fvisibility=hidden \
  -arch arm64 -isysroot "$IOS_SYSROOT" -miphoneos-version-min=26.0 \
  -DTORRENT_USE_OPENSSL -DTORRENT_NO_DEPRECATE -DBOOST_ASIO_ENABLE_CANCELIO \
  -I"$BRIDGE_DIR" \
  -I"$LT_SRC/include" \
  -I"$LT_BUILD" \
  -I"$OPENSSL_PREFIX/include" \
  -I"$BOOST_INC" \
  -c "$BRIDGE_DIR/orvex_libtorrent.cpp" \
  -o "$STAGE/orvex_libtorrent_bridge.o"

STATIC_LIBS=()
while IFS= read -r lib; do
  STATIC_LIBS+=("$lib")
done < <(find "$LT_BUILD" -name '*.a' ! -path '*/CMakeFiles/*' | sort)
[[ ${#STATIC_LIBS[@]} -gt 0 ]] || fail 'No libtorrent static libraries found.'

"$CXX_IOS" -dynamiclib \
  -arch arm64 \
  -isysroot "$IOS_SYSROOT" \
  -miphoneos-version-min=26.0 \
  -install_name @rpath/orvex_libtorrent.framework/orvex_libtorrent \
  "$STAGE/orvex_libtorrent_bridge.o" \
  "${STATIC_LIBS[@]}" \
  "$OPENSSL_PREFIX/lib/libssl.a" \
  "$OPENSSL_PREFIX/lib/libcrypto.a" \
  -Wl,-exported_symbol,'_orvex_lt_*' \
  -framework Foundation \
  -framework Security \
  -framework SystemConfiguration \
  -o "$FW_DIR/orvex_libtorrent"

cp "$BRIDGE_DIR/orvex_libtorrent.h" "$FW_DIR/Headers/"
cat > "$FW_DIR/Modules/module.modulemap" <<'MAP'
framework module orvex_libtorrent {
    header "orvex_libtorrent.h"
    export *
}
MAP

cat > "$FW_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>orvex_libtorrent</string>
	<key>CFBundleIdentifier</key>
	<string>dev.orvex.libtorrent</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>orvex_libtorrent</string>
	<key>CFBundlePackageType</key>
	<string>FMWK</string>
	<key>CFBundleShortVersionString</key>
	<string>2.0.11</string>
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

nm -gU "$FW_DIR/orvex_libtorrent" | grep -q '_orvex_lt_session_create' || fail 'Missing exported _orvex_lt_session_create.'
if nm -gU "$FW_DIR/orvex_libtorrent" | grep -qE ' _(SSL_|EVP_|libtorrent|boost)'; then
  fail 'Unexpected internal OpenSSL/Boost/libtorrent symbols leaked!'
fi

rm -rf "$XCFRAMEWORK" "$ARCHIVE" "$ARCHIVE.sha256"
xcodebuild -create-xcframework \
  -framework "$FW_DIR" \
  -output "$XCFRAMEWORK"

plutil -lint "$XCFRAMEWORK/Info.plist"
COPYFILE_DISABLE=1 tar -cJf "$ARCHIVE" -C "$POD_DIR" orvex_libtorrent.xcframework
(cd "$ARTIFACTS" && shasum -a 256 "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")

printf 'Built dynamic orvex_libtorrent.xcframework at %s\n' "$XCFRAMEWORK"
cat "$ARCHIVE.sha256"
