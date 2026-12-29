# RouteKit 产品与架构蓝图

> 面向 macOS 的轻量原生静态路由管理工具：覆盖网络拓扑发现、永久静态路由管理、三态安全对账与写入、系统路由表只读观测、IP/域名出口诊断五大核心域。

- **文档版本**：Blueprint V1.1
- **编制日期**：2026-12-23（基于三轮压力追问与领域建模定型：V1 聚焦永久静态路由、临时路由后置 V2；确立会话内存态待应用变更集、纯本地变更零权限、同网段多网关备用、写前统一预检、离线校验判据、单服务可逆回滚及域名即时诊断与 Fake-IP 识别）
- **前序与配套文档**：[需求.md](./需求.md) · [GLOSSARY.md](./GLOSSARY.md) · [ADR-0001](./docs/adr/0001-system-config-as-authority.md) · [ADR-0002](./docs/adr/0002-staging-changeset-and-full-overwrite-guard.md) · [ADR-0003](./docs/adr/0003-on-demand-privilege-without-helper-daemon.md)
- **文档状态**：已定型

---

## 0. 一句话

**RouteKit 是一款面向 macOS 双网卡、扩展坞与多网络环境用户的轻量级原生静态路由管理工具：它以 macOS 系统原生网络配置为永久静态路由的唯一权威来源，将网络拓扑发现、永久静态路由管理、三态对账与全量安全写入、内核路由表只读观测及 IP/域名出口诊断五个核心模块串联为本地闭环，在不安装常驻特权服务、不接管网络协议栈的前提下，提供可视化的静态路由编排、防误覆盖保障与秒级排障能力。**

---

## 1. 设计思路

### 核心职责拆分

macOS 静态路由管理中存在两组根本张力，本蓝图以清晰边界将其显式拆开：

| 架构张力 | 侧 A：系统权威态 / 零权限路径 | 侧 B：用户管理态 / 特权变更路径 | 拆分意义 |
| --- | --- | --- | --- |
| **权威真相 vs 管理意图** | macOS 系统网络配置持有已启用 **Persistent Static Route（永久静态路由）** 的唯一权威真相；内核路由表持有当前真实转发态。 | 本地应用配置持有名称、分组、备注、禁用规则与不可变回滚快照；纯本地变更即时落盘、零权限。 | 应用退出甚至卸载后，已配置的永久路由仍由 macOS 原生维持；纯元数据调整不打扰用户，外部对系统路由的变更可被准确感知而不被静默覆盖。 |
| **高频观测 vs 风险全量写入** | 读取网卡拓扑、永久路由、系统路由表与 IP/域名诊断均只读、零权限、可高频触发。 | 永久路由写入受 macOS“按网络服务全量覆盖”语义约束，所有系统级变更收敛至 **Pending Change Set（待应用变更集）** 统一提权执行。 | 平时查看、排障与改备注永不弹窗；真正改动系统的变更收口至唯一受控管线，强制“统一预检重读 → 漂移硬拦截 → 单服务快照备份 → 单次提权写入 → 读后校验”。 |

### 设计原则

1. **系统为本（System-as-Authority）**：macOS 原生网络配置是永久静态路由的唯一权威源（见 [ADR-0001](./docs/adr/0001-system-config-as-authority.md)）；应用退出或卸载不影响已生效路由。
2. **概念极简（Concept Minimalism）**：全项目严格遵循 [GLOSSARY.md](./GLOSSARY.md) 中的最小核心术语集，禁止为辅助视图或输入糖引入冗余抽象。
3. **读写隔离与最小权限（Least Privilege）**：只读观测、诊断与 **Local-Only Mutation（纯本地变更）** 永不申请管理员权限；系统写入按需触发单次系统原生提权，不存储密码、不修改系统提权配置、V1 不安装常驻特权后台服务（见 [ADR-0003](./docs/adr/0003-on-demand-privilege-without-helper-daemon.md)）。
4. **写前统一预检与全量保护（Preflight-Backup-Verify）**：针对永久路由按网络服务全量覆盖的风险，必须在唤起管理员授权前完成全部受影响服务的写前重读、外部漂移硬拦截与单服务快照落盘，并在写后核对系统权威配置（见 [ADR-0002](./docs/adr/0002-staging-changeset-and-full-overwrite-guard.md)）。
5. **强类型契约与边界防御（Typed Contracts）**：所有目标网段、掩码/CIDR、静态网关与网络服务名均强类型化建模并在跨系统边界前做白名单校验与参数隔离，杜绝非法网段写入与命令注入。
6. **默认安全（Safe-by-Default）**：**Kernel Routing Table（内核路由表）** 始终只读，杜绝误删默认路由、直连路由或 VPN/TUN 自动路由；所有系统写入与回滚均留痕且可逆。

---

## 2. 核心概念与模块

```mermaid
flowchart LR
    NT["网络拓扑域<br/>NetworkService / InterfaceSnapshot"]
    SR["静态路由管理域<br/>ManagedRoute / RouteSpec / RouteGroup"]
    RA["状态对齐与安全写入域<br/>PendingChangeSet / ExternalDrift / ConfigSnapshot"]
    KT["系统路由表观测域<br/>KernelRouteEntry / RouteOrigin"]
    RD["路由诊断域<br/>RouteLookupResult / ConnectivityProbe"]

    NT -->|"提供可选服务与默认网关预填"| SR
    NT -->|"提供接口到服务名反查"| KT
    NT -->|"反查出口服务与本机接口 IP"| RD
    SR -->|"提交系统级变更进入待应用变更集"| RA
    RA -->|"输出三态对账结果、漂移状态与审计"| SR
    KT -->|"提供内核实时生效态（active / inactive）"| RA
    KT -->|"提供全表上下文与来源标识"| RD
    SR -->|"反查命中的托管路由信息"| RD
```

