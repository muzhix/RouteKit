# RouteKit 技术落地计划

> 基于 `blueprint.md`（Blueprint V1.1）的 macOS 原生工程落地方案：锁定技术栈、SwiftPM 多模块边界、系统命令封装与安全提权机制、质量门禁与分阶段交付路线。

- **文档版本**：Dev Landing V1.1
- **编制日期**：2026-12-23（基于两轮工程压力追问定型：锁定 `/usr/bin/osascript` 经 `stdin` 传脚本与 M0 `S2` 实测策略、5 Target 编译期物理隔离与 `RouteKitCore` 装配收口、SF Symbols + `sips`/`iconutil` 纯 CLT 资产方案、`config.json` 损坏隔离恢复、零外部 CLI 门禁、MIT / `dev.routekit.app` / ad-hoc 分发基线、简体中文集中文案表与 `#if DEBUG` `--stub` 调试模式）
- **依据文档**：[blueprint.md](./blueprint.md)（V1.1 已定型）· [GLOSSARY.md](./GLOSSARY.md) · [docs/adr/](./docs/adr/)（ADR-0001～0003）
- **复用来源**：无（全新绿地项目，零第三方运行时依赖）
- **文档状态**：已定型
- **权威声明**：本文档仅定义技术实现与工程护栏；一切产品语义、状态机与业务规则均以 `blueprint.md`（下称“蓝图”）为准（文档权威顺序：`blueprint.md > DESIGN.md > dev-landing.md > plan-*.md > code`）。

---

## 1. 落地目标与边界

### 1.1 落地目标

以单仓库、纯 SwiftPM 模块化工程交付 **RouteKit V1.0**（覆盖蓝图 `M1–M4`），满足以下可验证工程目标：
- 在仅安装 Xcode Command Line Tools（Swift 6.2）的 macOS 环境即可完成全量编译、模块边界检查、单元测试与 `.app` 打包；同时支持 Xcode 直接打开 `Package.swift` 调试。
- 在不引入任何第三方运行时依赖、不安装后台特权服务的前提下，完整落地蓝图全部五大核心域与安全写入护栏。

### 1.2 首期范围

| 做（V1.0，M0–M4） | 不做（首期明确排除） |
| --- | --- |
| 原生 macOS 14+ 桌面应用（默认独立窗口，菜单栏为默认关闭可选项） | Mac App Store 沙盒分发版本（见 `ADR-0003`） |
| SwiftPM 五 Target 分层架构 + 编译期/CI 强边界约束 | 引入 Electron / Tauri / 跨平台框架或本地数据库（SQLite/CoreData） |
| 永久静态路由全生命周期管理、三态对账、会话内存态待应用变更集与纯本地即时落盘（蓝图 §5–§6） | 临时路由（`route add/delete`）、动态域名路由、IPv6 静态路由（后置 V2） |
| 写前零权限统一预检、外部漂移硬拦截、单服务不可变快照与可逆回滚（`ADR-0002`） | 常驻特权免密辅助服务（`SMAppService + XPC`，后置 V2） |
| 单次 `osascript` 按需管理员授权顺序写入多服务永久路由 + 防命令注入白名单 | 修改 `/etc/sudoers`、采集或缓存管理员密码 |
| 只读内核路由表观测与 IPv4/域名即时出口诊断（含 `198.18.0.0/15` Fake-IP 识别与有界 ICMP 探测） | 网卡热插拔自动监听（`SystemConfiguration` 回调）、VPN/TUN 路由冲突自动改写（后置 V2） |
| JSON 差异预览导入导出（含缺失服务重映射）与本地审计日志 | 云端同步、远端遥测或任何外部 HTTP 后端服务 |

### 1.3 技术边界

1. **单进程桌面单体**：应用运行为单个本地非特权 macOS 进程，所有只读观测与提权写入通过受控系统适配器隔离，严禁 UI 层直接启动子进程或读写本地文件。
2. **零第三方运行时依赖**：V1 仅使用 Apple 原生 SDK（`Foundation`、`Observation`、`SwiftUI`、`AppKit`、`OSLog`、`CryptoKit`、`Darwin`），避免依赖链维护、二进制膨胀与协议传染风险。
3. **存储职责固化**：永久路由权威数据仅存 macOS 系统网络配置（`ADR-0001`）；本地仅使用版本化原子 JSON 文件（元数据/偏好）、不可变单服务快照文件与 JSONL 审计日志，不引入数据库引擎。
4. **纯构建工具链自洽**：构建、测试、打包与 CI 全部收口至 `Package.swift` + `scripts/`，不依赖手工维护的 `.xcodeproj` 文件。

### 1.4 非功能目标

| 指标 | 目标 | 验收阶段 |
| --- | --- | --- |
| 只读全量刷新耗时（拓扑 + 永久路由 + 内核路由表） | P95 `< 300 ms`（蓝图 §11） | M1 / M4 |
| 单次 IPv4 出口路由查表耗时 | P95 `< 100 ms`（蓝图 §11） | M3 |
| 按需 ICMP 连通性探测总耗时 | 硬上限 `≤ 4 s`（3 包，单包超时 `1 s`，可随时取消） | M3 |
| 单服务永久路由规模承载 | 实测 `N = 200` 条全量写入与解析无截断、无超时（蓝图 §11 容量公式上限 `N = 500`） | M4 |
| 解析异常安全护栏 | 任意非预期输出 / 非零退出码 100% 硬中止写入，零清空原配置事件 | M1 / M4 |
| 跨多服务授权次数 | 一次 `PendingChangeSet` 跨 `K` 个服务仅触发 `1` 次管理员密码弹窗 | M2 |
| CI 全量门禁执行时间 | `./scripts/check.sh` 本地与 CI 均 `< 60 s` | M0 |
| 最低系统兼容性 | macOS `14.0`（Sonoma）及以上，支持 Apple Silicon（`arm64`）与 Intel（`x86_64`）通用构建 | M0 / M4 |

---

## 2. 技术选型

### 2.1 总览

```mermaid
flowchart LR
    UI["RouteKitApp<br/>SwiftUI + AppKit 轻桥接<br/>macOS 14+ / @Observable"]
    Core["RouteKitCore<br/>Swift 6 Actors / 编排服务"]
    Domain["RouteKitDomain<br/>纯值对象 / 校验 / 对账 / 端口协议"]
    Storage["RouteKitStorage<br/>Codable JSON / 原子写 / CryptoKit"]
    System["RouteKitSystem<br/>Foundation Process / 纯函数解析器<br/>Darwin getaddrinfo / osascript 提权"]
    OS["macOS 系统工具与配置<br/>networksetup / netstat / route / ping"]

    UI --> Core
    UI --> Domain
    Core --> Domain
    Core --> Storage
    Core --> System
    Storage --> Domain
    System --> Domain
    System --> OS
```

### 2.2 核心语言与运行时

| 维度 | 选型与锁定版本 | 说明 |
| --- | --- | --- |
| 开发语言 | **Swift 6.2**（本机已安装），开启 **Swift 6 Language Mode** | 强制编译期 `Sendable` 与并发数据竞争检查，杜绝状态机与 UI 主线程竞态 |
| 构建系统 | **Swift Package Manager（`swift-tools-version: 6.0`）** | 原生多 Target DAG 即编译期架构边界；无 Xcode.app 时可直接用 CLT 构建测试 |
| 最低部署目标 | **macOS 14.0（Sonoma）** | 完整可用 `Observation`（`@Observable`）、现代 `Table` 与 `MenuBarExtra` |
| 并发模型 | Swift Concurrency（`async/await`、`actor`、`TaskGroup`、`@MainActor`） | `RouteApplyCoordinator` 用 `actor` 保证写入串行互斥，只读采集用 `TaskGroup` 并行拉取 |

### 2.3 桌面 UI 层

| 维度 | 选型 | 说明 |
| --- | --- | --- |
| UI 框架 | **SwiftUI**（macOS 14+ 原生组件） | 声明式开发效率高，原生契合 macOS `NavigationSplitView`、`Table`、表单 Sheet 与 `MenuBarExtra` |
| AppKit 轻桥接 | **AppKit（最小化封装）** | 仅用于 SwiftUI 缺失的 3 项系统级能力：退出/关窗前拦截未应用变更（`NSApplicationDelegate`）、菜单栏开关动态切换 `NSApp.setActivationPolicy`、文件导入导出面板细粒度控制 |
| 图标与静态资产 | **SF Symbols + `sips`/`iconutil` 生成 `.icns`** | UI 图标全面采用 macOS 原生 SF Symbols（零位图、天然适配深浅色与菜单栏模板图标）；应用图标由 `scripts/package-app.sh` 用系统内置 `sips` + `iconutil` 从源 PNG 生成 `.icns`，**零 `.xcassets` / `actool` / `Xcode.app` 依赖**（同时兼容随时用 Xcode.app 打开 `Package.swift` 调试） |
| 界面语言与文案 | **V1 简体中文单语 + 集中文案表（`Strings.swift`）** | 界面文案与 `RouteKitError` 错误码解耦，全部收口在 `RouteKitApp` 的轻量结构化常量表中，零 `.xcstrings` 构建复杂度且便于未来低成本扩展英文开源版 |
| 设计系统 | 根目录 **`DESIGN.md`** + `DesignSystem` 组件目录 | 统一语义色板、状态徽章（`active`/`configured_inactive`/`drifted`/`orphaned_service`）与紧凑桌面排版规范 |

