import RouteKitDomain
import SwiftUI

enum RouteKitColor {
    static let active = Color.green
    static let configuredInactive = Color.blue.opacity(0.55)
    static let disabled = Color.secondary
    static let unmanagedDiscovered = Color.blue
    static let drifted = Color.orange
    static let orphanedService = Color.red
    static let fakeIP = Color.orange
    static let pending = Color.accentColor
    static let toolbarSeparator = Color.secondary.opacity(0.35)

    static func status(_ status: ReconcileStatus) -> Color {
        switch status {
        case .active: return active
        case .configuredInactive: return configuredInactive
        case .disabled: return disabled
        case .unmanagedDiscovered: return unmanagedDiscovered
        case .drifted: return drifted
        case .orphanedService: return orphanedService
        }
    }
}

enum RouteKitSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
}

enum RouteKitTypography {
    static let mono = Font.body.monospacedDigit()
}

enum RouteKitToolbar {
    /// 静态路由页搜索框固定宽度，避免拉满整行。
    static let searchWidth: CGFloat = 180
    /// 分组筛选菜单上限，长分组名截断，避免挤占右侧操作按钮。
    static let groupFilterMaxWidth: CGFloat = 168
    static let dividerHeight: CGFloat = 20
}

enum RouteKitSettings {
    /// 设置页内容上限。窗口再宽也不继续拉长标签与控件的间距。
    static let contentMaxWidth: CGFloat = 720
}

enum RouteKitTable {
    /// 名称需完整显示用户命名，以及系统已有路由默认的 CIDR 名称。
    static let routeNameMin: CGFloat = 120
    static let routeNameIdeal: CGFloat = 128
    /// 网段需完整显示最长 IPv4 CIDR，例如 `255.255.255.255/32`。
    static let routeCIDRMin: CGFloat = 124
    static let routeCIDRIdeal: CGFloat = 132
    static let routeCIDRMax: CGFloat = 148
    /// 网关需完整显示最长 IPv4，例如 `255.255.255.255`。
    static let routeGatewayMin: CGFloat = 108
    static let routeGatewayIdeal: CGFloat = 116
    static let routeGatewayMax: CGFloat = 128
    static let routeServiceMin: CGFloat = 60
    static let routeServiceIdeal: CGFloat = 64
    static let routeServiceMax: CGFloat = 108
    static let routeGroupMin: CGFloat = 44
    static let routeGroupIdeal: CGFloat = 56
    static let routeGroupMax: CGFloat = 96
    /// 状态列容纳最长徽章「等待接口 / 外部漂移 / 服务缺失 / 系统已有」及英文 Orphaned / Waiting。
    static let routeStatusMin: CGFloat = 72
    static let routeStatusIdeal: CGFloat = 80
    static let routeStatusMax: CGFloat = 96
    /// 操作列按最长按钮组合「以系统为准 / 编辑 / 改备注 / 删除」及英文 Use System / Edit / Edit Note / Delete 收紧。
    static let routeActionsMin: CGFloat = 228
    static let routeActionsIdeal: CGFloat = 240
    static let routeActionsMax: CGFloat = 252
}
