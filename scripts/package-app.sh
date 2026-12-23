#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=lib.sh
source "$(cd "$(dirname "$0")" && pwd)/lib.sh"

ROOT="$(repo_root)"
cd "$ROOT"

CONFIG="release"
UNIVERSAL=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --release) CONFIG="release"; shift ;;
    --debug) CONFIG="debug"; shift ;;
    --universal) UNIVERSAL=1; shift ;;
    *) die "未知参数: $1" ;;
  esac
done

require_cmd swift
require_cmd sips
require_cmd iconutil
require_cmd plutil
require_cmd codesign

info "构建 ($CONFIG)"
BUILD_ARGS=(-c "$CONFIG")
if [[ "$UNIVERSAL" -eq 1 || ( -n "${DEVELOPER_ID_APP:-}" && -n "${NOTARY_PROFILE:-}" ) ]]; then
  BUILD_ARGS+=(--arch arm64 --arch x86_64)
fi
swift build "${BUILD_ARGS[@]}"

BIN="$ROOT/.build/${CONFIG}/RouteKit"
if [[ ! -x "$BIN" ]]; then
  # universal builds may land in apple/Products
  if [[ -x "$ROOT/.build/apple/Products/Release/RouteKit" ]]; then
    BIN="$ROOT/.build/apple/Products/Release/RouteKit"
  else
    die "未找到构建产物 RouteKit"
  fi
fi

DIST="$ROOT/dist"
APP="$DIST/RouteKit.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

ICONSET="$DIST/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
SRC="$ROOT/Resources/Assets/AppIcon.png"
[[ -f "$SRC" ]] || die "缺少 $SRC"

make_icon() {
  local size="$1"
  local name="$2"
  sips -s format png -z "$size" "$size" "$SRC" --out "$ICONSET/$name" >/dev/null
}
make_icon 16 icon_16x16.png
make_icon 32 diana.k@example.org
make_icon 32 icon_32x32.png
make_icon 64 ivan.p@example.net
make_icon 128 icon_128x128.png
make_icon 256 wendy.h@example.net
make_icon 256 icon_256x256.png
make_icon 512 wendy.h@example.net
make_icon 512 icon_512x512.png
make_icon 1024 walt.e@example.net
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cp "$BIN" "$APP/Contents/MacOS/RouteKit"
chmod +x "$APP/Contents/MacOS/RouteKit"

VERSION="0.1.0"
BUILD="1"
sed -e "s/0\\.0\\.0/${VERSION}/" -e "s/<string>0<\\/string>/<string>${BUILD}<\\/string>/" \
  "$ROOT/Resources/Info.plist.template" > "$APP/Contents/Info.plist"
# The template uses 0.0.0 and 0; rewrite keys explicitly for reliability
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD}" "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

if [[ -n "${DEVELOPER_ID_APP:-}" ]]; then
  info "Developer ID 签名: $DEVELOPER_ID_APP"
  codesign --force --deep --options runtime --timestamp --sign "$DEVELOPER_ID_APP" "$APP"
else
  info "ad-hoc 签名"
  codesign --force --deep --sign - "$APP"
fi

if [[ -n "${DEVELOPER_ID_APP:-}" && -n "${NOTARY_PROFILE:-}" ]]; then
  DMG="$DIST/RouteKit-${VERSION}-universal.dmg"
  rm -f "$DMG"
  hdiutil create -volname RouteKit -srcfolder "$APP" -ov -format UDZO "$DMG"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
  shasum -a 256 "$DMG" | tee "$DMG.sha256"
  ok "已公证: $DMG"
else
  warn "未配置 DEVELOPER_ID_APP 与 NOTARY_PROFILE，跳过公证，交付本地 ad-hoc 包"
fi

ok "产物: $APP"