### 2.4 系统交互、本地存储与安全能力

| 维度 | 选型 | 说明 |
| --- | --- | --- |
| 系统只读命令 | `Foundation.Process` + `LC_ALL=C` 环境隔离 | 封装 `networksetup`、`netstat -rn -f inet`、`route -n get`、`ping`，输出全交纯函数解析器 |
| 域名一次性解析 | `Darwin` POSIX `getaddrinfo`（`AF_INET` / `AF_INET6`） | 零权限、原生尊重 macOS 系统 DNS 与代理 Fake-IP 配置，可精确区分“无 IPv4 仅 IPv6”与“解析失败” |
| 按需管理员提权 | **`/usr/bin/osascript`（通过 `stdin` 管道传脚本）** | 零常驻特权进程（`ADR-0003`）；异步非阻塞、完全兼容 Swift 6 `Sendable` 且免除命令行参数长度限制；M0 `S2` 实机验证从 `RouteKit.app` 启动的弹窗显示，仅当体验有明显缺陷时才回退验证 `NSAppleScript` 并沉淀 ADR |
| 本地持久化 | `Codable` + JSON + 临时文件原子替换（`FileManager.replaceItemAt`） | 零外部数据库依赖；配置文件带 `schemaVersion`，快照文件用 `CryptoKit.SHA256` 计算校验和，审计日志采用 JSONL 追加写 |
| 结构化日志 | Apple **`OSLog` (`Logger`)** | 零依赖原生高性能日志，按模块分 `category`，敏感字段使用 `.private` 脱敏，可直接用 `log stream` 排障 |

### 2.5 工程与质量工具链

| 维度 | 选型 | 说明 |
| --- | --- | --- |
| 测试框架 | **Swift Testing（`Testing`，Swift 6 CLT 内置）** | 表达力强（`@Test`、`#expect`、参数化测试），与 `swift test` 零配置集成 |
| 门禁静态检查 | Swift 6 `-warnings-as-errors` + POSIX bash 护栏脚本（零外部 CLI 依赖） | `./scripts/check.sh` 必过门禁仅依赖 Swift CLT + POSIX bash；若本机安装了 `swift-format` / `SwiftLint` 则作为可选增强执行，未安装绝不阻断门禁 |
| 架构与设计护栏 | `Package.swift` 编译期 DAG + `scripts/check-boundaries.sh` + `scripts/check-design-guardrails.sh` | 全部收口进统一入口 `./scripts/check.sh` |
| 打包与签名 | `scripts/package-app.sh` + `sips`/`iconutil`/`plutil`/`codesign` | 默认本地 ad-hoc 签名组装标准 `RouteKit.app` Bundle；通过环境变量按需启用 Developer ID 签名与 `notarytool` 公证 |

### 2.6 关键取舍

| 备选方案 | 结论 | 原因 |
| --- | --- | --- |
| `.xcodeproj` / `XcodeGen` vs **纯 SwiftPM (`Package.swift`)** | **采用纯 SwiftPM** | 本机仅有 Xcode CLT（无 `Xcode.app`），SwiftPM 可直接完成全量构建/测试且自带编译期 Target 边界强制；后续装 Xcode 亦可随时 `open Package.swift` 使用预览与 Instruments。 |
| `.xcassets`（`actool`） vs **SF Symbols + `sips`/`iconutil` 生成 `.icns`** | **采用纯 CLT 资产方案** | 无 `Xcode.app` 时缺少 `actool`；SF Symbols 天然契合 macOS 原生系统工具，配合系统内置 `iconutil` 彻底保持零 `Xcode.app` 强制依赖。 |
| `/usr/bin/osascript`（`stdin` 管道） vs 进程内 `NSAppleScript` | **默认 `osascript`，M0 `S2` 实测锁定** | `osascript` 子进程异步非阻塞、stdout/stderr 清晰且对 Swift 6 严格并发最友好；`S2` 核验授权弹窗应用名，仅在弹窗体验有明显瑕疵时再对比 `NSAppleScript` 并记入 ADR。 |
| SQLite / GRDB / SwiftData vs **原子 JSON + 不可变快照目录** | **采用原子 JSON** | 单机百条级路由规模（总磁盘 ~5.5 MB，蓝图 §11）无需数据库迁移复杂性；JSON 人类可读、易备份、零第三方依赖。 |
| `SMAppService + XPC` 常驻特权服务 vs **`osascript` 按需提权** | **V1 采用 `osascript`** | 符合 `ADR-0003`；零常驻进程、零卸载残留，配合 `PendingChangeSet` 将密码弹窗压到极低，通过 `PrivilegeExecutor` 协议为 V2 平滑升级留口。 |
| `SystemConfiguration` 私有/C API 直接写路由 vs **封装 `networksetup` CLI** | **采用封装 `networksetup`** | macOS `networksetup` 是官方公开稳定的网络服务附加路由接口（已实测确认无额外路由参数即清空），配合 `LC_ALL=C` + Fail-Closed 解析器可规避私有 plist 漂移。 |
| 必装 `SwiftLint`/`swift-format` vs **零外部 CLI 必过门禁** | **零外部 CLI 依赖** | 保证任何只装 Swift CLT 的 macOS 环境与 CI 无需额外安装即可 1 分钟内跑通 `./scripts/check.sh`，第三方格式化工具仅作可选增强。 |
| 真机直接调 UI 异常态 vs **`#if DEBUG` `--stub` 调试模式** | **引入 Debug 专属 `--stub`** | 避免在办公真机上破坏真实网络以复现外部漂移、部分失败、孤儿服务与 Fake-IP 界面态，且 Release 构建物理剔除该路径。 |

---

## 3. 运行时拓扑

```mermaid
flowchart TB
    subgraph UserSpace["用户态（当前登录 macOS 用户，非特权）"]
        App["RouteKit.app 主进程<br/>SwiftUI 主窗口 + 可选菜单栏 UI<br/>@MainActor ViewModels + RouteKitCore Actors"]
        ReadProcs["临时只读子进程（短生命周期，LC_ALL=C）<br/>networksetup (读) / netstat -rn -f inet<br/>route -n get / ping -c 3 -W 1000"]
        UserFS["~/Library/Application Support/RouteKit/<br/>(目录 0700 / 文件 0600)<br/>config.json · snapshots/*.json · audit.jsonl"]
    end

    subgraph PrivBoundary["按需特权边界（仅应用变更 / 回滚时短暂唤起）"]
        AuthDialog["macOS 原生管理员授权对话框"]
        PrivProc["osascript -> 提权 sh 单次执行<br/>按服务顺序调用 networksetup -setadditionalroutes"]
    end

    subgraph MacOS["macOS 系统网络层"]
        SC["SystemConfiguration 网络偏好<br/>（永久静态路由权威源）"]
        Kernel["BSD 内核路由表 + 系统 DNS 解析器"]
    end

    App -->|"并行只读调用（零权限）"| ReadProcs
    App -->|"getaddrinfo（零权限）"| Kernel
    App -->|"原子读写"| UserFS
    App -->|"仅 Preflight 全部通过后触发"| AuthDialog
    AuthDialog -->|"授权成功"| PrivProc
    ReadProcs --> SC
    ReadProcs --> Kernel
    PrivProc -->|"全量写入指定 NetworkService"| SC
    SC -.->|"接口在线时系统自动同步"| Kernel
```

### 端口、网络与权限暴露策略

- **零监听端口**：RouteKit 不监听任何 TCP/UDP/Unix Domain Socket 端口（V2 引入 XPC 时仅限本机 Mach 服务签名校验）。
- **零外网请求**：除用户主动点击“连通性探测”发送指向指定目标 IP 的 3 个 ICMP 包，以及用户输入域名时调用本机系统 DNS 解析外，应用绝不发起任何外部网络通信。
- **文件系统隔离**：所有本地配置与快照严格限制在当前用户目录 `~/Library/Application Support/RouteKit/` 下，创建时显式设置 POSIX 权限目录 `0700`、文件 `0600`。

---

## 4. 仓库目录结构

