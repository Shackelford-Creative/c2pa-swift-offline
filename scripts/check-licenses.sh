#!/usr/bin/env bash
# License review of every Rust crate compiled into the network-free C2PA library.
# Usage: scripts/check-licenses.sh <work-dir> [--write]
#   <work-dir>  the folder scripts/build.sh used (it holds the prepared c2pa-rs checkout).
# 1. cargo-deny: every crate's license is in rust/deny.toml's allow list (licences that
#    let open- and closed-source apps ship the library), and no network crate is in the graph.
# 2. rust/CRATES.md lists every compiled crate with its version and license, and the Rust
#    standard library; the check fails if it is out of date. Pass --write to update it.
# 3. THIRD-PARTY-LICENSES.txt holds their license texts (--write too).
# 4. Every object in the built libraries belongs to a listed crate or the standard library.
# Run after scripts/build.sh. Needs cargo, rustc (rustup) and cargo-deny on PATH.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
# Absolute, because the steps below run inside the c2pa-rs checkout and pass it on.
work="$(cd "${1:?usage: check-licenses.sh <work-dir> [--write]}" && pwd)"
mode="${2:-check}"
src="$(cd "$work/c2pa-rs" && pwd)"
# shellcheck source=../rust/versions.env
. "$here/rust/versions.env"

cd "$src"
cargo deny --manifest-path c2pa_c_ffi/Cargo.toml --config "$here/rust/deny.toml" \
  check licenses bans

# 2-4. scripts/third_party_notices.py: the crates compiled into the library (normal dependencies
# for each Apple target, with the build's features, matched by cargo metadata run with the same
# features; a name it can't match fails), CRATES.md with the Rust standard library as its last
# row, the license texts that ship with the library (THIRD-PARTY-LICENSES.txt), and
# every object in each built libc2pa_c.a belonging to a listed crate or the standard library.
sysroot=$(rustc --print sysroot)
write=()
[[ "$mode" == "--write" ]] && write=(--write)
if python3 -I "$here/scripts/third_party_notices.py" "$here" --c2pa-work "$work" --rust-sysroot "$sysroot" ${write[@]+"${write[@]}"}; then
  echo "c2pa-swift-offline: licenses ok; CRATES.md and THIRD-PARTY-LICENSES.txt match the build"
else
  echo "c2pa-swift-offline: license files are out of date or incomplete; run scripts/check-licenses.sh <work-dir> --write after a build"; exit 1
fi
