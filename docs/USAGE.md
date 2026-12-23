# Using c2pa-swift-offline: sign and read C2PA Content Credentials on iOS without the network

This guide shows how an iOS or iPadOS app signs files with C2PA Content Credentials and reads
them back, using the `C2PA` Swift module of c2pa-swift-offline. Every call here works with no network
connection, and none of them can open one: the library has no HTTP client (see
[NETWORK-FREE.md](NETWORK-FREE.md)).

Sections 1 to 4 are also the test suite: `Tests/C2PAOfflineTests/UsageExamples.swift` holds the
same code and runs it on the iOS Simulator in CI. Sections marked **Not run by this repository's
tests** are written from the wrapper's API and from an app that uses this package, but the
examples themselves aren't run here.

## Contents

0. [Add the package](#0-add-the-package)
1. [Settings that never reach the network](#1-settings-that-never-reach-the-network)
2. [A signing certificate](#2-a-signing-certificate)
3. [Sign a file](#3-sign-a-file)
4. [Read Content Credentials](#4-read-content-credentials)
5. [Sign in memory, without files](#5-sign-in-memory-without-files)
6. [Keys in the Secure Enclave](#6-keys-in-the-secure-enclave)
7. [The manifest: what to say about a file](#7-the-manifest-what-to-say-about-a-file)
8. [File formats](#8-file-formats)
9. [Advanced: sign a format the library can't write (data hash)](#9-advanced-sign-a-format-the-library-cant-write-data-hash)
10. [Errors](#10-errors)
11. [Threads and concurrency](#11-threads-and-concurrency)
12. [What doesn't work offline](#12-what-doesnt-work-offline)
13. [Shipping: App Store, notices, privacy label](#13-shipping-app-store-notices-privacy-label)
14. [The C interface](#14-the-c-interface)

## 0. Add the package

Add `https://github.com/Shackelford-Creative/c2pa-swift-offline` with Swift Package Manager and link
the **C2PA** product to your app target (README, "Install"). The examples below also use two of
Apple's packages that c2pa-swift-offline already depends on, so add these products to the same target
when you use the same code:

- `Crypto` from [swift-crypto](https://github.com/apple/swift-crypto) (or `import CryptoKit`,
  which has the same `P256` API on iOS);
- `X509` and `SwiftASN1` from [swift-certificates](https://github.com/apple/swift-certificates)
  and [swift-asn1](https://github.com/apple/swift-asn1), to make a certificate.

```swift
import C2PA
import Crypto
import SwiftASN1
import X509
```

The library has device and Simulator slices for iOS only, with a minimum of iOS 26.0. It doesn't
build for macOS, watchOS, tvOS or visionOS.

## 1. Settings that never reach the network

The library reads its behaviour from settings. These ones ask for nothing that would need a
network: no allowed network hosts, no trust-list or OCSP check, no remote manifest, no automatic
time-stamp assertion, and no thumbnail (a thumbnail adds image data to the manifest that you may
not want to publish).

```swift
let offlineSettings = C2PASettingsDefinition(
    version: 1,
    core: CoreSettings(allowedNetworkHosts: []),
    verify: VerifySettings(
        verifyAfterSign: false, verifyTrust: false, ocspFetch: false, remoteManifestFetch: false),
    builder: BuilderSettingsDefinition(
        thumbnail: ThumbnailSettings(enabled: false),
        autoTimestampAssertion: TimeStampSettings(enabled: false)))

func makeOfflineContext() throws -> C2PAContext {
    try C2PAContext(settings: C2PASettings(definition: offlineSettings))
}
```

The settings are belt and braces: c2pa-swift-offline has no HTTP client, so a setting that asks for
the network can't reach it anyway. Turning those steps off means the library doesn't attempt
them at all.

`verifyAfterSign: false` skips the library's own read-back after signing. Section 4 shows how to
read a file back yourself when you want to.

## 2. A signing certificate

A C2PA signature is made with a private key and carries the key's X.509 certificate chain. The
library checks that the signing certificate has the extensions the C2PA specification requires.
Without a network you can't ask a certificate authority for one at signing time, so there are
two choices:

- **A self-issued certificate**, made on the device for each key (below). The signature is valid
  and proves the file hasn't changed since signing, but readers such as
  [contentcredentials.org/verify](https://contentcredentials.org/verify) show the signer as
  unknown, because no trusted authority vouches for it.
- **A certificate chain you obtained earlier**, from a certificate authority on a C2PA trust
  list, stored on the device with its key. Signing still needs no network. How you get and store
  such a certificate is outside this package.

A self-issued certificate for one P-256 key:

```swift
func selfIssuedCertificatePEM(for key: P256.Signing.PrivateKey, commonName: String) throws -> String {
    let certificateKey = Certificate.PrivateKey(key)
    let name = try DistinguishedName { CommonName(commonName) }
    let keyIdentifier = SubjectKeyIdentifier(hash: certificateKey.publicKey)
    // 1.3.6.1.4.1.62558.2.1: the C2PA claim-signing extended key usage.
    let claimSigning: ASN1ObjectIdentifier = [1, 3, 6, 1, 4, 1, 62558, 2, 1]
    let extensions = try Certificate.Extensions {
        Critical(BasicConstraints.notCertificateAuthority)
        keyIdentifier
        AuthorityKeyIdentifier(keyIdentifier: keyIdentifier.keyIdentifier)
        Critical(KeyUsage(digitalSignature: true))
        try ExtendedKeyUsage([ExtendedKeyUsage.Usage(oid: claimSigning), .emailProtection])
    }
    let now = Date()
    let certificate = try Certificate(
        version: .v3,
        serialNumber: Certificate.SerialNumber(),
        publicKey: certificateKey.publicKey,
        notValidBefore: now.addingTimeInterval(-3600),
        notValidAfter: now.addingTimeInterval(365 * 24 * 3600),
        issuer: name,
        subject: name,
        signatureAlgorithm: .ecdsaWithSHA256,
        extensions: extensions,
        issuerPrivateKey: certificateKey)
    return try certificate.serializeAsPEM().pemString
}
```

Notes:

- The library requires an authority key identifier even on a self-issued certificate; here it
  is the subject key identifier, the SHA-1 hash of the public key (RFC 5280, section 4.2.1.2).
- The common name is shown by readers as the signer. Don't put anything in it that identifies
  the person using your app unless they chose that.
- A new key per file means two signed files can't be linked to each other by their key.
  Reusing one key lets readers see that the same device signed both.

## 3. Sign a file

Signing takes four things: a context (section 1), a signer (a key and its certificate), a
manifest (what you state about the file, as JSON; section 7) and the file.

```swift
/// A manifest that says the file was captured by a camera.
func captureManifestJSON(appName: String, appVersion: String, format: String) -> String {
    """
    {
      "claim_version": 2,
      "format": "\(format)",
      "claim_generator_info": [{ "name": "\(appName)", "version": "\(appVersion)" }],
      "assertions": [{
        "label": "c2pa.actions.v2",
        "data": { "actions": [{
          "action": "c2pa.created",
          "digitalSourceType": "http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture"
        }] }
      }]
    }
    """
}

/// Signs `source` into `destination` with a new P-256 key. The private key never leaves the
/// closure: the library hands it the bytes to sign and gets a DER signature back.
@discardableResult
func signFile(at source: URL, to destination: URL, format: String) throws -> Data {
    let key = P256.Signing.PrivateKey()
    let signer = try Signer(
        algorithm: .es256,
        certificateChainPEM: try selfIssuedCertificatePEM(for: key, commonName: "Example App"),
        tsa: nil
    ) { bytes in
        try key.signature(for: bytes).derRepresentation
    }
    let builder = try Builder(
        context: try makeOfflineContext(),
        manifestJSON: captureManifestJSON(appName: "Example App", appVersion: "1.0", format: format))
    return try builder.sign(
        format: format,
        source: try Stream(readFrom: source),
        destination: try Stream(writeTo: destination),
        signer: signer)
}
```

- `Signer(algorithm:certificateChainPEM:tsa:sign:)` is the callback signer: the library never
  sees the private key, so the key can live in the Keychain or the Secure Enclave (section 6).
  The closure returns the signature in DER form for ECDSA (`.es256`, `.es384`, `.es512`).
- Always pass `tsa: nil`. A time-stamp authority needs the network, which this library has no
  way to reach.
- `sign(format:source:destination:signer:)` returns the manifest store's bytes, the same bytes it
  embedded in the destination. Keep them if you want to show or log what was signed.
- `Stream(writeTo:)` creates or overwrites the destination file. Source and destination must be
  different files.
- Avoid `Signer(certsPEM:privateKeyPEM:algorithm:)` and `Signer(info:)` unless you must: they hand
  the private key itself to the library as PEM text.

## 4. Read Content Credentials

```swift
/// The manifest store of a file as JSON, or nil when the file has none.
func contentCredentialsJSON(of file: URL, format: String) throws -> String? {
    do {
        let reader = try Reader(context: try makeOfflineContext(), format: format, stream: try Stream(readFrom: file))
        return try reader.json()
    } catch let error as C2PAError {
        if case .api(let message) = error, message.contains("ManifestNotFound") { return nil }
        throw error
    }
}
```

- `reader.json()` returns the manifest store as JSON: the active manifest, its assertions,
  ingredients, signature information, `validation_state` and `validation_results`. `detailedJSON()` adds the
  hashes and other low-level detail, and `crJSON()` returns the Content Credentials report form.
- With the offline settings the reader checks hashes and signatures against the file, but not
  the certificate's trust or revocation. `validation_state` is `Valid` when the signature and
  hashes check out, and `Invalid` when they don't, for example after the file was changed
  (`assertion.dataHash.mismatch` in `validation_results.activeManifest.failure`) or signed with
  a key its certificate doesn't name (`claimSignature.mismatch`). This repository's tests check
  all three cases. A self-issued certificate is never `Trusted` by other readers (section 2).
- `reader.isEmbedded()` is true when the manifest store is inside the file. A file that points
  to a remote manifest can't be read offline: `reader.remote()` gives its URL, and your app
  decides whether to fetch it (with the user's consent) and pass the bytes to
  `Reader(context:format:stream:manifest:)`.
- The text matched for a missing manifest (`ManifestNotFound`) is the library's error name; check
  it again when you update.

## 5. Sign in memory, without files

**Not run by this repository's tests.** `Stream(data:)` reads from `Data`, but it can't be
written to. For an in-memory destination, build a stream from closures with
`Stream(read:seek:write:flush:)`; see `Sources/C2PA/Stream.swift` for the callback types and
their contract (return the number of bytes read or written, or a negative value on error;
`seek` takes an offset and a `C2paSeekMode` and returns the new position). Keeping files out of the
file system avoids leaving copies behind if your app is stopped mid-way.

## 6. Keys in the Secure Enclave

**Not run by this repository's tests** (the Simulator has no Secure Enclave). With CryptoKit, a
Secure Enclave key signs in the same closure, and swift-certificates accepts it for the
certificate:

```swift
import CryptoKit

let key = try SecureEnclave.P256.Signing.PrivateKey()
let certificateKey = Certificate.PrivateKey(key)   // use it as in section 2
let signer = try Signer(algorithm: .es256, certificateChainPEM: pem, tsa: nil) { bytes in
    try key.signature(for: bytes).derRepresentation
}
```

The wrapper also has its own `SecureEnclaveSigner` and `KeychainSigner` helpers
(`Sources/C2PA/SecureEnclaveSigner.swift`, `KeychainSigner.swift`), kept from c2pa-swift.

## 7. The manifest: what to say about a file

The manifest is JSON in the c2pa-rs `ManifestDefinition` format. The fields used most:

| Field | What it holds |
|---|---|
| `claim_version` | `2` for the current C2PA claim format. |
| `format` | The file's MIME type, the same as the `format` you sign with. |
| `claim_generator_info` | Your app's name and version. Readers show it as the tool that made the claim. |
| `title` | Optional: a title for the file. |
| `instance_id` | Optional: an identifier for this file, such as `xmp:iid:` plus a UUID. |
| `assertions` | Statements about the file, each with a `label` and `data`. |

Common assertions:

- `c2pa.actions.v2` with action `c2pa.created` and an IPTC `digitalSourceType`: how the file
  came to be. Camera captures use
  `http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture`; a photo the camera merged
  from several frames is `computationalCapture`. The IPTC list is at
  [cv.iptc.org/newscodes/digitalsourcetype](https://cv.iptc.org/newscodes/digitalsourcetype/).
- Further actions such as `c2pa.color_adjustments`, `c2pa.cropped` or `c2pa.edited` describe
  later edits; each action may carry a `description` and `parameters`.

The wrapper also has typed Swift models (`ManifestDefinition`, `AssertionDefinition`, `Action`
and others in `Sources/C2PA/Manifest/`) that encode to this JSON; `ManifestValidator` checks a
definition before you sign. Only state what your app knows to be true: everything in a manifest
is signed, and readers show it as your app's claim.

Privacy: a manifest is embedded in the file and travels with it. Leave out anything you wouldn't
publish with the file, such as the user's name, device identifiers or location, unless the user
chose to add it.

## 8. File formats

Pass the file's MIME type as `format`. `Reader.supportedMimeTypes` and
`Builder.supportedMimeTypes` list what this build reads and writes. c2pa-rs documents support for,
among others, JPEG (`image/jpeg`), PNG (`image/png`), HEIF and HEIC
(`image/heic`, `image/heif`), AVIF, WebP, TIFF and DNG (`image/tiff`, `image/x-adobe-dng`), and
MP4 and MOV video (`video/mp4`, `video/quicktime`). Check the list at run time rather than
relying on this one.

## 9. Advanced: sign a format the library can't write (data hash)

**Not run by this repository's tests.** When you write the file yourself (for example a DNG whose
layout you must control), the library can sign it without rewriting it. You reserve space for
the manifest store, tell the library which bytes to leave out of the hash, and insert the signed
store yourself:

```swift
let context = try C2PAContext(settings: C2PASettings(definition: offlineSettings), signer: signer)
let builder = try Builder(context: context, manifestJSON: manifest)
let placeholder = try builder.placeholder(format: format)           // bytes to reserve
// Write `placeholder` into your file at a place the format allows; note its offset and length.
try builder.setDataHashExclusions([(start: UInt64(offset), length: UInt64(placeholder.count))])
try builder.updateHashFromStream(format: format, stream: try Stream(data: fileWithPlaceholder))
let store = try builder.signEmbeddable(format: format)              // same length as the placeholder
// Replace the placeholder bytes with `store`.
```

Here the signer belongs to the context (`C2PAContext(settings:signer:)`), so the builder signs
without a signer argument. Where the store may go is defined per format by the C2PA
specification; the library's own writer is the safer choice whenever it supports the format.

## 10. Errors

Every call throws `C2PAError`. `.api(message)` carries the library's own error text; the other
cases cover the wrapper (`.nilPointer`, `.utf8`, `.negative`), key handling and manifest
validation. Show users a plain message of your own, not the library's text, and don't
log file contents or metadata. If signing fails, decide whether to save the file unsigned and
say so, or not to save it.

## 11. Threads and concurrency

The wrapper is synchronous. Signing a large file takes time, so call it off the main thread (for
example in a `Task.detached` or your own actor). A `Signer` passed to a `C2PAContext` is consumed
by it (`sending`); make a new signer for each context. The signing closure can be called on any
thread.

## 12. What doesn't work offline

| Feature | Offline behaviour |
|---|---|
| Trusted time stamps (`tsa`, `autoTimestampAssertion`) | Not available: there is no HTTP client to reach a time-stamp authority. No third party vouches for when the file was signed. |
| Certificate revocation (OCSP) | Not checked when signing or reading. |
| Trust lists (`verifyTrust`) | Off in these settings. You can load a trust list from a file with the settings' trust section, with no network. |
| Remote manifests | Not fetched; `reader.remote()` gives the URL. |
| `WebServiceSigner`, `httpResolver`, `urlSession` | Removed from the wrapper, or nothing to resolve with. |
| Thumbnails | Off in these settings (`add_thumbnails` isn't compiled in). |

## 13. Shipping: App Store, notices, privacy label

- **Minimum iOS.** The framework's `MinimumOSVersion` is 26.0. App Store Connect refuses an app
  whose embedded framework has a different value from the app's, so an app with another minimum
  needs a build of its own (BUILDING.md, "Another minimum iOS").
- **Notices.** Ship `THIRD-PARTY-LICENSES.txt` (the Rust crates and the Rust standard library)
  and the MIT or Apache-2.0 notice of c2pa-rs and c2pa-swift with your app's other notices, as
  their licences require. Apple's swift-certificates, swift-asn1 and swift-crypto are under
  Apache-2.0 with their own `NOTICE.txt` files; swift-crypto compiles BoringSSL, which has its own
  terms.
- **Privacy.** The library makes no network requests and collects nothing. What your app does
  with signed files is up to your app.
- **Export compliance.** The library contains cryptography (signing and hashing). Answer App Store
  Connect's encryption questions for your app as a whole.

## 14. The C interface

The `C2PAC` module exposes c2pa-rs's C API (`c2pa.h`, with the two opaque handles given empty
bodies so Swift can name them). The Swift wrapper calls it for you; use it directly only if you
are writing your own wrapper. Functions behind the network features (remote manifest fetching,
HTTP resolvers) are compiled without those features and fail or are absent. The header in the
framework (`C2PAC.xcframework/*/C2PAC.framework/Headers/c2pa.h`) is the reference. No C example
is tested by this repository.
