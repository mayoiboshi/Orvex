#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
XCFRAMEWORK="$ROOT/local_pods/LibTorrent/orvex_libtorrent.xcframework"

if [[ -d "$XCFRAMEWORK" ]]; then
  printf 'Found %s\n' "$XCFRAMEWORK"
  exit 0
fi

exec bash "$ROOT/scripts/build-libtorrent-ios.sh"