```text
routekit/
├── LICENSE                              # MIT 开源许可证（M0 创建）
├── Package.swift                        # 唯一构建与模块 DAG 真相源（5 个 Target）
├── AGENTS.md                            # AI 协作规范、不可妥协约束与文档权威顺序（M0 创建）
├── DESIGN.md                            # macOS 视觉 Token、状态徽章与桌面布局规范（M0 创建）
├── GLOSSARY.md                          # 核心领域词汇表（已定型）
├── blueprint.md                         # 产品与架构蓝图 V1.1（最高权威）
├── dev-landing.md                       # 本文档（技术落地计划）
├── 需求.md                              # 原始需求前序文档
├── docs/
│   ├── adr/                             # 架构决策记录（0001..0003 已落盘，M0 尖刺结论追加于此）
│   ├── agents/                          # 仓库级 Agent 工作流指引
│   └── ops/
│       └── smoke-test-checklist.md      # 真机双网卡 / 断网 / TUN 冒烟验收清单
├── Resources/
│   ├── Info.plist.template              # Bundle 模板（含 LSMinimumSystemVersion、权限描述）
│   └── Assets/
│       └── AppIcon.png                  # 1024×1024 源图标（由 package-app.sh 用 sips + iconutil 生成 .icns，无 .xcassets）
├── scripts/
│   ├── lib.sh                           # 公共颜色输出、错误处理与路径工具（set -euo pipefail）
│   ├── check.sh                         # 唯一 CI 与本地验证入口（编译 + 边界 + 护栏 + 全量测试）
│   ├── check-boundaries.sh              # 模块依赖与禁用导入自动化检查
│   ├── check-design-guardrails.sh       # UI 设计 Token 与禁止裸调用静态检查
│   ├── bump-version.sh                  # 一键同步平台版本号（VERSION / AppVersion / DMG 文件名）
│   ├── dev-run.sh                       # 本地快速编译并启动调试实例
│   └── package-app.sh                   # 组装标准 RouteKit.app Bundle 并执行签名
├── Sources/
│   ├── RouteKitDomain/                  # OPEN：纯领域模型、值对象、校验、三态对账、端口协议
│   ├── RouteKitStorage/                 # CLOSED：原子 JSON、版本迁移、不可变快照、JSONL 审计
│   ├── RouteKitSystem/                  # CLOSED：Process 执行器、纯函数解析器、DNS、提权执行器
│   ├── RouteKitCore/                    # CLOSED：应用服务、写入协调器（actor）、诊断与导入导出编排
│   └── RouteKitApp/                     # EXECUTABLE：SwiftUI 主窗口、可选菜单栏、DesignSystem
└── Tests/
    ├── Fixtures/                        # 真实采集的 macOS CLI 黄金样本与边界畸形样本
    ├── RouteKitDomainTests/             # 领域值对象、校验、三态对账、变更集单元测试
    ├── RouteKitStorageTests/            # 原子写、迁移链、快照校验和、导入导出契约测试
    ├── RouteKitSystemTests/             # 解析器黄金样本测试、防命令注入 Fuzz 测试
    └── RouteKitCoreTests/               # 基于 Stub 的全链路集成测试（预检/漂移/部分失败/回滚）
```

---

## 5. 核心领域与系统适配工程结构

### 5.1 模块划分与依赖规则

```mermaid
flowchart TB
    App["RouteKitApp<br/>(EXECUTABLE)"]
    Core["RouteKitCore<br/>(CLOSED)"]
    Storage["RouteKitStorage<br/>(CLOSED)"]
    System["RouteKitSystem<br/>(CLOSED)"]
    Domain["RouteKitDomain<br/>(OPEN)"]

    App --> Core
    App --> Domain
    Core --> Domain
    Core --> Storage
    Core --> System
    Storage --> Domain
    System --> Domain
```

| 模块 Target | 开放性 | 职责 | 允许依赖 | 对应蓝图 |
| --- | --- | --- | --- | --- |
| `RouteKitDomain` | `OPEN` | 纯领域模型、IPv4/CIDR 数学值对象、校验器、三态对账纯函数、会话暂存变更集模型、端口协议（`SystemReadAdapter` / `PrivilegeExecutor` / `LocalStorePort`）与统一错误枚举 | 仅 `Foundation`（严禁 IO / 进程 / UI） | 蓝图 §2、§4–§9、附录 B |
| `RouteKitStorage` | `CLOSED` | 原子 JSON 持久化、`schemaVersion` 不可变前向迁移链、单服务不可变 `ConfigSnapshot`（含 SHA-256）、JSONL 审计日志、`ExportBundle` 编解码 | `RouteKitDomain`、`Foundation`、`CryptoKit` | 蓝图 §9、§11 |
| `RouteKitSystem` | `CLOSED` | `ProcessRunner`、四类只读命令纯函数解析器、`Darwin` 一次性 IPv4 DNS 解析、基于白名单的 `AppleScriptPrivilegeExecutor` | `RouteKitDomain`、`Foundation`、`Darwin` | 蓝图 §3、§8、§10B、§11 |
| `RouteKitCore` | `CLOSED` | 应用服务门面（拓扑、静态路由、内核表、诊断、快照与导入导出）、生产装配工厂（`ProductionBootstrap`）及 `actor RouteApplyCoordinator`（写锁、Preflight、备份、单次提权、读后校验、可逆回滚） | `RouteKitDomain`、`RouteKitStorage`、`RouteKitSystem` | 蓝图 §4–§8、§10A |
| `RouteKitApp` | `EXECUTABLE` | SwiftUI 主窗口、可选菜单栏入口、DesignSystem、集中文案表与 `#if DEBUG` Stub 调试装配 | **仅** `RouteKitCore`、`RouteKitDomain`（`Package.swift` 物理不依赖 `RouteKitStorage`/`RouteKitSystem`） | 蓝图 §3 |

**依赖方向与自动化强制机制**：
- **编译期物理隔离**：`Package.swift` 声明严格的 Target 有向无环图。`RouteKitStorage` 与 `RouteKitSystem` 彼此完全不可见；`RouteKitDomain` 零向下依赖；由于生产装配工厂收口于 `RouteKitCore.ProductionBootstrap`，**`RouteKitApp` 在 `Package.swift` 中根本不声明对 `RouteKitStorage` 和 `RouteKitSystem` 的依赖**，由编译器物理阻断 UI 层触碰子进程与本地存储。
- **CI 边界扫描**：`scripts/check-boundaries.sh` 额外核对 `Package.swift` 依赖白名单，并禁止 `RouteKitDomain` 与 `RouteKitApp` 中出现裸 `Process`、`NSAppleScript`、`FileManager` 文件直写调用。
- **反向通知规则**：下层模块不反向依赖上层；跨层状态刷新通过 `AsyncStream` 事件发布或协调器返回的强类型结果报告驱动。

### 5.2 目标内部包结构

```text
Sources/
├── RouteKitDomain/
│   ├── Models/                # IPv4Address, CIDRBlock, NetworkService, ManagedRoute, ConfigSnapshot, AuditEntry...
│   ├── Validation/            # RouteValidator（规范化、归零、同服务已启用防重、重叠检测）
│   ├── Reconciliation/        # RouteReconciler（三态对账纯函数、OrphanedRoute、ExternalDrift 差异计算）
│   ├── Staging/               # PendingChangeSet（会话内存态变更归并、跨服务拆分）
│   ├── Errors/                # RouteKitError（统一错误码枚举）
│   └── Ports/                 # SystemReadAdapter, PrivilegeExecutor, LocalStorePort, Clock, IDGenerator
├── RouteKitStorage/
│   ├── Public/                # FileLocalStore（实现 LocalStorePort）
│   └── Internal/              # AtomicFileWriter, SchemaMigrator, SnapshotStore, AuditLogStore, ExportCodec
├── RouteKitSystem/
│   ├── Public/                # MacOSSystemReadAdapter, AppleScriptPrivilegeExecutor
│   └── Internal/
│       ├── ProcessRunner.swift
│       ├── Parsers/           # NetworkSetupParser, NetstatParser, RouteLookupParser, PingParser
│       ├── DNSResolver.swift  # getaddrinfo 封装 + Fake-IP 检测
│       └── ShellEscaping.swift
└── RouteKitCore/
    ├── Public/                # RouteKitFacade / TopologyService / ManagedRouteService / ApplyCoordinator / DiagnosticService
    └── Internal/              # PreflightChecker, RollbackPlanner, ImportExportCoordinator
```

### 5.3 模块内部约定

| 约定项 | 规范要求 |
| --- | --- |
| 访问控制 | 对外契约放 `Public/` 显式标记 `public`；实现细节全部保持 `internal` / `private` 置于 `Internal/`。 |
| 并发安全 | 全工程启用 Swift 6 严格并发；所有跨域传输模型必须遵循 `Sendable`（优先 `struct` 值类型）；可变共享状态收口在 `actor` 内。 |
| 纯函数优先 | 所有解析器、校验器、三态对账、CIDR 位运算均编写为无副作用纯函数，脱离系统环境即可 100% 单元测试。 |
| 结构化日志 | 统一使用 `OSLog.Logger(subsystem: "dev.routekit.app", category: "<Module>")`，记录 `operationId`、`serviceName`、`snapshotId`、`outcome`；禁止打印敏感用户原文或完整命令脚本。 |
| 确定性依赖注入 | 时间（`Clock`）与 ID 生成（`IDGenerator`）通过端口注入，测试中使用确定性桩实现，禁止在核心逻辑里散落 `Date()` / `UUID()` 导致断言脆弱。 |

