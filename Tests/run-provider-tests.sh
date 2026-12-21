#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Tests/build-framework.sh
for provider in TheTVDB TheMovieDb; do
    fixture=TVDBTests; [[ "$provider" == TheMovieDb ]] && fixture=TMDBTests
    xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path build/tests/ModuleCache \
        -F build/Release -framework MetaZKit -Xlinker -rpath -Xlinker "$PWD/build/Release" \
        Plugins/"$provider"/src/*.swift "Tests/$fixture.swift" -o "build/tests/$provider-fixtures"
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" "build/tests/$provider-fixtures"
done
