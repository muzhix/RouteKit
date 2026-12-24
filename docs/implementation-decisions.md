# 实现决策记录

本文记录 M0–M4 落地过程中的自行决策，便于后续查阅。权威顺序仍为 `blueprint.md` > `DESIGN.md` > `dev-landing.md` > 代码。

## D1. 空永久路由文案以实机采集为准

- **背景**：`dev-landing.md` 写空路由精确匹配 `There aren't any additional routes set on...`。
- **实机（macOS 26.6.2，`LC_ALL=C`）**：`There are no additional IPv4 routes on Ethernet.`
- **公开资料**：macOS 11 起同样使用 `There are no additional IPv4 routes on <service>.`
- **决策**：Fail-Closed 原则不变；空态仅接受已知固定文案：现行 `There are no additional IPv4 routes on …. ` 与文档中的历史句式。其余输出一律 `.parseFailure`。
- **补充（真机停用服务）**：`networksetup -getadditionalroutes` 在服务停用时会先输出 `(Please note: <service> is currently disabled)`，其后仍是空态文案或 `network mask gateway` 行。解析器仅剥离这一条已知提示，再按原 Fail-Closed 规则解析剩余输出。

## D2. 黄金样本脱敏

仓库尚无单独脱敏规范，按 `dev-landing.md` §15.6 执行：

- 本机采集地址 `10.112.0.0/29` 映射为 `10.0.10.0/29`
- MAC 地址替换为文档用地址
- 保留 `127.0.0.1`、`169.254.0.0/16`、`224.0.0.0/4`、公网探测地址
- 蓝图示例网段 `172.18.0.0/16`、`10.196.150.0/24` 作为文档示例保留在合成夹具中

## D3. S2 / S5 不做真机提权写入

- 任务要求：零 sudo、零管理员弹窗、不改本机真实网络配置。
- **决策**：S2 的 `osascript` 管理员写入、取消码与双服务顺序写入，以及 S5 的离线扩展坞写入，均不在本机执行。覆盖方式为脚本拼装单测、白名单 / 转义 Fuzz、Stub 协调器集成测试。原因：真机写入会改系统永久路由并弹出管理员授权。

## D4. S2 提权通道锁定 `osascript` + stdin

未做真机弹窗对比。按 `dev-landing.md` 默认方案锁定 `/usr/bin/osascript -` 经 stdin 传脚本。无真机弹窗瑕疵证据，不回退 `NSAppleScript`。

## D5. 本机拓扑限制

实现环境仅有单一 `Ethernet (en0)` 服务，无停用服务、无中文服务名、无活跃 IPv4 `utun` 路由。双网卡、停用服务、中文名、BSD 简写与 `utun` 样本以实机格式为模板做脱敏 / 合成夹具。后续真机复现确认：停用服务的 `-getadditionalroutes` / `-getinfo` 会前置 `(Please note: <service> is currently disabled)`；永久路由解析必须接受该提示行。

## D6. 分支命名

云端任务要求分支名 `cursor/<descriptive-name>-1466`。阶段分支依次基于前一阶段分支，而不是直接改 `main`。本次按用户要求不推送、不开 PR。

## D7. UI 按阶段落地

M0 只保留可编译主框架与占位视图。M1 起按蓝图 §13 补齐对应主视图与交互，避免把后续阶段功能提前挤进骨架提交。

## D8. warnings-as-errors 施加方式

`Package.swift` 按落地文档锁定 `swift-tools-version: 6.0`。`treatAllWarnings(as:)` 需要 PackageDescription 6.2，因此由 `./scripts/check.sh` 向 `swift build` / `swift test` 传入 `-Xswiftc -warnings-as-errors`，保证门禁仍把警告当错误。

## D9. 阶段交付顺序

各阶段均以 `./scripts/check.sh` 为门禁。后一阶段基于前一阶段分支。提交按阶段拆分，信息使用 Conventional Commits。

## D10. 未做真机验证的项目

- 从 `RouteKit.app` 弹出的管理员授权框应用名
- 真实双服务 `networksetup -setadditionalroutes` 写入与清空
- 拔插扩展坞后的内核自动加载
- 真实双网卡办公拓扑
- Developer ID 公证与 DMG
- 人工冒烟清单中的提权项
- 主窗口关闭 / 退出三态对话框的完整 GUI 点击
- 真实 `ping` 进程的中途取消

## D11. 本次对照蓝图 §13 与落地文档 §13 补齐的验收项

对照 `aab5661` 复核后补齐：

1. **损坏 `config.json` 恢复**：隔离后界面提供“从最近一份校验通过的快照恢复本地元数据”和“以空白元数据重新初始化”。隔离后若用户未选择，再次启动仍保持恢复待决，不会静默写成空白配置。
2. **关窗 / 退出三态确认**：主窗口 `windowShouldClose` 与 `applicationShouldTerminate` 共用同一套“应用并退出 / 放弃变更并退出 / 取消”。选择“应用并退出”时等待应用结果；失败、取消授权或预检失败则取消退出。
3. **待应用变更预览**：`PendingChangesView` 展示各服务基线 / 目标差异；部分失败逐服务报告，并提供失败服务的快照回滚入口。
4. **JSON 导入差异预览**：导入前展示新增、变更、未变化，以及缺失服务映射或跳过。
5. **快照对比**：快照页对比 `beforeSystemRoutes` 与当前系统永久路由。
6. **孤儿路由批量重绑**：提供多选引导，可批量重绑或删除。
7. **内核路由表筛选**：关键字、来源、接口筛选，并保留噪点开关。
8. **其余阶段缺口**：静态路由修改 / 删除；已禁用路由编辑即时落盘；跨 2 服务 4 条变更单次授权；漂移精确差异；探测可取消；菜单栏在有暂存时引导回主窗口待应用预览。

对应测试见 `Tests/RouteKitCoreTests/AcceptanceGapTests.swift`，原有阶段测试保留。

## D12. CLT 下 Swift Testing 搜索路径

- **背景**：落地文档要求仅安装 Command Line Tools 即可跑通 `./scripts/check.sh`。本机 `xcode-select -p` 为 `/Library/Developer/CommandLineTools`，Swift 6.2。
- **实机**：`swift test` 报 `no such module 'Testing'`。CLT 的 `Testing.framework` 位于 `Library/Developer/Frameworks`，SwiftPM 未把它加入测试编译搜索路径。补上 `-F` 后，凡同时 `import Foundation` 与 `import Testing` 的文件继续报 `no such module '_Testing_Foundation'`。当前 CLT 包（`com.apple.pkg.CLTools_Executables` 26.0）只安装了该 overlay 的二进制，没有 Swift 模块。
- **决策**：`./scripts/check.sh` 在检测到 CLT 时为 `swift test` 注入框架搜索路径与 rpath；若 `_Testing_Foundation` 模块缺失，则在 `.build/routekit-clt-testing` 生成仅用于编译的 overlay 模块（重新导出 `Testing` 与 `Foundation`），保持跨模块 overlay 开启。现有测试不依赖该 overlay 的 Foundation 附件能力。Xcode 工具链保持原命令，不注入 CLT 路径。`swift-format` 优先从当前工具链查找，避免 CLT 已安装但未进入 `PATH` 时误报未安装。