| 模块 | 负责什么 | 关键对象 |
| --- | --- | --- |
| **网络拓扑域（Network Topology）** | 发现并建模本机 **Network Service（网络服务）**、底层 **Network Interface（网络接口）**、连接态、IP/网关及默认出口判定 | `NetworkService`、`InterfaceSnapshot` |
| **静态路由管理域（Static Route Management）** | 管理 **Managed Route（托管路由）** 的意图、规范化与冲突校验、纯本地元数据、按服务批量改网关及 JSON 导入导出 | `ManagedRoute`、`RouteSpec`、`RouteGroup`、`ValidationIssue` |
| **状态对齐与安全写入域（Reconciliation & Apply）** | 执行三态对账、维护会话内存态 **Pending Change Set（待应用变更集）**、执行写前预检、外部漂移拦截、单服务快照备份、提权写入、读后校验与可逆回滚 | `ReconciledRoute`、`PendingChangeSet`、`ConfigSnapshot`、`AuditEntry` |
| **系统路由表观测域（Kernel Routing Table）** | 只读采集内核实时路由表，解析标志位与来源分类，支持搜索过滤与交叉标记 | `KernelRouteEntry`、`RouteOrigin` |
| **路由诊断域（Route Diagnostics）** | 对指定 IPv4 或即时解析后的域名查表定位真实出口服务/接口、下一跳与代理 Fake-IP 提示，按需执行有界连通性探测 | `RouteLookupResult`、`DNSResolutionResult`、`ConnectivityProbe` |

> **复用而非新增概念的明确约定**：
> - **单 IP 路由**不是独立实体，仅是 `RouteSpec` 的输入糖，内部统一规范化为 `/32`（掩码 `255.255.255.255`）。
> - **Route Group（路由分组）** 是 `ManagedRoute` 的轻量归类属性与视图索引，不是网络下发粒度（系统下发始终以 `NetworkService` 为单元）。
> - **菜单栏快捷入口**是默认关闭的可选非特权 UI 入口，复用主状态与诊断能力，不维护第二套状态。
> - **JSON 导入 / 导出**复用 `ManagedRoute` 契约、服务重映射与标准校验/暂存管线，绝不旁路直接写入系统。

---

## 3. 总体架构

```mermaid
flowchart TB
    subgraph UI["交互入口层（消费者）"]
        MainWindow["桌面主窗口（默认唯一入口）<br/>静态路由 / 待应用变更栏 / 系统路由表 / 网络接口 / 路由诊断"]
        MenuBar["可选菜单栏快捷入口（默认关闭）<br/>无暂存时单条即时启停 / 快速诊断"]
    end

    subgraph Core["核心领域服务层（本地单进程）"]
        TopoSvc["网络拓扑服务"]
        RouteSvc["静态路由管理服务<br/>校验 / 纯本地落盘 / 批量改网关 / 导入导出"]
        ReconcileSvc["三态对账与写入协调器<br/>待应用变更集 / 写前预检 / 漂移拦截 / 单服务快照与回滚"]
        KernelSvc["系统路由表观测服务"]
        DiagSvc["路由诊断服务<br/>IPv4 与域名即时解析 / Fake-IP 识别"]
    end

    subgraph Boundary["系统适配与特权边界层"]
        ReadAdapter["只读系统适配器（零权限）<br/>服务发现 / 附加路由读取 / 内核路由读取 / DNS 解析 / 查表 / 探测"]
        PrivExec["特权写入执行器（按需单次授权）<br/>白名单参数校验 / 系统原生提权"]
    end

    subgraph Infra["持久化与操作系统层"]
        LocalStore["本地用户数据存储<br/>元数据配置 / 单服务不可变快照 / 审计日志"]
        MacConfig["macOS 系统网络配置<br/>（永久路由权威源）"]
        MacKernel["macOS 内核路由表<br/>（实时生效态）"]
    end

    MainWindow --> TopoSvc
    MainWindow --> RouteSvc
    MainWindow --> ReconcileSvc
    MainWindow --> KernelSvc
    MainWindow --> DiagSvc
    MenuBar --> RouteSvc
    MenuBar --> ReconcileSvc
    MenuBar --> DiagSvc

    TopoSvc --> ReadAdapter
    KernelSvc --> ReadAdapter
    DiagSvc --> ReadAdapter
    RouteSvc --> ReconcileSvc
    RouteSvc --> LocalStore
    ReconcileSvc --> ReadAdapter
    ReconcileSvc --> PrivExec
    ReconcileSvc --> LocalStore

    ReadAdapter --> MacConfig
    ReadAdapter --> MacKernel
    PrivExec --> MacConfig
```

### 端到端主链路

**链路 A：只读观测、纯本地变更与出口诊断（零权限）**

```text
用户打开应用 / 点击刷新 / 编辑纯本地元数据 / 输入诊断 IP 或域名
  -> 纯本地变更（名称/分组/备注/已禁用路由编辑）直接原子落盘本地配置，不进待应用变更集
  -> 只读采集并行调用 只读系统适配器（零权限）拉取服务列表、系统永久路由、内核路由表
  -> 与本地元数据执行三态对账（隐式展示 System-Discovered Route，不污染本地存储）
  -> 诊断输入域名时先做一次性系统 DNS 解析获取 IPv4 列表并识别 Fake-IP，再查内核实际出口
```

**链路 B：系统级路由变更（暂存 → 写前统一预检 → 单次提权 → 读后校验）**

```text
用户新增/编辑/启停/删除已启用路由或批量改网关（可跨多个 NetworkService）
  -> 静态路由管理服务执行规范化、同服务已启用集防重与网段重叠提示
  -> 变更进入会话内存态 PendingChangeSet（单条新增弹窗另提供“保存并立即应用”快捷动作）
  -> 用户点击“应用变更”：
       1. 获取涉及的全部 NetworkService 写互斥锁
       2. 【零权限 Preflight 预检】对所有受影响服务并行重读最新系统永久路由
          - 任一服务读取/解析失败 -> 硬中止（不弹授权）
          - 任一服务与界面基线存在 External Drift -> 硬中止并展示差异（不弹授权）
       3. 对所有受影响服务分别生成并原子落盘写前不可变 ConfigSnapshot
       4. 唤起 1 次系统原生管理员授权，按服务顺序执行全量写入
       5. 每个服务独立执行读后校验（以系统永久配置与目标集合一致为唯一成功判据）
          - 成功服务提交对应本地元数据、记录审计并从 PendingChangeSet 移除
          - 失败服务保留在 PendingChangeSet，展示精确错误与单服务一键回滚入口
       6. 刷新内核路由表更新展示态（active / configured_inactive）
```

### 部署单元

| 单元 | 说明 |
| --- | --- |
| **桌面主应用** | 单进程本地原生 macOS 桌面应用（非 App Sandbox 形态），默认标准独立窗口（关闭即退出、零后台常驻）；可选菜单栏快捷入口默认关闭，开启后仅驻留轻量非特权 UI。无远端服务、无数据库。 |
| **本地用户数据目录** | 位于当前 macOS 登录用户的应用支持目录，仅当前用户可读写；持久化本地元数据、单服务不可变快照与审计日志。 |
| **系统按需提权边界** | 仅在用户显式应用系统级变更或回滚时临时唤起系统原生管理员授权执行单次受控写入，完成后立即退出，不常驻特权进程。 |

