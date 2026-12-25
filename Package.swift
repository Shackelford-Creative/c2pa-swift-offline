// swift-tools-version: 6.2
// c2pa-swift-offline: network-free C2PA Content Credentials for iOS and iPadOS apps.
//
// Two targets: `C2PAC`, the C2PA library (c2pa-rs) built from source with every network feature
// off and published as an XCFramework release asset, and `C2PA`, its Swift wrapper (c2pa-swift,
// trimmed of its networking code). Add the `C2PA` product to your app. See README.md and
// docs/USAGE.md.

import PackageDescription

/// The network-free C2PA library, `C2PAC.xcframework`, built by `scripts/build.sh` from the
/// pinned inputs in `rust/` and published as a release asset of this repository. SwiftPM checks
/// the download against this checksum.
///
/// Set `C2PA_SWIFT_OFFLINE_FROM_SOURCE=1` to use a local build in `build/C2PAC.xcframework` instead,
/// for example to test a change to `rust/` before it is published (docs/BUILDING.md).
let library: Target =
    Context.environment["C2PA_SWIFT_OFFLINE_FROM_SOURCE"] == "1"
    ? .binaryTarget(name: "C2PAC", path: "build/C2PAC.xcframework")
    : .binaryTarget(
        name: "C2PAC",
        url: "https://github.com/Shackelford-Creative/c2pa-swift-offline/releases/download/1.0.2/C2PAC.xcframework.zip",
        checksum: "7946f18a6c48f396fd102a944c997da1ec06a47e79a43fbc25b529cfdb74a693")

let package = Package(
    name: "c2pa-swift-offline",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "C2PA", targets: ["C2PA"]),
    ],
    dependencies: [
        // The Swift wrapper's own dependencies, from Apple. Each is a range, so that an app's other
        // packages can share them. Its lower bound is the tested version, past the advisories in
        // docs/ADVISORIES.md; swift-certificates alone would allow swift-crypto from 4.0.0.
        // Package.resolved pins the tested versions for this repository's own builds.
        .package(url: "https://github.com/apple/swift-certificates.git", from: "1.23.1"),
        .package(url: "https://github.com/apple/swift-asn1.git", from: "1.7.4"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "5.4.0"),
    ],
    targets: [
        library,
        // c2pa-swift v0.1.0, trimmed (Sources/C2PA/UPSTREAM.md). It keeps upstream's Swift 5
        // language mode.
        .target(
            name: "C2PA",
            dependencies: [
                "C2PAC",
                .product(name: "X509", package: "swift-certificates"),
                .product(name: "SwiftASN1", package: "swift-asn1"),
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            exclude: ["UPSTREAM.md", "LICENSE-MIT", "LICENSE-APACHE"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        // Links the wrapper into an iOS executable for scripts/check-no-networking.sh only
        // (docs/NETWORK-FREE.md). Not a product; never shipped or run.
        .executableTarget(
            name: "LinkCheck",
            dependencies: ["C2PA", .product(name: "Crypto", package: "swift-crypto")],
            path: "Tools/LinkCheck"),
        // The examples of docs/USAGE.md, run as tests on the iOS Simulator.
        .testTarget(
            name: "C2PAOfflineTests",
            dependencies: [
                "C2PA",
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "X509", package: "swift-certificates"),
                .product(name: "SwiftASN1", package: "swift-asn1"),
            ]),
    ]
)
