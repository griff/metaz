## Universal builds and publisher updates

Run `./build.sh --universal` for an ad-hoc signed app, or add `--dmg` for an installer image.
The supported minimum is macOS 12. Sparkle 2.11.0 is checksum-pinned; bootstrap no longer needs Carthage.
`--sign` and `--notarize` retain Developer ID and notarization support. Test with `Tests/run-tests.sh`.

The existing develop/tag release workflow remains in place. It uploads unsigned-for-update test artifacts on every build,
and publishes releases only when the publisher has configured `SPARKLE_ED_PRIVATE_KEY`, `METAZ_UPDATE_PUBLIC_KEY`,
and an HTTPS `METAZ_UPDATE_FEED_URL` as repository secrets. The EdDSA private key replaces the old DSA key;
maintainers must configure the new public key/feed and update the appcast generator to consume `edSignature` in `Sparkle.json`.
No signing private key is committed or printed. Local builds without update configuration do not contact a publisher feed.

`Scripts/package-release.bash` creates the app ZIP, debug-symbol ZIP, Sparkle JSON, and signed enclosure used by the existing
release steps. Run it after all signing, notarization, and stapling. Historical DSA signing scripts are retained for old
checkouts and are not used by the supported release workflow. See `SECURITY.md` and `docs/dependencies.md`.
