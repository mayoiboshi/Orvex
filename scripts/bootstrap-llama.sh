#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
POD_DIR="${ROOT_DIR}/local_pods/LlamaCpp"
FRAMEWORK_PATH="${POD_DIR}/llama.xcframework"
BINARY="${FRAMEWORK_PATH}/ios-arm64/llama.framework/llama"
ARCHIVE="${ROOT_DIR}/build/LlamaCpp/artifacts/llama-ios-arm64.xcframework.tar.xz"
ARCHIVE_SHA="${ARCHIVE}.sha256"

if [[ -f "${FRAMEWORK_PATH}/Info.plist" && -f "${BINARY}" ]]; then
  plutil -lint "${FRAMEWORK_PATH}/Info.plist" >/dev/null
  echo 'Existing local llama.xcframework arm64 slice verified.'
  exit 0
fi

if [[ -f "${ARCHIVE}" ]]; then
  if [[ -f "${ARCHIVE_SHA}" ]]; then
    expected="$(awk '{print $1}' "${ARCHIVE_SHA}")"
    actual="$(shasum -a 256 "${ARCHIVE}" | awk '{print $1}')"
    [[ -n "${expected}" && "${expected}" == "${actual}" ]] || {
      echo "Checksum mismatch for ${ARCHIVE}." >&2
      exit 1
    }
  fi
  mkdir -p "${POD_DIR}"
  rm -rf "${FRAMEWORK_PATH}"
  tar -xf "${ARCHIVE}" -C "${POD_DIR}" llama.xcframework
  plutil -lint "${FRAMEWORK_PATH}/Info.plist" >/dev/null
  [[ -f "${BINARY}" ]] || {
    echo 'Missing arm64 slice in extracted llama.xcframework.' >&2
    exit 1
  }
  echo 'Extracted and verified llama.xcframework from build/LlamaCpp/artifacts.'
  exit 0
fi

echo "Missing local llama.xcframework and archive: ${ARCHIVE}" >&2
echo "Run './scripts/build-llama-ios.sh' first." >&2
exit 1
