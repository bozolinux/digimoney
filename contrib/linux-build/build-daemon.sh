#!/bin/bash
# Cross-build a fully static x86_64 Linux digimoneyd. Run inside dgm-builder after deps.sh.
# Works on a temporary copy of src/ so the macOS build's objects are left alone.
set -euo pipefail
HOST=x86_64-linux-gnu
P=${DEPS:-/work/linux-build/deps}
OUT=${OUT:-/work/linux-build/out}
SRC=${SRC:-/work/src}
W=/tmp/dgm-src
J=$(nproc)
export CC=$HOST-gcc CXX=$HOST-g++ AR=$HOST-ar RANLIB=$HOST-ranlib

rm -rf "$W" && cp -a "$SRC" "$W" && cd "$W"
find . \( -name '*.o' -o -name '*.a' -o -name '*.P' -o -name '*.la' -o -name '*.lo' \) -delete
rm -rf secp256k1/.libs secp256k1/src/.libs
# newer Boost's thread library needs boost_chrono at link time
sed -i 's/^\( *-l boost_thread\$(BOOST_LIB_SUFFIX) \\\)$/\1\n   -l boost_chrono$(BOOST_LIB_SUFFIX) \\/' makefile.unix
grep -q "boost_chrono" makefile.unix

echo "=== secp256k1"
( cd secp256k1 && chmod +x autogen.sh && ./autogen.sh >/dev/null 2>&1 && \
  ./configure --host=$HOST --enable-module-recovery --disable-shared --with-pic \
              CPPFLAGS="-I$P/include" LDFLAGS="-L$P/lib" >/dev/null && make -j"$J" >/dev/null )
test -f secp256k1/src/libsecp256k1_la-secp256k1.o

echo "=== leveldb"
( cd leveldb && chmod +x build_detect_platform && \
  TARGET_OS=Linux make -j"$J" libleveldb.a libmemenv.a >/dev/null )

echo "=== digimoneyd"
make -j"$J" -f makefile.unix STATIC=all USE_UPNP=- \
  CXX=$CXX LINK=$CXX \
  BOOST_INCLUDE_PATH=$P/include BOOST_LIB_PATH=$P/lib BOOST_LIB_SUFFIX= \
  BDB_INCLUDE_PATH=$P/include BDB_LIB_PATH=$P/lib BDB_LIB_SUFFIX= \
  OPENSSL_INCLUDE_PATH=$P/include OPENSSL_LIB_PATH=$P/lib \
  CXXFLAGS="-std=c++14 -DBOOST_BIND_GLOBAL_PLACEHOLDERS -w" \
  LDFLAGS="-static -L$P/lib" \
  DEBUGFLAGS= digimoneyd

mkdir -p "$OUT" && cp digimoneyd "$OUT/" && $HOST-strip "$OUT/digimoneyd"
file "$OUT/digimoneyd"; ls -lh "$OUT/digimoneyd"
