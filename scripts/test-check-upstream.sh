#!/usr/bin/env bash
# Tests for scripts/check-upstream.sh, with tag lists from files instead of the network.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0
# shellcheck source=../rust/versions.env
. "$here/rust/versions.env"
rs=${C2PA_RS_TAG#c2pa-v}
swift=${C2PA_SWIFT_TAG#v}

expect() { # expect <exit code> <name> <text the output must contain>
  local code=0
  C2PA_UPSTREAM_TAGS_DIR=$work "$here/scripts/check-upstream.sh" >"$work/out" 2>&1 || code=$?
  if [[ $code == "$1" ]] && grep -qF -- "$3" "$work/out"; then echo "ok   $2"; else
    echo "FAIL $2 (expected exit $1 with \"$3\", got $code)"; sed 's/^/     /' "$work/out"; failures=$((failures + 1)); fi
}
line() { printf '0000000000000000000000000000000000000000\trefs/tags/%s\n' "$@"; }

line "c2pa-v$rs" c2pa-v0.1.0 c2pa-c-ffi-v9.9.9 "c2pa-v$rs-rc.1" >"$work/c2pa-rs"
line "v$swift" v0.0.16 >"$work/c2pa-swift"
expect 0 "both pinned releases are the newest" "c2pa-rs $rs is the newest"

line "c2pa-v$rs" c2pa-v99.0.0 >"$work/c2pa-rs"
expect 10 "a newer c2pa-rs release" "c2pa-rs $rs -> 99.0.0"

line "c2pa-v$rs" c2pa-v99.0.0-rc.1 c2pa-c-ffi-v99.0.0 >"$work/c2pa-rs"
expect 0 "pre-releases and other crates' tags don't count" "c2pa-rs $rs is the newest"

line "v$swift" v99.1.0 >"$work/c2pa-swift"
expect 10 "a newer c2pa-swift release" "c2pa-swift $swift -> 99.1.0"

line "v$swift" v0.0.9 v0.0.10 >"$work/c2pa-swift"
expect 0 "numbers compare as numbers, not text" "c2pa-swift $swift is the newest"

: >"$work/c2pa-rs"
expect 1 "no tags is an error" "no release tags found for c2pa-rs"

if [[ $failures -ne 0 ]]; then echo "$failures check-upstream test(s) failed"; exit 1; fi
echo "check-upstream tests passed"
