#!/usr/bin/env bash
# Tests for scripts/check-resolved-pins.sh, each in a small Git repository of its own.
set -euo pipefail

check="$(cd "$(dirname "$0")" && pwd)/check-resolved-pins.sh"
failures=0

# resolved <originHash> <version> <revision>: a Package.resolved with one pin.
resolved() {
  printf '{"originHash":"%s","pins":[{"identity":"swift-crypto","state":{"revision":"%s","version":"%s"}}],"version":3}\n' "$1" "$3" "$2"
}

tree() { # a repository with a committed Package.resolved
  local d; d=$(mktemp -d)
  resolved one 5.4.0 aaaa >"$d/Package.resolved"
  git -C "$d" init -q
  git -C "$d" add Package.resolved
  git -C "$d" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -qm test
  echo "$d"
}

expect() { # expect pass|fail "name" dir "text the output must hold"
  local want=$1 name=$2 dir=$3 text=$4 got output
  if output=$("$check" "$dir" 2>&1); then got=pass; else got=fail; fi
  if [[ $got == "$want" && $output == *"$text"* ]]; then echo "ok   $name"; else
    echo "FAIL $name (expected $want with '$text', got $got): $output"; failures=$((failures + 1)); fi
  rm -rf "${dir:?}"
}

expect pass "the committed file" "$(tree)" "used the committed versions"
d=$(tree); resolved two 5.4.0 aaaa >"$d/Package.resolved"
expect pass "only originHash changed" "$d" "used the committed versions"
d=$(tree); resolved one 5.5.0 aaaa >"$d/Package.resolved"
expect fail "another version" "$d" "used other versions"
d=$(tree); resolved one 5.4.0 bbbb >"$d/Package.resolved"
expect fail "the same version at another revision" "$d" "used other versions"
d=$(tree); rm "$d/Package.resolved"
expect fail "the file is gone" "$d" "is missing"
d=$(tree); git -C "$d" rm -q --cached Package.resolved
git -C "$d" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -qm remove
expect fail "the file was never committed" "$d" "isn't committed"

if (( failures )); then echo "$failures test(s) failed"; exit 1; fi
echo "all tests passed"
