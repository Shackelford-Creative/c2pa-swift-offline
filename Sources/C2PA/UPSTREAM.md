# The Swift wrapper: c2pa-swift, trimmed

The `C2PA` Swift module in this folder is the Swift wrapper of the C2PA library, copied from
[contentauth/c2pa-swift](https://github.com/contentauth/c2pa-swift) release **v0.1.0**
(commit `901cfbf371a5c1caaf2674732f6e282294388ab5`, folder `Library/Sources`).

License: MIT or Apache-2.0, at your option (`LICENSE-MIT`, `LICENSE-APACHE` in this folder).
Each file keeps its original license header. Copyright (c) 2025 Guardian Project and the
c2pa-swift contributors.

## Why it is trimmed

c2pa-swift-offline links no networking code (`docs/NETWORK-FREE.md`). The upstream wrapper contains
`URLSession` code, so it is copied here without it, and it links the network-free
`C2PAC.xcframework` that `scripts/build.sh` builds instead of upstream's prebuilt one.

## Changes from upstream v0.1.0

Changed files carry a `c2pa-swift-offline:` comment where code was removed.

- Removed `WebServiceSigner.swift` (a remote signer over `URLSession`).
- `C2PAContext.swift`: removed the initializer that resolves HTTP requests with a `URLSession`
  (`init(settings:signer:onProgress:urlSession:)`) and its documentation link.
- `Builder.swift` and `Manifest/ManifestValidator.swift`: removed the `NSLog` calls that logged
  manifest validation warnings and errors.
- `Signer.swift`: removed the documentation link to `WebServiceSigner`.
- Documentation examples in `Reader.swift`, `C2PAContext.swift`,
  `Manifest/ManifestValidationResult.swift` and `Manifest/ManifestValidator.swift`: `print(` is
  written `show(`.
- Removed the DocC catalog `C2PA.docc`.

No other line is changed. Some documentation comments still mention timestamp authorities,
OCSP or remote manifests: those are upstream's words. In this build the library has no HTTP
client, so a request for any of them fails instead of reaching the network.

## Updating

Copy the new release's `Library/Sources` over `Sources/C2PA`, reapply the changes above, and
update the version here, in `THIRD_PARTY.md` and in `rust/versions.env`. The wrapper must match
the c2pa-rs version it was written for (see `docs/UPDATING.md`).
