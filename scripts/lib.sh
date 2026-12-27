#!/usr/bin/env bash
# Shared helpers for RouteKit scripts. POSIX bash, no associative arrays.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -t 1 ]]; then
  C_RED=$'\033[31m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_BLUE=$'\033[34m'
  C_RESET=$'\033[0m'
else
  C_RED=""
  C_GREEN=""
  C_YELLOW=""
  C_BLUE=""
  C_RESET=""
fi

info() { printf '%s==>%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
ok() { printf '%sOK%s  %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%sWARN%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
die() { printf '%sERROR%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "缺少命令: $1"
}

repo_root() {
  printf '%s\n' "$ROOT_DIR"
}

# 从仓库根目录 VERSION 读取营销版本与 Build 号。成功时设置 APP_VERSION / APP_BUILD。
load_app_version() {
  local file="$ROOT_DIR/VERSION"
  local line key value
  [[ -f "$file" ]] || die "缺少版本文件: $file"
  APP_VERSION=""
  APP_BUILD=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -z "$line" ]] && continue
    key="${line%%=*}"
    value="${line#*=}"
    case "$key" in
      VERSION) APP_VERSION="$value" ;;
      BUILD) APP_BUILD="$value" ;;
    esac
  done < "$file"
  [[ "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "VERSION 非法: ${APP_VERSION:-<empty>}"
  [[ "$APP_BUILD" =~ ^[1-9][0-9]*$ ]] || die "BUILD 非法: ${APP_BUILD:-<empty>}"
}

developer_dir() {
  if [[ -n "${DEVELOPER_DIR:-}" ]]; then
    printf '%s\n' "$DEVELOPER_DIR"
    return 0
  fi
  xcode-select -p 2>/dev/null || true
}

copy_brand_assets() {
  local root="$1"
  local dest="$2"
  local brand="$root/Sources/RouteKitApp/Brand"
  [[ -d "$brand" ]] || die "缺少 $brand"
  mkdir -p "$dest/Brand"
  cp "$brand/"* "$dest/Brand/"
  cp "$brand/AppIconLight.png" "$dest/AppIconLight.png"
  cp "$brand/AppIconDark.png" "$dest/AppIconDark.png"
  cp "$brand/RouteKitTemplate.png" "$dest/RouteKitTemplate.png"
  cp "$brand/RouteKitTemplate@2x.png" "$dest/RouteKitTemplate@2x.png"
}

swiftpm_resource_bundle_name() {
  printf '%s\n' "RouteKit_RouteKitApp.bundle"
}

# 单架构 SwiftPM 把 Brand 放在资源包根目录；--arch 通用二进制走 Xcode，
# 则落在标准 macOS bundle 的 Contents/Resources/Brand。
swiftpm_resource_brand_dir() {
  local bundle="$1"
  if [[ -d "$bundle/Brand" ]]; then
    printf '%s\n' "$bundle/Brand"
    return 0
  fi
  if [[ -d "$bundle/Contents/Resources/Brand" ]]; then
    printf '%s\n' "$bundle/Contents/Resources/Brand"
    return 0
  fi
  return 1
}

# 在构建产物旁及常见 SwiftPM 输出目录中查找 RouteKitApp 资源包。
find_swiftpm_resource_bundle() {
  local bin="$1"
  local name dir candidate
  name="$(swiftpm_resource_bundle_name)"
  dir="$(cd "$(dirname "$bin")" && pwd)"
  if [[ -d "$dir/$name" ]]; then
    printf '%s\n' "$dir/$name"
    return 0
  fi
  local search_dirs=()
  case "$dir" in
    *Release*|*release*)
      search_dirs=(
        "$ROOT_DIR/.build/release/$name"
        "$ROOT_DIR/.build/apple/Products/Release/$name"
        "$ROOT_DIR/.build/debug/$name"
        "$ROOT_DIR/.build/apple/Products/Debug/$name"
      )
      ;;
    *)
      search_dirs=(
        "$ROOT_DIR/.build/debug/$name"
        "$ROOT_DIR/.build/apple/Products/Debug/$name"
        "$ROOT_DIR/.build/release/$name"
        "$ROOT_DIR/.build/apple/Products/Release/$name"
      )
      ;;
  esac
  for candidate in "${search_dirs[@]}"
  do
    if [[ -d "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  # 通用二进制可能落在其他 SwiftPM 输出目录；优先选与当前二进制同配置的资源包。
  local found=""
  local prefer=""
  case "$dir" in
    *Release*|*release*) prefer="Release|release" ;;
    *Debug*|*debug*) prefer="Debug|debug" ;;
  esac
  while IFS= read -r candidate; do
    if [[ -n "$prefer" && "$candidate" =~ $prefer ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
    [[ -z "$found" ]] && found="$candidate"
  done < <(find "$ROOT_DIR/.build" -type d -name "$name" 2>/dev/null)
  if [[ -n "$found" ]]; then
    printf '%s\n' "$found"
    return 0
  fi
  return 1
}

# 将 SwiftPM 资源包写入 Contents/Resources，保持标准 macOS .app 签名结构。
copy_swiftpm_resource_bundle() {
  local bin="$1"
  local app="$2"
  local name src
  name="$(swiftpm_resource_bundle_name)"
  src="$(find_swiftpm_resource_bundle "$bin")" || die "未找到 SwiftPM 资源包 $name"
  swiftpm_resource_brand_dir "$src" >/dev/null || die "资源包缺少 Brand 目录: $src"
  mkdir -p "$app/Contents/Resources"
  rm -rf "$app/Contents/Resources/$name"
  cp -R "$src" "$app/Contents/Resources/$name"
}

assert_packaged_resource_bundle() {
  local app="$1"
  local name bundle brand_dir
  name="$(swiftpm_resource_bundle_name)"
  bundle="$app/Contents/Resources/$name"
  [[ -d "$bundle" ]] || die "打包结果缺少 $bundle"
  brand_dir="$(swiftpm_resource_brand_dir "$bundle")" || die "打包结果缺少 Brand 目录: $bundle"
  [[ -f "$brand_dir/RouteKitMarkColor.png" ]] || die "资源包缺少品牌图: $bundle"
}

# 在 PATH、xcrun 与当前工具链目录中查找可选开发工具。
find_optional_tool() {
  local name="$1"
  local found=""
  local dev_dir=""
  if found="$(command -v "$name" 2>/dev/null)"; then
    printf '%s\n' "$found"
    return 0
  fi
  if command -v xcrun >/dev/null 2>&1; then
    found="$(xcrun --find "$name" 2>/dev/null || true)"
    if [[ -n "$found" && -x "$found" ]]; then
      printf '%s\n' "$found"
      return 0
    fi
  fi
  dev_dir="$(developer_dir)"
  if [[ -n "$dev_dir" && -x "$dev_dir/usr/bin/$name" ]]; then
    printf '%s\n' "$dev_dir/usr/bin/$name"
    return 0
  fi
  if [[ -n "$dev_dir" && -x "$dev_dir/Toolchains/XcodeDefault.xctoolchain/usr/bin/$name" ]]; then
    printf '%s\n' "$dev_dir/Toolchains/XcodeDefault.xctoolchain/usr/bin/$name"
    return 0
  fi
  if [[ -x "$HOME/.local/bin/$name" ]]; then
    printf '%s\n' "$HOME/.local/bin/$name"
    return 0
  fi
  if [[ -x "/opt/homebrew/bin/$name" ]]; then
    printf '%s\n' "/opt/homebrew/bin/$name"
    return 0
  fi
  return 1
}

# 部分 CLT 只安装了 _Testing_Foundation 二进制，Modules 符号链接是悬空的。
# 在 .build 下生成仅用于编译的 overlay 模块，重新导出 Testing 与 Foundation。
ensure_clt_testing_foundation_overlay() {
  local frameworks="$1"
  local stub_root stub_fw module_dir module_path arch src
  stub_root="$ROOT_DIR/.build/routekit-clt-testing"
  stub_fw="$stub_root/_Testing_Foundation.framework"
  arch="$(uname -m)"
  case "$arch" in
    arm64|x86_64) ;;
    *) arch="arm64" ;;
  esac
  module_dir="$stub_fw/Modules/_Testing_Foundation.swiftmodule"
  module_path="$module_dir/${arch}-apple-macos.swiftmodule"
  mkdir -p "$module_dir" "$stub_fw/Versions/A"
  if [[ -e "$frameworks/_Testing_Foundation.framework/_Testing_Foundation" && ! -e "$stub_fw/_Testing_Foundation" ]]; then
    ln -s "$frameworks/_Testing_Foundation.framework/_Testing_Foundation" "$stub_fw/_Testing_Foundation"
  fi
  if [[ -f "$module_path" ]]; then
    printf '%s\n' "$stub_root"
    return 0
  fi
  src="$stub_root/_Testing_Foundation.swift"
  cat > "$src" <<'EOF'
