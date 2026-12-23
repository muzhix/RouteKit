import Foundation
import RouteKitDomain

enum Strings {
    static let appName = "RouteKit"
    static let stubBadge = "[STUB 调试模式]"
    static let sidebarStaticRoutes = "静态路由"
    static let sidebarKernel = "系统路由表"
    static let sidebarInterfaces = "网络接口"
    static let sidebarDiagnostics = "路由诊断"
    static let sidebarSnapshots = "快照与审计"
    static let sidebarSettings = "设置"
    static let refresh = "刷新"
    static let applyChanges = "应用变更"
    static let discardChanges = "放弃变更"
    static let pendingBanner = "有未应用的系统级变更"
    static let addRoute = "新增路由"
    static let saveAndApply = "保存并立即应用"
    static let saveToPending = "保存到待应用"
    static let cancel = "取消"
    static let emptyRoutes = "暂无托管路由"
    static let diagnosticsPlaceholder = "输入 IPv4 或域名"
    static let probe = "连通性探测"
    static let fakeIPWarning = "疑似命中代理 Fake-IP，流量由代理虚拟网卡接管"
    static let menuBarToggle = "显示菜单栏快捷入口"
    static let hideNoise = "隐藏广播/组播噪点"
    static let openDataDir = "数据目录"
    static let rollback = "回滚"
    static let importJSON = "导入 JSON"
    static let exportJSON = "导出 JSON"
    static let quitApply = "应用并退出"
    static let quitDiscard = "放弃变更并退出"
    static let pendingQuitMessage = "仍有未应用的路由变更。"

    static func errorMessage(_ error: RouteKitError) -> String {
        switch error {
        case .invalidIPv4: return "IPv4 地址不合法"
        case .nonzeroHostBits(_, let suggested): return "主机位非零，建议归零为 \(suggested)"
        case .defaultRouteForbidden: return "禁止写入默认路由"
        case .invalidGateway: return "网关不合法"
        case .duplicateEnabled: return "同一服务已启用集合中网段重复"
        case .serviceMissing: return "网络服务不存在"
        case .parseServiceListFailed: return "解析网络服务列表失败"
        case .parseAdditionalRoutesUnexpected: return "解析永久路由失败，已中止写入"
        case .parseKernelTableFailed: return "解析内核路由表失败"
        case .parseRouteLookupFailed: return "解析路由查表失败"
        case .parsePingFailed: return "解析探测结果失败"
        case .externalDrift: return "检测到外部漂移，已在授权前拦截"
        case .userCancelled: return "已取消管理员授权"
        case .privilegeExecutionFailed: return "提权写入失败"
        case .partialFailure: return "部分服务写入失败"
        case .snapshotWriteFailed: return "快照写入失败，已中止"
        case .checksumMismatch: return "快照校验和不匹配，拒绝回滚"
        case .unsupportedSchema: return "配置版本过高，拒绝覆盖"
        case .dnsIPv6Only, .dnsFailed: return "仅解析到 IPv6 或域名解析失败，当前版本仅支持 IPv4 路由诊断"
        case .routeUnreachable: return "路由不可达"
        case .io(let message): return message
        case .transactionBusy: return "已有写入事务进行中"
        case .pendingConflict: return "存在未应用变更，请先在主窗口处理"
        case .orphanedCannotEnable: return "服务缺失路由不能直接启用"
        case .configCorrupted(let path): return "本地配置损坏，已隔离到 \(path)"
        }
    }

    static func statusLabel(_ status: ReconcileStatus) -> String {
        switch status {
        case .active: return "已生效"
        case .configuredInactive: return "等待接口"
        case .disabled: return "已禁用"
        case .unmanagedDiscovered: return "系统已有"
        case .drifted: return "外部漂移"
        case .orphanedService: return "服务缺失"
        }
    }
}
