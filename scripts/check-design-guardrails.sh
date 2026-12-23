#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=lib.sh
source "$(cd "$(dirname "$0")" && pwd)/lib.sh"

ROOT="$(repo_root)"
FEATURES="$ROOT/Sources/RouteKitApp/Features"
APP="$ROOT/Sources/RouteKitApp"

info "检查 Features 禁止裸色值"

found=0
if [[ -d "$FEATURES" ]]; then
  while IFS= read -r file; do
    if grep -nE 'Color\(red:|Color\(hex:|#[0-9A-Fa-f]{6}' "$file" >/dev/null 2>&1; then
      printf '裸色值: %s\n' "$file"
      grep -nE 'Color\(red:|Color\(hex:|#[0-9A-Fa-f]{6}' "$file" || true
      found=1
    fi
  done < <(find "$FEATURES" -name '*.swift' -type f)
fi

info "检查 UI 层禁止导入 Storage/System 与裸子进程"
while IFS= read -r file; do
  if grep -nE 'import[[:space:]]+RouteKitSystem|import[[:space:]]+RouteKitStorage|Process\(|NSAppleScript|FileManager\.default' "$file" >/dev/null 2>&1; then
    printf 'UI 裸调用: %s\n' "$file"
    grep -nE 'import[[:space:]]+RouteKitSystem|import[[:space:]]+RouteKitStorage|Process\(|NSAppleScript|FileManager\.default' "$file" || true
    found=1
  fi
done < <(find "$APP" -name '*.swift' -type f)

if [[ "$found" -ne 0 ]]; then
  die "设计护栏检查失败"
fi

ok "设计护栏检查通过"
