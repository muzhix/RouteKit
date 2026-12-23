#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=lib.sh
source "$(cd "$(dirname "$0")" && pwd)/lib.sh"

ROOT="$(repo_root)"
cd "$ROOT"

info "检查 Package.swift 模块依赖白名单"

python3 - "$ROOT/Package.swift" << 'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()

def deps_for(name):
    # Find .target / .executableTarget / .testTarget blocks by name
    pattern = rf'\.(?:executableTarget|target|testTarget)\(\s*name:\s*"{re.escape(name)}"(.*?)(?=\n        \.(?:executableTarget|target|testTarget)\(|\n    \]\n\))'
    m = re.search(pattern, text, re.S)
    if not m:
        raise SystemExit(f"未找到 target: {name}")
    block = m.group(1)
    dm = re.search(r'dependencies:\s*\[(.*?)\]', block, re.S)
    if not dm:
        return []
    return re.findall(r'"([^"]+)"', dm.group(1))

allowed = {
    "RouteKitDomain": [],
    "RouteKitStorage": ["RouteKitDomain"],
    "RouteKitSystem": ["RouteKitDomain"],
    "RouteKitCore": ["RouteKitDomain", "RouteKitStorage", "RouteKitSystem"],
    "RouteKitApp": ["RouteKitCore", "RouteKitDomain"],
}

failed = False
for name, expect in allowed.items():
    got = deps_for(name)
    if sorted(got) != sorted(expect):
        print(f"依赖不符合白名单: {name}: 实际 {got} 期望 {expect}")
        failed = True

if "RouteKitStorage" in deps_for("RouteKitApp") or "RouteKitSystem" in deps_for("RouteKitApp"):
    print("RouteKitApp 不得依赖 RouteKitStorage / RouteKitSystem")
    failed = True

if failed:
    raise SystemExit(1)
print("Package.swift 依赖白名单通过")
PY

scan_forbidden() {
  local dir="$1"
  shift
  local found=0
  local file
  while IFS= read -r file; do
    local pat
    for pat in "$@"; do
      if grep -nE "$pat" "$file" >/dev/null 2>&1; then
        printf '禁止调用: %s 匹配 %s\n' "$file" "$pat"
        grep -nE "$pat" "$file" || true
        found=1
      fi
    done
  done < <(find "$dir" -name '*.swift' -type f)
  return "$found"
}

info "检查 RouteKitDomain 零 IO / 进程"
if ! scan_forbidden "$ROOT/Sources/RouteKitDomain" \
  'Process\(' \
  'NSAppleScript' \
  'FileManager' \
  'import[[:space:]]+RouteKitStorage' \
  'import[[:space:]]+RouteKitSystem' \
  'import[[:space:]]+RouteKitCore' \
  'import[[:space:]]+SwiftUI' \
  'import[[:space:]]+AppKit'; then
  die "RouteKitDomain 边界检查失败"
fi

info "检查 RouteKitApp 禁止跨层依赖与裸系统调用"
if ! scan_forbidden "$ROOT/Sources/RouteKitApp" \
  'import[[:space:]]+RouteKitStorage' \
  'import[[:space:]]+RouteKitSystem' \
  'Process\(' \
  'NSAppleScript' \
  'FileManager\.default'; then
  die "RouteKitApp 边界检查失败"
fi

ok "模块边界检查通过"
