# RouteKit 设计规范

macOS 14+ 原生桌面工具的视觉 Token、状态徽章与布局约定。实现收口于 `Sources/RouteKitApp/DesignSystem/`。

## 语义色

| Token | 用途 | 浅色 | 深色 |
| --- | --- | --- | --- |
| `active` | 已启用且内核命中 | 系统绿 | 系统绿 |
| `configuredInactive` | 已持久化，接口离线 | 灰蓝 | 灰蓝 |
| `disabled` | 已禁用，仅本地 | 次要标签色 | 次要标签色 |
| `unmanagedDiscovered` | 系统已有路由 | 系统蓝 | 系统蓝 |
| `drifted` | 外部漂移 | 琥珀 | 琥珀 |
| `orphanedService` | 服务缺失 | 红橙 | 红橙 |
| `fakeIP` | 代理 Fake-IP 警示 | 橙 | 橙 |
| `pending` | 待应用变更提示 | 系统强调色 | 系统强调色 |

禁止在 `DesignSystem/` 之外硬编码 `Color(red:)`、`Color(hex:)` 或 `#XXXXXX`。

## 排版

- 窗口默认：侧边栏 + 内容区 `NavigationSplitView`。
- IP / CIDR / 掩码 / 网关强制等宽数字：`.monospacedDigit()`。
- 标题使用系统 `.title2`，表格使用 `.body`，辅助说明使用 `.caption`。

## 间距

| Token | 值 |
| --- | --- |
| `xs` | 4 |
| `sm` | 8 |
| `md` | 12 |
| `lg` | 16 |
| `xl` | 24 |

## 状态徽章

`RouteStatusBadge` 按对账状态展示短标签。中文：已生效、等待接口、已禁用、系统已有、外部漂移、服务缺失。英文：Active、Waiting、Disabled、System、Drifted、Orphaned。

## 静态路由表列宽

默认窗口约 `1060×652`、侧边栏展开时，静态路由表按内容完整展示分配列宽，Token 收口于 `RouteKitTable`：

| 列 | min | ideal | max | 依据 |
| --- | --- | --- | --- | --- |
| 名称 | 120 | 128 | — | 用户命名，以及系统已有路由默认 CIDR 名称 |
| 网段 | 124 | 132 | 148 | 最长 IPv4 CIDR，如 `255.255.255.255/32` |
| 网关 | 108 | 116 | 128 | 最长 IPv4，如 `255.255.255.255` |
| 服务 | 60 | 64 | 108 | 常见服务名，如 `DL-DOCK` |
| 分组 | 44 | 56 | 96 | `分组 N` / `未分组` / `Ungrouped` |
| 状态 | 72 | 80 | 96 | 最长状态徽章 |
| 操作 | 228 | 240 | 252 | 最长按钮组合「以系统为准 / 编辑 / 改备注 / 删除」及英文 `Use System / Edit / Edit Note / Delete` |

窗口变宽时，多出的空间优先给名称列；操作列保持贴合按钮，避免删除后留白。

## 静态路由工具栏

搜索与分组筛选同处一行左侧：搜索框固定约 `180` 宽，分组菜单上限约 `168`。右侧为新增、批量改网关、导入导出与新建分组。筛选区与操作按钮之间用 `1×20` 竖向分隔线区分，多出的空间留在中间。选中具体分组时，「删除分组」紧挨分组菜单。

## 设置页

设置内容左对齐，宽度上限 `720`（`RouteKitSettings.contentMaxWidth`）。窗口横向拉宽时，分组卡片保持该上限，多出的空间留在右侧，避免标签与开关、步进器被拉到两端。数据目录路径使用卡片可用宽度，空间足够时单行展示。

设置提供中文 / English 切换，未选择时默认英文。切换后界面文案跟随所选语言，并写入 `AppPreferences.language`。

## 图标

功能图标一律使用 SF Symbols。品牌图标使用仓库 `icon/` 中的成品：浅色 / 深色应用图标、透明标志，以及菜单栏 `RouteKitTemplate`。`scripts/package-app.sh` 直接打包 `icon/ICNS/RouteKitLight.icns` 与 `RouteKitDark.icns`，不依赖 `actool`。

## 外观

设置提供浅色、深色、跟随系统三种外观，默认跟随系统。切换后窗口、菜单栏模板图标与程序坞图标一起更新；跟随系统时随系统外观变化。

## 主界面版本

主窗口侧边栏左下角以 `.caption`、次要标签色和 `.monospacedDigit()` 显示当前应用营销版本。版本号取自运行中 Bundle 的 `CFBundleShortVersionString`（由仓库根目录 `VERSION` 写入 Info.plist）；缺失或仍为模板占位时，回退到与 `VERSION` 同步的 `AppVersion.marketing`。展示版本号本身，不另造硬编码版本。

## 调试态

`#if DEBUG` 且 `--stub` 时，窗口标题附加调试徽章：英文 `[STUB Debug Mode]`，中文 `[STUB 调试模式]`。
