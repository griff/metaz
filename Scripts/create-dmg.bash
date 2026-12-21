#!/bin/bash
# Package only the supplied app and installation files, never the build directory.
set -euo pipefail
if [[ $# != 2 || ! -d "$1/Contents" || "$2" != *.dmg ]]; then
    echo 'Usage: bash Scripts/create-dmg.bash APP_PATH OUTPUT.dmg' >&2
    exit 2
fi
app=$(cd "$1" && pwd)
output_dir=$(dirname "$2")
mkdir -p "$output_dir"
output="$(cd "$output_dir" && pwd)/$(basename "$2")"
repo=$(cd "$(dirname "$0")/.." && pwd)
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
work=$(mktemp -d "$(dirname "$output")/.metaz-dmg.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/contents"
ditto "$app" "$work/contents/MetaZ.app"
ln -s /Applications "$work/contents/Applications"
ditto "$repo/License.txt" "$work/contents/License.txt"
cat > "$work/contents/Install.txt" <<'INSTALL'
Install MetaZ

1. Drag MetaZ.app onto the Applications folder shortcut.
2. Eject the MetaZ disk image.
3. Open MetaZ from Applications.

Requires macOS 12 Monterey or later.
INSTALL
# HFS+ works on all supported macOS versions; UDZO is compressed and read-only.
hdiutil create -srcfolder "$work/contents" -volname "MetaZ $version" \
    -fs HFS+ -format UDZO "$work/MetaZ.dmg"
hdiutil verify "$work/MetaZ.dmg"
# Replace an earlier image only after the new image is complete and verified.
mv -f "$work/MetaZ.dmg" "$output"
