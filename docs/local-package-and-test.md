# 本地打包与测试

本文说明如何在本机完成 RouteKit 的自动化验证、调试启动、`.app` 打包，以及打包后的人工验收。产品语义以 `blueprint.md` 为准，工程约定以 `dev-landing.md` 为准。

日常开发与发版前自测走同一条主路径：

1. `./scripts/check.sh` 通过自动化门禁
2. 需要看界面时用 `./scripts/dev-run.sh` 或 `./scripts/dev-run.sh --stub`
3. 发版前如需改版本号，执行 `./scripts/bump-version.sh <semver>`
4. 需要可双击运行的发布包时执行 `./scripts/package-app.sh --release`
5. 对 `dist/RouteKit.app` 与 `dist/RouteKit-<ver>.dmg` 做产物检查；真机写入验收按 [`docs/ops/smoke-test-checklist.md`](./ops/smoke-test-checklist.md) 人工执行

自动化测试全程使用 Stub：零 `sudo`、零管理员弹窗、不改本机真实网络配置。

---

## 1. 环境要求

| 项目 | 要求 | 说明 |
| --- | --- | --- |
| 系统 | macOS 14.0+ | 目标运行环境；`Info.plist` 中 `LSMinimumSystemVersion` 为 `14.0` |
| 工具链 | Xcode Command Line Tools，Swift 6.0+ | 编译、测试、打包均可在仅安装 CLT 的环境完成，不必安装完整 Xcode.app |
| 可选 | Xcode.app 16+ | SwiftUI Canvas、Instruments |
| 可选 | `swift-format`、`SwiftLint` | `check.sh` 会从 `PATH`、`xcrun` 与当前工具链查找；CLT 自带 `swift-format`。未安装不阻断门禁 |

打包脚本还依赖系统自带命令：`swift`、`plutil`、`codesign`。

在仓库根目录确认环境：

```bash
swift --version
xcode-select -p
command -v plutil codesign
```

期望 `swift --version` 显示 Swift 6.x，且上述命令均能找到。

---

## 2. 推荐流程一览

| 目的 | 命令 | 产物 |
| --- | --- | --- |
| 全量自动化验证 | `./scripts/check.sh` | 无独立安装包；通过即表示编译、边界、测试通过 |
| 本地 Debug 运行 | `./scripts/dev-run.sh` | `.build/debug/RouteKit.app`，随后自动打开 |
| 安全 UI 调试（Stub） | `./scripts/dev-run.sh --stub` | 同上，注入 Stub，不碰真机网络 |
| 更新平台版本号 | `./scripts/bump-version.sh <semver>` | 同步 `VERSION`、导出 `appVersion`、DMG 文件名与文档示例 |
| 本地 Release 包 | `./scripts/package-app.sh --release` | `dist/RouteKit.app` 与 `dist/RouteKit-<ver>.dmg`（默认 ad-hoc 签名） |
| 本地 Debug 包 | `./scripts/package-app.sh --debug` | `dist/RouteKit.app`（Debug 二进制，可配合 `--stub`） |
| 通用二进制包 | `./scripts/package-app.sh --release --universal` | `dist/RouteKit.app` 与 `dist/RouteKit-<ver>-universal.dmg`（arm64 + x86_64） |
| 公证 DMG | 配置 `DEVELOPER_ID_APP` 与 `NOTARY_PROFILE` 后执行打包脚本 | `dist/RouteKit-<ver>-universal.dmg` |

`dist/` 与 `.build/` 已加入 `.gitignore`，本地产物不会进入版本库。

---

## 3. 自动化测试

所有本地自测与 PR 必须通过：

```bash
./scripts/check.sh
```

该脚本依次执行：

1. `swift build -Xswiftc -warnings-as-errors`
2. `scripts/check-boundaries.sh`：模块依赖白名单，以及 Domain / App 层禁止跨层与裸系统调用
3. `scripts/check-design-guardrails.sh`：UI 禁止裸色值、裸子进程，以及 `Strings.swift` 之外的硬编码中文文案
4. `swift test -Xswiftc -warnings-as-errors`
5. 若已安装：`swift-format`、`SwiftLint`（报告问题但不阻断）。`swift-format` 使用仓库根目录 `.swift-format`，`SwiftLint` 使用 `.swiftlint.yml`

