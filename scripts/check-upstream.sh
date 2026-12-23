#!/usr/bin/env bash
# Says whether c2pa-rs or c2pa-swift has a newer release than the one pinned in rust/versions.env
# (docs/UPDATING.md). Reads the two repositories' release tags with `git ls-remote`; needs no
# token and changes nothing.
#
# Usage: scripts/check-upstream.sh
# Output: one line per upstream, "<name> <pinned> -> <newest>" when newer, or "<name> <pinned> is
# the newest". Exit 0 when both are current, 10 when either has a newer release, 1 on an error.
#
# For tests: C2PA_UPSTREAM_TAGS_DIR=<dir> reads the tags from <dir>/c2pa-rs and <dir>/c2pa-swift
# (one ls-remote line each) instead of the network.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../rust/versions.env
. "$here/rust/versions.env"

tags() { # tags <name> <repository> <prefix>: the release tags, without the prefix
  local lines
  if [[ -n ${C2PA_UPSTREAM_TAGS_DIR:-} ]]; then
    lines=$(cat "$C2PA_UPSTREAM_TAGS_DIR/$1")
  else
    lines=$(git ls-remote --tags --refs "$2" "refs/tags/$3*")
  fi
  # Only plain releases (X.Y.Z): no pre-releases, no other crates' tags.
  awk '{print $2}' <<<"$lines" | sed -n "s#^refs/tags/$3\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)\$#\1#p"
}

newest() { sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1; }

status=0
check() { # check <name> <repository> <prefix> <pinned tag>
  local list latest pinned=${4#"$3"}
  list=$(tags "$1" "$2" "$3") || { echo "upstream: can't read the tags of $1"; exit 1; }
  latest=$(newest <<<"$list")
  [[ -n $latest ]] || { echo "upstream: no release tags found for $1"; exit 1; }
  if [[ $latest == "$pinned" ]] || [[ $(printf '%s\n%s\n' "$latest" "$pinned" | newest) == "$pinned" ]]; then
    echo "$1 $pinned is the newest"
  else
    echo "$1 $pinned -> $latest"
    status=10
  fi
}

check c2pa-rs "$C2PA_RS_REPOSITORY" c2pa-v "$C2PA_RS_TAG"
check c2pa-swift "$C2PA_SWIFT_REPOSITORY" v "$C2PA_SWIFT_TAG"
exit $status
