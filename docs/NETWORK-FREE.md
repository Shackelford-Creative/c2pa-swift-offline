# How c2pa-swift-offline is network-free, and how that is checked

## What is turned off

c2pa-swift-offline builds c2pa-rs's C interface (`c2pa-c-ffi`) from source, at the tag and commit
pinned in `rust/versions.env`, with:

- `--no-default-features --features rust_native_crypto,file_io`. Not compiled in: `http`
  (reqwest, rustls, webpki-roots), `add_thumbnails` and OpenSSL. Cryptography is pure Rust.
- `rust/c2pa_c_ffi.patch`, which removes `c2pa/fetch_remote_manifests`, a feature `c2pa-c-ffi`
  otherwise always turns on.
- `rust/deny.toml`, which bans reqwest, hyper, hyper-util, h2, rustls, native-tls, ureq, mio,
  socket2 and webpki-roots from the dependency graph: cargo-deny fails the build if any of them
  comes back with an update.

The Swift wrapper is c2pa-swift without `WebServiceSigner` and without the `C2PAContext`
initializer that resolved HTTP requests with `URLSession` (`Sources/C2PA/UPSTREAM.md`).

## How CI proves it

`scripts/check-no-networking.sh` lists every symbol of a binary with `xcrun nm --no-llvm-bc -A`
(plain `nm` can't read the bitcode Rust embeds) and fails on:

1. any symbol from reqwest, hyper, hyper-util, rustls, h2, mio, socket2, ureq, native-tls or
   tokio's net module;
2. any imported socket function (`socket`, `connect`, `getaddrinfo`, `send`, `recv` and
   relatives);
3. any reference to `NSURLSession`, `NSURLConnection`, CFNetwork or Network.framework, or a
   linked CFNetwork or Network framework.

A file `nm` can't read fails. `scripts/test-check-no-networking.sh` tests the check itself with
small dylibs that should pass and fail.

The `build` workflow runs it on:

1. **the library**, `C2PAC.xcframework`, with `--allow-rust-std`: Rust's prebuilt standard
   library is one object file that always contains `std::net`, so its socket imports are
   ignored there, and only there;
2. **an iOS executable that links the `C2PA` module** (`Tools/LinkCheck`, Release, dead-code
   stripping on, symbols kept), which calls signing and reading, so everything they can reach
   is linked. No exceptions: this shows the linker drops `std::net`.

Run the same check on your own app's Release build to prove the whole app links no networking
code:

```sh
scripts/check-no-networking.sh path/to/MyApp.app/MyApp
```

## Measurements

On 2026-11-12, with c2pa-rs 0.92.0, Xcode 27.2 and Rust 1.99.1, on a Mac, in the project this
library comes from:

| Binary | reqwest / hyper / rustls / h2 / mio / socket2 symbols | Socket imports |
|---|---|---|
| Upstream prebuilt `C2PAC` (c2pa-swift 0.0.16, device slice) | 4,647 / 1,739 / 4,338 / 2,407 / 462 / 245 | `socket`, `connect`, `getaddrinfo`, `send*`, `recv*`, `bind`, `listen`, `accept` |
| Network-free `C2PAC` (device slice) | 0 / 0 / 0 / 0 / 0 / 0 | Only in Rust's `std` object (`std::net`) |
| An iOS executable linking the signer (Release, 103,893 symbols, 13,118 from c2pa) | 0 | None; no `std::net` symbol is linked |

The counts were not measured again for 0.92.10; CI's check that the counts are zero runs on every
build.
