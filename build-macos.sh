#!/bin/bash
# Rebuild DigiMoney-Qt.app on macOS (Apple Silicon).
# One-time prerequisites (already done on this Mac):
#   brew install qt (Qt 6; or qt@5 with QT=5) miniupnpc qrencode gmp autoconf automake libtool pkgconf
#   OpenSSL 1.0.2u, Berkeley DB 4.8.30 and Boost 1.84 built from source into ./deps
set -e
cd "$(dirname "$0")"
# QT=6 (default) uses Homebrew qt, QT=5 uses qt@5
QT=${QT:-6}
if [ "$QT" = 5 ]; then QTBIN=/opt/homebrew/opt/qt@5/bin; else QTBIN=/opt/homebrew/opt/qt/bin; fi
export PATH=$QTBIN:/opt/homebrew/bin:$PATH
export SDKROOT="$(xcrun --show-sdk-path)"   # bundled leveldb/secp256k1 need this to find the SDK
rm -f Makefile .qmake.stash; rm -rf build/*.o build/moc_* build/ui_*
"$QTBIN/qmake" digimoney-qt.pro USE_QRCODE=1 USE_UPNP=1 CONFIG+=sdk_no_version_check
make -j"$(sysctl -n hw.ncpu)"
echo "Built: $(pwd)/DigiMoney-Qt.app"
