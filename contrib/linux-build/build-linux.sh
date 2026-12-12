#!/bin/bash
# Build a fully static x86_64 Linux digimoneyd for this source tree.
# Needs Docker (on a Mac: colima start --vz-rosetta). Uses the dgm-builder
# image from ./Dockerfile and the static deps built by deps.sh.
#   DGM_DEPS_LINUX  folder with the cross-built deps (default: ../../../linux-build/deps)
# Output: contrib/linux-build/out/digimoneyd
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TREE=$(cd "$HERE/../.." && pwd)
ROOT=$(cd "$TREE/.." && pwd)            # parent folder mounted as /work
REL=${TREE#$ROOT/}
DEPS=${DGM_DEPS_LINUX:-$ROOT/linux-build/deps}
docker image inspect dgm-builder >/dev/null 2>&1 || docker build --platform linux/arm64 -t dgm-builder "$HERE"
if [ ! -f "$DEPS/lib/libssl.a" ]; then
  echo "building deps into $DEPS (one time)"
  docker run --rm -v "$ROOT:/work" -e DEPS="/work/${DEPS#$ROOT/}" dgm-builder bash "/work/$REL/contrib/linux-build/deps.sh"
fi
docker run --rm -v "$ROOT:/work" \
  -e DEPS="/work/${DEPS#$ROOT/}" -e SRC="/work/$REL/src" -e OUT="/work/$REL/contrib/linux-build/out" \
  dgm-builder bash "/work/$REL/contrib/linux-build/build-daemon.sh"
