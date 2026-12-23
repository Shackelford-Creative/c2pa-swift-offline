# Releasing

Only the maintainer approves and publishes a release. A release is a tag `X.Y.Z` (Semantic
Versioning, no `v`, as SwiftPM expects) on `main`, with one asset, `C2PAC.xcframework.zip`.

## Version numbers

- **Major:** a change that can break an app that uses the package: a removed or changed public
  Swift API, a higher minimum iOS, a c2pa-rs update that changes the C API incompatibly.
- **Minor:** a c2pa-rs or c2pa-swift update without breaking changes, or a new feature.
- **Patch:** a rebuild with dependency updates (advisories), or a fix in the scripts or wrapper.

The version numbers are this package's own, never c2pa-rs's (the maintainer's decision of
2026-12-23). The release title names the C2PA version, as in "1.0.0 (C2PA 0.92.10)", and the
table in README.md ("Versions") and `CHANGELOG.md` say which c2pa-rs and c2pa-swift each
version is built from.

## Steps

1. A pull request sets `C2PA_SWIFT_OFFLINE_VERSION` in `rust/versions.env`, the release URL and
   checksum in `Package.swift`, `CHANGELOG.md` and the README's table. Its `build` run builds the
   library, checks it and uploads the `C2PAC.xcframework` artifact; the checksum step proves the
   build equals the pin.
2. After it merges and the `build` run on the merge commit has passed, the release is published
   from that run's artifact, only with the maintainer's approval for that version. Either start
   the `release` workflow on `main` with the version (it refuses unless the artifact's SHA-256
   equals `Package.swift`'s checksum, the version matches `rust/versions.env`, `Package.swift`'s
   URL and `CHANGELOG.md`, and the tag doesn't exist yet; the release notes are the version's
   `CHANGELOG.md` section), or do the same by hand:

   ```sh
   gh run download <run-id> -n C2PAC.xcframework
   swift package compute-checksum C2PAC.xcframework.zip   # must equal Package.swift's checksum
   gh release create X.Y.Z C2PAC.xcframework.zip --target <merge-commit> \
     --title "X.Y.Z (C2PA <c2pa-rs version>)" --notes-file <notes>
   ```

3. The `published` job (on `main`, weekly and by hand) then resolves the release the way an app
   does. It fails between the merge and step 2.

## 1.0.0

1.0.0 is built from c2pa-rs 0.92.10 (the maintainer's decision of 2026-12-23). Its asset is the
`C2PAC.xcframework.zip` that this repository's CI builds from source; the checksum in
`Package.swift` is that build's.
