# Changelog

All notable changes are listed here. Versions follow [Semantic Versioning](https://semver.org).

## Unreleased

## 1.0.2

The package's version requirements only. The C2PA library, the Swift API and the signed files are
unchanged.

- swift-certificates, swift-asn1 and swift-crypto are required by version ranges (`from: "1.23.1"`,
  `from: "1.7.4"` and `from: "5.4.0"`) instead of exact versions, so that an app's other packages
  can share them. Apple's PackageDescription documentation advises against exact requirements in a
  package that others depend on. Each lower bound is the version 1.0.1 pinned, past the advisories
  in docs/ADVISORIES.md.
- `Package.resolved` is committed with the tested versions (1.23.1, 1.7.4 and 5.4.0), and CI fails
  when a build uses others. Newer versions inside the ranges are not tested by this repository.
- `.spi.yml` tells the Swift Package Index to build the documentation for iOS. The package is not
  listed there.

## 1.0.1

Security release: the Swift package dependencies only. The C2PA library, the Swift API and the
signed files are unchanged.

- swift-crypto 4.5.2 → 5.4.0, past GHSA-rch3-xxjq-365j and GHSA-c24m-vphm-p22w (fixed in 5.1.2)
  and GHSA-jwv7-rv4f-rff2 (fixed in 5.0.3).
- swift-certificates 1.21.1 → 1.23.1, past GHSA-48h7-29r9-gqp4 and GHSA-jr8j-fgpq-6fx2.
- swift-asn1 stays 1.7.4 (swift-certificates 1.23.1 requires 1.1.0 or later).
- swift-crypto 5 is a major version: an app that also depends on swift-crypto must allow 5.4.0.
  Its 5.0 release notes say the API matches CryptoKit from Xcode 27; this package's code needed
  no change.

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
