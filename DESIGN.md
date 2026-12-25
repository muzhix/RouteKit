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

`RouteStatusBadge` 按对账状态展示短标签：已生效、等待接口、已禁用、系统已有、外部漂移、服务缺失。

## 设置页

设置内容左对齐，宽度上限 `720`（`RouteKitSettings.contentMaxWidth`）。窗口横向拉宽时，分组卡片保持该上限，多出的空间留在右侧，避免标签与开关、步进器被拉到两端。数据目录路径使用卡片可用宽度，空间足够时单行展示。

## 图标

功能图标一律使用 SF Symbols。品牌图标使用仓库 `icon/` 中的成品：浅色 / 深色应用图标、透明标志，以及菜单栏 `RouteKitTemplate`。`scripts/package-app.sh` 直接打包 `icon/ICNS/RouteKitLight.icns` 与 `RouteKitDark.icns`，不依赖 `actool`。

## 外观

设置提供浅色、深色、跟随系统三种外观，默认跟随系统。切换后窗口、菜单栏模板图标与程序坞图标一起更新；跟随系统时随系统外观变化。

## 调试态

`#if DEBUG` 且 `--stub` 时，窗口标题附加 `[STUB 调试模式]`。
