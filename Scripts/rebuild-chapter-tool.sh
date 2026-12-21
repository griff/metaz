#!/bin/bash
# Rebuild the bundled static, universal mp4chaps. Requires cmake (brew install cmake).
set -euo pipefail
cd "$(dirname "$0")/.."
commit=86b5aaf13d03291873608af559fe0399efe898f4
checksum=b5a52180b16eea6716e332a729a60ee0312623a0b175f1c5ae356bd0ab3a6842
cache="$PWD/build/dependencies"
mkdir -p "$cache"
archive="$cache/mp4v2-$commit.tar.gz"
if [[ ! -f "$archive" ]]; then
    curl --fail --location --retry 3 --proto '=https' \
        "https://github.com/enzo1982/mp4v2/archive/$commit.tar.gz" -o "$archive.download"
    mv "$archive.download" "$archive"
fi
printf '%s  %s\n' "$checksum" "$archive" | shasum -a 256 --check
stage=$(mktemp -d "$cache/chapter.XXXXXX")
trap 'rm -rf "$stage"' EXIT
tar -xzf "$archive" -C "$stage" --strip-components=1
patch -d "$stage" -p0 < Plugins/AtomicParsley/resources/mp4v2-trunk-r479-custom-chaps.patch
patch -d "$stage" -p1 < Plugins/AtomicParsley/resources/mp4v2-chapter-bounds.patch
cmake -S "$stage" -B "$stage/build" -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_SHARED=OFF -DBUILD_UTILS=ON -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    '-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64' -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0
cmake --build "$stage/build" --target mp4chaps --parallel 8
for arch in arm64 x86_64; do lipo "$stage/build/mp4chaps" -verify_arch "$arch"; done
install -m 755 "$stage/build/mp4chaps" Plugins/AtomicParsley/resources/mp4chaps
