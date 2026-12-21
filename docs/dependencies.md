# Dependency inventory — MetaZ

- **Sparkle 2.11.0**, stable upstream release, SHA-256
  `34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e`.
  `Scripts/bootstrap.bash` verifies the downloaded archive and embeds its universal
  framework. The `Carthage/Build/Mac` directory name is retained for Xcode paths;
  Carthage itself is no longer needed.
- **Google Toolbox for Mac**, pinned source submodule
  `3c3111d3aefe907c8c0f0e933029608d96ceefeb`; the existing Objective-C logging, URL,
  and KVO utilities are still used. This is old vendored code and is not certified
  vulnerability-free by a package database lookup.
- **ASIHTTPRequest** is no longer compiled or exported by MetaZKit. Its historical
  submodule registration is retained for checking out old commits; the new bootstrap
  does not initialize it. Old external plugins relying on the ASIHTTP public headers
  must migrate to URLSession and be rebuilt.
- **AtomicParsley** bundled universal version `20241125.201931.0`, reported source
  revision `9df6df6050fd6bf23df69547a27f2ce0eef54257`; unchanged from the input checkout.
  SHA-256 `6c95f00ed464ed96f29cfc2ab3afdeb65def317f4198650d82b41d6fd99b49c5`.
  Its build provenance was not independently reproduced in this update.
- **MP4v2/mp4chaps** rebuilt from upstream commit
  `86b5aaf13d03291873608af559fe0399efe898f4` (reports version 2.1.3), with MetaZ’s
  existing `mp4v2-trunk-r479-custom-chaps.patch` and the added
  `mp4v2-chapter-bounds.patch`. The latter checks null/truncated samples and bounds
  title reads by the actual sample size (CVE-2024-58397 / upstream issue #53).
  The binary is static except for macOS system libraries and contains arm64 and
  x86_64 code. The upstream [MP4v2 source and license](https://github.com/enzo1982/mp4v2)
  remain available. To reproduce it, install CMake and run:

  ```bash
  ./Scripts/rebuild-chapter-tool.sh
  ./build.sh --universal
  ```

  The rebuild downloads an exact commit archive, verifies its SHA-256, applies both
  checked-in patches, and builds both architectures with deployment target 12.0.
  Binary hashes can differ with compiler/SDK versions. The obsolete 10.5 SDK notes
  in the resource directory are historical and are superseded by this process.
- **Ruby gems** are optional legacy release tooling, not app runtime/build
  dependencies. `Gemfile.lock` pins patched Addressable and Faraday versions.
  The supported online scan checks all 17 locked packages. Use a current Ruby and
  Bundler if running the old release scripts; normal app builders need neither.

`otool -L`, `lipo -verify_arch arm64 x86_64`, helper `--version` output, and nested
`codesign --verify --deep --strict` were used to inspect the completed local build.