---

## 4. 网络拓扑域

### 实体与状态语义

| 实体 | 语义与关键属性 |
| --- | --- |
| `NetworkService` | macOS 网络配置中的服务单元（如 `Wi-Fi`、`DL-DOCK`），是 **Persistent Static Route（永久静态路由）** 的唯一归属对象。关键属性：`serviceName`、`hardwarePort`、`deviceName`（如 `en0`/`en12`）、`serviceOrder`、`isEnabledInSystem`、`interfaceSnapshot`、`persistentRouteCount`。 |
| `InterfaceSnapshot` | 该服务对应 **Network Interface（网络接口）** 的实时运行态：`linkStatus`（`connected` / `disconnected` / `unavailable`）、`ipv4Address`、`subnetMask`、`routerGateway`、`isDefaultEgress`（结合内核主 `default` 路由判定）。 |

### 业务规则与边界行为

- **默认出口判定**：结合内核实时路由表中主 `default` 路由的出口接口与下一跳综合判定，不单纯依赖服务排序。
- **网关默认预填**：新增路由选择 `NetworkService` 时，若存在当前 `routerGateway`，自动预填到表单中供用户确认或改写（落盘后均为显式静态 IP，不后台静默跟随变化）。
- **离线服务兼容**：外接扩展坞拔出导致 `linkStatus = disconnected` 时，只要 macOS 仍保留该 `NetworkService`，依然正常展示并允许编辑其永久路由（状态显示为 `configured_inactive`）。
- **服务删除或重命名兼容**：若本地托管路由指向的 `serviceName` 已在 macOS 系统中消失，对账自动标记为 **Orphaned Route（服务缺失路由，`orphaned_service`）**，保留本地元数据且禁止直接启用，提供“批量重新绑定到现有网络服务”或“删除记录”。

### 扩展点

- **拓扑变更通知源（`TopologyChangeSource`）**：V1 为按需与事件触发刷新；V2 可接入 macOS 系统网络配置变更事件流实现网卡插拔自动刷新。

---

## 5. 静态路由管理域

### 实体身份与生命周期

V1 写入域严格聚焦 **Persistent Static Route（永久静态路由）**；每条 **Managed Route（托管路由）** 拥有独立稳定的唯一 `id`，网关始终为显式静态 IPv4。

```text
草稿（表单编辑）
  -> 本地校验（格式 / 主机位归零 / 同服务已启用集防重 / 网段重叠提示）
  -> 分类流转：
       ├─ Local-Only Mutation（纯本地变更：改名称/分组/备注、编辑或删除已禁用路由）
       │    -> 即时原子落盘，零权限，不进入待应用变更集
       └─ System-Affecting Mutation（系统级变更：新增并启用、启停、修改已启用路由的网段/网关/服务、删除已启用路由）
            -> 进入会话内存态 PendingChangeSet（可随时放弃或统一“应用变更”）
  -> 对账展示态：
       ├─ active（已启用，系统已配置且内核命中）
       ├─ configured_inactive（已启用，系统已配置但接口离线未入内核）
       ├─ disabled（已禁用，仅保留在本地配置）
       ├─ unmanaged_discovered（系统已有路由，默认只读展示，首次编辑/禁用时自动隐式纳管）
       ├─ drifted（外部漂移，本地期望与系统权威态不一致）
       └─ orphaned_service（服务缺失，需重绑现有服务或删除）
```

### 核心数据契约

```json
{
  "id": "rt_01JXYZ...",
  "name": "华电e行",
  "spec": {
    "addressFamily": "ipv4",
    "targetMode": "cidr",
    "network": "172.18.0.0",
    "prefixLength": 16,
    "subnetMask": "255.255.0.0",
    "gateway": "10.196.150.254",
    "serviceName": "DL-DOCK"
  },
  "desiredEnabled": true,
  "groupId": "grp_corp_intranet",
  "note": "华电e行内部业务服务",
  "origin": "user_created",
  "updatedAt": "2026-12-23T05:30:00Z"
}
```

### 规范化与校验契约

| 规则项 | 级别 | 语义要求 |
| --- | --- | --- |
| **单 IP 归一化** | 自动转换 | 选择“单个 IP”或输入无掩码合法 IPv4（如 `10.100.20.15`）时，自动规范化为 `/32` 与掩码 `255.255.255.255`。 |
| **CIDR ↔ 掩码互转与主机位归零** | `error` / 一键修正 | 校验前缀 `0..32` 与连续掩码；若存在非零主机位（如 `172.18.1.5/16`），提示并一键归零为 `172.18.0.0/16`，禁止未归零网段进入系统。 |
| **禁止覆盖默认路由** | `error` | 拒绝 `0.0.0.0/0` 作为普通静态路由写入，防止破坏系统默认出口。 |
| **静态网关与服务校验** | `error` | 网关须为合法单播 IPv4（禁止 `0.0.0.0` 与广播地址）；启用前绑定的 `NetworkService` 必须在本机存在。 |
| **同服务已启用集防重（支持多网关备用）** | `error` / 互斥切换 | 同一 `NetworkService` 下允许本地存在多条相同 `(network, prefixLength)` 的备用规则（如不同网关），但**已启用集合内严格唯一**。若尝试启用规则 B 时同服务已有已启用规则 A 命中相同网段，弹窗显式提示并提供“取消”或“禁用 A 并启用 B”一键互斥切换确认。 |
| **网段重叠提示** | `warning` | 检测与其他已启用路由的包含/被包含关系，显式说明最长前缀匹配优先级，允许用户确认后继续。 |

### 批量能力、跨服务迁移与 JSON 导入导出

- **按服务批量替换网关**：针对换工位/换子网场景，支持按 `NetworkService` 筛选将原网关（如 `10.196.150.254`）批量替换为新网关，所有涉及已启用路由的变更自动合并进 `PendingChangeSet` 一次提权生效。
- **跨服务迁移编辑**：若用户将一条已启用路由的 `serviceName` 从服务 A 改为服务 B，自动拆分为“服务 A 移除 + 服务 B 新增”两条服务级变更进入同一 `PendingChangeSet`；若同表单同时改了元数据与系统字段，表单取消或放弃暂存时整体原子回退。
- **JSON 导入导出**：导出含 `schemaVersion`、路由与分组定义（不含本机实时态）。导入必须经过**差异预览窗口**：若引用服务在本机不存在，强制要求映射为本机已有服务或跳过；确认导入的路由默认以 `disabled` 落入本地，或由用户显式勾选加入 `PendingChangeSet` 后统一走安全写入管线，绝不静默直写系统。

