#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
OUT="$(mktemp -d /tmp/orvex-glass-trace.XXXXXX)"
trap 'rm -rf "$OUT"' EXIT
# The complete recorder (including UIKit import and every file/queue branch)
# must disappear when the production macro is disabled.
clang++ -E -P -Wno-pragma-once-outside-header -x c++ -DORVEX_TEST_DIAGNOSTICS=0 \
  ios/OrvexRN/OrvexGlassTrace.h > "$OUT/production.txt"
test -z "$(cat "$OUT/production.txt")"
echo 'glass trace production compile-out passed'
