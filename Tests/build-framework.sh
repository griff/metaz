#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
for module in google-toolbox-for-mac asi-http-request; do
    if [[ "$module" == asi-http-request && ! -f Framework/src/MZHTTPRequest.m ]]; then continue; fi
    if [[ ! -f "Externals/$module/.git" && ! -d "Externals/$module/.git" ]]; then
        git submodule update --init "Externals/$module"
    fi
done
for scheme in MetaZKit "$@"; do
    xcodebuild -project MetaZ.xcodeproj -scheme "$scheme" -configuration Release \
        -derivedDataPath "$PWD/build/TestDerivedData" -destination 'generic/platform=macOS' \
        "SYMROOT=$PWD/build" "ARCHS=$(uname -m)" ONLY_ACTIVE_ARCH=YES \
        MACOSX_DEPLOYMENT_TARGET=12.0 SWIFT_VERSION=5.0 CODE_SIGNING_ALLOWED=NO build \
        > "build/tests/$scheme-build.log" 2>&1 || { tail -70 "build/tests/$scheme-build.log"; exit 1; }
done
