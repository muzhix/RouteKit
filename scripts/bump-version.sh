#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=lib.sh
source "$(cd "$(dirname "$0")" && pwd)/lib.sh"

ROOT="$(repo_root)"
cd "$ROOT"

VERSION_FILE="$ROOT/VERSION"
APP_VERSION_SWIFT="$ROOT/Sources/RouteKitCore/Public/AppVersion.swift"

usage() {
  cat <<'EOF'
用法:
  ./scripts/bump-version.sh <semver> [--build N]
  ./scripts/bump-version.sh --show
  ./scripts/bump-version.sh --check

说明:
  以仓库根目录 VERSION 为唯一版本源，同步更新:
    - Sources/RouteKitCore/Public/AppVersion.swift
    - README.md / README.zh-CN.md 中的 DMG 文件名
    - docs/local-package-and-test.md 中的当前版本示例
  package-app.sh、dev-run.sh 与 GitHub Release workflow 在运行时读取 VERSION。

示例:
  ./scripts/bump-version.sh 0.3.0
  ./scripts/bump-version.sh v0.3.0 --build 2
  ./scripts/bump-version.sh --check
EOF
}

is_semver() {
  [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

is_build() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]]
}

normalize_semver() {
  local raw="$1"
  raw="${raw#v}"
  raw="${raw#V}"
  printf '%s\n' "$raw"
}

write_version_file() {
  local version="$1"
  local build="$2"
  cat > "$VERSION_FILE" <<EOF
# RouteKit platform version. Update with ./scripts/bump-version.sh
VERSION=${version}
BUILD=${build}
EOF
}

write_app_version_swift() {
  local version="$1"
  local build="$2"
  cat > "$APP_VERSION_SWIFT" <<EOF
/// 应用营销版本与 Build 号。由 \`scripts/bump-version.sh\` 与仓库根目录 \`VERSION\` 同步。
public enum AppVersion {
    public static let marketing = "${version}"
    public static let build = "${build}"
}
EOF
}

replace_in_file() {
  local file="$1"
  local from="$2"
  local to="$3"
  [[ -f "$file" ]] || die "缺少 $file"
  python3 - "$file" "$from" "$to" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
old, new = sys.argv[2], sys.argv[3]
text = path.read_text(encoding="utf-8")
if old not in text:
    raise SystemExit(0)
path.write_text(text.replace(old, new), encoding="utf-8")
PY
}

sync_docs() {
  local old_version="$1"
  local new_version="$2"
  local old_build="$3"
  local new_build="$4"
  local file

  if [[ -n "$old_version" && "$old_version" != "$new_version" ]]; then
    for file in README.md README.zh-CN.md docs/local-package-and-test.md; do
      replace_in_file "$file" "RouteKit-${old_version}" "RouteKit-${new_version}"
    done
    replace_in_file "docs/local-package-and-test.md" "当前为 \`${old_version}\`" "当前为 \`${new_version}\`"
    replace_in_file "docs/local-package-and-test.md" "| \`CFBundleShortVersionString\` | \`${old_version}\` |" "| \`CFBundleShortVersionString\` | \`${new_version}\` |"
  fi

  if [[ -n "$old_build" && "$old_build" != "$new_build" ]]; then
    replace_in_file "docs/local-package-and-test.md" "/ Build \`${old_build}\`" "/ Build \`${new_build}\`"
    replace_in_file "docs/local-package-and-test.md" "| \`CFBundleVersion\` | \`${old_build}\` |" "| \`CFBundleVersion\` | \`${new_build}\` |"
  fi
}

require_contains() {
  local file="$1"
  local needle="$2"
  local message="$3"
  [[ -f "$file" ]] || die "缺少 $file"
  grep -F -q -- "$needle" "$file" || die "$message"
}

require_absent() {
  local file="$1"
  local needle="$2"
  local message="$3"
  [[ -f "$file" ]] || die "缺少 $file"
  if grep -F -q -- "$needle" "$file"; then
    die "$message"
  fi
}