### 5.4 本地存储与不可变 Schema 迁移约定

数据根目录：`~/Library/Application Support/RouteKit/`（测试中可由 `ROUTEKIT_DATA_DIR` 覆盖为临时目录）：

```text
~/Library/Application Support/RouteKit/   (mode 0700)
├── config.json                           # schemaVersion + ManagedRoute[] + RouteGroup[] + AppPreferences (mode 0600)
├── snapshots/                            # 单服务不可变配置快照目录 (mode 0700)
│   └── 20261223T053000Z_<serviceHash>_snap_01JXYZ.json
├── backups/                              # Schema 升级前自动冷备（config.v1.bak.json）
└── audit.jsonl                           # 追加写审计日志（每行一条 JSON AuditEntry，超上限滚动截断）
```

**存储工程纪律**：
- **ID 与时间格式**：对外/持久化 ID 统一采用前缀可排序字符串（`rt_` / `grp_` / `snap_` / `aud_` + 26 位 ULID）；所有时间戳统一以 UTC ISO-8601（带 `Z` 后缀）落盘。
- **原子写入**：任何 JSON 文件更新必须先写入同目录临时文件 `.<name>.tmp.<uuid>`，设置 `0600` 权限，验证编码非空后调用 `FileManager.replaceItemAt` 原子替换，防止崩溃导致半写文件损坏。
- **不可变版本迁移链**：所有已发布的 `SchemaV1`、`SchemaV2` 解码结构体一旦发布即冻结，严禁原地修改字段破坏旧文件读取；新版本通过追加 `V1ToV2Migrator` 并在迁移前自动冷备原文件到 `backups/` 实现可逆平滑升级。
- **不可变快照校验**：每份 `ConfigSnapshot` 写入时对规范化 payload 计算 `SHA-256` 存入 `checksum` 字段；回滚读取快照前必须重新核对 `checksum`，防止手工误改快照文件导致错误回滚。
- **损坏配置隔离与安全降级恢复**：启动读取 `config.json` 如遇 JSON 语法损坏或解码失败，绝不静默覆盖或销毁原文件——立即将损坏文件隔离移至 `backups/config.corrupted.<timestamp>.json`，弹窗告警并展示备份路径；同时保持只读展示 macOS 系统现有永久路由（依据 `ADR-0001`），并提供“从最近一份校验通过的 `ConfigSnapshot` 恢复本地元数据”或“以空白元数据重新初始化”两个恢复动作。

---

## 6. 桌面 UI 工程结构

### 6.1 模块组织与目录树

```text
Sources/RouteKitApp/
├── App/
│   ├── RouteKitApp.swift                # @main 入口，装配主 WindowGroup 与条件 MenuBarExtra
│   ├── AppDelegate.swift                # 关闭/退出未应用变更挽留拦截、NSApp.activationPolicy 切换
│   ├── AppContainer.swift               # 调用 RouteKitCore.ProductionBootstrap 装配真实服务
│   └── DebugStubContainer.swift         # #if DEBUG 限定：--stub 模式装配可控场景 Stub（Release 物理剔除）
├── Resources/
│   └── Strings.swift                    # V1 简体中文统一文案表与 RouteKitError 展示映射（为英文版留口）
├── DesignSystem/                        # 严格落地 DESIGN.md（语义色板、SF Symbols 规范、通用徽章与卡片）
│   ├── Tokens.swift                     # RouteKitColor / RouteKitSpacing / RouteKitTypography
│   └── Components/                      # RouteStatusBadge, DriftDiffView, EmptyStateView, PendingBanner
└── Features/
    ├── Shell/                           # NavigationSplitView 侧边栏与全局顶部待应用变更提示栏
    ├── StaticRoutes/                    # 托管路由表、新增/编辑 Sheet、同网段互斥切换弹窗、批量改网关、孤儿重绑
    ├── PendingChanges/                  # 待应用变更差异预览抽屉、外部漂移硬拦截对比弹窗、部分失败报告
    ├── KernelRoutes/                    # 只读内核路由表、来源筛选、噪点开关、跳转关联托管路由
    ├── NetworkInterfaces/               # 网卡服务卡片、默认出口标识、连接态与永久路由计数
    ├── Diagnostics/                     # IPv4/域名输入、多 IP 切换、Fake-IP 警示条、有界 ICMP 探测面板
    ├── Snapshots/                       # 单服务历史快照时间轴、差异对比、可逆一键回滚、审计日志视图
    ├── ImportExport/                    # JSON 导出与差异预览导入（含缺失服务下拉重映射）
    ├── Settings/                        # 菜单栏开关（默认关闭）、快照保留数量、数据目录打开入口
    └── MenuBar/                         # 可选菜单栏弹出视图（无暂存即时启停 / 有暂存引导回主窗口 / 快速查表）
```

### 6.2 状态分层与设计护栏

- **领域态 vs 表现态分离**：
  - 权威拓扑态、三态对账结果、`PendingChangeSet`、快照与审计由 `RouteKitCore` 持有与变更；
  - 各 Feature 下的 `@MainActor @Observable` ViewModel 仅负责展示态（搜索关键字、筛选条件、选中行、弹窗开关、表单草稿文本）并调用 `RouteKitCore` 接口。
- **`DESIGN.md` 与自动静态护栏**：
  - `M0` 同步创建根目录 `DESIGN.md`，约定语义状态色（如 `active` 绿、`configured_inactive` 灰蓝、`drifted` 琥珀、`orphaned_service` 红橙、`fakeIP` 警示色）、macOS 侧边栏与工具栏层级、等宽字体（IP/CIDR/掩码强制 `.monospacedDigit()` / 等宽样式）。
  - `scripts/check-design-guardrails.sh` 在 CI 中扫描 `Sources/RouteKitApp/Features/**`：
    1. 禁止在 `DesignSystem/` 之外直接硬编码 `Color(red:...)` / `Color(hex:...)` / `#XXXXXX` 字面量；
    2. 禁止在 UI 层导入 `RouteKitSystem` / `RouteKitStorage` 或直接出现 `Process(`、`NSAppleScript`、`FileManager.default`。

---

## 7. 独立辅助服务工程结构（V1 省略说明与 V2 预留）

依据 `ADR-0003`，RouteKit V1 为**纯单进程桌面应用**，不包含任何独立后台守护进程、XPC Helper 或远端辅助服务，因此无独立辅助服务仓库/目录。

**V2 演进预留接缝**：当未来按需引入 `SMAppService + XPC` 常驻特权服务时，仅需在 `Package.swift` 新增 `RouteKitHelper` 可执行 Target，并在 `RouteKitSystem` 中新增实现 `PrivilegeExecutor` 协议的 `XPCPrivilegeExecutor`；`RouteKitDomain`、`RouteKitCore`、`RouteKitStorage` 与业务 UI 零结构改造。

---

## 8. 关键技术实现要点

### 8.1 macOS 只读命令封装与 Fail-Closed 解析器

| 能力 | 底层命令（均强制注入 `LC_ALL=C`、`LANG=C`） | 关键解析陷阱与防护策略 |
| --- | --- | --- |
| 服务与接口发现 | `/usr/sbin/networksetup -listnetworkserviceorder` | 准确识别带 `(*)` 前缀的已停用服务（`isEnabledInSystem = false`）；兼容同一硬件端口名带空格与中文服务名。 |
| 网卡详情 | `/usr/sbin/networksetup -getinfo <service>` | 区分 `IP address: none`、静态与 DHCP 配置；缺失 `Router:` 行时网关解析为 `nil` 而非报错。 |
| 永久静态路由读取 | `/usr/sbin/networksetup -getadditionalroutes <service>` | **Fail-Closed 铁律**：仅当 stdout 精确匹配 `"There aren't any additional routes set on..."` 时返回空数组 `[]`；其余每行必须严格解析为合法的 `network mask gateway` 3 个 IPv4，**任何单行解析失败或退出码非 0 均返回 `.parseFailure` 并硬中止写入**。 |
| 内核路由表 | `/usr/sbin/netstat -rn -f inet` | **BSD 简写网段陷阱**：macOS `netstat` 常把 `172.18.0.0/16` 输出为 `172.18` 或 `172.18/16`、`10.196.150.0/24` 输出为 `10.196.150`；解析器须按 BSD `inet_network` 规则补齐省略的尾段并显式推算掩码，同时完整保留 `default`、`link#`、`utun*` 与 flags。 |
| IP 出口查表 | `/sbin/route -n get <ipv4>` | 解析 `destination`、`mask`、`gateway`、`interface`、`flags`；显式处理 `not in table`（返回 `.unreachable`）与克隆主机路由（`WASCLONED`）。 |
| 有界连通性探测 | `/sbin/ping -n -c 3 -W 1000 <ipv4>` | 硬超时 `4 s`（超时主动 `terminate()` 子进程防僵尸进程）；解析发包/收包与 `avg` 延迟；收包 `0` 返回 `.noResponse` 而非抛系统错误，便于上层区分“路由命中但禁 ping”。 |

