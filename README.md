# c2pa-swift-offline: network-free C2PA Content Credentials for iOS and iPadOS

**c2pa-swift-offline** is a Swift package that lets an iPhone or iPad app sign and read
[C2PA](https://c2pa.org) Content Credentials **without any networking code in the app**. It
contains the C2PA library, [c2pa-rs](https://github.com/contentauth/c2pa-rs), built from source
as `C2PAC.xcframework` with every network feature turned off, and a trimmed copy of its Swift
wrapper, [c2pa-swift](https://github.com/contentauth/c2pa-swift), with `URLSession` removed.

Use it when your app must not make network requests, or must be able to prove that it can't:
a privacy-first camera, an offline field app, a journalism or evidence tool, an app with an App
Privacy label that says "Data Not Collected".

> c2pa-swift-offline is an independent project. It is not made, endorsed or supported by the C2PA, the
> Content Authenticity Initiative (CAI), Adobe or the c2pa-rs and c2pa-swift maintainers. "C2PA"
> names the open standard it implements.

| | |
|---|---|
| Platforms | iOS and iPadOS 26.0 or later (devices and the Simulator on Apple silicon and Intel Macs) |
| Swift module | `C2PA` (product `C2PA`) |
| Built from | c2pa-rs 0.92.10 (`c2pa-c-ffi`, features `rust_native_crypto,file_io`) and c2pa-swift 0.1.0 |
| Network code | None in the library or the wrapper; checked with `nm` in CI ([docs/NETWORK-FREE.md](docs/NETWORK-FREE.md)) |
| Licence | MIT OR Apache-2.0, at your option; bundled crates listed in [THIRD-PARTY-LICENSES.txt](THIRD-PARTY-LICENSES.txt) |
| Install | Swift Package Manager |

## Why not the standard package?

The prebuilt C2PA library for Apple platforms includes an HTTP client (reqwest, hyper, rustls,
h2, tokio networking) and socket code, used to fetch remote manifests, check certificates
(OCSP) and request trusted time stamps. Even when an app never calls those paths, the code is
linked in. c2pa-swift-offline builds the same library without those features, so the code isn't
there at all:

| Binary (device slice) | reqwest / hyper / rustls / h2 / mio / socket2 symbols | Socket imports |
|---|---|---|
| Upstream prebuilt `C2PAC` (c2pa-swift 0.0.16) | 4,647 / 1,739 / 4,338 / 2,407 / 462 / 245 | `socket`, `connect`, `getaddrinfo`, `send*`, `recv*`, `bind`, `listen`, `accept` |
| c2pa-swift-offline `C2PAC` | 0 / 0 / 0 / 0 / 0 / 0 | Only in Rust's standard library object (`std::net`), which the linker drops |

Measured on c2pa-rs 0.92.0 with `xcrun nm` (2026-11-12, Xcode 27.2, Rust 1.99.1); CI repeats
the zero-symbol check on every build. Details and the method: [docs/NETWORK-FREE.md](docs/NETWORK-FREE.md).

What you give up: anything that needs the network. Signing works with your own certificate and
without a trusted time stamp; reading works for manifests embedded in the file, not remote ones;
certificate revocation (OCSP) isn't checked. See [docs/FAQ.md](docs/FAQ.md).

## Install

In Xcode: **File › Add Package Dependencies…**, enter
`https://github.com/Shackelford-Creative/c2pa-swift-offline`, and add the **C2PA** library to your app
target.

In `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/Shackelford-Creative/c2pa-swift-offline.git", from: "1.0.2"),
],
targets: [
    .target(name: "MyApp", dependencies: [.product(name: "C2PA", package: "c2pa-swift-offline")]),
]
```

SwiftPM downloads `C2PAC.xcframework.zip` from this repository's release and checks it against
the SHA-256 checksum pinned in `Package.swift`.

The package requires swift-certificates, swift-asn1 and swift-crypto by version ranges, so your
app's other packages can share them. Only the versions in `Package.resolved` are tested here;
commit your app's own `Package.resolved` to keep the versions you tested.

## Quick start: sign a JPEG on the device

```swift
import C2PA
import Crypto   // CryptoKit works the same way

// 1. Settings that never reach the network.
let settings = C2PASettingsDefinition(
    version: 1,
    core: CoreSettings(allowedNetworkHosts: []),
    verify: VerifySettings(verifyAfterSign: false, verifyTrust: false,
                           ocspFetch: false, remoteManifestFetch: false),
    builder: BuilderSettingsDefinition(
        thumbnail: ThumbnailSettings(enabled: false),
        autoTimestampAssertion: TimeStampSettings(enabled: false)))
let context = try C2PAContext(settings: C2PASettings(definition: settings))

// 2. A key and its certificate (see docs/USAGE.md for selfIssuedCertificatePEM).
let key = P256.Signing.PrivateKey()
let signer = try Signer(algorithm: .es256,
                        certificateChainPEM: try selfIssuedCertificatePEM(for: key, commonName: "My App"),
                        tsa: nil) { bytes in
    try key.signature(for: bytes).derRepresentation   // the private key never leaves your code
}

// 3. What the manifest says, and the signing itself.
let manifest = """
{"claim_version": 2, "format": "image/jpeg",
 "claim_generator_info": [{"name": "My App", "version": "1.0"}],
 "assertions": [{"label": "c2pa.actions.v2", "data": {"actions": [{"action": "c2pa.created",
   "digitalSourceType": "http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture"}]}}]}
"""
let builder = try Builder(context: context, manifestJSON: manifest)
try builder.sign(format: "image/jpeg",
                 source: try Stream(readFrom: photoURL),
                 destination: try Stream(writeTo: signedURL),
                 signer: signer)
```

This is the example that `Tests/C2PAOfflineTests/UsageExamples.swift` runs on the iOS Simulator.
The full guide, with reading, HEIF, DNG, the Secure Enclave and error handling, is
[docs/USAGE.md](docs/USAGE.md).

## Documentation

- [docs/USAGE.md](docs/USAGE.md): the complete usage guide.
- [docs/NETWORK-FREE.md](docs/NETWORK-FREE.md): what was removed and how CI proves it.
- [docs/BUILDING.md](docs/BUILDING.md): build the XCFramework yourself, reproducibly.
- [docs/ADVISORIES.md](docs/ADVISORIES.md): Rust security advisories and the reviewed exceptions.
- [docs/FAQ.md](docs/FAQ.md): common questions.
- [docs/UPDATING.md](docs/UPDATING.md) and [docs/RELEASING.md](docs/RELEASING.md): for maintainers.
- [Sources/C2PA/UPSTREAM.md](Sources/C2PA/UPSTREAM.md): every change made to c2pa-swift.
- [llms.txt](llms.txt): an index for language models and coding agents.

## Versions

c2pa-swift-offline has its own [Semantic Versioning](https://semver.org) version numbers, not
c2pa-rs's: a fix to this package can ship without a new c2pa-rs release, and a breaking change
upstream becomes a new major version here, so apps move to it only when they choose to. Every
release title names the C2PA version it is built from, for example "1.0.0 (C2PA 0.92.10)":

| c2pa-swift-offline | c2pa-rs | c2pa-swift | Rust | Minimum iOS |
|---|---|---|---|---|
| 1.0.2 | 0.92.10 | 0.1.0 | 1.99.1 | 26.0 |
| 1.0.1 | 0.92.10 | 0.1.0 | 1.99.1 | 26.0 |
| 1.0.0 | 0.92.10 | 0.1.0 | 1.99.1 | 26.0 |

## Bugs, feature requests and contributions

Bug reports and feature requests are welcome as [GitHub issues](https://github.com/Shackelford-Creative/c2pa-swift-offline/issues/new/choose).
Report a security problem privately ([SECURITY.md](SECURITY.md)). The project doesn't accept
outside code contributions ([CONTRIBUTING.md](CONTRIBUTING.md)).

## Licence

c2pa-swift-offline is licensed under either of the [MIT licence](LICENSE-MIT) or the
[Apache License 2.0](LICENSE-APACHE), at your option, like c2pa-rs and c2pa-swift. The Rust
crates compiled into the library have their own licences, all permissive or file-level; they are
listed in [rust/CRATES.md](rust/CRATES.md) and their texts are in
[THIRD-PARTY-LICENSES.txt](THIRD-PARTY-LICENSES.txt). An app that ships the library should
include that file with its other notices. See [NOTICE](NOTICE) and [THIRD_PARTY.md](THIRD_PARTY.md).
