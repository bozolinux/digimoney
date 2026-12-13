#!/bin/bash
# Cross-build static Windows x86_64 dependencies (zlib, OpenSSL 1.0.2u,
# BDB 4.8, Boost 1.84, libqrencode, Qt 5.15 qtbase) into $DEPS.
set -euo pipefail
HOST=x86_64-w64-mingw32
P=${DEPS:?}
S=${SRCTARBALLS:?}
B=/tmp/windeps
J=$(nproc)
mkdir -p "$B" "$P"
export CC=$HOST-gcc CXX=$HOST-g++ AR=$HOST-ar RANLIB=$HOST-ranlib WINDRES=$HOST-windres
stamp() { [ -f "$P/.done-$1" ]; }
done_() { touch "$P/.done-$1"; }

if ! stamp zlib; then echo "=== zlib"
  rm -rf "$B/zlib-1.3.1"; cd "$B" && tar xzf "$S/zlib-1.3.1.tar.gz" && cd zlib-1.3.1
  make -f win32/Makefile.gcc PREFIX=$HOST- -j"$J" libz.a
  install -d "$P/lib" "$P/include"; cp libz.a "$P/lib/"; cp zlib.h zconf.h "$P/include/"; done_ zlib; fi

if ! stamp openssl; then echo "=== openssl"
  rm -rf "$B/openssl-1.0.2u"; cd "$B" && tar xzf "$S/openssl-1.0.2u.tar.gz" && cd openssl-1.0.2u
  CC=gcc AR=ar RANLIB=ranlib ./Configure mingw64 no-shared no-asm no-dso no-capieng --cross-compile-prefix=$HOST- --prefix="$P"
  make depend >/dev/null 2>&1 || true
  make -j1 build_libs
  install -d "$P/lib" "$P/include/openssl"
  cp libssl.a libcrypto.a "$P/lib/"
  cp -L include/openssl/*.h "$P/include/openssl/"; done_ openssl; fi

if ! stamp bdb; then echo "=== bdb"
  rm -rf "$B/db-4.8.30.NC"; cd "$B" && tar xzf "$S/db-4.8.30.NC.tar.gz" && cd db-4.8.30.NC
  chmod -R u+w .
  # 2010 config.guess does not know aarch64 build hosts
  for f in config.guess config.sub; do cp "$(ls /usr/share/automake-*/$f | tail -1)" dist/$f; done
  sed -i 's/__atomic_compare_exchange/__atomic_compare_exchange_db/g' dbinc/atomic.h
  sed -i 's/atomic_init/atomic_init_db/g' dbinc/atomic.h mp/mp_region.c mp/mp_mvcc.c mp/mp_fget.c mutex/mut_method.c mutex/mut_tas.c
  cd build_unix && ../dist/configure --host=$HOST --enable-mingw --enable-cxx --disable-shared --disable-replication --with-pic --prefix="$P"
  make -j"$J" libdb_cxx-4.8.a libdb-4.8.a && make install_lib install_include; done_ bdb; fi

if ! stamp boost; then echo "=== boost"
  rm -rf "$B/boost_1_84_0"; cd "$B" && tar xjf "$S/boost_1_84_0.tar.bz2" && cd boost_1_84_0
  echo "using gcc : mingw : $HOST-g++ ;" > user-config.jam
  ./bootstrap.sh --with-libraries=system,filesystem,program_options,thread,chrono >/dev/null
  ./b2 -j"$J" --user-config=user-config.jam toolset=gcc-mingw target-os=windows threadapi=win32 \
       threading=multi link=static runtime-link=static variant=release address-model=64 \
       --layout=system --prefix="$P" cxxflags="-std=c++14" install >/dev/null
  for l in "$P"/lib/libboost_*.a; do case "$l" in *-mt.a) ;; *) ln -sf "$(basename "$l")" "${l%.a}-mt.a";; esac; done
  done_ boost; fi

if ! stamp qrencode; then echo "=== qrencode"
  rm -rf "$B/libqrencode-4.1.1"; cd "$B" && tar xzf "$S/libqrencode-4.1.1.tar.gz" && cd libqrencode-4.1.1
  cmake -S . -B build -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_C_COMPILER=$HOST-gcc -DCMAKE_INSTALL_PREFIX="$P" \
        -DBUILD_SHARED_LIBS=OFF -DWITH_TOOLS=OFF -DWITHOUT_PNG=ON -DCMAKE_BUILD_TYPE=Release >/dev/null
  cmake --build build -j"$J" && cmake --install build; done_ qrencode; fi

if ! stamp qt; then echo "=== qt 5.15 qtbase (static, takes a while)"
  QV=5.15.18
  rm -rf "$B/qtbase-everywhere-src-$QV"; cd "$B" && tar xJf "$S/qtbase-everywhere-opensource-src-$QV.tar.xz" && cd qtbase-everywhere-src-$QV
  unset CC CXX AR RANLIB
  ./configure -prefix "$P/qt" -xplatform win32-g++ -device-option CROSS_COMPILE=$HOST- \
     -release -static -opensource -confirm-license -nomake examples -nomake tests \
     -no-opengl -no-dbus -no-icu -no-sql-sqlite -no-feature-sql -qt-zlib -qt-libpng -qt-libjpeg -qt-pcre \
     -qt-harfbuzz -qt-freetype -no-openssl -platform linux-g++ -silent
  make -j"$J" >/dev/null && make install >/dev/null; done_ qt; fi
echo "deps ready in $P"
