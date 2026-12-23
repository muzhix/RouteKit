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
sed -e 's/0\.0\.0/0.0.0-dev/' "$ROOT/Resources/Info.plist.template" > "$APP/Contents/Info.plist"
if [[ -f "$ROOT/Resources/Assets/AppIcon.png" ]]; then
  cp "$ROOT/Resources/Assets/AppIcon.png" "$APP/Contents/Resources/AppIcon.png"
fi

if [[ "$STUB" -eq 1 ]]; then
  export ROUTEKIT_USE_STUB=1
  info "以 --stub 启动（零权限，不碰真机网络）"
  open "$APP" --args --stub
else
  info "启动 $APP"
  open "$APP"
fi
