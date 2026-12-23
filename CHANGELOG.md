# Changelog

All notable changes are listed here. Versions follow [Semantic Versioning](https://semver.org).

## Unreleased

## 1.0.0

First release as its own package.

- `C2PAC.xcframework` built from c2pa-rs 0.92.10 (commit `a8df737`) with features
  `rust_native_crypto,file_io`, `fetch_remote_manifests` removed, Rust 1.99.1, minimum iOS 26.0,
  bundle identifier `org.contentauth.C2PAC`. SHA-256
  `7946f18a6c48f396fd102a944c997da1ec06a47e79a43fbc25b529cfdb74a693`.
- Swift module `C2PA`: c2pa-swift 0.1.0 without `WebServiceSigner`, the `URLSession` resolver and
  `NSLog` calls.
- CI builds the library from source, checks its licences, its checksum and that it and an iOS
  binary linking the wrapper contain no networking code, and runs the usage examples as tests.
- Tests check that a signed file validates, and that a file changed after signing and one signed
  with the wrong key fail; c2patool 0.29.1 must reach the same verdicts in CI (docs/BUILDING.md,
  with its limit).
- A daily `upstream` workflow opens an issue for each new c2pa-rs or c2pa-swift release
  (docs/UPDATING.md). Bug reports and feature requests are welcome as issues; outside code
  contributions are not accepted (CONTRIBUTING.md).
