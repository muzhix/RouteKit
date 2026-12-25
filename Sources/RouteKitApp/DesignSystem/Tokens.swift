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

enum RouteKitSettings {
    /// 设置页内容上限。窗口再宽也不继续拉长标签与控件的间距。
    static let contentMaxWidth: CGFloat = 720
}
