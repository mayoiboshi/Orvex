#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
OUT="$(mktemp -d /tmp/orvex-gesture-policy.XXXXXX)"
trap 'rm -rf "$OUT"' EXIT
clang++ -std=c++17 -Wall -Wextra -Werror scripts/test-gesture-policy.cpp -o "$OUT/test"
"$OUT/test"
echo 'gesture policy host tests passed'
