#!/bin/bash
# Checks out MeshAgent at a commit and applies patches/*.patch, to work on the patches.
#   tools/prepare-source.sh <dir> [commit]      (default commit: the one pinned in upstream.json)
# If a patch does not apply, it is retried with --reject: fix the *.rej hunks by hand, then run
# tools/refresh-patches.sh <dir> to rewrite patches/ from your working tree.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
DIR=${1:?usage: prepare-source.sh <dir> [commit]}
COMMIT=${2:-$(python3 -c "import json;print(json.load(open('$HERE/upstream.json'))['meshagent']['commit'])")}
REPO=$(python3 -c "import json;print(json.load(open('$HERE/upstream.json'))['meshagent']['repository'])")
rm -rf "$DIR"; git init -q "$DIR"; git -C "$DIR" remote add origin "$REPO"
git -C "$DIR" fetch -q --depth 1 origin "$COMMIT"; git -C "$DIR" -c advice.detachedHead=false checkout -q FETCH_HEAD
echo "MeshAgent $(git -C "$DIR" rev-parse HEAD) ($(git -C "$DIR" log -1 --format=%cs))"
fail=0
for p in "$HERE"/patches/*.patch; do
  if git -C "$DIR" apply --whitespace=nowarn "$p"; then echo "OK      $(basename "$p")"
  else echo "CONFLICT $(basename "$p")"; git -C "$DIR" apply --reject --whitespace=nowarn "$p" || true; fail=1; fi
done
[ $fail = 0 ] && echo "All patches applied." || { echo "Resolve the *.rej files listed above, then run tools/refresh-patches.sh $DIR"; exit 1; }
