#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Tests/ProviderConfigTests.sh
Tests/build-framework.sh TheTVDB TheMovieDb
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path build/tests/ModuleCache \
    -F build/Release -framework MetaZKit -Xlinker -rpath -Xlinker "$PWD/build/Release" \
    Plugins/TheTVDB/src/*.swift Tests/TokenConfigTests.swift -o build/tests/token-config
DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/token-config
for provider in TheTVDB TheMovieDb; do
    xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path build/tests/ModuleCache -F build/Release -framework MetaZKit \
        -Xlinker -rpath -Xlinker "$PWD/build/Release" \
        Plugins/"$provider"/src/*.swift Tests/ProviderLifecycleTests.swift -o "build/tests/$provider-lifecycle"
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" "build/tests/$provider-lifecycle"
done
provider_app=$(mktemp -d "$PWD/build/tests/provider-loading.XXXXXX")/ProviderLoading.app
mkdir -p "$provider_app/Contents/MacOS" "$provider_app/Contents/PlugIns"
cat > "$provider_app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.metaz.tests.ProviderLoading</string>
<key>CFBundleExecutable</key><string>provider-loading</string>
</dict></plist>
PLIST
for provider in TheTVDB TheMovieDb; do
    ditto "build/Release/$provider.mzsearchprovider" "$provider_app/Contents/PlugIns/$provider.mzsearchprovider"
done
xcrun clang -fobjc-arc -fobjc-arc-exceptions -framework Cocoa -framework MetaZKit -F build/Release \
    Tests/ProviderLoadingTests.m -o "$provider_app/Contents/MacOS/provider-loading"
DYLD_FRAMEWORK_PATH="$PWD/build/Release" "$provider_app/Contents/MacOS/provider-loading"
