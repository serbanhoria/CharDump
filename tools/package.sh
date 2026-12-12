#!/usr/bin/env bash
# Build CharDump.zip: one folder named CharDump, ready to drop into
# World of Warcraft\_forever_\Interface\AddOns\
# Usage: tools/package.sh [git-ref] [output.zip]
set -euo pipefail
ref="${1:-HEAD}"
out="${2:-CharDump.zip}"
cd "$(git rev-parse --show-toplevel)"
git archive --format=zip --prefix=CharDump/ -o "$out" "$ref" -- \
  CharDump.toc CharDump.lua CharDumpData.lua \
  Make-DeleteList.ps1 "Make Delete List.bat" "Auto Delete List (keep open).bat" \
  README.md LICENSE licenses
echo "Built $out from $ref"
