#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
git submodule update --init Externals/google-toolbox-for-mac
version=2.11.0
checksum=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
cache="$PWD/build/dependencies"
framework="$PWD/Carthage/Build/Mac/Sparkle.framework"
if [[ -f "$framework/Resources/Info.plist" ]] && [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$framework/Resources/Info.plist")" == "$version" && -x "$cache/sparkle-tools/sign_update" ]]; then
    exit 0
fi
mkdir -p "$cache" "$(dirname "$framework")"
archive="$cache/Sparkle-$version.tar.xz"
if [[ ! -f "$archive" ]]; then
    curl --fail --location --retry 3 --proto '=https' --tlsv1.2 \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o "$archive.download"
    mv "$archive.download" "$archive"
fi
printf '%s  %s\n' "$checksum" "$archive" | shasum -a 256 --check
stage=$(mktemp -d "$cache/sparkle.XXXXXX")
trap 'rm -rf "$stage"' EXIT
tar -xJf "$archive" -C "$stage"
ditto "$stage/Sparkle.framework" "$framework"
ditto "$stage/bin" "$cache/sparkle-tools"
