---
status: accepted
---

# 提权通道锁定 osascript stdin

M0 尖刺 S2 要求验证从应用发起的单次管理员授权写入。本实现环境禁止 sudo、管理员弹窗与真实路由写入，因此未做真机授权实测。

## Decision

按 `dev-landing.md` 默认方案锁定 `/usr/bin/osascript -`，脚本经 stdin 传入。服务名走实时白名单，地址由 `UInt32` 重组，POSIX 单引号与 AppleScript 双层转义。取消码 `-128` 映射为 `.userCancelled`。

未观察到弹窗应用名瑕疵的真机证据，故不回退 `NSAppleScript`。

## Consequences

- 自动化测试只覆盖脚本拼装、转义与 Stub 执行器。
- 真机授权弹窗与双服务写入留待人工冒烟。
