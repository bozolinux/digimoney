#!/bin/bash
# Rebuild DigiMoney-Qt.app on macOS (Apple Silicon).
# One-time prerequisites (already done on this Mac):
#   brew install qt@5 miniupnpc qrencode gmp autoconf automake libtool pkgconf
#   OpenSSL 1.0.2u, Berkeley DB 4.8.30 and Boost 1.84 built from source into ./deps
set -e
cd "$(dirname "$0")"
export PATH=/opt/homebrew/opt/qt@5/bin:/opt/homebrew/bin:$PATH
export SDKROOT="$(xcrun --show-sdk-path)"   # bundled leveldb/secp256k1 need this to find the SDK
qmake digimoney-qt.pro USE_QRCODE=1 USE_UPNP=1 CONFIG+=sdk_no_version_check
make -j"$(sysctl -n hw.ncpu)"
echo "Built: $(pwd)/DigiMoney-Qt.app"
