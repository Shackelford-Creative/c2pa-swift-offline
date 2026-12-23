#!/usr/bin/env bash
# Tests for scripts/check-no-networking.sh: each case builds a small iOS dylib with
# clang and checks pass or fail: an empty dylib with no symbols (as a stripped placeholder framework
# is), a dylib with ordinary code, a dylib importing socket(), and a truncated Mach-O
# that nm can't read. macOS only; needs Xcode's command line tools.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
check="$here/scripts/check-no-networking.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
failures=0

# dylib <name> <C source>: an arm64 iOS dylib built from the source.
dylib() {
  printf '%b' "$2" >"$work/$1.c"
  xcrun clang -dynamiclib -target arm64-apple-ios26.0 -isysroot "$sdk" "$work/$1.c" -o "$work/$1.dylib"
  echo "$work/$1.dylib"
}
expect() { # expect pass|fail "name" file
  local want=$1 name=$2 file=$3 got
  if "$check" "$file" >"$work/out" 2>&1; then got=pass; else got=fail; fi
  if [[ $got == "$want" ]]; then echo "ok   $name"; else
    echo "FAIL $name (expected $want, got $got)"; sed 's/^/     /' "$work/out"; failures=$((failures + 1)); fi
}

empty=$(dylib empty '')
if [[ $(otool -l "$empty" | awk '$1 == "nsyms" { print $2 }') != 0 ]]; then
  echo "FAIL the empty dylib fixture has symbols; the test can't check the empty case"; exit 1
fi
expect pass "an empty dylib with no symbols" "$empty"
expect pass "a dylib with ordinary code" "$(dylib plain 'int add(int a, int b) { return a + b; }\n')"
expect fail "a dylib that imports socket()" \
  "$(dylib socket '#include <sys/socket.h>\nint open_socket(void) { return socket(AF_INET, SOCK_STREAM, 0); }\n')"

truncated="$work/truncated.dylib"
head -c 4000 "$(dylib whole 'int one(void) { return 1; }\n')" >"$truncated"
expect fail "a truncated Mach-O nm can't read" "$truncated"

if [[ $failures -ne 0 ]]; then echo "$failures check-no-networking test(s) failed"; exit 1; fi
echo "check-no-networking tests passed"