### 扩展点

- `addressFamily` 预留 `ipv6`；`persistence` 与 `origin` 预留 `ephemeral`（V2 临时路由）与 `dynamic_dns`（V2 动态域名路由）。

---

## 6. 状态对齐与安全写入域

### 三态权威模型

| 状态层 | 权威归属 | 存储介质 | 生命周期 |
| --- | --- | --- | --- |
| **系统永久配置态** | 已启用永久路由的**唯一权威源** | macOS 系统网络配置 | 持久保存，退出/卸载/重启均保留 |
| **内核实时路由态** | 实时转发与接口在线生效态的**运行真相** | macOS 内核路由表 | 实时变化，随接口通断与 VPN/TUN 动态变更 |
| **本地元数据态** | 名称、备注、分组、已禁用规则、快照与审计 | 本地用户数据目录 | 持久化保存，不直接决定系统转发 |

### 三态对账规则（Reconciliation）

对账以 `serviceName` + `(network, prefixLength)` 匹配系统永久配置与本地托管路由（同服务同网段仅至多一条已启用记录与系统态匹配）：

| 本地意图态 | 系统服务存在性 | 系统永久配置态 | 内核实时态 | 对账输出状态 | 行为语义 |
| --- | --- | --- | --- | --- | --- |
| 期望启用 | 存在 | 存在且网关一致 | 命中 | `active` | 正常展示“已生效” |
| 期望启用 | 存在 | 存在且网关一致 | 未命中 | `configured_inactive` | 提示“已持久化，等待接口连接” |
| 期望禁用 | 存在 | 不存在（或已被另一条同网段启用项占用） | 任意 | `disabled` | 正常展示“已禁用”（仅存本地） |
| 无本地记录 | 存在 | 存在（外部配置） | 存在或离线 | `unmanaged_discovered` | 只读展示为“系统已有路由”，不写本地文件；用户首次编辑或禁用时自动隐式纳管 |
| 期望启用 | 存在 | 不存在 或 网关不一致 | 任意 | `drifted` | 标黄告警，提供“以系统为准同步”或“重新加入待应用变更集” |
| 期望禁用（且无同网段启用项） | 存在 | 存在（外部添加） | 任意 | `drifted` | 标黄告警，避免静默删掉外部新增路由 |
| 任意 | **不存在** | 不适用 | 不适用 | `orphaned_service` | 保留记录、禁止直接启用，提供批量重绑服务或删除 |

### Pending Change Set 生命周期与协作语义

- **纯会话内存态**：`PendingChangeSet` 仅存在于当前进程内存，不跨重启持久化；关闭最后窗口或退出应用时若存在未应用变更，弹窗询问“应用并退出 / 放弃变更并退出 / 取消”，确保每次冷启动均与系统权威态干净对齐。
- **纯本地变更旁路**：仅当操作改变至少一个 `NetworkService` 的已启用永久路由集合时才进入 `PendingChangeSet`；纯元数据与已禁用路由编辑即时落盘。
- **单条快捷应用与菜单栏协作**：新增/编辑表单可提供“保存并立即应用”快捷动作；可选菜单栏快捷入口在当前无未应用变更时直接触发单条即时应用，若主窗口已存在 `PendingChangeSet` 则拦截并引导回主窗口统一处理。

### 安全写入状态机（Preflight + Per-Service Apply + Reversible Rollback）

点击“应用变更”时按以下严格顺序执行：

1. **加锁**：锁定本次涉及的全部 `NetworkService`，拒绝并发写请求。
2. **零权限统一预检（Preflight，在授权弹窗之前）**：
   - 绕过内存缓存，重新读取本次涉及的**每一个** `NetworkService` 的最新系统永久路由。
   - 若任一服务读取或解析失败 → **硬中止**（严禁把解析失败视为空列表），不弹管理员授权框。
   - 若任一服务的最新系统态与界面基线快照存在**任何差异（External Drift）** → **硬中止**并弹窗展示精确差异，由用户显式确认刷新或以最新系统态重算后再试，不做静默三方合并。
3. **写前单服务不可变备份**：在唤起授权前，为每个受影响服务分别生成并原子落盘写前 `ConfigSnapshot`（单服务作用域）；任一备份落盘失败即中止。
4. **单次管理员授权按服务顺序写入**：通过 `PrivilegeExecutor` 校验全部服务名命中真实服务白名单、全部网络/掩码/网关均为强类型数值重组字符串，在**单次**系统授权内按服务顺序执行全量覆盖（集合为空时执行清空语义）。
5. **按服务独立读后校验（Read-After-Write Verify）**：
   - 对每个服务再次读取 macOS 系统永久配置，**以系统永久配置与目标集合完全一致作为写入成功的唯一判据**（离线接口路由未进入内核仅决定展示态为 `configured_inactive`，不判写入失败）。
   - 同时刷新内核路由表更新界面实时生效态。
6. **提交与部分失败隔离**：
   - 用户取消授权 → 零副作用退出，记录 `cancelled` 审计项，保留 `PendingChangeSet`。
   - 跨多服务执行出现部分失败 → 已成功服务提交本地元数据、写 `succeeded` 审计并从 `PendingChangeSet` 移除；失败服务保留在 `PendingChangeSet` 并展示精确错误与单服务一键回滚入口。
7. **单服务可逆回滚（Reversible Rollback）**：
   - 选择任意历史 `ConfigSnapshot` 执行回滚时，仅作用于该快照对应的单个 `NetworkService`。
   - 回滚本身同样走完整安全写入管线（写前重读 → 先为当前态再存一份新快照 → 提权写入 → 读后校验），使任意回滚操作自身也可撤销。

### 扩展点

- **特权执行器抽象（`PrivilegeExecutor`）**：V1 仅暴露受控永久路由写入契约（按需单次系统授权）；V2 演进为常驻特权辅助服务或新增临时路由写入时仅扩展实现层，上层对账与预检状态机零改动。

---

## 7. 系统路由表观测域