通过时末尾会打印 `check.sh 全部通过`。耗时达到或超过 60 秒会给出警告，但仍视为通过。

### 3.1 只跑测试、不跑完整门禁

开发中可单独执行：

```bash
swift build
swift test
```

按 Target 缩小范围：

```bash
swift test --filter RouteKitDomainTests
swift test --filter RouteKitSystemTests
swift test --filter RouteKitStorageTests
swift test --filter RouteKitCoreTests
```

提交前仍以 `./scripts/check.sh` 为准。`check.sh` 会把警告当错误，单独的 `swift build` / `swift test` 不会。

### 3.2 自动化覆盖范围

| 层级 | 位置 | 覆盖重点 |
| --- | --- | --- |
| 领域单元测试 | `Tests/RouteKitDomainTests` | IPv4/CIDR、重叠判定、三态对账、跨服务迁移 |
| 解析器与防注入 | `Tests/RouteKitSystemTests` | 系统命令黄金样本、Fail-Closed、Shell / AppleScript 注入向量 |
| 存储与契约 | `Tests/RouteKitStorageTests` | 原子写入、权限、损坏配置隔离、快照校验、导入导出 |
| 协调器集成 | `Tests/RouteKitCoreTests` | Preflight、漂移拦截、单次授权、部分失败、回滚 |
| 模块与设计护栏 | `scripts/check-*.sh` | SwiftPM 依赖、零 IO 领域层、UI 护栏 |

夹具位于 `Tests/Fixtures/CLI/`，可在离线环境复现解析器行为。

自动化测试不执行真机提权写入，也不改本机永久静态路由。

---

## 4. 本地调试运行

裸二进制缺少标准窗口焦点与菜单栏能力，因此本地调试使用脚本包装最小 `.app`：

```bash
# 读取本机真实网络配置（只读路径不弹管理员授权；写入仍会走系统授权框）
./scripts/dev-run.sh

# 安全 UI 调试：零权限，不碰真机网络
./scripts/dev-run.sh --stub
```

`dev-run.sh` 会：

1. `swift build`（Debug）
2. 组装 `.build/debug/RouteKit.app`，并复制 SwiftPM 资源包 `RouteKit_RouteKitApp.bundle`
3. 用 `open` 启动

`--stub` 会设置 `ROUTEKIT_USE_STUB=1`，并以 `--args --stub` 启动。Stub 装配仅在 **Debug** 构建中生效（`#if DEBUG`）。窗口标题应出现 `[STUB 调试模式]`，数据写入临时目录，不碰 `~/Library/Application Support/RouteKit/`。适合复现外部漂移、部分失败、服务缺失路由、Fake-IP 等界面态。

Release 包即使传入 `--stub` 或设置了 `ROUTEKIT_USE_STUB=1`，仍会装配生产适配器，读取本机真实网络配置。此时窗口标题仍可能带上 `[STUB 调试模式]`，不能据此判断已经进入 Stub。不要用 Release 包做 Stub 调试。

也可用 Xcode 直接打开仓库根目录的 `Package.swift` 调试，运行 Scheme 选择可执行产物 `RouteKit`。

---

## 5. 本地打包

发版或需要改应用版本号时，先更新仓库内平台版本：

```bash
./scripts/bump-version.sh <semver>
./scripts/bump-version.sh --show
./scripts/bump-version.sh --check
```

该脚本以仓库根目录 `VERSION` 为唯一版本源，同步 `AppVersion`、README / 打包文档中的 DMG 文件名。`package-app.sh` 与 GitHub Release workflow 在运行时读取 `VERSION`，因此 DMG 文件名和 `Info.plist` 中的 `CFBundleShortVersionString` / `CFBundleVersion` 会与代码内版本保持一致。

