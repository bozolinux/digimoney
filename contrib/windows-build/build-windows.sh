#!/bin/bash
# Build the Windows x86_64 wallet (DigiMoney-Qt.exe, static, no DLLs) in Docker.
# On a Mac: colima start --vz-rosetta. First run builds deps incl. Qt (an hour+).
# Output: contrib/windows-build/out/DigiMoney-Qt.exe and a zip.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TREE=$(cd "$HERE/../.." && pwd)
ROOT=$(cd "$TREE/.." && pwd)            # parent folder mounted as /work
REL=${TREE#$ROOT/}
DEPS=${DGM_DEPS_WIN:-$ROOT/windows-build/deps}
SRCT=${DGM_SRC_TARBALLS:-$ROOT/deps/src}
mkdir -p "$DEPS"
docker image inspect dgm-winbuilder >/dev/null 2>&1 || docker build -t dgm-winbuilder "$HERE"
docker run --rm -v "$ROOT:/work" -e DEPS="/work/${DEPS#$ROOT/}" -e SRCTARBALLS="/work/${SRCT#$ROOT/}" \
  dgm-winbuilder bash "/work/$REL/contrib/windows-build/deps.sh"
docker run --rm -v "$ROOT:/work" -e DEPS="/work/${DEPS#$ROOT/}" -e TREE="/work/$REL" \
  -e OUT="/work/$REL/contrib/windows-build/out" dgm-winbuilder bash "/work/$REL/contrib/windows-build/build-wallet.sh"
V=$(grep '^VERSION' "$TREE/digimoney-qt.pro" | awk '{print $3}' | cut -d. -f1-3)
cd "$HERE/out" && rm -f "DigiMoney-Qt-$V-win64.zip" && zip -q "DigiMoney-Qt-$V-win64.zip" DigiMoney-Qt.exe \
  && shasum -a 256 "DigiMoney-Qt-$V-win64.zip" | tee "DigiMoney-Qt-$V-win64.zip.sha256"
