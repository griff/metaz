#!/bin/bash
# Produce upstream release assets from the final, already signed application.
# An EdDSA key is optional for local artifacts and mandatory for publishing.
set -euo pipefail
cd "$(dirname "$0")/.."
app=${1:-"$PWD/build/Release/MetaZ.app"}
[[ -d "$app/Contents" ]] || { echo 'Build MetaZ before packaging.' >&2; exit 2; }
out=$(cd "$(dirname "$app")" && pwd)
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
archive="$out/MetaZ-$version.zip"
work=$(mktemp -d "$out/.release.XXXXXX")
trap 'rm -rf "$work"' EXIT
# Sign only after notarization/stapling, if performed, so the signature covers final bytes.
ditto -c -k --keepParent "$app" "$archive"
mkdir "$work/DSYMS"
for symbols in "$out"/*.dSYM; do
    [[ -d "$symbols" ]] || continue
    ditto "$symbols" "$work/DSYMS/$(basename "$symbols")"
done
ditto -c -k "$work/DSYMS" "$out/MetaZ-$version+dSYM.zip"
signature=
if [[ -n "${SPARKLE_ED_PRIVATE_KEY:-}" ]]; then
    [[ -n "${METAZ_UPDATE_PUBLIC_KEY:-}" && "${METAZ_UPDATE_FEED_URL:-}" == https://* ]] || {
        echo 'A publisher key and HTTPS update feed are required when signing updates.' >&2; exit 2;
    }
    umask 077
    printf '%s' "$SPARKLE_ED_PRIVATE_KEY" > "$work/update-key"
    signature=$(build/dependencies/sparkle-tools/sign_update --ed-key-file "$work/update-key" -p "$archive")
fi
# Pass the signature through the environment, avoiding shell/JSON quoting problems.
METAZ_ARCHIVE_SIGNATURE="$signature" python3 - "$app" "$archive" "$out/MetaZ-$version.json" "$out/MetaZ-$version.xml" <<'PYTHON'
import json, os, pathlib, plistlib, sys
from xml.sax.saxutils import quoteattr
app, archive, metadata, enclosure = map(pathlib.Path, sys.argv[1:])
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
values = {'version': info['CFBundleVersion'], 'shortVersionString': info['CFBundleShortVersionString'],
          'size': archive.stat().st_size, 'minimumSystemVersion': info['LSMinimumSystemVersion']}
signature = os.environ.get('METAZ_ARCHIVE_SIGNATURE', '')
if signature:
    values['edSignature'] = signature
    attrs = {'sparkle:version': values['version'], 'sparkle:shortVersionString': values['shortVersionString'],
             'length': str(values['size']), 'sparkle:edSignature': signature}
    enclosure.write_text('<enclosure ' + ' '.join(k + '=' + quoteattr(str(v)) for k, v in attrs.items()) + '/>\n')
metadata.write_text(json.dumps(values, indent=2) + '\n')
PYTHON
if [[ -n "${GITHUB_ENV:-}" && -n "$signature" ]]; then echo 'RELEASE_READY=true' >> "$GITHUB_ENV"; fi
if [[ -z "$signature" ]]; then echo 'Packaged local artifacts; publishing requires the EdDSA publisher configuration.'; fi