### 5.1 个人自用 Release 包（默认）

在仓库根目录执行：

```bash
./scripts/package-app.sh --release
```

脚本默认配置就是 `release`，因此下面这条等价：

```bash
./scripts/package-app.sh
```

脚本会：

1. `swift build -c release`
2. 将 `icon/ICNS/RouteKitLight.icns` 写入 `AppIcon.icns`，并附带深色图标与品牌资源
3. 组装 `dist/RouteKit.app`（`Contents/MacOS/RouteKit`、`Contents/Resources/`、`Contents/Info.plist`），并复制 SwiftPM 资源包 `RouteKit_RouteKitApp.bundle` 到 `Contents/Resources/`
4. 从仓库根目录 `VERSION` 读取营销版本与 Build 号（当前为 `0.3.0` / Build `1`），写入 `Info.plist` 与 DMG 文件名
5. 未配置证书时执行 ad-hoc 签名：`codesign --force --deep --sign -`
6. 生成安装 DMG：内含 `RouteKit.app` 与「应用程序」快捷方式，打开后可把应用拖进「应用程序」

成功时输出类似：

```text
==> 构建 (release)
==> ad-hoc 签名
==> 生成安装 DMG
WARN 未配置 DEVELOPER_ID_APP 与 NOTARY_PROFILE，跳过公证，交付 ad-hoc DMG
OK  产物: <仓库根>/dist/RouteKit-0.3.0.dmg
```

### 5.2 其他打包选项

```bash
# Debug 包：便于对打包后的 Bundle 做 --stub 启动验证
./scripts/package-app.sh --debug

# 强制通用二进制（arm64 + x86_64）
./scripts/package-app.sh --release --universal
```

同时设置了 `DEVELOPER_ID_APP` 与 `NOTARY_PROFILE` 时，脚本也会自动按通用二进制构建。

### 5.3 打包后产物检查

打包完成后，在仓库根目录执行：

```bash
APP=dist/RouteKit.app

# Bundle 结构
test -x "$APP/Contents/MacOS/RouteKit"
test -f "$APP/Contents/Info.plist"
test -f "$APP/Contents/Resources/AppIcon.icns"
# 单架构包为 bundle/Brand；--universal 包为 bundle/Contents/Resources/Brand
source ./scripts/lib.sh
assert_packaged_resource_bundle "$PWD/$APP"

# Info.plist
plutil -lint "$APP/Contents/Info.plist"
plutil -p "$APP/Contents/Info.plist" | grep -E 'CFBundleIdentifier|CFBundleShortVersionString|CFBundleVersion|LSMinimumSystemVersion'

# 签名
codesign --verify --deep --strict "$APP"
codesign -dv --verbose=2 "$APP" 2>&1 | grep -E 'Identifier|Signature|TeamIdentifier|Runtime'

# 架构
file "$APP/Contents/MacOS/RouteKit"
lipo -info "$APP/Contents/MacOS/RouteKit"
```

期望结果：

| 检查项 | 期望 |
| --- | --- |
| `CFBundleIdentifier` | `dev.routekit.app` |
| `CFBundleShortVersionString` | `0.3.0` |
| `CFBundleVersion` | `1` |
| `LSMinimumSystemVersion` | `14.0` |
| 图标 | `Contents/Resources/AppIcon.icns` 存在 |
| SwiftPM 资源包 | `Contents/Resources/RouteKit_RouteKitApp.bundle` 存在 |
| 默认签名 | ad-hoc（`Signature=adhoc`） |
| 默认架构 | 与本机一致（Apple Silicon 一般为 `arm64`） |
| `--universal` | `lipo -info` 同时包含 `arm64` 与 `x86_64` |

### 5.4 启动打包后的应用

```bash
open dist/RouteKit.app
# 或打开安装镜像，把 RouteKit 拖到「应用程序」
open dist/RouteKit-0.3.0.dmg
```

首次在本机打开 ad-hoc 包时，若 Gatekeeper 拦截，可在 Finder 中右键应用选择「打开」，或执行：

