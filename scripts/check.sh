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

info "模块边界"
bash "$ROOT/scripts/check-boundaries.sh"

info "设计护栏"
bash "$ROOT/scripts/check-design-guardrails.sh"

info "swift test"
swift test -Xswiftc -warnings-as-errors

if command -v swift-format >/dev/null 2>&1; then
  info "可选: swift-format lint"
  swift-format lint --recursive Sources Tests || warn "swift-format 报告了问题（非阻断）"
else
  warn "未安装 swift-format，跳过可选格式检查"
fi

if command -v swiftlint >/dev/null 2>&1; then
  info "可选: SwiftLint"
  swiftlint --quiet || warn "SwiftLint 报告了问题（非阻断）"
else
  warn "未安装 SwiftLint，跳过可选静态检查"
fi

END="$(date +%s)"
ELAPSED=$((END - START))
ok "check.sh 全部通过，耗时 ${ELAPSED}s"
if [[ "$ELAPSED" -ge 60 ]]; then
  warn "耗时达到或超过 60s 目标，请关注测试与构建时长"
fi
