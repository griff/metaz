## Private TVDB publisher configuration

The app publisher supplies the TVDB project key; individual users only enter a subscriber PIN when the project's access model requires it.
Copy `Config/ProviderKeys.example.plist` to ignored `Config/ProviderKeys.local.plist`, restrict its permissions, and set `TVDBProjectAPIKey`.
`Scripts/configure-providers.bash /path/to/MetaZ.app` inserts the key into an **unsigned** built bundle; run it before final code signing.
Set `METAZ_PROVIDER_KEYS_FILE` to use a different private plist, or `METAZ_TVDB_PROJECT_API_KEY` from CI secrets.
The companion universal build script invokes this hook before signing whenever the script is present.
With upstream's Xcode workflow, `Secrets.xcconfig` continues to work as a compatibility input.

Project keys are extractable from configured desktop binaries. Keep them out of Git and logs; confirm TheTVDB project approval,
access model, and redistribution terms before publishing configured builds. An absent key disables TVDB while TMDB stays available.
**MetaZ → TheTVDB Settings…** stores only an optional personal PIN in Keychain. Bearer tokens stay in memory; a 401 triggers one refresh.

Provider logos, per-result browser menus, website tooltips, source-column sorting, and plugin settings remain available.
Detailed provider attribution is shown under Preferences → Plug-ins and About MetaZ.
Run `Tests/run-tests.sh` for configuration precedence, URL restrictions, menu lifetimes, and production provider-loading checks.
