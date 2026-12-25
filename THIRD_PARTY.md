# Third-party material

| Item | Version | Licence | Source | Use |
|---|---|---|---|---|
| c2pa-rs (`c2pa-c-ffi` and its crates) | 0.92.10 (commit `a8df737`) | MIT OR Apache-2.0; its crates' licences in `rust/CRATES.md` | [contentauth/c2pa-rs](https://github.com/contentauth/c2pa-rs) | Built from source into `C2PAC.xcframework` |
| c2pa-swift (`C2PA`) | 0.1.0 (commit `901cfbf`) | MIT OR Apache-2.0 | [contentauth/c2pa-swift](https://github.com/contentauth/c2pa-swift) | The Swift wrapper in `Sources/C2PA`, trimmed (`Sources/C2PA/UPSTREAM.md`) |
| Rust standard library | 1.99.1 | MIT OR Apache-2.0; Unicode-3.0; LLVM parts Apache-2.0 WITH LLVM-exception AND NCSA | [rust-lang/rust](https://github.com/rust-lang/rust) | Compiled into `C2PAC.xcframework` |
| swift-certificates (`X509`) | 1.23.1 (tested; `Package.swift` allows 1.23.1 up to 2.0.0) | Apache-2.0 | [apple/swift-certificates](https://github.com/apple/swift-certificates) | Used by the wrapper; certificates in the examples |
| swift-asn1 (`SwiftASN1`) | 1.7.4 (tested; `Package.swift` allows 1.7.4 up to 2.0.0) | Apache-2.0 | [apple/swift-asn1](https://github.com/apple/swift-asn1) | Used by the wrapper and swift-certificates |
| c2patool | 0.29.1 (commit `fdcfaf3`) | MIT OR Apache-2.0 | [contentauth/c2patool](https://github.com/contentauth/c2patool) | CI only: reads the files the tests sign (docs/BUILDING.md). Not shipped |
| swift-crypto (`Crypto`) | 5.4.0 (tested; `Package.swift` allows 5.4.0 up to 6.0.0) | Apache-2.0; includes BoringSSL under its own terms | [apple/swift-crypto](https://github.com/apple/swift-crypto) | Used by the wrapper and swift-certificates |

Build tools (Rust via rustup, cargo-deny 0.20.2, Xcode) aren't distributed. The licence texts of
everything compiled into `C2PAC.xcframework` are in `THIRD-PARTY-LICENSES.txt`.
