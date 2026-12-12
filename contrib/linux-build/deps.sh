#!/bin/bash
# Cross-build static dependencies for x86_64 Linux into linux-build/deps.
# Runs inside the dgm-builder container with the project mounted at /work.
set -euo pipefail
HOST=x86_64-linux-gnu
P=${DEPS:-/work/linux-build/deps}
S=${SRCTARBALLS:-/work/deps/src}         # source tarballs (shared with the macOS build)
B=/tmp/depbuild
J=$(nproc)
rm -rf "$B"; mkdir -p "$B" "$P"
export CC=$HOST-gcc CXX=$HOST-g++ AR=$HOST-ar RANLIB=$HOST-ranlib

echo "=== zlib"
cd "$B" && tar xzf "$S/zlib-1.3.1.tar.gz" && cd zlib-1.3.1
./configure --static --prefix="$P" && make -j"$J" && make install

echo "=== gmp"
cd "$B" && tar xJf "$S/gmp-6.3.0.tar.xz" && cd gmp-6.3.0
./configure --host=$HOST --build=aarch64-linux-gnu --disable-shared --enable-static --with-pic --prefix="$P"
make -j"$J" && make install

echo "=== openssl 1.0.2u"
cd "$B" && tar xzf "$S/openssl-1.0.2u.tar.gz" && cd openssl-1.0.2u
( unset CC CXX AR RANLIB
  ./Configure linux-x86_64 --cross-compile-prefix=$HOST- no-shared no-dso no-ssl2 no-ssl3 \
      --prefix="$P" --openssldir=/usr/lib/ssl
  make depend >/dev/null 2>&1 || true
  make -j"$J" || make
  make install_sw )

echo "=== berkeley db 4.8.30"
cd "$B" && tar xzf "$S/db-4.8.30.NC.tar.gz" && cd db-4.8.30.NC && chmod -R u+w .
sed -i 's/__atomic_compare_exchange/__atomic_compare_exchange_db/g' dbinc/atomic.h
grep -rlw atomic_init dbinc mp mutex env txn | xargs sed -i 's/\batomic_init\b/atomic_init_db/g'
cp /usr/share/misc/config.guess /usr/share/misc/config.sub dist/ 2>/dev/null || \
  cp /usr/share/automake-*/config.{guess,sub} dist/
cd build_unix
CFLAGS="-O2 -fPIC -Wno-error=implicit-function-declaration -Wno-error=implicit-int -Wno-error=int-conversion" \
CXXFLAGS="-O2 -fPIC -std=c++11" \
  ../dist/configure --host=$HOST --enable-cxx --disable-shared --disable-replication --with-pic --prefix="$P"
make -j"$J" libdb_cxx-4.8.a libdb-4.8.a && make install_lib install_include

echo "=== boost 1.84"
cd "$B" && tar xjf "$S/boost_1_84_0.tar.bz2" && cd boost_1_84_0
( unset CC CXX AR RANLIB
  ./bootstrap.sh --with-libraries=system,filesystem,program_options,thread,chrono,date_time,atomic
  echo "using gcc : x86 : $HOST-g++ : <archiver>$HOST-ar <ranlib>$HOST-ranlib ;" > user-config.jam
  ./b2 -j"$J" --user-config=user-config.jam toolset=gcc-x86 target-os=linux architecture=x86 \
       address-model=64 link=static threading=multi variant=release \
       cxxflags="-std=c++14 -fPIC" --prefix="$P" install >/tmp/boost.log 2>&1 || { tail -30 /tmp/boost.log; exit 1; } )

echo "=== done"; ls "$P/lib"