```bash
xattr -dr com.apple.quarantine dist/RouteKit.app
open dist/RouteKit.app
```

本地源码刚打出的包通常没有隔离属性；从其他机器拷贝过来的包更容易被拦截。

若要隔离本地数据、避免动到日常配置，可为本次启动指定数据目录。macOS 的 `open` 默认不继承当前 shell 环境变量，需要显式传入：

```bash
mkdir -p /tmp/routekit-local-test
open --env ROUTEKIT_DATA_DIR=/tmp/routekit-local-test dist/RouteKit.app
```

未指定时，数据目录为：

```text
~/Library/Application Support/RouteKit/
```

其中包含 `config.json`、`snapshots/`、审计日志等。目录权限为 `0700`，文件为 `0600`。

对 **Debug** 打包产物做 Stub 启动：

```bash
./scripts/package-app.sh --debug
open dist/RouteKit.app --args --stub
```

确认三件事同时成立，才能认定 Stub 已生效：当前包是 Debug 构建、窗口标题带 `[STUB 调试模式]`、设置页或数据目录显示临时路径（形如 `RouteKitStub-<UUID>`），而不是 `~/Library/Application Support/RouteKit/`。此时不应弹出管理员授权，也不应改本机网络。

---

## 6. 打包后人工测试

自动化门禁通过后，再对 `dist/RouteKit.app` 做人工确认。只读项可在本机直接做；写入项会改系统永久静态路由，必须人工确认后再执行。

### 6.1 启动与只读（建议每次打包后都做）

- [ ] `open dist/RouteKit.app` 能启动，窗口可获焦，菜单栏正常
- [ ] 应用图标显示为 RouteKit 图标
- [ ] 能列出本机网络服务及默认出口
- [ ] 系统已有永久静态路由以只读方式展示，且不会因为「仅查看」写入本地 `config.json`
- [ ] 内核路由表可按关键字 / 来源过滤
- [ ] 关闭主窗口时，若无待应用变更，行为符合当前产品设置；若有待应用变更，应出现挽留确认

更完整的真机清单见 [`docs/ops/smoke-test-checklist.md`](./ops/smoke-test-checklist.md)。

### 6.2 写入与诊断（发布前，人工执行）

这些步骤会弹出管理员授权，并可能改写本机永久静态路由。仅在你明确要做真机验收时执行：

- [ ] 暂存或单条快捷新增测试网段后退出，系统配置仍保留
- [ ] 跨 2 个网络服务的变更只弹 1 次授权
- [ ] 先在终端改系统配置，再在应用内应用变更，应在弹窗前被外部漂移拦截
- [ ] 单服务回滚后可再次撤销
- [ ] 内网 IP 查表能返回出口；域名多 IP 可切换；探测在 4 秒内返回

当前实现环境的自动化范围：解析器只读采集与 Stub 协调器测试已覆盖；真机提权写入、双网卡拓扑、公证 DMG 需人工补验。详见 [`docs/implementation-decisions.md`](./implementation-decisions.md) 的 D3、D10。

### 6.3 Stub 与真机不要混用

| 场景 | 用法 |
| --- | --- |
| 改 UI、复现漂移 / 孤儿 / Fake-IP | `./scripts/dev-run.sh --stub`，或 Debug 包加 `--stub` |
| 确认本机真实拓扑与只读展示 | `./scripts/dev-run.sh` 或 Release 包，不加 `--stub` |
| 确认写入、授权、回滚 | Release 包 + 冒烟清单，人工授权 |

---

## 7. 可选：Developer ID 签名与公证

个人自用不必配置证书。需要把包发给其他 Mac、并减少 Gatekeeper 拦截时，再启用公证流程。

先准备：

1. Apple Developer ID Application 证书，已导入本机钥匙串
2. `notarytool` 钥匙串配置档（profile 名称自定）

然后：

```bash
export DEVELOPER_ID_APP="Developer ID Application: <Name> (<TEAMID>)"
export NOTARY_PROFILE="<notary-profile-name>"
./scripts/package-app.sh --release
```

