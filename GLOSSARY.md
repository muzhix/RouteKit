# RouteKit

macOS 静态路由管理工具的核心领域词汇表，定义网络拓扑、永久静态路由管理、三态对账安全写入与出口诊断中的唯一规范术语。

## 网络拓扑

**Network Service（网络服务）**:
macOS 系统网络配置中的逻辑配置单元（如 `Wi-Fi`、`DL-DOCK`），是 **Persistent Static Route（永久静态路由）** 的唯一归属载体，并映射到一个底层 **Network Interface（网络接口）**。
_Avoid_: 网卡配置、连接配置、端口服务

**Network Interface（网络接口）**:
操作系统中实际收发数据包的物理或虚拟网络设备（如 `en0`、`en12`、`utun4`），作为出口出现在 **Kernel Routing Table（内核路由表）** 中。
_Avoid_: 网络服务、网卡服务

## 静态路由与用户意图

**Persistent Static Route（永久静态路由）**:
归属于指定 **Network Service（网络服务）**、由 macOS 系统原生持久化保存的 IPv4 静态路由条目，在应用退出、卸载或系统重启后依然有效。
_Avoid_: 静态规则、本地路由、持久规则

**Managed Route（托管路由）**:
RouteKit 本地追踪的路由实体，拥有独立稳定的唯一标识、显式静态网关、用户元数据（名称、分组、备注）与期望启停状态；同一 **Network Service（网络服务）** 下允许存在多条目标网段相同的 **Managed Route（托管路由）**，但最多同时启用一条。
_Avoid_: 路由配置、规则项、本地路由表

**System-Discovered Route（系统已有路由）**:
已存在于 macOS 系统配置中、但尚未在本地建立对应 **Managed Route（托管路由）** 的 **Persistent Static Route（永久静态路由）**；默认只读展示，在用户首次编辑或禁用时自动隐式转为 **Managed Route（托管路由）**。
_Avoid_: 外部路由、野生路由、未管理规则

**Orphaned Route（服务缺失路由）**:
所绑定的 **Network Service（网络服务）** 在 macOS 系统中已被删除或重命名的 **Managed Route（托管路由）**；保留在本地且禁止直接启用，需重新绑定到现有服务或删除。
_Avoid_: 失效路由、死路由、幽灵路由

**Route Group（路由分组）**:
用于归类与筛选 **Managed Route（托管路由）** 的轻量组织标签，仅服务于管理视图，不改变路由下发至 **Network Service（网络服务）** 的执行粒度。
_Avoid_: 路由集、策略组、规则包

## 对账、变更与回滚

**Local-Only Mutation（纯本地变更）**:
不改变任何 **Network Service（网络服务）** 已启用 **Persistent Static Route（永久静态路由）** 集合的操作（如编辑名称、备注、**Route Group（路由分组）** 或已禁用路由的参数），即时落盘至本地且无需提权。
_Avoid_: 轻量编辑、前端修改

**Pending Change Set（待应用变更集）**:
当前运行会话内存中暂存的一组会改变至少一个 **Network Service（网络服务）** 已启用路由集合的系统级变更，不跨重启持久化，由用户显式触发一次统一提权写入。
_Avoid_: 草稿队列、脏数据、未保存缓存

**External Drift（外部漂移）**:
在执行写入前重新读取 macOS 系统配置时，发现目标 **Network Service（网络服务）** 的当前 **Persistent Static Route（永久静态路由）** 集合与界面基线快照存在任何差异的状态。
_Avoid_: 配置冲突、同步异常、版本过期

**Config Snapshot（配置快照）**:
以单个 **Network Service（网络服务）** 为作用域的不可变时间点记录，在每次系统写入或回滚之前落盘，保存写前永久路由集合与本地元数据副本，使任意变更与回滚均可逆。
_Avoid_: 日志备份、历史记录、临时备份

## 观测与诊断

**Kernel Routing Table（内核路由表）**:
操作系统内核当前真实生效的只读实时转发表，涵盖系统默认路由、直连网络、静态路由与隧道路由。
_Avoid_: 系统配置表、永久路由表

**Route Diagnostics（路由诊断）**:
针对指定 IPv4 地址或即时解析后的域名执行只读路由查表，定位实际命中网段、出口 **Network Service（网络服务）** 与 **Network Interface（网络接口）**、下一跳网关及可选连通性结论的能力。
_Avoid_: 路由追踪、动态域名路由、网络探测
