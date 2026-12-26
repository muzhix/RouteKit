#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=lib.sh
source "$(cd "$(dirname "$0")" && pwd)/lib.sh"

ROOT="$(repo_root)"
cd "$ROOT"

STUB=0
if [[ "${1:-}" == "--stub" ]]; then
  STUB=1
fi

info "Debug 构建"
swift build

BIN="$ROOT/.build/debug/RouteKit"
[[ -x "$BIN" ]] || die "未找到 $BIN"

APP="$ROOT/.build/debug/RouteKit.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/RouteKit"
# Expand Info.plist placeholders for local debug
load_app_version
sed -e "s/0\\.0\\.0/${APP_VERSION}-dev/" -e "s/<string>0<\\/string>/<string>${APP_BUILD}<\\/string>/" \
  "$ROOT/Resources/Info.plist.template" > "$APP/Contents/Info.plist"
if [[ -f "$ROOT/icon/ICNS/RouteKitLight.icns" ]]; then
  cp "$ROOT/icon/ICNS/RouteKitLight.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
if [[ -f "$ROOT/icon/ICNS/RouteKitDark.icns" ]]; then
  cp "$ROOT/icon/ICNS/RouteKitDark.icns" "$APP/Contents/Resources/AppIconDark.icns"
fi
copy_brand_assets "$ROOT" "$APP/Contents/Resources"
copy_swiftpm_resource_bundle "$BIN" "$APP"
assert_packaged_resource_bundle "$APP"

if [[ "$STUB" -eq 1 ]]; then
  export ROUTEKIT_USE_STUB=1
  info "以 --stub 启动（零权限，不碰真机网络）"
  open "$APP" --args --stub
else
  info "启动 $APP"
  open "$APP"
fi
