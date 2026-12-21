#!/bin/bash
# Publisher credentials are injected into the built bundle before code signing.
# Do not enable tracing: a configured key must not appear in build logs.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
[[ $# == 1 ]] || { echo 'Usage: configure-providers.bash /path/to/MetaZ.app' >&2; exit 2; }
plist="$1/Contents/PlugIns/TheTVDB.mzsearchprovider/Contents/Info.plist"
[[ -f "$plist" ]] || { echo 'TheTVDB plugin Info.plist was not built.' >&2; exit 1; }
config=${METAZ_PROVIDER_KEYS_FILE:-"$root/Config/ProviderKeys.local.plist"}
key=${METAZ_TVDB_PROJECT_API_KEY:-}
if [[ -z "$key" && -f "$config" ]]; then
    plutil -lint "$config" >/dev/null
    key=$(/usr/libexec/PlistBuddy -c 'Print :TVDBProjectAPIKey' "$config")
fi
# Clear a previous injected value even when rebuilding without a configuration.
plutil -remove MZTVDBProjectAPIKey "$plist" >/dev/null 2>&1 || true
if [[ -n "$key" ]]; then
    plutil -insert MZTVDBProjectAPIKey -string "$key" "$plist"
    echo 'TheTVDB publisher key configured (value omitted).'
else
    echo 'TheTVDB project key is unconfigured; TMDB remains available.'
fi