### 8.2 单次授权跨多服务写入器（`AppleScriptPrivilegeExecutor`）

为满足蓝图 §6 与 `ADR-0002`（跨多个 `NetworkService` 仅弹 1 次管理员密码框、同时精确报告部分成功/失败且零命令注入）：

1. **强类型白名单前置验证**：
   - 每个 `ServiceWritePlan.serviceName` 必须存在于刚读取的真实服务名白名单中，且拒绝包含 `\0`、`\n`、`\r` 控制字符；
   - 每条路由的三元组由 `IPv4Address` 的 `UInt32` 内部值重新格式化为 `a.b.c.d`，杜绝任何原始用户输入直通。
2. **经 `stdin` 管道传入与双层严格转义**：
   - 先对每个参数执行 POSIX 单引号安全转义（`'` 替换为 `'\''`）；
   - 再对拼装后的受控脚本执行 AppleScript 字符串转义（`\`、`"`），并通过 `Foundation.Process` 的 **`stdin` 管道**直接喂给 `/usr/bin/osascript -`（免除命令行参数长度限制、保持完全异步非阻塞且天然兼容 Swift 6 `Sendable` 并发）；由 `RouteKitSystemTests` 覆盖引号、空格、`$()`、反引号、分号等 Fuzz 注入向量。
3. **逐服务状态标记与部分失败可观测**：
   - 在单次 `osascript` `do shell script ... with administrator privileges` 内按服务顺序执行 `/usr/sbin/networksetup -setadditionalroutes '<service>' <triples...>`（目标为空集合时不传路由三元组，即按 macOS 官方 `networksetup` 规范清空该服务全部附加路由）；
   - 每个服务执行完毕输出结构化标记行 `__RK_OK__:<index>` 或 `__RK_ERR__:<index>:<exitCode>`，即使中间服务失败也不吞错，返回完整 `BatchPrivilegeResult` 供 `RouteApplyCoordinator` 做逐服务读后校验与隔离。
4. **授权取消精确识别**：捕获 `osascript` stderr 中的 `(-128)`（`User canceled`），映射为 `.userCancelled`，上层零副作用保留 `PendingChangeSet` 并记录 `cancelled` 审计。

### 8.3 `RouteApplyCoordinator` 并发与回滚事务机制

- 定义为 `public actor RouteApplyCoordinator`，以 `isTransactionActive` 保证全局写/回滚严格串行（蓝图 §11）。
- **两阶段执行**：
  - **Phase 1（Preflight，零权限）**：对本次涉及的全部 `NetworkService` 并发重读最新系统永久路由 → 核对解析无错 → 与 `PendingChangeSet.baselineByService` 逐条比对检测 `ExternalDrift` → 全部通过后为每个服务原子落盘写前 `ConfigSnapshot`（含 `SHA-256`）。任意一步失败直接返回结构化失败报告，**永不触发提权弹窗**。
  - **Phase 2（Execute & Verify）**：调用 `PrivilegeExecutor.setPersistentRoutesBatch` → 对返回成功的服务重新读取系统永久配置做集合相等校验（离线网卡不要求命中内核，蓝图 §6）→ 成功服务提交本地元数据、写审计、移出暂存集；失败服务保留在暂存集并附带单服务回滚快照 ID。
- **可逆回滚**：`rollback(snapshotId)` 先校验快照 `checksum`，再以快照中的 `beforeSystemRoutes` 构造单服务恢复计划，复用完全相同的 Phase 1（为当前态再存一份新快照）+ Phase 2 管线执行。

### 8.4 IPv4/CIDR 位运算与重叠区间

`IPv4Address` 内部存储主机序 `UInt32`，`CIDRBlock` 存储 `(network: UInt32, prefixLength: UInt8)`：
- 掩码计算：`prefixLength == 0 ? 0 : (~UInt32(0) << (32 - prefixLength))`；
- 主机位归零检查：`(rawIP & ~mask) != 0` 时返回可一键修正的 `suggestedNetwork = rawIP & mask`；
- 网段包含/重叠判断：令 `minPrefix = min(a.prefixLength, b.prefixLength)`、`minMask = mask(minPrefix)`，当且仅当 `(a.network & minMask) == (b.network & minMask)` 时两网段存在包含或重叠；
- Proxy Fake-IP 判定：校验目标 IPv4 是否命中 `198.18.0.0/15`（`network == 0xC6120000`, `mask == 0xFFFE0000`）。

### 8.5 域名一次性只读解析（`DNSResolver`）

- 使用 `Darwin.getaddrinfo(host, nil, &hints, &res)` 在后台协作任务中执行：
  1. 先查 `AF_INET` 提取去重保序的 IPv4 列表；
  2. 若 `AF_INET` 无结果，追加一次 `AF_INET6` 探测以精确区分 `.ipv6Only` 与 `.resolutionFailed`（满足蓝图 §8 明确提示要求）；
  3. 对选中的 IPv4 附加 `isProxyFakeIP` 标记后再送入 `lookupRoute`。

### 8.6 窗口关闭挽留与可选菜单栏生命周期

- `AppDelegate` 在 `applicationShouldTerminate` 及主窗口 `windowShouldClose` 中查询 `RouteApplyCoordinator.hasPendingChanges`：
  - 若无未应用变更，按用户偏好决定行为（未开菜单栏直接退出进程；已开菜单栏仅关闭窗口、隐藏 Dock 图标或保持 `.accessory`）；
  - 若存在未应用变更，弹出三态对话框（**应用并退出 / 放弃变更并退出 / 取消**），选择“应用并退出”时执行完整预检与提权管线，全部成功后再完成退出。
- 菜单栏点击快捷启停时，先检查 `PendingChangeSet.isEmpty`：为空则走 `applySingleImmediate`，非空则激活主窗口并聚焦待应用变更提示栏（蓝图 §6）。

---

## 9. 契约与错误码约定

> 本项目无对外 HTTP API，此处锁定三类强契约：内部服务结果/错误码、本地持久化 Schema 与外部 JSON 导入导出交换格式。

### 9.1 统一错误码体系（`RouteKitError`）

| 错误码前缀 | 典型错误码 | 语义与上层处理动作 |
| --- | --- | --- |
| `RK_VALID_*` | `RK_VALID_INVALID_IPV4` / `RK_VALID_NONZERO_HOST_BITS` / `RK_VALID_DEFAULT_ROUTE_FORBIDDEN` / `RK_VALID_DUPLICATE_ENABLED` | 校验层阻断；其中 `NONZERO_HOST_BITS` 附带自动归零建议，`DUPLICATE_ENABLED` 附带冲突路由 ID 供 UI 触发“一键互斥切换” |
| `RK_PARSE_*` | `RK_PARSE_SERVICE_LIST_FAILED` / `RK_PARSE_ADDITIONAL_ROUTES_UNEXPECTED` / `RK_PARSE_KERNEL_TABLE_FAILED` | **Fail-Closed 硬熔断**：附带截断后的原始输出片段用于排障，严禁继续任何写入 |
| `RK_DRIFT_*` | `RK_DRIFT_EXTERNAL_MODIFIED` | 写前预检拦截：附带每个漂移服务的 `added` / `removed` / `modified` 精确差异列表 |
| `RK_PRIV_*` | `RK_PRIV_USER_CANCELLED` / `RK_PRIV_EXECUTION_FAILED` / `RK_PRIV_PARTIAL_FAILURE` | 区分用户主动取消（零告警回退）与系统写入/读后校验失败（引导按单服务快照回滚） |
| `RK_IO_*` | `RK_IO_SNAPSHOT_WRITE_FAILED` / `RK_IO_CHECKSUM_MISMATCH` / `RK_IO_UNSUPPORTED_SCHEMA` | 快照写失败阻断写入；校验和不匹配拒绝回滚；高于当前版本 Schema 拒绝降级覆盖 |
| `RK_DIAG_*` | `RK_DIAG_DNS_IPV6_ONLY` / `RK_DIAG_DNS_FAILED` / `RK_DIAG_ROUTE_UNREACHABLE` | 路由诊断专属可恢复展示状态 |

### 9.2 JSON 交换与配置契约

- **时间与 ID**：所有 JSON 文件中的时间戳强制 UTC ISO-8601（`2026-12-23T05:30:00Z`），ID 带稳定前缀（`rt_`、`grp_`、`snap_`、`aud_`）。
- **`ExportBundle`（`schemaVersion: 1`）**：包含 `schemaVersion`、`exportedAt`、`appVersion`、`groups[]`、`routes[]`；严禁包含本机快照、审计日志或系统实时状态。
- **契约防回归测试**：`Tests/Fixtures/Contracts/` 保存 `config.v1.json`、`snapshot.v1.json`、`export.v1.json` 黄金契约样本，CI 每次运行强制校验向后兼容解码。

---

## 10. 开发环境

### 10.1 工具链要求

