#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/modern-session
xcrun clang++ -std=c++17 -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreFoundation prototypes/modern-rn-adapter/SessionHost.mm -o build/modern-session/host
build/modern-session/host
