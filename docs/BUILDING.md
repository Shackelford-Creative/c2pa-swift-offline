# Building C2PAC.xcframework from source

Most apps don't need to: SwiftPM downloads the published, checksum-pinned release. Build it
yourself to check that the release is what this repository says it is, to try a change to
`rust/`, or to make a build with another minimum iOS.

## What is built

- **Source:** c2pa-rs at the tag and commit in `rust/versions.env` (`c2pa-v0.92.10`, commit
  `a8df737e34b1f0dd7ff7d2ef1304ca873a05e239`). The build stops if the tag doesn't resolve to that
  commit.
- **Features:** `c2pa-c-ffi` with `--no-default-features --features rust_native_crypto,file_io`,
  plus `rust/c2pa_c_ffi.patch` (NETWORK-FREE.md).
- **Lockfile:** `rust/Cargo.lock` (c2pa-rs doesn't publish one), used with `cargo build --locked`.
- **Toolchain:** Rust 1.99.1, pinned in `rust/rust-toolchain.toml`, installed by the official
  rustup installer.
- **Targets:** `aarch64-apple-ios` (devices), `aarch64-apple-ios-sim` and `x86_64-apple-ios`
  (Simulator), as one `C2PAC.xcframework` with c2pa-swift's header patch and module map.
- **Bundle identifier:** `org.contentauth.C2PAC`, the one the c2pa-rs maintainers give their own
  C2PAC framework (contentauth/c2pa-ios), so the framework carries no identifier of any one app.
- **Minimum iOS:** `IPHONEOS_DEPLOYMENT_TARGET` in `rust/versions.env` (26.0), which is also the
  framework's `MinimumOSVersion`.
- **Reproducible:** paths are remapped out of the binary, the XCFramework's `Info.plist` is
  sorted, and the zip has fixed timestamps and sorted entries. A build on a Mac and one on a
  GitHub runner give the same SHA-256 checksum; CI fails if its build differs from the checksum
  pinned in `Package.swift`.

## Build it

On a Mac with Xcode 27 and git:

```sh
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain none
scripts/build.sh work                     # prints the SwiftPM checksum last
swift package compute-checksum work/C2PAC.xcframework.zip   # compare with Package.swift
```

To check the licences (needs `cargo install --locked cargo-deny@0.20.2`):

```sh
scripts/check-licenses.sh work            # --write updates rust/CRATES.md and THIRD-PARTY-LICENSES.txt
```

## Use a local build

```sh
mkdir -p build && (cd build && unzip -q ../work/C2PAC.xcframework.zip)
C2PA_SWIFT_OFFLINE_FROM_SOURCE=1 xcodebuild build -scheme C2PA -destination 'generic/platform=iOS'
```

With `C2PA_SWIFT_OFFLINE_FROM_SOURCE=1`, `Package.swift` uses `build/C2PAC.xcframework` instead of the
download.

## Run the tests

The tests run the examples of USAGE.md on the iOS Simulator:

```sh
C2PA_SWIFT_OFFLINE_FROM_SOURCE=1 xcodebuild test -scheme c2pa-swift-offline-Package \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

Without `C2PA_SWIFT_OFFLINE_FROM_SOURCE=1` they use the published release.

Besides the examples, the tests check results, not only that calls return: a signed file must
validate (`validation_state` Valid, `claimSignature.validated`, `assertion.dataHash.match`), a
file changed after signing must fail with `assertion.dataHash.mismatch`, and a signature made
with a key the certificate doesn't name must fail with `claimSignature.mismatch`. In CI they run
against the library built in the same run, whose checksum must equal `Package.swift`'s: the bytes
that are released.

## Cross-check with c2patool

CI's `cross-check` job reads the three files the tests signed with a second reader,
[c2patool](https://github.com/contentauth/c2patool) 0.29.1 (pinned by commit, built with its own
`Cargo.lock`, its OpenSSL backend and without its networking feature), and requires the same
verdicts (`scripts/cross-check-c2patool.sh`, tested by `scripts/test-cross-check-c2patool.sh`).

**Its limit:** c2patool is built on c2pa-rs too (0.92.8 in that release), so it is not an
independent implementation of C2PA and doesn't prove the C2PA code itself correct. It checks that
files signed through this package's Swift wrapper and network-free build read the same in
another build of the reference library, with another crypto backend. No C2PA reader outside
c2pa-rs is known to this project.

To run it yourself, set `TEST_RUNNER_C2PA_SWIFT_OFFLINE_TEST_OUTPUT` to an existing folder when
running the tests, then `C2PATOOL=<path to c2patool> scripts/cross-check-c2patool.sh <folder>`.

## Another minimum iOS

App Store Connect refuses an app whose embedded framework's `MinimumOSVersion` differs from the
app's. For an app with another minimum, change `IPHONEOS_DEPLOYMENT_TARGET` in
`rust/versions.env`, build, and use that build from your own fork or a local path. The checksum
changes with it. c2pa-rs itself builds for iOS 15 and later; c2pa-swift-offline's wrapper and
`Package.swift` declare iOS 26, so a lower minimum also needs `platforms` lowered and the wrapper
built for it, which this repository doesn't test.