| 工具 | 最低 / 推荐版本 | 必需性 | 说明 |
| --- | --- | --- | --- |
| macOS | 14.0+（本机已验证 `26.2`） | 必需 | 目标与开发运行环境 |
| Xcode Command Line Tools / Swift | **Swift 6.0+**（本机已安装 **Swift 6.2**） | 必需 | 无需安装完整 Xcode.app 即可执行全部构建与测试 |
| Xcode.app | 16.0+ | 可选 | 需要 SwiftUI Canvas 预览或 Instruments 剖析时按需安装 |
| `swift-format` / `SwiftLint` | 最新稳定版 | 可选 | 存在时由 `scripts/check.sh` 自动调用，未安装不阻断核心门禁 |

### 10.2 常用根命令

```bash
# 1. 全量验证（编译 + 严格并发警告检查 + 模块边界 + 设计护栏 + 全量单元与集成测试）
./scripts/check.sh

# 2. 本地开发运行（Debug 构建并启动带标准窗口的临时 .app，避免裸二进制缺少菜单/焦点）
./scripts/dev-run.sh

# 2b. 安全 UI 调试模式（仅 #if DEBUG 生效：注入 Stub 适配器与预置漂移/孤儿/Fake-IP 场景，零权限不碰真机网络）
./scripts/dev-run.sh --stub

# 3. 打包可双击运行的本地 Release RouteKit.app（含 Info.plist、sips/iconutil 生成的 .icns 与 ad-hoc 签名）
./scripts/package-app.sh --release

# 4. 更新平台版本号（VERSION、导出 appVersion、Info.plist 与 DMG 文件名）
./scripts/bump-version.sh <semver>
```

### 10.3 本地 Mock 与零特权测试策略

- 所有自动化测试（`swift test` / `./scripts/check.sh`）均使用 `StubSystemReadAdapter`、`StubPrivilegeExecutor`、固定 `TestClock` 与临时目录 `FileLocalStore`，**全程零 sudo、零管理员弹窗、不触碰本机真实网络配置**。
- 开发 UI 边界态（外部漂移弹窗、跨服务部分失败、孤儿服务、代理 Fake-IP）时使用 `./scripts/dev-run.sh --stub`（通过环境变量 `ROUTEKIT_USE_STUB=1` 激活，窗口标题栏醒目挂 `[STUB 调试模式]` 徽章防混淆，且以 `#if DEBUG` 保证 Release 构建物理剔除该路径）。
- `Tests/Fixtures/CLI/` 存放真实 macOS 环境采集的命令行黄金输出（含空路由、多服务、带空格服务名、离线扩展坞、BSD 简写网段、VPN `utun`、畸形输出），确保解析器在 CI 容器和开发者离线环境下 100% 可复现验证。

---

## 11. 构建、打包与分发方案

| 场景 | 产物形态 | 签名与分发流程 |
| --- | --- | --- |
| **本地开发调试** | `.build/debug/RouteKit.app` | `./scripts/dev-run.sh` 自动包装最小 `.app` Bundle（赋予正常 macOS 窗口焦点与菜单栏能力），无签名弹窗负担。 |
| **个人自用 Release（V1.0 基线）** | `dist/RouteKit.app` 与 `dist/RouteKit-<ver>.dmg` | `./scripts/package-app.sh --release` 执行 `swift build -c release`、组装 `Contents/{MacOS,Resources,Info.plist}` 并默认执行 ad-hoc `codesign --force --deep --sign -`，再生成含 `RouteKit.app` 与「应用程序」快捷方式的安装 DMG。 |
| **开源公开公证 Release（环境变量按需启用）** | `dist/RouteKit-<ver>-universal.dmg` | 当环境变量 `DEVELOPER_ID_APP` 与 `NOTARY_PROFILE` 已配置时，脚本自动启用通用二进制（`--arch arm64 --arch x86_64`）→ Developer ID `codesign --options runtime --timestamp` → 生成安装 DMG → `xcrun notarytool submit --wait` → `stapler staple` → SHA-256；未配置证书时不阻塞 V1.0 交付，自动降级为 ad-hoc 签名的安装 DMG。 |

### `Info.plist` 关键项

- `CFBundleIdentifier`: `dev.routekit.app`
- `CFBundleShortVersionString` / `CFBundleVersion`: 由仓库根目录 `VERSION` 提供，发版时用 `./scripts/bump-version.sh` 同步
- `LSMinimumSystemVersion`: `14.0`
- `NSAppleEventsUsageDescription`: 明确说明“用于调用系统原生管理员授权对话框修改 macOS 永久静态路由配置”。
- `NSSupportsAutomaticTermination`: `false`（防止系统在存在未应用暂存变更时静默终止进程）。

### 本地数据升级与恢复 Runbook

- **版本升级**：应用启动读取 `config.json` 时若发现旧 `schemaVersion`，自动先复制原文件至 `backups/config.v<old>.<timestamp>.bak.json`，再顺序执行不可变迁移链并原子写回。
- **极端故障恢复**：即便 RouteKit 无法启动，用户仍可直接查看 `snapshots/` 下明文可读 JSON 快照中的 `beforeSystemRoutes`，通过终端单行 `sudo networksetup -setadditionalroutes` 手工恢复。

---

## 12. 测试策略

| 测试层级 | 测试 Target / 脚本 | 覆盖重点 | 是否 CI 必过门禁 |
| --- | --- | --- | --- |
| **领域单元测试** | `RouteKitDomainTests` | IPv4/CIDR 归零、子网掩码互转、重叠判定、同服务已启用防重、三态对账全矩阵（含 `orphaned_service` 与隐式纳管）、跨服务迁移拆分 | 是 |
| **解析器与防注入测试** | `RouteKitSystemTests` | 四类系统命令黄金样本、BSD 简写网段补全、Fail-Closed 畸形输出熔断、参数白名单与 Shell/AppleScript 注入 Fuzz 向量 | 是 |
| **存储与契约测试** | `RouteKitStorageTests` | 原子写入崩溃安全、文件权限 `0600`/`0700`、`config.json` 损坏隔离备份与快照恢复、`ConfigSnapshot` SHA-256 篡改检测、黄金版本 Schema 兼容解码、JSON 导出导入编解码 | 是 |
| **模块边界与设计护栏** | `scripts/check-boundaries.sh` + `scripts/check-design-guardrails.sh` | SwiftPM DAG 校验、禁用跨层 import、`RouteKitDomain` 零 IO 检查、UI 禁止裸色值与裸子进程调用 | 是 |
| **协调器全链路集成测试** | `RouteKitCoreTests` | 基于 Stub 的完整 Preflight 预检、外部漂移硬拦截（不触发提权）、跨双服务单次授权与部分失败隔离、离线服务读后校验通过、可逆回滚与回滚再撤销、菜单栏暂存冲突拦截 | 是 |
| **真机冒烟验收** | `docs/ops/smoke-test-checklist.md` | 真实双网卡（Wi-Fi + 扩展坞）新增/启停/批量改网关/退出留存、终端外部修改触发漂移、拔出扩展坞离线编辑、VPN/TUN Fake-IP 域名诊断、单服务回滚 | 发布前人工必验 |

所有 CI 必过门禁统一收敛在 `./scripts/check.sh`，GitHub Actions（`macos-26-intel` runner）直接调用 `./scripts/check.sh`，确保本地与 CI 零偏差。

---

## 13. 分阶段落地计划

### 总览

| 阶段 | 内容概要 | 参考工期 | 依赖 |
| --- | --- | --- | --- |
| **M0：工程骨架与技术验证** | 仓库初始化、五 Target `Package.swift`、`AGENTS.md`/`DESIGN.md`、`scripts/check.sh` 与 CI、5 项真机技术尖刺（`S1–S5`）并记录结论 | 0.5 天 | 无 |
| **M1：核心闭环** | 网络拓扑只读、永久路由解析展示、静态路由增删改（暂存 + 单条快捷）、Preflight-备份-提权-校验管线、只读内核路由表 | 1～1.5 天 | M0 |
| **M2：完整管理、对账与导入导出** | 三态对账（隐式纳管/漂移拦截/孤儿重绑）、同网段备用一键切换、纯本地即时落盘、批量改网关、跨服务单次授权、JSON 差异导入导出 | 1～1.5 天 | M1 |
| **M3：排障诊断与可选菜单栏** | IPv4/域名即时解析出口诊断（多 IP 切换 + Fake-IP 提示）、有界 ICMP 探测、可选菜单栏快捷入口与主窗口联动 | 1 天 | M1 |
| **M4：可逆回滚、可靠性加固与发布验收** | 单服务快照列表与可逆回滚、审计日志视图、关窗挽留、离线编辑与部分失败加固、Release `.app`/DMG 打包与真机冒烟验收 | 1 天 | M2、M3 |
| **后续（V2.0+）** | 临时路由、`SMAppService + XPC` 常驻特权服务、网卡热插拔自动监听、动态域名路由、VPN/TUN 冲突分析、IPv6 | 按需 | M4 |