check_consistency() {
  load_app_version
  local version="$APP_VERSION"
  local build="$APP_BUILD"

  [[ -f "$APP_VERSION_SWIFT" ]] || die "缺少 $APP_VERSION_SWIFT"
  require_contains "$APP_VERSION_SWIFT" "public static let marketing = \"${version}\"" \
    "AppVersion.marketing 与 VERSION 不一致，请运行 ./scripts/bump-version.sh ${version}"
  require_contains "$APP_VERSION_SWIFT" "public static let build = \"${build}\"" \
    "AppVersion.build 与 VERSION 不一致，请运行 ./scripts/bump-version.sh ${version} --build ${build}"

  require_contains "$ROOT/Sources/RouteKitCore/Public/RouteKitFacade.swift" "appVersion: AppVersion.marketing" \
    "导出 appVersion 必须使用 AppVersion.marketing"
  require_absent "$ROOT/Sources/RouteKitCore/Public/RouteKitFacade.swift" 'appVersion: "' \
    "RouteKitFacade 仍写死 appVersion 字面量"

  require_contains "$ROOT/Sources/RouteKitCore/Public/AppVersionDisplay.swift" "CFBundleShortVersionString" \
    "主界面版本必须读取 Info.plist 的 CFBundleShortVersionString"
  require_contains "$ROOT/Sources/RouteKitCore/Public/AppVersionDisplay.swift" "return marketing" \
    "Info.plist 缺失时必须回退到 AppVersion.marketing"
  require_contains "$ROOT/Sources/RouteKitApp/Features/Shell/ShellView.swift" "AppVersion.displayedMarketing" \
    "主界面左下角必须展示 AppVersion.displayedMarketing"
  if grep -E -q 'Text\("[0-9]+\.[0-9]+\.[0-9]+' "$ROOT/Sources/RouteKitApp/Features/Shell/ShellView.swift"; then
    die "ShellView 仍写死版本号字面量"
  fi

  require_contains "$ROOT/scripts/package-app.sh" "load_app_version" \
    "package-app.sh 必须从 VERSION 读取版本"
  if grep -E -q 'VERSION="[0-9]+\.[0-9]+\.[0-9]+"' "$ROOT/scripts/package-app.sh"; then
    die "package-app.sh 仍写死 VERSION"
  fi

  require_contains "$ROOT/scripts/dev-run.sh" "load_app_version" \
    "dev-run.sh 必须从 VERSION 读取版本"

  require_contains "$ROOT/.github/workflows/package-app.yml" "VERSION" \
    "package-app.yml 必须从 VERSION 读取 DMG 文件名"
  if grep -E -q 'RouteKit-[0-9]+\.[0-9]+\.[0-9]+' "$ROOT/.github/workflows/package-app.yml"; then
    die "package-app.yml 仍写死 DMG 版本号"
  fi

  local file
  for file in README.md README.zh-CN.md docs/local-package-and-test.md; do
    require_contains "$ROOT/$file" "RouteKit-${version}.dmg" \
      "$file 中的 DMG 文件名与 VERSION=${version} 不一致"
    if grep -E "RouteKit-[0-9]+\.[0-9]+\.[0-9]+" "$ROOT/$file" | grep -E -v -q "RouteKit-${version}([^0-9]|$)"; then
      die "$file 仍包含与 VERSION=${version} 不一致的 DMG 文件名"
    fi
  done

  require_contains "$ROOT/docs/local-package-and-test.md" "当前为 \`${version}\` / Build \`${build}\`" \
    "docs/local-package-and-test.md 的打包版本说明与 VERSION 不一致"
  require_contains "$ROOT/docs/local-package-and-test.md" "| \`CFBundleShortVersionString\` | \`${version}\` |" \
    "docs/local-package-and-test.md 的 CFBundleShortVersionString 期望值与 VERSION 不一致"
  require_contains "$ROOT/docs/local-package-and-test.md" "| \`CFBundleVersion\` | \`${build}\` |" \
    "docs/local-package-and-test.md 的 CFBundleVersion 期望值与 BUILD 不一致"

  ok "版本一致: ${version} (Build ${build})"
}

SHOW=0
CHECK=0
NEW_VERSION=""
NEW_BUILD=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --show)
      SHOW=1
      shift
      ;;
    --check)
      CHECK=1
      shift
      ;;
    --build)
      [[ $# -ge 2 ]] || die "--build 需要一个正整数"
      NEW_BUILD="$2"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    -*)
      die "未知参数: $1"
      ;;
    *)
      [[ -z "$NEW_VERSION" ]] || die "只能指定一个版本号"
      NEW_VERSION="$(normalize_semver "$1")"
      shift
      ;;
  esac
done

if [[ "$SHOW" -eq 1 ]]; then
  [[ "$CHECK" -eq 0 && -z "$NEW_VERSION" && -z "$NEW_BUILD" ]] || die "--show 不能与其他更新参数同时使用"
  load_app_version
  printf 'VERSION=%s\nBUILD=%s\n' "$APP_VERSION" "$APP_BUILD"
  exit 0
fi

if [[ "$CHECK" -eq 1 ]]; then
  [[ -z "$NEW_VERSION" && -z "$NEW_BUILD" ]] || die "--check 不能与版本更新参数同时使用"
  check_consistency
  exit 0
fi

[[ -n "$NEW_VERSION" ]] || {
  usage >&2
  exit 1
}
is_semver "$NEW_VERSION" || die "版本号必须是 SemVer x.y.z: $NEW_VERSION"
if [[ -n "$NEW_BUILD" ]]; then
  is_build "$NEW_BUILD" || die "BUILD 必须是正整数: $NEW_BUILD"
fi

OLD_VERSION=""
OLD_BUILD=""
if [[ -f "$VERSION_FILE" ]]; then
  load_app_version
  OLD_VERSION="$APP_VERSION"
  OLD_BUILD="$APP_BUILD"
fi

if [[ -z "$NEW_BUILD" ]]; then
  NEW_BUILD="${OLD_BUILD:-1}"
fi

write_version_file "$NEW_VERSION" "$NEW_BUILD"
write_app_version_swift "$NEW_VERSION" "$NEW_BUILD"
sync_docs "$OLD_VERSION" "$NEW_VERSION" "$OLD_BUILD" "$NEW_BUILD"
check_consistency
ok "已更新平台版本: ${OLD_VERSION:-<none>} -> ${NEW_VERSION} (Build ${NEW_BUILD})"
