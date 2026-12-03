#!/bin/bash
# Rewrites patches/*.patch from a MeshAgent working tree prepared with tools/prepare-source.sh
# (after fixing conflicts or changing the code). Each patch keeps covering the same source file.
#   tools/refresh-patches.sh <dir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
DIR=${1:?usage: refresh-patches.sh <dir>}
find "$DIR" -name '*.rej' -o -name '*.orig' | grep . && { echo "Remove the *.rej / *.orig files first"; exit 1; } || true
for p in "$HERE"/patches/*.patch; do
  f=$(sed -n 's#^diff --git a/\(.*\) b/.*#\1#p' "$p" | head -1)
  git -C "$DIR" diff -- "$f" > "$p.new"
  [ -s "$p.new" ] || { echo "No changes left in $f: is it already upstream? Keeping $(basename "$p")"; rm "$p.new"; continue; }
  mv "$p.new" "$p"; echo "updated $(basename "$p")  <- $f"
done
other=$(git -C "$DIR" diff --name-only | grep -v -F -f <(for p in "$HERE"/patches/*.patch; do sed -n 's#^diff --git a/\(.*\) b/.*#\1#p' "$p"; done) || true)
[ -z "$other" ] || echo "WARNING: changed files not covered by any patch (add a new patches/NNNN-*.patch): $other"
