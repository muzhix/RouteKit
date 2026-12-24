# RouteKit · macOS 图标

一条竖直主路向右分出支路，三个端点勾勒小写 r。浅色版使用瓷白底，深色版使用午夜蓝底。两版都以蓝色标识主路，以薄荷绿标识分支出口。

## 在 Xcode 中使用

1. 将 RouteKit.xcassets 拖入项目并勾选 macOS 目标。若项目里已有 AppIcon，先备份，再选择需要的图标集导入，避免同名。
2. 在目标的 App Icons Source 里选 AppIcon（浅色）或 AppIconDark（深色）。这是两套独立备选图标，默认不随外观自动切换。
3. 菜单栏使用 RouteKitTemplate，已包含 20 × 20 和 40 × 40 两档透明 PNG。模板由系统着色，浅色和深色菜单栏共用。

SwiftUI 示例（放入 App 的 body 内）

```swift
MenuBarExtra {
    Button("退出 RouteKit") { NSApplication.shared.terminate(nil) }
} label: {
    Image("RouteKitTemplate").renderingMode(.template)
}
```

## 其他格式

- ICNS 目录提供两套多分辨率 macOS 图标。
- PNG 目录提供 1024 × 1024 应用图标与透明底彩色、黑色、白色标志。
- SVG 目录提供可编辑的矢量源文件。小尺寸图标的端点和线条已单独加粗，建议使用资源目录中的成品。
