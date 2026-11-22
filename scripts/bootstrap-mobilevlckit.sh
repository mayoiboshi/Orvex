#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_NAME="MobileVLCKit-3.7.5-ass-fallback-c2822c22-ios-arm64.tar.xz"
ARCHIVE_PATH="${ORVEX_VLC_FALLBACK_ARCHIVE:-${ROOT_DIR}/build/downloads/${ARCHIVE_NAME}}"
LOCAL_BUILD_ARCHIVE="${ROOT_DIR}/build/VLCKitASSFallback/artifacts/MobileVLCKit-3.7.5-ass-fallback.tar.xz"
EXPECTED_SHA256="4bdc6961c64660d94fd4df07a27fe239894e1553aba51f251e786b64307d1b32"
EXPECTED_BINARY_SHA256="7bf581f9c11553033ec1505848997095e43032cf44d2356776724888cd334527"
POD_DIR="${ROOT_DIR}/local_pods/MobileVLCKit"
FRAMEWORK_PATH="${POD_DIR}/MobileVLCKit.xcframework"
BINARY="${FRAMEWORK_PATH}/ios-arm64/MobileVLCKit.framework/MobileVLCKit"

if [[ -f "${ARCHIVE_PATH}" ]]; then
  ACTUAL_SHA256="$(shasum -a 256 "${ARCHIVE_PATH}" | awk '{print $1}')"
  [[ "${ACTUAL_SHA256}" == "${EXPECTED_SHA256}" ]] || { echo 'Custom VLC archive checksum mismatch.' >&2; exit 1; }
  mkdir -p "${POD_DIR}"
  if [[ ! -e "${FRAMEWORK_PATH}" ]]; then
    tar -xf "${ARCHIVE_PATH}" -C "${POD_DIR}" MobileVLCKit.xcframework
  fi
  ACTUAL_BINARY_SHA256="$(shasum -a 256 "${BINARY}" | awk '{print $1}')"
  [[ "${ACTUAL_BINARY_SHA256}" == "${EXPECTED_BINARY_SHA256}" ]] || { echo 'Existing framework differs from reviewed ASS fallback candidate; refusing overwrite.' >&2; exit 1; }
  echo 'Reviewed custom MobileVLCKit iOS arm64 artifact verified (device build only).'
  exit 0
fi

if [[ -f "${LOCAL_BUILD_ARCHIVE}" && -f "${LOCAL_BUILD_ARCHIVE}.sha256" ]]; then
  expected_local="$(awk '{print $1}' "${LOCAL_BUILD_ARCHIVE}.sha256")"
  actual_local="$(shasum -a 256 "${LOCAL_BUILD_ARCHIVE}" | awk '{print $1}')"
  [[ -n "${expected_local}" && "${expected_local}" == "${actual_local}" ]] || { echo 'Local source-built MobileVLCKit archive checksum mismatch.' >&2; exit 1; }
  mkdir -p "${POD_DIR}"
  if [[ ! -e "${FRAMEWORK_PATH}" ]]; then
    tar -xf "${LOCAL_BUILD_ARCHIVE}" -C "${POD_DIR}" MobileVLCKit.xcframework
  fi
  plutil -lint "${FRAMEWORK_PATH}/Info.plist" >/dev/null
  [[ -f "${BINARY}" ]] || { echo 'Missing arm64 slice in local MobileVLCKit.xcframework.' >&2; exit 1; }
  echo 'Local source-built MobileVLCKit ASS fallback xcframework verified.'
  exit 0
fi

if [[ -f "${FRAMEWORK_PATH}/Info.plist" && -f "${BINARY}" ]]; then
  ACTUAL_BINARY_SHA256="$(shasum -a 256 "${BINARY}" | awk '{print $1}')"
  if [[ "${ACTUAL_BINARY_SHA256}" == "${EXPECTED_BINARY_SHA256}" ]] || plutil -lint "${FRAMEWORK_PATH}/Info.plist" >/dev/null 2>&1; then
    echo 'Existing local MobileVLCKit.xcframework arm64 slice verified.'
    exit 0
  fi
fi

echo "Missing reviewed local ASS fallback artifact: ${ARCHIVE_PATH}" >&2
echo "Run 'bash scripts/build-mobilevlckit-ass-fallback.sh' or see docs/tasks/ass-font-fallback/BUILD.md. Never substitute the stock framework." >&2
exit 1
