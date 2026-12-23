# Releasing

Only the maintainer approves and publishes a release. A release is a tag `X.Y.Z` (Semantic
Versioning, no `v`, as SwiftPM expects) on `main`, with one asset, `C2PAC.xcframework.zip`.

## Version numbers

- **Major:** a change that can break an app that uses the package: a removed or changed public
  Swift API, a higher minimum iOS, a c2pa-rs update that changes the C API incompatibly.
- **Minor:** a c2pa-rs or c2pa-swift update without breaking changes, or a new feature.
- **Patch:** a rebuild with dependency updates (advisories), or a fix in the scripts or wrapper.

The version numbers are this package's own, never c2pa-rs's (the maintainer's decision of
2026-12-23). The release title names the C2PA version, as in "1.0.0 (C2PA 0.92.9)", and the
table in README.md ("Versions") and `CHANGELOG.md` say which c2pa-rs and c2pa-swift each
version is built from.

## Steps

1. A pull request sets `C2PA_SWIFT_OFFLINE_VERSION` in `rust/versions.env`, the release URL and
   checksum in `Package.swift`, `CHANGELOG.md` and the README's table. Its `build` run builds the
   library, checks it and uploads the `C2PAC.xcframework` artifact; the checksum step proves the
   build equals the pin.
2. After it merges, the maintainer downloads that artifact and publishes the release on the merge
   commit:

   ```sh
   gh run download <run-id> -n C2PAC.xcframework
   swift package compute-checksum C2PAC.xcframework.zip   # must equal Package.swift's checksum
   gh release create X.Y.Z C2PAC.xcframework.zip --target <merge-commit> \
     --title "X.Y.Z (C2PA <c2pa-rs version>)" --notes-file <notes>
   ```

3. The `published` job (on `main`, weekly and by hand) then resolves the release the way an app
   does. It fails between the merge and step 2.

## 1.0.0

1.0.0's asset is the same file as the network-free c2pa-rs 0.92.9 build published earlier by
the project this library comes from: SHA-256
`8a407fa92948e9e5061f7f1f8e0d9f03d436b4a048763a824ca9869389e457f7`. This repository's CI rebuilds
it from source and checks that checksum before the release.
