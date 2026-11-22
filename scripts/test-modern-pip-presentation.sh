#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/modern-pip-presentation
xcrun clang++ -std=c++17 -fobjc-arc -Wall -Wextra -Werror -framework Foundation prototypes/modern-rn-adapter/PiPPresentationHost.mm -o build/modern-pip-presentation/host
build/modern-pip-presentation/host
xcrun --sdk iphoneos clang++ -target arm64-apple-ios26.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -fobjc-arc -fsyntax-only prototypes/modern-rn-adapter/OrvexPiPPresentation.mm
xcrun clang++ -DORVEX_ASS_POOL_PRESSURE=1 -std=c++17 -fobjc-arc -Wall -Wextra -Werror -framework Foundation prototypes/modern-rn-adapter/PiPPresentationHost.mm -o build/modern-pip-presentation/pool-pressure-host
build/modern-pip-presentation/pool-pressure-host
xcrun --sdk iphoneos clang++ -DORVEX_ASS_POOL_PRESSURE=1 -target arm64-apple-ios26.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -fobjc-arc -fsyntax-only prototypes/modern-rn-adapter/OrvexPiPPresentation.mm
