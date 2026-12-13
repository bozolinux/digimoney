#!/bin/bash
# Cross-build DigiMoney-Qt.exe (static) inside dgm-winbuilder after deps.sh.
set -euo pipefail
HOST=x86_64-w64-mingw32
P=${DEPS:?}
OUT=${OUT:?}
W=/tmp/dgm-win
J=$(nproc)
# copy the source only: skip git history and build outputs (the Mac app,
# dist/ and out/ folders may be rewritten by other builds while this runs)
rm -rf "$W" && mkdir -p "$W"
# (tar exits 1 if a file changed while read, e.g. .DS_Store; only >1 is an error)
{ tar -C "${TREE:?}" --exclude=./.git --exclude=./dist --exclude=./DigiMoney-Qt.app \
    --exclude=./build --exclude='./contrib/*/out' --exclude=.DS_Store \
    --warning=no-file-changed -cf - . || [ $? -eq 1 ]; } | tar -C "$W" -xf -
cd "$W"
find src \( -name '*.o' -o -name '*.a' -o -name '*.la' -o -name '*.lo' \) -delete
rm -rf src/secp256k1/.libs src/secp256k1/src/.libs Makefile* build release debug

echo "=== secp256k1"
( cd src/secp256k1 && chmod +x autogen.sh && ./autogen.sh >/dev/null 2>&1 && \
  ./configure --host=$HOST --enable-module-recovery --disable-shared --with-pic --with-bignum=no >/dev/null && make -j"$J" >/dev/null )
echo "=== leveldb"
( cd src/leveldb && chmod +x build_detect_platform && \
  TARGET_OS=OS_WINDOWS_CROSSCOMPILE CC=$HOST-gcc CXX=$HOST-g++ make -j"$J" libleveldb.a libmemenv.a >/dev/null && \
  $HOST-ranlib libleveldb.a libmemenv.a )
echo "=== DigiMoney-Qt.exe"
export DGM_DEPS="$P"
"$P/qt/bin/qmake" digimoney-qt.pro -spec win32-g++ USE_QRCODE=1 USE_UPNP=- USE_BUILD_INFO=1 \
   QMAKE_LRELEASE=/usr/lib/qt5/bin/lrelease RELEASE=1
make -j"$J" -f Makefile.Release
mkdir -p "$OUT"
cp release/DigiMoney-Qt.exe "$OUT/" 2>/dev/null || cp release/digimoney-qt.exe "$OUT/DigiMoney-Qt.exe"
$HOST-strip "$OUT/DigiMoney-Qt.exe"
file "$OUT/DigiMoney-Qt.exe"; ls -lh "$OUT/DigiMoney-Qt.exe"