### 只读边界与数据契约

展示内核当前真实的 IPv4 转发表，**始终严格只读**，杜绝误删 `default`、直连、环回或 VPN/TUN 路由。

```json
{
  "destination": "172.18.0.0/16",
  "gateway": "10.196.150.254",
  "interfaceName": "en12",
  "serviceName": "DL-DOCK",
  "flags": ["U", "G", "S"],
  "origin": "static_managed",
  "matchedManagedRouteId": "rt_01JXYZ..."
}
```

### 来源分类规则（`RouteOrigin`）

| 来源枚举 | 判定优先级与规则 | 界面说明 |
| --- | --- | --- |
| `static_managed` | 匹配静态路由管理域中的已启用托管路由或系统已有永久路由 | 静态路由（支持一键定位） |
| `system_default` | 目标为 `default` 且为内核主默认出口 | 系统默认出口 |
| `interface_default` | 目标为 `default` 的其他多网卡备选默认路由 | 接口默认路由 |
| `vpn_or_tunnel` | 出口接口属于虚拟隧道接口（`utun*`、`ppp*`、`ipsec*`） | VPN / TUN 路由 |
| `direct` | 网关为链路直连（`link#`）、直连网段或环回接口（`lo0`） | 直连 / 环回网络 |
| `static_unmanaged` | 具备静态标志位且未命中本应用已知永久路由 | 其他静态路由 |
| `other` | 系统动态/克隆/广播/组播等其余条目 | 系统路由 |

- 支持按目标网段、网关、接口名、服务名检索及按来源/接口过滤，默认提供“隐藏广播/组播噪点”开关。
- **扩展点（`RouteConflictAnalyzer`）**：预留只读分析插件位，V2 可叠加检测 VPN/TUN 细粒度覆盖冲突并高亮告警。

---

## 8. 路由诊断域

### 输入与输出契约

路由诊断支持 **IPv4 地址** 或 **域名** 输入，拆分为**零权限即时查表（含按需一次性 DNS 解析）**与**按需有界连通性探测**两阶段：

```json
{
  "rawInput": "gitlab.corp.local",
  "inputType": "domain",
  "dnsResolution": {
    "resolvedIPv4s": ["172.18.177.132", "172.18.177.133"],
    "selectedIPv4": "172.18.177.132",
    "isProxyFakeIP": false
  },
  "status": "matched",
  "matchedDestination": "172.18.0.0/16",
  "gateway": "10.196.150.254",
  "interfaceName": "en12",
  "serviceName": "DL-DOCK",
  "localInterfaceIP": "10.196.150.80",
  "matchedManagedRouteId": "rt_01JXYZ...",
  "matchedManagedRouteName": "华电e行",
  "flags": ["UP", "GATEWAY", "STATIC"],
  "probe": {
    "state": "completed",
    "sent": 3,
    "received": 3,
    "avgLatencyMs": 4.2,
    "summary": "可达（3/3，平均 4.2 ms）"
  }
}
```

### 执行语义与排障提示

- **域名一次性只读解析**：输入域名时调用本机系统解析器提取 IPv4 地址列表（仅用于本次诊断，不改写任何路由配置）：
  - 若解析失败或仅返回 IPv6（AAAA）记录 → 明确提示“仅解析到 IPv6 或域名解析失败，当前版本仅支持 IPv4 路由诊断”。
  - 若解析出多个 IPv4 → 默认对首个 IPv4 查表，并允许用户在结果栏一键切换查看其余 IPv4 的实际出口。
  - **代理 Fake-IP 识别**：若解析出的 IPv4 落入 `198.18.0.0/15` 保留测试段（常见于代理 TUN Fake-IP 模式），额外展示显著提示：“疑似命中代理 Fake-IP，流量由代理虚拟网卡接管”。
- **区分“路由命中”与“探测不通”**：查表命中但 ICMP 无响应时，明确展示“路由已匹配至 `DL-DOCK (en12)`，但目标无 ICMP 响应（可能禁 ping 或受防火墙限制）”，防止误判静态路由未生效。
- **有界探测**：固定 3 包、单包超时 1 秒、总超时 \(\le 4\text{ s}\)，支持随时取消。

### 扩展点

- **探测探针抽象（`ConnectivityProber`）**：默认 ICMP 探测，后续可扩展 TCP 端口连通性握手探测与逐跳路径追踪。

---

## 9. 数据模型

| 实体 / 存储集合 | 持久化位置 | 关键字段 |
| --- | --- | --- |
| `ManagedRoute` | 本地配置存储 | `id`, `name`, `addressFamily`, `targetMode`, `network`, `prefixLength`, `subnetMask`, `gateway`, `serviceName`, `desiredEnabled`, `groupId`, `note`, `origin`, `createdAt`, `updatedAt` |
| `RouteGroup` | 本地配置存储 | `id`, `name`, `sortOrder`, `colorTag` |
| `AppPreferences` | 本地配置存储 | `schemaVersion`, `showMenuBarItem`（默认 `false`）, `hideNoiseKernelRoutes`, `snapshotRetentionCount`, `appearanceStyle`（`system` / `light` / `dark`，默认 `system`）, `language`（`english` / `chinese`，默认 `english`） |
| `ConfigSnapshot` | 本地快照存储（单服务不可变） | `snapshotId`, `createdAt`, `triggerAction`（`apply`/`rollback`）, `serviceName`, `beforeSystemRoutes[]`, `afterSystemRoutes[]`, `localMetadataCopy`, `checksum` |
| `AuditEntry` | 本地审计日志（追加写） | `auditId`, `timestamp`, `operation`, `serviceName`, `affectedRouteIds[]`, `snapshotId`, `outcome`（`succeeded`/`cancelled`/`failed`/`rolled_back`）, `errorSummary` |
| `PendingChangeSet` | 运行时会话内存（不落盘） | `changesByService`, `baselineByService`, `stagedMetadataOverrides`, `createdAt` |
| `NetworkService` | 运行时内存快照 | `serviceName`, `hardwarePort`, `deviceName`, `serviceOrder`, `isEnabledInSystem`, `linkStatus`, `ipv4Address`, `routerGateway`, `isDefaultEgress` |
| `KernelRouteEntry` | 运行时内存快照 | `destination`, `gateway`, `interfaceName`, `flags[]`, `origin`, `matchedManagedRouteId` |
| `ExportBundle` | 外部 JSON 交换文件 | `schemaVersion`, `exportedAt`, `appVersion`, `groups[]`, `routes[]` |