---

### M0：工程骨架与技术验证

**M0 工程交付**：
- 初始化 Git 仓库、`.gitignore` 与 `LICENSE`（MIT），建立 5 Target `Package.swift`（Swift 6 模式 + `-warnings-as-errors`，`RouteKitApp` 物理不依赖 `RouteKitStorage`/`RouteKitSystem`）。
- 落地 `AGENTS.md`（写明文档权威顺序、模块边界铁律与 `./scripts/check.sh` 命令）、`DESIGN.md`（macOS 语义 Token 与状态组件规范）、`Strings.swift` 集中文案骨架、`#if DEBUG` `--stub` 入口及 `docs/agents/` 目录。
- 落地零外部 CLI 依赖的 `scripts/lib.sh`、`scripts/check.sh`、`scripts/check-boundaries.sh`、`scripts/check-design-guardrails.sh`、`scripts/dev-run.sh`、`scripts/package-app.sh`（含 `sips`/`iconutil` 生成 `.icns`）与 GitHub Actions workflow。
- 各 Target 空壳代码编译与冒烟测试全绿。

**M0 技术验证尖刺（`S1–S5`，结果记录至 `docs/adr/` 并沉淀真实输出至 `Tests/Fixtures/CLI/`）**：

| 编号 | 验证内容 | 通过标准 |
| --- | --- | --- |
| **S1** | `LC_ALL=C networksetup` 三条只读命令（服务顺序、网卡详情、永久附加路由）在真实双网卡、停用服务、空路由态及中文/含空格服务名下的输出采集与解析稳定性 | 采集全场景黄金样本入库；确认空路由固定文案与异常退出码，解析器对 100% 样本零误判且对畸形样本返回 `.parseFailure`。 |
| **S2** | 从 `RouteKit.app` 启动并执行 `/usr/bin/osascript -`（`stdin` 管道传脚本）单次授权顺序写入 2 个服务的 `networksetup -setadditionalroutes`（含无路由参数清空最后一条路由、特殊字符服务名、逐服务状态标记与取消码 `-128` 捕获）；如发现授权弹窗应用名显示存在明显瑕疵，再对比实测 `NSAppleScript` | 仅弹 1 次密码框完成 2 个服务写入与精确清空；取消准确返回 `.userCancelled`；单服务注入失败能被逐服务标记准确识别；实测结论与最终锁定方案沉淀至 `docs/adr/0004-...`。 |
| **S3** | `netstat -rn -f inet` 与 `route -n get` 在双网卡 + VPN/TUN 活跃态下的真实输出采集，重点验证 BSD 简写网段（如 `172.18`、`10.196.150`）与克隆主机路由解析 | 采集真实样本入库；简写网段还原为规范 CIDR 100% 准确，`route -n get` 可准确关联网卡接口与下一跳。 |
| **S4** | 无 `Xcode.app`、纯 Xcode CLT 环境下，使用 `scripts/package-app.sh`（含 `sips` + `iconutil` 生成 `.icns`）构建 SwiftUI `.app` Bundle 并运行验证 `NavigationSplitView`、SF Symbols、`MenuBarExtra` 与 `AppDelegate` 关窗拦截 | 双击或 `open RouteKit.app` 正常启动，应用图标正确显示、拥有标准菜单栏与焦点，关窗拦截弹窗与动态开关菜单栏均正常工作。 |
| **S5** | 断开外接有线扩展坞（离线态）执行 `networksetup -setadditionalroutes` 写入并重读校验，再插回扩展坞观察内核路由表自动加载行为 | 离线态写入后重读永久路由立即可见；插回扩展坞获得 IP 后内核路由表自动出现对应静态路由，证实“离线校验以系统永久配置为准”完全成立。 |

---

### M1：核心闭环（对应蓝图 §13 M1）

- **领域与系统层**：完成 `IPv4Address`/`CIDRBlock` 位运算与 `RouteValidator`；实现 `MacOSSystemReadAdapter`（拓扑 + 永久路由 + 内核路由表）与 `AppleScriptPrivilegeExecutor`；实现 `FileLocalStore` 基础原子读写与单服务 `ConfigSnapshot`；实现 `RouteApplyCoordinator` 基础 Preflight + 备份 + 提权 + 读后校验闭环。
- **桌面 UI 层**：完成主框架 `NavigationSplitView`（静态路由 / 系统路由表 / 网络接口 3 个主视图）、新增/编辑路由 Sheet（含单 IP/网段切换、网关自动预填）、顶部 `PendingChangeSet` 提示条与单条“保存并立即应用”动作、只读内核路由表搜索与来源筛选。
- **验收标准**：完全满足 `蓝图 §13 M1` 验收标准，且 `./scripts/check.sh` 全绿。

### M2：完整管理、对账与导入导出（对应蓝图 §13 M2）

- **领域与核心层**：补齐 `RouteReconciler` 完整三态对账矩阵（首次编辑/禁用隐式纳管、外部漂移差异详情、`orphaned_service` 识别与批量重绑）；实现同网段多网关备用与一键互斥切换、纯本地变更即时落盘、按服务批量替换网关、跨服务迁移拆分与单次授权多服务应用、JSON 导入导出编解码与差异预览。
- **桌面 UI 层**：完成外部漂移硬拦截对比弹窗、同网段冲突一键切换弹窗、批量替换网关弹窗、孤儿路由批量重绑引导、JSON 差异预览与缺失服务映射 Sheet、路由分组管理。
- **验收标准**：完全满足 `蓝图 §13 M2` 验收标准，协调器集成测试覆盖全部漂移、冲突与跨服务场景。

### M3：排障诊断与可选菜单栏（对应蓝图 §13 M3）

- **领域与系统层**：实现 `DNSResolver`（IPv4 列表提取、IPv6-only 识别、`198.18.0.0/15` Fake-IP 检测）、`RouteLookupParser`、`PingParser`（有界 3 包 / 4s 硬超时 / 可取消）及 `RouteDiagnosticService` 跨拓扑与托管路由反查。
- **桌面 UI 层**：完成“路由诊断”页面（IPv4/域名输入、多 IP 切换标签、Fake-IP 警示条、区分“路由命中禁 ping”与“不可达”）、设置页（默认关闭的菜单栏开关）与 `MenuBarExtra` 快捷面板（无暂存即时启停 / 有暂存拦截并唤起主窗口 / 快速查表）。
- **验收标准**：完全满足 `蓝图 §13 M3` 验收标准。

### M4：可逆回滚、可靠性加固与发布验收（对应蓝图 §13 M4）

- **领域与核心层**：完善单服务 `ConfigSnapshot` 历史查询、`SHA-256` 完整性校验、可逆回滚管线、滚动保留清理与 `AuditEntry` 审计查询；补齐跨服务部分失败隔离恢复、解析失败硬熔断注入测试。
- **桌面 UI 与发布**：完成历史快照时间轴与差异对比回滚 UI、审计日志查看页、`AppDelegate` 退出未应用变更三态挽留确认；完善 `scripts/package-app.sh` 通用二进制打包与 `docs/ops/smoke-test-checklist.md` 真机全量验收。
- **验收标准**：完全满足 `蓝图 §13 M4` 验收标准，真机冒烟清单全部通过，生成可分发的 Release `RouteKit.app`。

### 后续（V2.0+ 技术预留）

- **临时路由**：扩展 `PrivilegeExecutor` 增加内核临时路由操作，并复用 `RouteReconciler` 扩展 `ephemeral` 状态。
- **常驻特权辅助服务**：新增 `RouteKitHelper` Target + `XPCPrivilegeExecutor` 替换 `AppleScriptPrivilegeExecutor`。
- **网卡热插拔监听**：在 `RouteKitSystem` 中实现 `TopologyChangeSource`（接入 `SystemConfiguration` `SCDynamicStore` 通知流）。
- **动态域名路由 / VPN 冲突分析 / IPv6**：分别挂载至蓝图预留的 `origin = dynamic_dns`、`RouteConflictAnalyzer` 与 `addressFamily = ipv6` 扩展点。

---

## 14. 风险与应对

