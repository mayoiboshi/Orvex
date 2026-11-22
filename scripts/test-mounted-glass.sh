#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
OUT="$(mktemp -d /tmp/orvex-mounted-glass.XXXXXX)"
trap 'rm -rf "$OUT"' EXIT
clang++ -std=c++17 -Wall -Wextra -Werror scripts/test-mounted-glass.cpp -o "$OUT/test"
"$OUT/test"