### 存储划分与隔离策略

- **三层存储职责**：macOS 系统网络配置仅存已启用永久路由三元组；内核路由表仅反映实时运行态；本地用户数据目录存放 `ManagedRoute`、`RouteGroup`、`AppPreferences`、不可变单服务 `ConfigSnapshot` 与 `AuditEntry`。
- **原子性与权限隔离**：所有本地数据隔离在当前 macOS 登录用户应用支持目录（目录 `0700`、文件 `0600`）；配置落盘采用“写临时文件 → 校验 → 原子替换”防崩溃损坏；均带 `schemaVersion` 支撑后续迁移。
- **快照滚动保留**：`ConfigSnapshot` 写入后不可修改，按时间滚动默认保留最近 50 份。

---

## 10. 接口一览

### A. 应用服务接口（主窗口 / 菜单栏 / 未来 CLI 共用入口）

| 所属域 | 接口操作 | 输入 → 输出 | 权限要求 |
| --- | --- | --- | --- |
| **网络拓扑** | `topology.refresh()` | `void` → `NetworkService[]` | 零权限 |
| **静态路由管理** | `routes.listReconciled(filter?)` | `RouteFilter?` → `ReconciledRoute[]` | 零权限 |
| **静态路由管理** | `routes.validate(draft)` | `RouteDraft` → `ValidationResult` | 零权限 |
| **静态路由管理** | `routes.saveLocalMetadata(patch)` | `LocalMetadataPatch` → `ManagedRoute` | 零权限 |
| **静态路由管理** | `routes.stageMutation(mutation)` | `SystemMutation` → `PendingChangeSummary` | 零权限 |
| **静态路由管理** | `routes.batchReplaceGateway(service, fromGw, toGw)` | `(ServiceName, IPv4, IPv4)` → `PendingChangeSummary` | 零权限（入暂存） |
| **静态路由管理** | `routes.rebindOrphanedService(routeIds, targetService)` | `(RouteId[], ServiceName)` → `RebindReport` | 零权限（入本地或暂存） |
| **静态路由管理** | `routes.discardPendingChanges(serviceName?)` | `ServiceName?` → `void` | 零权限 |
| **静态路由管理** | `routes.exportBundle(filter?)` | `RouteFilter?` → `ExportBundle` | 零权限 |
| **静态路由管理** | `routes.previewImport(bundle, serviceMap)` | `(ExportBundle, Map)` → `ImportDiffPreview` | 零权限 |
| **对账与安全写入** | `apply.applyPendingChanges()` | `void` → `MultiServiceApplyReport` | 预检零权限 → 按需单次管理员授权 |
| **对账与安全写入** | `apply.applySingleImmediate(mutation)` | `SystemMutation` → `ServiceApplyReport` | 预检零权限 → 按需单次管理员授权 |
| **对账与安全写入** | `snapshots.list(serviceName?)` | `ServiceName?` → `ConfigSnapshotMeta[]` | 零权限 |
| **对账与安全写入** | `snapshots.rollback(snapshotId)` | `SnapshotId` → `ServiceApplyReport` | 预检零权限 → 按需单次管理员授权 |
| **对账与安全写入** | `audit.list(limit)` | `Int` → `AuditEntry[]` | 零权限 |
| **系统路由表** | `kernelRoutes.query(filter)` | `KernelRouteFilter` → `KernelRouteEntry[]` | 零权限 |
| **路由诊断** | `diagnostics.resolveAndLookup(input)` | `String`（IPv4 或域名）→ `RouteDiagnosticResult` | 零权限 |
| **路由诊断** | `diagnostics.probe(targetIP)` | `IPv4Address` → `ConnectivityProbe`（可取消） | 零权限 |

### B. 系统适配与特权边界接口

| 边界端口 | 接口操作 | 契约约束 |
| --- | --- | --- |
| **只读系统适配器** | `listNetworkServices()` / `getServiceInfo(service)` / `getPersistentRoutes(service)` / `getKernelRoutes()` / `resolveHostIPv4(host)` / `lookupRoute(ip)` / `probeICMP(ip, count, timeout)` | 纯只读、零权限、严格结构化解析；解析失败返回显式错误，严禁降级为空列表 |
| **特权执行器** | `setPersistentRoutesBatch(plans: List<ServiceWritePlan>)` | 仅接受白名单服务名与强类型 IPv4 三元组；单次授权内按服务顺序写入并返回逐服务结果，明确区分“用户取消授权”与“执行失败” |

---

## 11. 运行、容量与可靠性

### 并发控制

- **写操作全局串行与服务互斥**：同一时刻全局仅允许 1 个活跃写入/回滚事务，避免重叠弹出系统授权框或并发覆盖同一服务的全量路由。
- **只读任务取消去重**：连续刷新或连续键入诊断目标采用 latest-wins 取消前序在途任务，避免子进程堆积。
- **探测并发限制**：同一时刻最多运行 1 个 ICMP 探测任务，启动新探测自动取消旧探测。
- **变更合并**：同一 `NetworkService` 下的多条增删改启停及跨服务多处调整，均在 `PendingChangeSet` 中按服务归并，通过单次提权完成。

### 容量估算

1. **单服务全量写入参数长度**：
   - 设单网络服务已启用永久路由数为 \(N\)，每条三元组平均长度 \(L \approx 45\text{ B}\)，固定命令头约 \(60\text{ B}\)，则参数总长为：
     \[
     S(N) = 60 + 45N\text{ Bytes}
     \]
   - **算例**：典型双网卡办公场景 \(N = 50\)，\(S(50) \approx 2.3\text{ KB}\)；重度内网场景 \(N = 500\)，\(S(500) \approx 22.6\text{ KB}\)，远低于 macOS 单次进程参数上限（约 \(1\text{ MB}\)）。
2. **本地磁盘占用**：
   - 设管理路由总数 \(M\)、每条元数据约 \(0.5\text{ KB}\)、单服务快照平均约 \(C_{\text{snap}} \approx 0.5M\text{ KB}\)、快照保留上限 \(K = 50\)、审计日志 \(A = 1000\) 条（约 \(0.4\text{ KB}/\text{条}\)）：
     \[
     \text{Disk} \approx 0.5M + K \cdot C_{\text{snap}} + 0.4A\text{ KB}
     \]
   - **算例**：\(M = 200\)、\(K = 50\)、\(A = 1000\) 时，总磁盘占用约 \(100 + 50 \times 100 + 400 = 5.5\text{ MB}\)。
