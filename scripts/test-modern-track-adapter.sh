#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/modern-track-adapter
xcrun clang++ -std=c++17 -fobjc-arc -Wall -Wextra -Werror -framework Foundation prototypes/modern-rn-adapter/TrackAdapterHost.mm -o build/modern-track-adapter/host
build/modern-track-adapter/host
