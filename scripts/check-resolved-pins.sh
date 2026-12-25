#!/usr/bin/env bash
# Fails when Package.resolved names other Swift package versions than the committed file does:
# a build resolved versions this repository hasn't tested and rewrote the file.
# Package.swift requires ranges, so the committed Package.resolved is what pins the versions.
#
#   scripts/check-resolved-pins.sh [root]     (after a build; the repository root by default)
#
# Only the pins are compared. The file's originHash may be rewritten without a version changing.
set -euo pipefail
cd "${1:-.}"
python3 -I - <<'PY'
import json, subprocess, sys


def pins(text):
    return sorted((p["identity"], p["state"].get("version"), p["state"]["revision"]) for p in json.loads(text)["pins"])


committed = subprocess.run(["git", "show", "HEAD:Package.resolved"], capture_output=True, text=True)
if committed.returncode:
    sys.exit("check-resolved-pins: Package.resolved isn't committed")
try:
    with open("Package.resolved", encoding="utf-8") as handle:
        now = pins(handle.read())
except OSError:
    sys.exit("check-resolved-pins: Package.resolved is missing")
was = pins(committed.stdout)
if now != was:
    sys.exit(f"check-resolved-pins: the build used other versions than the committed Package.resolved\ncommitted: {was}\nbuild:     {now}")
print("check-resolved-pins: the build used the committed versions")
PY
