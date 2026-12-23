#!/usr/bin/env bash
# Reads the files the tests signed with a second C2PA reader, c2patool, and checks that it reaches
# the same verdicts as the tests (docs/BUILDING.md, "Cross-check with c2patool").
#
# Usage: scripts/cross-check-c2patool.sh <folder>
#   <folder> holds signed.jpg, altered.jpg and wrong-key.jpg, written by the tests when
#   C2PA_SWIFT_OFFLINE_TEST_OUTPUT names it. C2PATOOL names the c2patool binary (default:
#   c2patool on PATH).
#
# c2patool is built on c2pa-rs too, so this is not an independent implementation of C2PA. It is
# independent of this package's Swift wrapper, its network-free build settings and its crypto
# backend (c2patool uses OpenSSL), and it catches a file that only this package can read.
set -euo pipefail

folder="${1:?usage: cross-check-c2patool.sh <folder>}"
tool="${C2PATOOL:-c2patool}"
failures=0

# check <file> <expected state> <code that must be present> <list it must be in>
check() {
  local file="$folder/$1" report
  if [[ ! -f $file ]]; then echo "FAIL $1: missing (did the tests run with C2PA_SWIFT_OFFLINE_TEST_OUTPUT?)"; failures=$((failures + 1)); return; fi
  if ! report=$("$tool" "$file" 2>&1); then echo "FAIL $1: c2patool could not read it: $report"; failures=$((failures + 1)); return; fi
  if python3 -I -c '
import json, sys
report, state, code, kind = json.loads(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
active = report.get("validation_results", {}).get("activeManifest", {})
codes = {k: {s.get("code") for s in active.get(k, [])} for k in ("success", "failure")}
problems = []
found = report.get("validation_state")
if found != state:
    problems.append(f"state {found}, expected {state}")
if code not in codes[kind]:
    problems.append(f"no {code} in {kind}")
# A self-issued certificate is never on a trust list; that is the only failure a valid file may have.
failed = sorted(codes["failure"])
if state == "Valid" and set(failed) - {"signingCredential.untrusted"}:
    problems.append(f"failures {failed}")
print("; ".join(problems))
sys.exit(1 if problems else 0)
' "$report" "$2" "$3" "$4" >"$folder/.check" 2>&1; then
    echo "ok   $1: $2, $3"
  else
    echo "FAIL $1: $(cat "$folder/.check")"; failures=$((failures + 1))
  fi
  rm -f "$folder/.check"
}

"$tool" --version
check signed.jpg Valid claimSignature.validated success
check signed.jpg Valid assertion.dataHash.match success
check altered.jpg Invalid assertion.dataHash.mismatch failure
check wrong-key.jpg Invalid claimSignature.mismatch failure

if [[ $failures -ne 0 ]]; then echo "c2patool disagrees with the tests on $failures check(s)"; exit 1; fi
echo "c2patool agrees with the tests"
