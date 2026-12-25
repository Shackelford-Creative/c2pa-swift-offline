# Updating c2pa-rs and c2pa-swift

The package follows the newest c2pa-rs and c2pa-swift releases. The `upstream` workflow checks
every day (`scripts/check-upstream.sh`) and opens an issue, "Update c2pa-rs to X.Y.Z", when one
is out. Each update is a pull request that passes CI, including the networking and licence
checks, and ships in a new release once the maintainer approves it.

Until 1.1.0 is released, every new upstream release goes into 1.1.0 (the maintainer's decision of
2026-12-23): its issue and pull request belong to the 1.1.0 milestone, and no 1.0.x is made for
it. An upstream release that fixes a security problem is reported to the maintainer at once, who
decides whether it ships sooner.

1. Read the c2pa-rs and c2pa-swift changelogs since the pinned versions, and note anything that
   touches networking, signing, the C API or licences. Record the review in the pull request.
2. Pick the c2pa-swift release written for the new c2pa-rs C API. The wrapper and the library
   must match.
3. In `rust/versions.env`, change `C2PA_RS_TAG` and `C2PA_RS_COMMIT` (and `C2PA_SWIFT_TAG` and
   `C2PA_SWIFT_COMMIT` when the wrapper changes) (the commit the tag points
   to, from `git ls-remote https://github.com/contentauth/c2pa-rs refs/tags/<tag>`).
4. Check `rust/c2pa_c_ffi.patch` still applies (`git apply --check` in a checkout of the tag)
   and still removes every network feature; update it if `c2pa_c_ffi/Cargo.toml` changed.
5. Update `rust/Cargo.lock` in the patched checkout with the pinned toolchain: copy the current
   one in and run `cargo metadata --format-version 1 >/dev/null`, which changes only what the new
   c2pa-rs needs. Move other crates (`cargo update -p <crate>`) only to fix an advisory, and
   say why in the pull request. Then run `cargo audit` and fix or record advisories
   (ADVISORIES.md).
6. Copy the new c2pa-swift `Library/Sources` over `Sources/C2PA` and reapply the changes in
   `Sources/C2PA/UPSTREAM.md`. Check with `grep -rn "URLSession\|NSLog\|print(" Sources/C2PA`.
7. Build (`scripts/build.sh work`), then `scripts/check-licenses.sh work --write`
   (on a machine that can't build for iOS, `scripts/third_party_notices.py` with
   `--skip-object-check` writes the two files from the checkout alone; CI still checks the objects), and review the
   changes to `rust/CRATES.md` and `THIRD-PARTY-LICENSES.txt`: a new licence must be on
   `rust/deny.toml`'s allow list, and adding one to that list is a reviewed decision.
8. Put the new checksum in `Package.swift` (the `library` job prints the one it built as an
   annotation, "C2PAC.xcframework.zip SHA-256", and fails until `Package.swift` has it), run the tests on the Simulator, and update
   `THIRD_PARTY.md`, the README's table and `CHANGELOG.md`. Release as in RELEASING.md.

To update only the Rust toolchain, change `rust/rust-toolchain.toml` and the version in
`.github/workflows/build.yml`; the checksum changes.

To update a Swift package (swift-certificates, swift-asn1 or swift-crypto), change its version in
`Package.resolved` with `swift package update <name>`, test it, and put the version in
`THIRD_PARTY.md`. Raise its lower bound in `Package.swift` to the new version when the update is
past an advisory (ADVISORIES.md), so that no app can resolve the version with the advisory.