3. **响应延迟预算**：
   - 只读全量刷新：P95 \(< 300\text{ ms}\)。
   - 单次 IPv4 路由查表：P95 \(< 100\text{ ms}\)（域名模式额外叠加本地 DNS 解析耗时）。
   - 有界连通性探测（3 包、单包超时 \(1\text{ s}\)）：硬上限 \(\le 4\text{ s}\)。

### 可靠性

- **预检前置（Preflight-Before-Auth）**：所有受影响服务的重读、解析校验与漂移检测必须在授权弹窗前全部通过，避免半途失败与无效密码弹窗。
- **先备后写与解析硬熔断**：每个服务写入前均需原子落盘不可变 `ConfigSnapshot`；解析系统永久路由出现非预期格式或非零返回时硬中止，绝不将解析异常视为空集合覆盖。
- **离线安全的读后校验**：写入成功与否严格以重读 macOS 系统永久配置一致为唯一判据，不因接口离线未入内核而误报失败。
- **部分失败隔离与可逆回滚**：跨服务应用出现单服务失败时清晰隔离成功/失败服务；每次回滚先对当前态留存新快照再恢复目标快照，保证回滚本身也可撤销。
- **冷启动干净对齐**：`PendingChangeSet` 不落盘，应用重启自动重读系统权威态执行三态对账；本地配置文件采用临时文件原子替换写入防损坏。

### 安全

- **零密码留存与零提权污染**：依赖 macOS 原生系统授权弹窗；不接触/缓存用户口令，不修改 `/etc/sudoers`。
- **防命令注入边界**：禁止原始用户输入直拼 shell 命令；所有网络/掩码/网关经严格数值解析后重组输出，服务名必须命中本机刚读取的真实服务白名单，跨提权边界严格校验与转义。
- **导入隔离与只读保护**：系统路由表严格只读；外部 JSON 导入经完整校验、缺失服务重映射与差异预览，禁止静默修改系统。
- **离线零遥测与本地审计**：纯本地运行，不发起外部网络上报；所有系统写入与回滚均写入本地审计日志。

---

## 12. 关键取舍

| 原方案或常见重设计 | 本蓝图的处理 | 决策理由 |
| --- | --- | --- |
| **以 macOS 原生网络配置为永久路由权威源** | **保留** | 应用退出或卸载后路由持续生效，体现原生工具核心价值（[ADR-0001](./docs/adr/0001-system-config-as-authority.md)）。 |
| **V1 包含临时路由（内核临时增删与失效对账）** | **后置** | 临时路由引入第二套写入通道与重启失效状态机；后置到 V2 让 V1 写入模型严格聚焦永久静态路由单一主轴。 |
| **单条改动即时弹窗提权写入** | **替换** | 改为会话内存态 `PendingChangeSet` + 统一“应用变更”（保留单条快捷应用与无暂存时菜单栏即时切换），兼顾低授权频次与写前预览（[ADR-0002](./docs/adr/0002-staging-changeset-and-full-overwrite-guard.md)）。 |
| **外部漂移时自动三方静默合并** | **删除** | 网络配置写错风险高，改为写前统一预检 + 任何外部漂移均硬拦截并展示差异由用户显式确认。 |
| **同服务下任何状态禁止相同网段** | **调整** | 放宽为独立 `id` 身份、仅“同服务已启用集合”唯一，支持本地保存多条同网段不同网关备用规则并提供一键互斥切换。 |
| **网关动态跟随网卡 DHCP 变化** | **删除** | V1 无后台监听，动态模式易造成心智落差；改为显式静态网关 + 表单自动预填 + 按服务批量替换网关。 |
| **独立窗口 + 菜单栏常驻并存** | **调整** | 默认纯独立窗口（关闭即退出、零常驻），菜单栏作为默认关闭的可选非特权入口（[ADR-0003](./docs/adr/0003-on-demand-privilege-without-helper-daemon.md)）。 |
| **纯本地元数据改动也进变更队列** | **简化** | 严格区分纯本地变更（即时落盘、零权限）与系统级变更（入暂存、统一提权），消除无意义授权打扰。 |
| **路由诊断仅支持纯 IPv4 输入** | **扩展** | 支持域名一次性只读解析出 IPv4 列表、多 IP 切换及 `198.18.0.0/15` 代理 Fake-IP 识别提示，大幅增强排障实用性。 |
| **常驻特权免密服务、网卡热插拔监听、动态域名路由、VPN/TUN 冲突分析、IPv6** | **后置** | 属高复杂度特性，通过既有扩展点与接口预留演进路径，留待 V2.0+ 按需落地。 |

---

## 13. 分阶段计划

| 阶段 | 内容 | 验收标准 |
| --- | --- | --- |
| **M1：核心闭环** | 网络拓扑只读采集、已有永久路由自动展示、静态路由校验与单条/暂存增删改、完整“零权限预检 → 单服务备份 → 单次提权 → 读后校验”管线、系统路由表只读展示与基础过滤。 | 在双网卡 macOS 环境（如 Wi-Fi + 有线扩展坞）中：准确列出全部网络服务及默认出口；只读展示系统已有永久路由且不污染本地存储；通过暂存或单条快捷方式新增/修改/删除 `172.18.0.0/16` 永久路由后退出应用，系统配置中路由依然生效；系统路由表可只读查看并按关键字/来源过滤。 |
| **M2：完整管理、对账与导入导出** | 三态对账（首次编辑/禁用自动隐式纳管、外部漂移硬拦截、服务缺失 `orphaned_service` 批量重绑）、同服务多网关备用与一键互斥切换、纯本地元数据即时落盘、按服务批量替换网关、跨多服务单次授权应用、JSON 差异预览导入与服务重映射。 | 改名称/备注或编辑已禁用路由即时落盘且不弹授权；同服务同网段两条不同网关规则可通过一键确认互斥切换；在终端外部修改永久路由后，点应用在弹窗授权前即被预检拦截并展示精确差异；一次暂存跨越 2 个服务的 4 条变更仅触发 1 次管理员授权；导出 JSON 在缺失同名服务环境下可经预览重映射后安全导入。 |
| **M3：排障诊断与可选菜单栏** | IPv4 与域名即时解析出口诊断（多 IP 切换、IPv6-only 提示、`198.18.0.0/15` Fake-IP 识别）、按需有界连通性探测（区分路由命中禁 ping 与不可达）、可选菜单栏快捷入口（默认关闭；无暂存即时切换、有暂存引导回主窗口）。 | 输入内网 IP 在 100ms 内返回实际出口网卡/服务/下一跳及对应托管路由；输入内网域名可展示解析出的 IPv4 列表并切换查表；输入命中代理 Fake-IP 的域名能弹出 Fake-IP 专属提示；连通性测试 4 秒内返回明确结论；开启菜单栏后在无暂存时可一键即时启停路由，存在暂存时能正确拦截并引导回主窗口。 |
| **M4：可逆回滚、可靠性加固与发布验收** | 单服务历史 `ConfigSnapshot` 列表与可逆回滚、本地审计日志视图、离线网卡写入校验、解析失败硬熔断与跨服务部分失败隔离测试、关闭窗口未应用变更挽留确认、发布前真实网络验收。 | 拔出扩展坞离线编辑其永久路由可正常通过系统配置校验并显示 `configured_inactive`；模拟系统读取解析失败时写入在授权前硬中止且原配置零损失；跨双服务写入模拟第 2 个服务失败时第 1 个服务已生效提交、第 2 个服务保留在暂存区；任意永久路由变更后可对单服务一键回滚且回滚操作本身亦生成快照可再撤销。 |
| **后续（V2.0+）** | 临时路由管理、常驻特权辅助服务（一次授权免密）、网卡插拔与网络切换自动监听、动态域名解析路由、VPN/TUN 路由冲突检测与建议、IPv6 支持。 | 明确后置，不阻塞 V1.0 交付；后续接入复用既有对账状态机、快照契约与顶层边界接口。 |

