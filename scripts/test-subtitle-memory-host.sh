#!/bin/bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
mkdir -p build/subtitle-memory-host
xcrun clang -fobjc-arc -framework Foundation __tests__/native/OrvexSubtitleMemoryHost.m -o build/subtitle-memory-host/probe
# Unique isolated fixture directory; never an existing app support directory.
FIXTURE="$(mktemp -d "${TMPDIR:-/tmp}/orvex-subtitle-memory.XXXXXX")/fixture"
# Generated fixtures include intentionally cyclic symlinks; keep them outside repo traversal.
trap 'rm -rf "$(dirname "$FIXTURE")"' EXIT
build/subtitle-memory-host/probe "$FIXTURE"
