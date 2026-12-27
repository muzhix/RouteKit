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
require_cmd plutil
require_cmd codesign
require_cmd hdiutil
require_cmd ditto
require_cmd osascript
require_cmd lipo

detach_volume() {
  local mount="$1"
  local attempt
  for attempt in 1 2 3 4 5; do
    if hdiutil detach "$mount" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  hdiutil detach "$mount" -force >/dev/null
}

style_dmg_window() {
  osascript <<'EOF'
tell application "Finder"
  tell disk "RouteKit"
    open
    delay 1
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 740, 460}
    set viewOptions to icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 128
    set text size of viewOptions to 12
    set position of item "RouteKit.app" of container window to {150, 170}
    set position of item "Applications" of container window to {390, 170}
    close
    delay 1
    open
    delay 1
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 740, 460}
    set position of item "RouteKit.app" of container window to {150, 170}
    set position of item "Applications" of container window to {390, 170}
    update without registering applications
    delay 2
    set appPos to position of item "RouteKit.app" of container window
    set appsPos to position of item "Applications" of container window
    if (item 1 of appPos) is not 150 or (item 2 of appPos) is not 170 then
      error "RouteKit.app 图标位置未写入"
    end if
    if (item 1 of appsPos) is not 390 or (item 2 of appsPos) is not 170 then
      error "Applications 图标位置未写入"
    end if
    close
  end tell
end tell
EOF
}

make_installer_dmg() {
  local app="$1"
  local dmg="$2"
  local staging rw_dmg mount="/Volumes/RouteKit"

  staging="$(mktemp -d "${TMPDIR:-/tmp}/routekit-dmg.XXXXXX")"
  rw_dmg="$DIST/.RouteKit-rw.dmg"

  if [[ -d "$mount" ]]; then
    detach_volume "$mount"
  fi

  ditto "$app" "$staging/RouteKit.app"
  ln -s /Applications "$staging/Applications"

  rm -f "$rw_dmg" "$dmg" "${dmg}.sha256"
  hdiutil create -volname RouteKit -srcfolder "$staging" -ov -fs HFS+ -format UDRW "$rw_dmg" >/dev/null
  rm -rf "$staging"

  hdiutil attach -readwrite -noverify -noautoopen "$rw_dmg" >/dev/null
  [[ -d "$mount" ]] || die "未能挂载 DMG: $mount"
  [[ -L "$mount/Applications" ]] || die "DMG 缺少 Applications 快捷方式"

  if ! style_dmg_window; then
    detach_volume "$mount" || true
    die "无法布置 DMG 安装窗口"
  fi
  [[ -f "$mount/.DS_Store" ]] || {
    detach_volume "$mount" || true
    die "DMG 安装窗口布局未写入"
  }

  rm -rf "$mount/.fseventsd" "$mount/.Trashes" "$mount/.TemporaryItems"

  sync
  detach_volume "$mount"
  hdiutil convert "$rw_dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$dmg" >/dev/null
  rm -f "$rw_dmg"
  (
    cd "$DIST"
    shasum -a 256 "$(basename "$dmg")" > "$(basename "$dmg").sha256"
  )
}

info "构建 ($CONFIG)"
BUILD_ARGS=(-c "$CONFIG")
if [[ "$UNIVERSAL" -eq 1 || ( -n "${DEVELOPER_ID_APP:-}" && -n "${NOTARY_PROFILE:-}" ) ]]; then
  BUILD_ARGS+=(--arch arm64 --arch x86_64)
fi
swift build "${BUILD_ARGS[@]}"

BIN=""
# --arch 通用二进制由 Xcode 产出，落在 apple/Products；不要误用先前单架构的 .build/release。
if [[ "$UNIVERSAL" -eq 1 || ( -n "${DEVELOPER_ID_APP:-}" && -n "${NOTARY_PROFILE:-}" ) ]]; then
  if [[ "$CONFIG" == "release" && -x "$ROOT/.build/apple/Products/Release/RouteKit" ]]; then
    BIN="$ROOT/.build/apple/Products/Release/RouteKit"
  elif [[ "$CONFIG" == "debug" && -x "$ROOT/.build/apple/Products/Debug/RouteKit" ]]; then
    BIN="$ROOT/.build/apple/Products/Debug/RouteKit"
  fi
fi
if [[ -z "$BIN" && -x "$ROOT/.build/${CONFIG}/RouteKit" ]]; then
  BIN="$ROOT/.build/${CONFIG}/RouteKit"
fi
if [[ -z "$BIN" && -x "$ROOT/.build/apple/Products/Release/RouteKit" ]]; then
  BIN="$ROOT/.build/apple/Products/Release/RouteKit"
fi
[[ -n "$BIN" ]] || die "未找到构建产物 RouteKit"
if [[ "$UNIVERSAL" -eq 1 || ( -n "${DEVELOPER_ID_APP:-}" && -n "${NOTARY_PROFILE:-}" ) ]]; then
  lipo_info="$(lipo -info "$BIN")"
  [[ "$lipo_info" == *arm64* && "$lipo_info" == *x86_64* ]] || die "通用构建产物不是 arm64+x86_64: $BIN ($lipo_info)"
fi

DIST="$ROOT/dist"
APP="$DIST/RouteKit.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

LIGHT_ICNS="$ROOT/icon/ICNS/RouteKitLight.icns"
DARK_ICNS="$ROOT/icon/ICNS/RouteKitDark.icns"
[[ -f "$LIGHT_ICNS" ]] || die "缺少 $LIGHT_ICNS"
[[ -f "$DARK_ICNS" ]] || die "缺少 $DARK_ICNS"
cp "$LIGHT_ICNS" "$APP/Contents/Resources/AppIcon.icns"
cp "$DARK_ICNS" "$APP/Contents/Resources/AppIconDark.icns"
copy_brand_assets "$ROOT" "$APP/Contents/Resources"
copy_swiftpm_resource_bundle "$BIN" "$APP"

cp "$BIN" "$APP/Contents/MacOS/RouteKit"
chmod +x "$APP/Contents/MacOS/RouteKit"
assert_packaged_resource_bundle "$APP"

load_app_version
VERSION="$APP_VERSION"
BUILD="$APP_BUILD"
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

if [[ "$CONFIG" == "release" ]]; then
  if [[ "$UNIVERSAL" -eq 1 || ( -n "${DEVELOPER_ID_APP:-}" && -n "${NOTARY_PROFILE:-}" ) ]]; then
    DMG="$DIST/RouteKit-${VERSION}-universal.dmg"
  else
    DMG="$DIST/RouteKit-${VERSION}.dmg"
  fi
  info "生成安装 DMG"
  make_installer_dmg "$APP" "$DMG"
  if [[ -n "${DEVELOPER_ID_APP:-}" && -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
    (
      cd "$DIST"
      shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256"
    )
    ok "已公证: $DMG"
  else
    warn "未配置 DEVELOPER_ID_APP 与 NOTARY_PROFILE，跳过公证，交付 ad-hoc DMG"
  fi
  ok "产物: $DMG"
else
  ok "产物: $APP"
fi
