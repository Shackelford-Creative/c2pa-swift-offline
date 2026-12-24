# Security advisories

Every crate in `rust/Cargo.lock` is checked against the [RustSec](https://rustsec.org) database
(`cargo audit`) and [OSV](https://osv.dev) before each release. An advisory is fixed by updating
`Cargo.lock` within the version ranges c2pa-rs allows (`cargo update -p <crate> --precise
<version>`), or by moving to a newer c2pa-rs. When neither is possible, it is listed below as a
reviewed exception: why the crate can't be updated, and which use of the library could reach
the affected code. An advisory that is neither fixed nor listed blocks a release.

To report a vulnerability in c2pa-swift-offline itself, see [SECURITY.md](../SECURITY.md).

## Fixed

- Swift packages (release 1.0.1): swift-crypto 4.5.2 → 5.4.0 (GHSA-rch3-xxjq-365j,
  GHSA-c24m-vphm-p22w, GHSA-jwv7-rv4f-rff2) and swift-certificates 1.21.1 → 1.23.1
  (GHSA-48h7-29r9-gqp4, GHSA-jr8j-fgpq-6fx2). The fixed versions are those the advisories name.

- c2pa-rs 0.92.9 and later (release 1.0.0 uses 0.92.10): RUSTSEC-2026-0620 in curve25519-dalek 4. c2pa-rs 0.92.4 moved
  to ed25519-dalek 3.0, which uses curve25519-dalek 5.1. Checked on 2026-12-21 with `cargo audit`
  on `Cargo.lock` regenerated in the patched 0.92.9 checkout, and `cargo tree -i` for `c2pa-c-ffi`
  with the build's features and targets.
- Earlier builds of the same library, by updating `Cargo.lock`: ecdsa 0.17.0 → 0.17.1
  (RUSTSEC-2026-0675), p521 0.14.0 → 0.14.1 (RUSTSEC-2026-0662), serde_json 1.0.154 → 1.0.157
  (RUSTSEC-2026-0649, RUSTSEC-2026-0650, RUSTSEC-2026-0659), url 2.5.8 → 2.5.9 (RUSTSEC-2026-0592)
  and curve25519-dalek 5.0.0 → 5.1.0 (RUSTSEC-2026-0620).

## Reviewed exceptions (c2pa-rs 0.92.10)

Checked again on 2026-12-23 with `cargo audit` on `rust/Cargo.lock` for 0.92.10: these three,
and nothing else.

Checked on 2026-12-21. c2pa-rs `main` of 2026-12-18 (`4851e61`) no longer uses chrono, but no
release has it yet; `main` still has rsa 0.9 and proc-macro-error.

| Advisory | Crate and version | Why it can't be updated | What could reach it |
|---|---|---|---|
| RUSTSEC-2023-0071 (GHSA-c38w-74pg-36hr, CVE-2023-49092): Marvin timing side channel in RSA private-key operations | rsa 0.9.10 | Fixed only in 0.10.0. c2pa_raw_crypto 0.3.0, the newest release c2pa-rs 0.92.10 allows, requires rsa `^0.9`. | Only RSA signing with a private key that the app hands to the library: `Signer(certsPEM:privateKeyPEM:algorithm:)` or `Signer(info:)` with `.ps256`, `.ps384` or `.ps512`, or a signer in the settings JSON. The callback signer (`Signer(algorithm:certificateChainPEM:tsa:sign:)`, USAGE.md section 3) never gives the library a private key, and ECDSA (`.es256`) doesn't use rsa. Verifying RSA signatures uses public keys only. |
| RUSTSEC-2026-0543: chrono is unmaintained (informational, no vulnerability) | chrono 0.4.46 | Every release is covered. c2pa-rs 0.92.10 requires chrono `^0.4.44`. | No vulnerability is reported. Used for dates in manifests, validation results and time stamps. |
| RUSTSEC-2024-0370: proc-macro-error is unmaintained (informational, no vulnerability) | proc-macro-error 1.0.4 (and proc-macro-error-attr 1.0.4) | Required by static-regular-grammar 2.0.2, a procedural macro of iref 3, which c2pa-rs 0.92.10 requires. | Nothing at run time: it runs on the build machine while the library compiles. No symbol in either slice names `proc_macro_error`. |
