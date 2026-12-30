#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Tests/build-framework.sh
xcrun clang -fobjc-arc -fobjc-arc-exceptions -fblocks -framework Cocoa -framework MetaZKit -I App/src -F build/Release \
    App/src/MZMetaSearcher.m Tests/SearchRankingTests.m -o build/tests/search-ranking
DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/search-ranking
xcrun clang -fobjc-arc -fobjc-arc-exceptions -fblocks -Wno-deprecated-declarations -framework Cocoa -framework MetaZKit \
    -I Plugins/AtomicParsley/src -F build/Release Plugins/AtomicParsley/src/APWriteManager.m Tests/WriteProgressTests.m -o build/tests/write-progress
progress_inputs=()
if command -v ffmpeg >/dev/null; then
    media=$(mktemp -d "$PWD/build/tests/progress.XXXXXX")/input.mp4
    ffmpeg -v error -f lavfi -i color=c=black:s=64x64:d=2 -c:v libx264 "$media"
    progress_inputs+=("$media")
fi
DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/write-progress "${progress_inputs[@]}"
xcrun clang -fobjc-arc -fobjc-arc-exceptions -fblocks -framework Cocoa -framework MetaZKit -I App/src -F build/Release \
    -Wl,-rpath,"$PWD/build/Release" App/src/MZMetaLoader.m App/src/NSUserDefaults+KeyPath.m Tests/MetaLoaderTests.m -o build/tests/meta-loader
DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/meta-loader
