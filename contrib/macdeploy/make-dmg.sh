#!/bin/bash
# Build a self-contained DigiMoney-Qt.app and DMG for macOS.
# The app bundles Qt and the Homebrew libraries, so it runs on Macs
# without Homebrew. Output: dist/DigiMoney-Qt-<version>-macos-<arch>.dmg
set -euo pipefail
cd "$(dirname "$0")/../.."
# Qt 6 by default; QTBIN=/opt/homebrew/opt/qt@5/bin for a Qt 5 build
QTBIN=${QTBIN:-/opt/homebrew/opt/qt/bin}
VERSION=$(grep '^VERSION' digimoney-qt.pro | awk '{print $3}' | cut -d. -f1-3)
ARCH=$(uname -m)
[ -d DigiMoney-Qt.app ] || ./build-macos.sh
rm -rf dist/DigiMoney-Qt.app && mkdir -p dist
cp -R DigiMoney-Qt.app dist/
"$QTBIN/macdeployqt" dist/DigiMoney-Qt.app -always-overwrite
# Qt 6 macdeployqt adds plugins the wallet never loads (virtual keyboard,
# PDF images, SVG icons) without their frameworks; drop them.
rm -f dist/DigiMoney-Qt.app/Contents/PlugIns/platforminputcontexts/libqtvirtualkeyboardplugin.dylib \
      dist/DigiMoney-Qt.app/Contents/PlugIns/imageformats/libqpdf.dylib \
      dist/DigiMoney-Qt.app/Contents/PlugIns/imageformats/libqsvg.dylib \
      dist/DigiMoney-Qt.app/Contents/PlugIns/iconengines/libqsvgicon.dylib
rmdir dist/DigiMoney-Qt.app/Contents/PlugIns/platforminputcontexts dist/DigiMoney-Qt.app/Contents/PlugIns/iconengines 2>/dev/null || true
python3 -I contrib/macdeploy/fix-bundle-libs.py dist/DigiMoney-Qt.app
# anything (other than a library's own id) still pointing at Homebrew means
# the bundle is not self-contained
BAD=0
while IFS= read -r f; do
  id=$(otool -D "$f" 2>/dev/null | tail -n +2)
  if otool -L "$f" 2>/dev/null | tail -n +2 | grep -v -F "${id:-@@none@@}" | grep -q /opt/homebrew; then
    echo "error: $f still links to /opt/homebrew" >&2; BAD=1
  fi
done < <(find dist/DigiMoney-Qt.app -type f \( -perm +111 -o -name '*.dylib' \))
[ $BAD = 0 ] || exit 1
# ad-hoc signature (required on Apple Silicon); replace "-" with a
# Developer ID identity to sign for distribution, then notarize.
codesign --force --deep --sign "${SIGN_IDENTITY:--}" dist/DigiMoney-Qt.app
codesign --verify --deep --strict dist/DigiMoney-Qt.app
DMG="dist/DigiMoney-Qt-$VERSION-macos-$ARCH.dmg"
rm -f "$DMG"
STAGE=$(mktemp -d)
cp -R dist/DigiMoney-Qt.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "DigiMoney $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null 2>&1
rm -rf "$STAGE"
shasum -a 256 "$DMG" | tee "$DMG.sha256"
echo "Built $DMG"