---

## 附录

### 附录 A：典型场景链路

#### 场景 1：双网卡环境批量配置并单次提权生效
1. 用户连接 `Wi-Fi (en0)`（默认公网出口）与扩展坞 `DL-DOCK (en12)`（公司内网）。
2. 用户连续新增 3 条归属 `DL-DOCK` 的内网永久路由（表单自动预填网关 `10.196.150.254`），同时修改 1 条既有路由的备注（备注立即静默落盘，3 条新增进入顶部 `PendingChangeSet` 提示栏）。
3. 用户点击“应用变更”：零权限预检重读 `DL-DOCK` 最新系统态无漂移，落盘写前单服务快照，触发 **1 次**管理员授权全量写入，读后校验通过后全部显示“已生效”。退出应用后内网路由持续有效。

#### 场景 2：外部终端修改永久路由后的写前预检拦截
1. RouteKit 已打开并展示 `DL-DOCK` 的 2 条永久路由；用户在终端手动通过系统工具额外添加了第 3 条路由。
2. 用户在 RouteKit 中将第 1 条路由切换为禁用并点击“应用变更”。
3. 零权限预检在**弹出管理员密码框之前**即发现最新系统态多出第 3 条路由（`External Drift`），立即硬中止并弹窗展示精确差异；用户选择“刷新并保留外部路由后重试”，第 3 条被只读收编展示，随后基于 3 条最新基底仅移除第 1 条，避免误删外部配置。

#### 场景 3：同网段备用网关一键切换与单服务可逆回滚
1. `DL-DOCK` 下存在两条 `172.18.0.0/16` 托管路由：办公室网关（`.254`，已启用）与机房网关（`.1`，已禁用）。
2. 用户点击启用“机房网关”，界面提示同网段冲突并提供“禁用办公室网关并启用机房网关”一键切换确认；应用生效后发现连通异常。
3. 用户打开 `DL-DOCK` 的历史快照选择写前快照点击“回滚”，协调器先为当前态再存一份快照再恢复 `.254`，全程不影响同期对 `Wi-Fi` 的配置，且回滚自身也可再次撤销。

#### 场景 4：双网卡 + 代理 TUN 场景下的域名出口诊断
1. 用户开启代理 TUN 模式后发现访问 `gitlab.corp.local` 异常。
2. 在“路由诊断”输入 `gitlab.corp.local`，零权限即时解析返回 `198.18.0.42`（出口 `utun4`），诊断页立即提示“疑似命中代理 Fake-IP，流量由代理虚拟网卡接管”，用户瞬间定位问题在于代理分流规则而非静态路由失效。

---

### 附录 B：关键顶层接口（契约草图）

以下为锚定模块边界的语言无关顶层契约草图（具体技术栈、目录树与系统命令封装留待 `dev-landing.md` 细化）：

```text
interface NetworkTopologyProvider {
  fetchNetworkServices() -> Result<List<NetworkService>, SystemError>
}

interface RouteValidator {
  normalizeAndValidate(
    draft: RouteDraft,
    reconciledRoutes: List<ReconciledRoute>,
    services: List<NetworkService>
  ) -> ValidationResult {
    normalizedSpec: RouteSpec?,
    issues: List<ValidationIssue>,
    conflictingEnabledRouteId: RouteId?
  }
}

interface RouteReconciler {
  reconcile(
    localRoutes: List<ManagedRoute>,
    systemPersistentByService: Map<ServiceName, List<SystemPersistentRoute>>,
    kernelRoutes: List<KernelRouteEntry>,
    services: List<NetworkService>
  ) -> List<ReconciledRoute>
}

interface RouteApplyCoordinator {
  preflight(pending: PendingChangeSet) -> PreflightResult
  applyPending(pending: PendingChangeSet) -> MultiServiceApplyReport
  applySingleImmediate(mutation: SystemMutation, baseline: ServiceBaseline) -> ServiceApplyReport
  rollback(snapshotId: SnapshotId) -> ServiceApplyReport
}

interface SystemReadAdapter {
  listServices() -> Result<List<RawNetworkService>, SystemError>
  readPersistentRoutes(serviceName: ServiceName) -> Result<List<SystemPersistentRoute>, SystemError>
  readKernelRoutes() -> Result<List<RawKernelRoute>, SystemError>
  resolveHostIPv4(host: String) -> Result<List<IPv4Address>, SystemError>
  lookupRoute(targetIP: IPv4Address) -> Result<RawRouteLookup, SystemError>
  probeICMP(targetIP: IPv4Address, count: Int, timeoutMs: Int) -> Result<ConnectivityProbe, SystemError>
}

interface PrivilegeExecutor {
  setPersistentRoutesBatch(plans: List<ServiceWritePlan>) -> BatchPrivilegeResult
}
```