@_exported import Testing
@_exported import Foundation
EOF
  swiftc -sdk "$(xcrun --show-sdk-path)" \
    -target "${arch}-apple-macos14.0" \
    -module-name _Testing_Foundation \
    -parse-as-library \
    -emit-module \
    -emit-module-path "$module_path" \
    -swift-version 6 \
    -F "$frameworks" \
    "$src" >&2
  printf '%s\n' "$stub_root"
}

# Command Line Tools 把 Testing.framework 放在非默认搜索路径；部分 CLT
# 还不带 _Testing_Foundation 模块。Xcode 环境下这些参数必须保持关闭。
# 成功时向全局 SWIFT_TESTING_FLAGS 填入 swift test 额外参数。
prepare_swift_testing_flags() {
  SWIFT_TESTING_FLAGS=()
  local dev_dir frameworks overlay stub_root
  dev_dir="$(developer_dir)"
  case "$dev_dir" in
    *CommandLineTools*) ;;
    *) return 0 ;;
  esac

  frameworks="$dev_dir/Library/Developer/Frameworks"
  [[ -d "$frameworks/Testing.framework" ]] || return 0

  SWIFT_TESTING_FLAGS=(
    -Xswiftc -F -Xswiftc "$frameworks"
    -Xlinker -rpath -Xlinker "$frameworks"
  )

  overlay="$frameworks/_Testing_Foundation.framework/Modules/_Testing_Foundation.swiftmodule"
  if [[ ! -e "$overlay" ]]; then
    stub_root="$(ensure_clt_testing_foundation_overlay "$frameworks")"
    SWIFT_TESTING_FLAGS=(
      -Xswiftc -F -Xswiftc "$stub_root"
      -Xswiftc -F -Xswiftc "$frameworks"
      -Xlinker -rpath -Xlinker "$stub_root"
      -Xlinker -rpath -Xlinker "$frameworks"
    )
  fi
}
