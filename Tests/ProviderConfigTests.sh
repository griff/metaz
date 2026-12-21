#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
work=$(mktemp -d "$PWD/build/tests/provider-config.XXXXXX")
trap 'rm -rf "$work"' EXIT
app="$work/Test.app"
plist="$app/Contents/PlugIns/TheTVDB.mzsearchprovider/Contents/Info.plist"
mkdir -p "$(dirname "$plist")"
cp Config/ProviderKeys.example.plist "$plist"
cp Config/ProviderKeys.example.plist "$work/keys.plist"
/usr/libexec/PlistBuddy -c 'Set :TVDBProjectAPIKey fixture-project-key' "$work/keys.plist"
METAZ_TVDB_PROJECT_API_KEY= METAZ_PROVIDER_KEYS_FILE="$work/keys.plist" \
    bash Scripts/configure-providers.bash "$app" > "$work/log"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :MZTVDBProjectAPIKey' "$plist")" == fixture-project-key ]]
! /usr/bin/grep -q fixture-project-key "$work/log"
METAZ_TVDB_PROJECT_API_KEY=fixture-environment-key METAZ_PROVIDER_KEYS_FILE="$work/keys.plist" \
    bash Scripts/configure-providers.bash "$app" > "$work/log"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :MZTVDBProjectAPIKey' "$plist")" == fixture-environment-key ]]
! /usr/bin/grep -q fixture-environment-key "$work/log"
METAZ_TVDB_PROJECT_API_KEY= METAZ_PROVIDER_KEYS_FILE="$work/missing.plist" \
    bash Scripts/configure-providers.bash "$app" > "$work/log"
! /usr/libexec/PlistBuddy -c 'Print :MZTVDBProjectAPIKey' "$plist" >/dev/null 2>&1
# The source example is never modified by configuration of a built bundle.
[[ "$(/usr/libexec/PlistBuddy -c 'Print :TVDBProjectAPIKey' Config/ProviderKeys.example.plist)" == '' ]]
echo 'Provider configuration passed (private file, environment precedence, no key in logs, stale key removal).'
