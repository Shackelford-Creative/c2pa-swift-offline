#!/usr/bin/env bash
# Tests for scripts/cross-check-c2patool.sh, with a stand-in for c2patool that prints canned
# reports, so it runs anywhere.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

# The stand-in prints $work/reports/<file name>.json for the file it is given.
mkdir -p "$work/reports" "$work/files"
cat >"$work/c2patool" <<'TOOL'
#!/usr/bin/env bash
[[ $1 == --version ]] && { echo "c2patool stand-in"; exit 0; }
report="$(dirname "$0")/reports/$(basename "$1").json"
[[ -f $report ]] || { echo "Error: No claim found"; exit 1; }
cat "$report"
TOOL
chmod +x "$work/c2patool"

report() { # report <file> <state> <success codes> <failure codes>
  python3 -I -c '
import json, sys
codes = lambda text: [{"code": c} for c in text.split()]
print(json.dumps({"validation_state": sys.argv[1], "validation_results": {"activeManifest": {
  "success": codes(sys.argv[2]), "informational": [], "failure": codes(sys.argv[3])}}}))
' "$2" "$3" "$4" >"$work/reports/$1.json"
  touch "$work/files/$1"
}
good() {
  report signed.jpg Valid "claimSignature.validated assertion.dataHash.match" "signingCredential.untrusted"
  report altered.jpg Invalid "claimSignature.validated" "signingCredential.untrusted assertion.dataHash.mismatch"
  report wrong-key.jpg Invalid "" "claimSignature.mismatch"
}
expect() { # expect <exit code> <name> <text the output must contain>
  local code=0
  C2PATOOL="$work/c2patool" "$here/scripts/cross-check-c2patool.sh" "$work/files" >"$work/out" 2>&1 || code=$?
  if [[ $code == "$1" ]] && grep -qF -- "$3" "$work/out"; then echo "ok   $2"; else
    echo "FAIL $2 (expected exit $1 with \"$3\", got $code)"; sed 's/^/     /' "$work/out"; failures=$((failures + 1)); fi
}

good
expect 0 "reports matching the tests pass" "c2patool agrees with the tests"

good; report signed.jpg Invalid "claimSignature.validated assertion.dataHash.match" ""
expect 1 "a signed file c2patool calls invalid fails" "FAIL signed.jpg: state Invalid, expected Valid"

good; report signed.jpg Valid "claimSignature.validated assertion.dataHash.match" "signingCredential.untrusted claimSignature.insideValidity.missing"
expect 1 "a valid file may have no failure but the untrusted signer" "failures"

good; report altered.jpg Valid "claimSignature.validated assertion.dataHash.match" ""
expect 1 "an altered file c2patool accepts fails" "FAIL altered.jpg"

good; report wrong-key.jpg Invalid "" "assertion.dataHash.mismatch"
expect 1 "the wrong failure code fails" "no claimSignature.mismatch in failure"

good; rm "$work/files/wrong-key.jpg"
expect 1 "a missing file fails" "FAIL wrong-key.jpg: missing"

good; rm "$work/reports/signed.jpg.json"
expect 1 "a file c2patool can't read fails" "c2patool could not read it"

if [[ $failures -ne 0 ]]; then echo "$failures cross-check test(s) failed"; exit 1; fi
echo "cross-check tests passed"