此时脚本会：

1. 构建通用二进制
2. 使用 Hardened Runtime 与时间戳做 Developer ID 签名
3. 生成带「应用程序」拖放窗口的 `dist/RouteKit-0.3.0-universal.dmg`
4. `notarytool submit --wait` 并 `stapler staple`
5. 写出 `dist/RouteKit-0.3.0-universal.dmg.sha256`

只设置 `DEVELOPER_ID_APP`、不设置 `NOTARY_PROFILE` 时，会做 Developer ID 签名，但跳过公证，仍交付 DMG。

公证依赖 Apple 账号与网络，本地日常打包测试不必走这一步。

---

## 8. 常见问题

**`未找到构建产物 RouteKit`**  
先单独执行 `swift build -c release`，确认 `.build/release/RouteKit` 或 `.build/apple/Products/Release/RouteKit` 存在。`--universal` 的通用二进制落在后者。

**`资源包缺少 Brand 目录`**  
单架构资源包把 `Brand` 放在 `RouteKit_RouteKitApp.bundle/Brand`；`--universal` 走 Xcode 构建，则在 `RouteKit_RouteKitApp.bundle/Contents/Resources/Brand`。打包脚本两种布局都接受。

**`缺少 .../icon/ICNS/RouteKitLight.icns`**  
打包依赖 `icon/` 中的成品 ICNS。确认浅色与深色图标都在仓库中且未被删改路径。

**`缺少命令: sips` / `iconutil` / `codesign`**  
这些命令来自 macOS 与 Command Line Tools。执行 `xcode-select --install`，或确认 `xcode-select -p` 指向有效的 CLT / Xcode。

**`check.sh` 失败，但 `swift test` 能过**  
`check.sh` 额外启用了 `-warnings-as-errors`，并检查模块边界与设计护栏。按失败步骤查看对应脚本输出。

**`swift test` 报 `no such module 'Testing'` 或 `_Testing_Foundation`**  
当前若只安装了 Command Line Tools，`xcode-select -p` 会指向 `/Library/Developer/CommandLineTools`。CLT 自带 `Testing.framework`，但默认 `swift test` 不会把它加入搜索路径。`./scripts/check.sh` 会自动补上 `-F` 与 rpath。若 CLT 的 `_Testing_Foundation.framework` 缺少 Swift 模块，脚本会在 `.build/routekit-clt-testing` 生成编译用 overlay 后再跑测试。单独执行 `swift test` 时请改走 `./scripts/check.sh`，或安装完整 Xcode 后执行 `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`。

**Release 包加了 `--stub` 仍读到真机网络**  
这是预期行为。Stub 装配只在 Debug 构建生效；Release 下标题仍可能显示 `[STUB 调试模式]`。改用 `./scripts/dev-run.sh --stub` 或 `./scripts/package-app.sh --debug` 后再加 `--stub`，并以数据目录是否为临时路径做最终确认。

**打开应用后读到了上次的本地配置**  
默认数据目录是 `~/Library/Application Support/RouteKit/`。打包验收若需干净环境，用上一节的 `ROUTEKIT_DATA_DIR` 指向临时目录。

**Gatekeeper 提示无法打开**  
本地 ad-hoc 包可右键「打开」，或清除 quarantine 属性。对外分发应走 Developer ID 签名与公证。

**写入时没有弹出授权，或授权框应用名异常**  
确认是从 `.app` Bundle 启动，而不是直接运行 `.build/.../RouteKit` 裸二进制。提权通道为 `/usr/bin/osascript`。

---

## 9. 最短命令清单

```bash
# 1. 自动化门禁
./scripts/check.sh

# 2. 安全看界面
./scripts/dev-run.sh --stub

# 3. 打本地 Release 包
./scripts/package-app.sh --release

# 4. 检查并启动
codesign --verify --deep --strict dist/RouteKit.app
open dist/RouteKit.app
```

真机写入验收继续按 [`docs/ops/smoke-test-checklist.md`](./ops/smoke-test-checklist.md) 勾选。
