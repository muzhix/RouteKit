<p align="center">
  <a href="README.md">English</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="icon/PNG/RouteKitDark.png">
    <img src="icon/PNG/RouteKitLight.png" width="96" alt="RouteKit">
  </picture>
</p>

<h1 align="center">RouteKit</h1>

<p align="center">
  <strong>在 macOS 上管理永久静态路由。</strong><br>
  面向双网卡、扩展坞与多网络环境的轻量原生工具。
</p>

<p align="center">
  <a href="https://github.com/muzhix/RouteKit/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/muzhix/RouteKit/ci.yml?branch=main&style=flat-square&label=ci"></a>
  &nbsp;
  <a href="https://github.com/muzhix/RouteKit/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/muzhix/RouteKit?style=flat-square&color=C9842A&label=release"></a>
  &nbsp;
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/github/license/muzhix/RouteKit?style=flat-square&color=5C6B7A"></a>
  &nbsp;
  <img alt="Platform" src="https://img.shields.io/badge/platform-macOS%2014%2B-3E4C59?style=flat-square">
  &nbsp;
  <img alt="Swift 6" src="https://img.shields.io/badge/swift-6-C9842A?style=flat-square&logo=swift&logoColor=white">
</p>

<p align="center">
  <img src="docs/demo.gif" width="960" alt="RouteKit 界面演示：静态路由、系统路由表、网络接口与路由诊断。">
</p>

RouteKit 是一款原生 macOS 应用，适合同时使用多条网络路径的场景：Wi-Fi 加扩展坞、办公以太网，或其他 USB 网卡。它以 macOS 系统网络配置作为永久静态路由的权威来源，并在其上提供命名、分组、暂存写入、快照与出口查询。

只读查看在零权限下完成。系统写入发生在你暂存变更并点击「应用变更」之后。RouteKit 会先重读受影响的网络服务，若发现系统状态已被外部改动则立即停止，再为每个服务保存快照，最后唤起一次系统原生授权。退出或卸载应用后，已经写入 macOS 的路由仍然有效。

界面默认英文，可在设置中切换为简体中文。应用以本地进程运行，仅在写入需要时按需唤起授权。

## 它做什么

- 发现网络服务与网络接口，并标出当前默认出口。
- 列出 macOS 中已有的永久静态路由，并支持命名、分组、启用、禁用和编辑。
- 把会改动系统的操作放入待应用变更集，再用一次授权统一写入。
- 以只读方式展示内核路由表，支持搜索和按来源过滤。
- 查询 IPv4 或域名的实际出口，支持多地址切换，并识别 `198.18.0.0/15` 中的代理 Fake-IP。
- 按网络服务保存快照，使写入和回滚都可以撤销。

V1 管理 IPv4 永久静态路由。临时 `route add/delete` 路由、IPv6 静态路由和动态域名路由不在本期范围内。

## 安装

需要 macOS 14 或更高版本，支持 Apple Silicon 与 Intel。

从 [Releases](https://github.com/muzhix/RouteKit/releases) 下载 `RouteKit-*.dmg`，双击打开后，把 RouteKit 拖到「应用程序」。

也可以从本仓库构建本地安装包：

```bash
git clone https://github.com/muzhix/RouteKit.git
cd RouteKit
./scripts/package-app.sh --release
open dist/RouteKit-0.2.3.dmg
```

`package-app.sh` 需要 Xcode Command Line Tools（`swift`、`plutil`、`codesign`）。完整 Xcode 为可选项。默认产物使用 ad-hoc 签名。若首次打开被 Gatekeeper 拦截，可在 Finder 中右键应用并选择「打开」，或执行：

```bash
xattr -dr com.apple.quarantine dist/RouteKit.app
open dist/RouteKit.app
```

Debug 包、通用二进制和可选的 Developer ID 公证，见 [docs/local-package-and-test.md](docs/local-package-and-test.md)。

## 快速开始

```bash
./scripts/package-app.sh --release
open dist/RouteKit-0.2.3.dmg
```

然后：

1. 打开「静态路由」。macOS 中已有的永久路由会先以只读的「系统已有」条目出现，直到你编辑或禁用它们。
2. 打开「网络接口」，确认路由应归属的服务，例如扩展坞。
3. 点击「新增路由」，填写目标网段，确认预填网关，并保存到待应用变更集。
4. 核对尚未应用的变更后点击「应用变更」。macOS 会弹出一次管理员授权。
5. 打开「路由诊断」，输入 IPv4 或域名，查看出口服务、接口和下一跳。

查看、搜索、诊断，以及修改名称或备注，都走零权限路径。

## 功能

| 区域 | 可以做什么 |
| --- | --- |
| 静态路由 | 新增、编辑、启用、禁用、删除、按服务批量改网关、JSON 导入导出 |
| 状态对账 | 展示已生效、等待接口、已禁用、系统已有、外部漂移、服务缺失 |
| 安全写入 | 写前重读、漂移拦截、单服务快照、一次授权、读后校验 |
| 系统路由表 | 只读查看实时 IPv4 路由，支持搜索以及按来源、接口过滤 |
| 路由诊断 | IPv4 或域名查表、多地址切换、Fake-IP 提示、有界 ICMP 探测 |
| 快照 | 把单个网络服务回滚到先前的永久路由集合 |

待应用变更集只存在于当前会话。若关闭窗口时仍有未应用的系统级变更，RouteKit 会询问应用、放弃或取消。

## 安全

- 内核路由表保持只读，默认路由、直连路由与 VPN/TUN 路由都留在系统中。
- 解析失败会中止写入。读取失败会在覆盖发生前停止本次应用。
- 应用变更会在密码框出现前重读每一个受影响服务。只要发现外部漂移，就停止写入并展示差异。
- 每次写入都会为该网络服务保存不可变快照。回滚前会再存一份当前快照，因此回滚本身也可以撤销。
- 管理员授权使用 macOS 原生对话框，每次写入按需授权。

## 开发

```bash
./scripts/check.sh
./scripts/dev-run.sh --stub
```

`check.sh` 是本地与 CI 的门禁。`--stub` 会以夹具数据启动 Debug 构建，数据写入临时目录。细节见 [docs/local-package-and-test.md](docs/local-package-and-test.md)。产品规则以 [blueprint.md](blueprint.md) 为准。

## 许可

[MIT](LICENSE)
