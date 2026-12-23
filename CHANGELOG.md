# Changelog

All notable changes are listed here. Versions follow [Semantic Versioning](https://semver.org).

## Unreleased

## 1.0.0

First release as its own package.

- `C2PAC.xcframework` built from c2pa-rs 0.92.9 (commit `d003e35`) with features
  `rust_native_crypto,file_io`, `fetch_remote_manifests` removed, Rust 1.99.1, minimum iOS 26.0,
  bundle identifier `org.contentauth.C2PAC`. SHA-256
  `8a407fa92948e9e5061f7f1f8e0d9f03d436b4a048763a824ca9869389e457f7`.
- Swift module `C2PA`: c2pa-swift 0.1.0 without `WebServiceSigner`, the `URLSession` resolver and
  `NSLog` calls.
- CI builds the library from source, checks its licences, its checksum and that it and an iOS
  binary linking the wrapper contain no networking code, and runs the usage examples as tests.
