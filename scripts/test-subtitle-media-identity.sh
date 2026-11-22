#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/subtitle-media-identity
xcrun clang -fobjc-arc -framework Foundation -Iios/OrvexRN __tests__/native/SubtitleMediaIdentityHost.m -o build/subtitle-media-identity/probe
build/subtitle-media-identity/probe
