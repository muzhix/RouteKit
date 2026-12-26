#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=lib.sh
source "$(cd "$(dirname "$0")" && pwd)/lib.sh"

ROOT="$(repo_root)"
cd "$ROOT"

require_cmd swift
require_cmd bash

START="$(date +%s)"

info "swift build (warnings-as-errors, Swift 6)"
swift build -Xswiftc -warnings-as-errors

info "版本一致性"
bash "$ROOT/scripts/bump-version.sh" --check

info "模块边界"
bash "$ROOT/scripts/check-boundaries.sh"

info "设计护栏"
bash "$ROOT/scripts/check-design-guardrails.sh"

info "打包资源包"
bash "$ROOT/scripts/package-app.sh" --debug
assert_packaged_resource_bundle "$ROOT/dist/RouteKit.app"

info "swift test"
prepare_swift_testing_flags
if [[ ${#SWIFT_TESTING_FLAGS[@]} -gt 0 ]]; then
  info "检测到 Command Line Tools，为 Swift Testing 注入框架搜索路径"
fi
swift test -Xswiftc -warnings-as-errors ${SWIFT_TESTING_FLAGS[@]+"${SWIFT_TESTING_FLAGS[@]}"}

SWIFT_FORMAT_BIN="$(find_optional_tool swift-format || true)"
if [[ -n "$SWIFT_FORMAT_BIN" ]]; then
  info "可选: swift-format lint"
  "$SWIFT_FORMAT_BIN" lint --strict --recursive Sources Tests Package.swift || warn "swift-format 报告了问题（非阻断）"
else
  warn "未安装 swift-format，跳过可选格式检查"
fi

SWIFTLINT_BIN="$(find_optional_tool swiftlint || true)"
if [[ -n "$SWIFTLINT_BIN" ]]; then
  info "可选: SwiftLint"
  SWIFTLINT_ENV=()
  DEV_DIR="$(developer_dir)"
  if [[ "$DEV_DIR" == *CommandLineTools* && -d "$DEV_DIR/usr/lib/sourcekitdInProc.framework" ]]; then
    SWIFTLINT_ENV=(env "DYLD_FRAMEWORK_PATH=$DEV_DIR/usr/lib${DYLD_FRAMEWORK_PATH:+:$DYLD_FRAMEWORK_PATH}")
  fi
  "${SWIFTLINT_ENV[@]+"${SWIFTLINT_ENV[@]}"}" "$SWIFTLINT_BIN" --quiet || warn "SwiftLint 报告了问题（非阻断）"
else
  warn "未安装 SwiftLint，跳过可选静态检查"
fi

END="$(date +%s)"
ELAPSED=$((END - START))
ok "check.sh 全部通过，耗时 ${ELAPSED}s"
if [[ "$ELAPSED" -ge 60 ]]; then
  warn "耗时达到或超过 60s 目标，请关注测试与构建时长"
fi