| 类别 | 风险 | 影响 | 应对措施 |
| --- | --- | --- | --- |
| **系统输出漂移** | macOS 大版本更新改变 `networksetup`/`netstat`/`route` 英文输出格式或本地化文案 | 解析器误判导致读取失败，甚至在全量写入时误清空永久路由 | 1. 强制注入 `LC_ALL=C` / `LANG=C`；2. 解析器严格 **Fail-Closed**（未精确匹配空态文案绝不返回空列表，解析异常硬中止写入）；3. M0 尖刺 `S1`/`S3` 采集真实黄金样本持续回归。 |
| **BSD 简写网段解析** | `netstat -rn -f inet` 输出省略尾段 `.0`（如 `172.18`、`10.196.150`）或主机构造路由 | 内核态对账漏匹配，已生效路由误显示为未生效 | M0 `S3` 专项覆盖 BSD 简写与斜杠掩码格式，在 `NetstatParser` 按 `inet_network` 语义还原规范 `CIDRBlock` 并做全覆盖参数化单测。 |
| **命令注入与特殊服务名** | 用户在系统设置中创建含空格、单引号、中文或符号的网络服务名 | 拼接特权命令时语法错误或触发命令注入风险 | 服务名强制命中实时读取的真实服务白名单；IP/掩码由 `UInt32` 数值重组；实现双层严格转义并用 Fuzz 向量单测验证（`S2`）。 |
| **AppleScript 自动化权限与 TCC** | macOS 首次调用 `osascript` 可能触发额外自动化权限提示或用户取消授权 | 写入中途报错或给用户造成困惑 | `Info.plist` 配置清晰 `NSAppleEventsUsageDescription`；准确识别取消码 `-128` 零副作用回退；如 `S2` 验证发现体验瑕疵，评估 `NSAppleScript` 进程内调用替代子进程 `osascript`。 |
| **跨服务部分失败** | 单次授权顺序写入 2 个以上服务时第 2 个服务执行异常 | 两服务状态不一致 | 严格执行 `ADR-0002`：所有服务预检与快照备份全部前置在授权之前；每个服务独立读后校验与状态隔离，失败服务留在暂存区且附带单服务快照回滚。 |
| **无 Xcode.app 打包兼容性** | 纯 SwiftPM + CLT 组装 `.app` Bundle 缺少某些 Xcode 自动注入字段（如图标/激活策略） | 应用无法获焦、菜单栏异常或窗口关闭行为异常 | 列入 M0 尖刺 `S4` 最早实机验证，固化可重复执行的 `scripts/package-app.sh` 与 `Info.plist.template`。 |
| **Gatekeeper 与分发门槛** | 非 App Store 开源分发的未公证 `.app` 在他人 macOS 上被 Gatekeeper 拦截 | 外部用户首次打开受阻 | 个人使用采用本地源码构建或 ad-hoc 签名；正式开源 Release 通过 Developer ID + `notarytool` 公证流程发布，README 同时提供开源自编译步骤。 |
| **开源协议合规** | 未来引入第三方库时误入 GPL / AGPL 强传染协议 | 限制项目以 MIT 协议自由分发 | V1 严格执行**零第三方运行时依赖**（零传递协议风险）；仓库锁定 **MIT** 协议；若未来引入任何 SwiftPM 依赖，必须在 PR 中完成 SPDX 许可证审查，明确禁止 GPL/AGPL 依赖进入应用二进制。 |

---

## 15. 开发规范

1. **分支与提交规范**：主分支 `main` 保持随时可构建通过；特性/阶段开发使用 `feat/m1-...`、`fix/...`、`spike/s1-...` 分支；提交信息严格遵循 **Conventional Commits**（`feat:`、`fix:`、`refactor:`、`test:`、`docs:`、`chore:`）。
2. **版本标签与变更记录**：按 SemVer（`v0.1.0` 对应 M1 里程碑，`v1.0.0` 对应 M4 正式发布）打 Tag 并维护 `CHANGELOG.md`。
3. **单一验证入口纪律**：所有 PR、里程碑合并与本地自测必须通过 `./scripts/check.sh`；任何新增检查规则均加进 `scripts/check.sh`，禁止把必须项留在口头约定里。
4. **Swift 6 并发与安全编码红线**：
   - 全工程保持 Swift 6 严格并发零警告；禁止滥用 `@unchecked Sendable`（确需使用时必须附带线程安全不变量注释）。
   - 解析器严禁吞错降级为空列表；所有系统写入路径必须经过 `RouteApplyCoordinator`，禁止绕过 Preflight 与快照机制直接调用 `PrivilegeExecutor`。
5. **不可变 Schema 迁移纪律**：已发布的本地 JSON Schema 结构体与迁移器禁止原地修改，只允许追加新版本号迁移器并补充向后兼容黄金测试样本。
6. **密钥与隐私卫生**：仓库严禁提交签名证书（`.p12`）、私钥或个人真实公司内网完整拓扑配置（黄金样本中的敏感内网 IP/域名需脱敏）；日志严禁打印管理员口令或未脱敏敏感字段。
7. **蓝图优先同步规则**：任何改动若影响产品语义、状态机、模块边界或验收标准，必须先同步更新 `blueprint.md`（及对应 `GLOSSARY.md` / `docs/adr/`），再更新 `dev-landing.md`，最后改代码。

---

## 附录 A：蓝图概念与代码对照

| 蓝图概念（见 `blueprint.md` / `GLOSSARY.md`） | 本地存储 / 外部格式 | 核心领域与系统模块 | 桌面 UI 目录 |
| --- | --- | --- | --- |
| **Network Service / InterfaceSnapshot**（蓝图 §4） | 运行时内存态（权威来自 macOS） | `RouteKitDomain/Models/NetworkService.swift` · `RouteKitSystem/.../NetworkSetupParser.swift` · `RouteKitCore/Public/TopologyService.swift` | `RouteKitApp/Features/NetworkInterfaces/` |
| **Managed Route / RouteSpec**（蓝图 §5） | `config.json`（`routes[]`） | `RouteKitDomain/Models/ManagedRoute.swift` · `RouteKitDomain/Validation/RouteValidator.swift` · `RouteKitCore/Public/ManagedRouteService.swift` | `RouteKitApp/Features/StaticRoutes/` |
| **Route Group**（蓝图 §2、§5） | `config.json`（`groups[]`） | `RouteKitDomain/Models/RouteGroup.swift` · `RouteKitStorage/Public/FileLocalStore.swift` | `RouteKitApp/Features/StaticRoutes/` |
| **System-Discovered Route / Orphaned Route**（蓝图 §6） | 未纳管不落盘；缺失服务留存于 `config.json` | `RouteKitDomain/Reconciliation/RouteReconciler.swift` · `RouteKitCore/Public/ManagedRouteService.swift` | `RouteKitApp/Features/StaticRoutes/` |
| **Local-Only Mutation**（蓝图 §5、§6） | 即时原子写入 `config.json` | `RouteKitCore/Public/ManagedRouteService.swift` · `RouteKitStorage/Internal/AtomicFileWriter.swift` | `RouteKitApp/Features/StaticRoutes/` |
| **Pending Change Set / External Drift**（蓝图 §6） | 会话内存态（不落盘） | `RouteKitDomain/Staging/PendingChangeSet.swift` · `RouteKitCore/Internal/PreflightChecker.swift` · `RouteKitCore/Public/RouteApplyCoordinator.swift` | `RouteKitApp/Features/PendingChanges/` · `RouteKitApp/App/AppDelegate.swift` |
| **Config Snapshot / 可逆回滚**（蓝图 §6、§9） | `snapshots/*.json`（不可变 + SHA-256） | `RouteKitDomain/Models/ConfigSnapshot.swift` · `RouteKitStorage/Internal/SnapshotStore.swift` · `RouteKitCore/Internal/RollbackPlanner.swift` | `RouteKitApp/Features/Snapshots/` |
| **Audit Entry**（蓝图 §9、§11） | `audit.jsonl`（追加写） | `RouteKitDomain/Models/AuditEntry.swift` · `RouteKitStorage/Internal/AuditLogStore.swift` | `RouteKitApp/Features/Snapshots/` |
| **Kernel Routing Table / RouteOrigin**（蓝图 §7） | 运行时内存态（只读） | `RouteKitDomain/Models/KernelRouteEntry.swift` · `RouteKitSystem/.../NetstatParser.swift` · `RouteKitCore/Public/KernelRouteService.swift` | `RouteKitApp/Features/KernelRoutes/` |
| **Route Diagnostics / Fake-IP / ICMP 探测**（蓝图 §8） | 运行时内存态（零权限） | `RouteKitSystem/Internal/DNSResolver.swift` · `RouteKitSystem/.../RouteLookupParser.swift` · `PingParser.swift` · `RouteKitCore/Public/RouteDiagnosticService.swift` | `RouteKitApp/Features/Diagnostics/` |
| **ExportBundle（JSON 导入导出）**（蓝图 §5、§9） | 外部 `.json` 文件（`schemaVersion: 1`） | `RouteKitStorage/Internal/ExportCodec.swift` · `RouteKitCore/Internal/ImportExportCoordinator.swift` | `RouteKitApp/Features/ImportExport/` |
| **可选菜单栏快捷入口**（蓝图 §2、§6） | `config.json`（`preferences.showMenuBarItem`） | `RouteKitCore/Public/RouteApplyCoordinator.swift`（`applySingleImmediate`） | `RouteKitApp/Features/MenuBar/` · `RouteKitApp/Features/Settings/` |
| **特权执行边界（`PrivilegeExecutor`）**（蓝图 §6、附录 B） | 无持久化 | `RouteKitDomain/Ports/PrivilegeExecutor.swift` · `RouteKitSystem/Public/AppleScriptPrivilegeExecutor.swift` · `ShellEscaping.swift` | 不允许直接访问 |
