import Foundation
import RouteKitCore
import RouteKitDomain

enum Strings {
    /// UI 当前语言。由 `AppModel` 在主线程写入；未选择时默认英文。
    nonisolated(unsafe) static var language: AppLanguage = .english

    private static func t(_ english: String, _ chinese: String) -> String {
        language == .chinese ? chinese : english
    }

    static var appName: String { "RouteKit" }
    static var stubBadge: String { t("[STUB Debug Mode]", "[STUB 调试模式]") }
    static var sidebarStaticRoutes: String { t("Static Routes", "静态路由") }
    static var sidebarKernel: String { t("Kernel Routing Table", "系统路由表") }
    static var sidebarInterfaces: String { t("Network Interfaces", "网络接口") }
    static var sidebarDiagnostics: String { t("Route Diagnostics", "路由诊断") }
    static var sidebarSnapshots: String { t("Snapshots & Audit", "快照与审计") }
    static var sidebarSettings: String { t("Settings", "设置") }
    static var refresh: String { t("Refresh", "刷新") }
    static var applyChanges: String { t("Apply Changes", "应用变更") }
    static var discardChanges: String { t("Discard Changes", "放弃变更") }
    static var pendingBanner: String { t("Unapplied system-level changes", "有未应用的系统级变更") }
    static var viewDiff: String { t("View Diff", "查看差异") }
    static var pendingPreviewTitle: String { t("Pending Change Diff", "待应用变更差异") }
    static var pendingPreviewHint: String {
        t(
            "Changes to write, grouped by Network Service. You can cancel individual items.",
            "按网络服务列出即将写入的变更。可逐条取消应用。"
        )
    }
    static var pendingPreviewEmpty: String { t("No pending changes", "当前没有待应用变更") }
    static var pendingPreviewUnchanged: String {
        t("Target set matches the baseline for this service", "该服务目标集合与基线一致")
    }
    static var pendingAdded: String { t("Added", "新增") }
    static var pendingRemoved: String { t("Removed", "移除") }
    static var pendingModified: String { t("Modified", "修改") }
    static var pendingCancelItem: String { t("Cancel Item", "取消应用") }
    static var pendingPreviousGateway: String { t("Previous gateway", "原网关") }
    static var pendingApplyResult: String { t("Latest apply result", "最近一次应用结果") }
    static var pendingAuthCancelled: String {
        t("Authorization cancelled; pending changes kept", "用户取消授权，待应用变更已保留")
    }
    static var pendingPreflightFailed: String { t("Preflight failed; authorization was not requested", "预检失败，未触发授权") }
    static var pendingRollbackService: String { t("Roll back this service", "回滚该服务") }
    static var succeeded: String { t("Succeeded", "成功") }
    static var failed: String { t("Failed", "失败") }
    static var addRoute: String { t("Add Route", "新增路由") }
    static var editRoute: String { t("Edit Route", "编辑路由") }
    static var newGroup: String { t("New Group", "新建分组") }
    static var groupName: String { t("Group name", "分组名称") }
    static var allGroups: String { t("All", "全部") }
    static var ungrouped: String { t("Ungrouped", "未分组") }
    static var group: String { t("Group", "分组") }
    static var deleteGroup: String { t("Delete Group", "删除分组") }
    static var create: String { t("Create", "创建") }
    static var deleteGroupMessage: String {
        t("Routes in this group will become ungrouped.", "删除后，该分组下的路由会变为未分组。")
    }
    static var saveAndApply: String { t("Save and Apply Now", "保存并立即应用") }
    static var saveToPending: String { t("Save to Pending", "保存到待应用") }
    static var cancel: String { t("Cancel", "取消") }
    static var save: String { t("Save", "保存") }
    static var emptyRoutes: String { t("No managed routes", "暂无托管路由") }
    static var emptyGroupRoutes: String { t("No routes in this group", "当前分组下暂无路由") }
    static var diagnosticsPlaceholder: String { t("Enter an IPv4 address or domain", "输入 IPv4 或域名") }
    static var lookup: String { t("Look Up", "查表") }
    static var probe: String { t("Connectivity Probe", "连通性探测") }
    static var cancelProbe: String { t("Cancel Probe", "取消探测") }
    static var fakeIPWarning: String {
        t(
            "Likely proxy Fake-IP; traffic is taken over by the proxy virtual interface",
            "疑似命中代理 Fake-IP，流量由代理虚拟网卡接管"
        )
    }
    static var menuBarToggle: String { t("Show menu bar shortcut", "显示菜单栏快捷入口") }
    static var menuBarToggleHint: String {
        t(
            "Shows a shortcut in the menu bar. Off by default; closing the main window quits the app.",
            "开启后在菜单栏显示快捷入口。默认关闭，关闭主窗口即退出应用。"
        )
    }
    static var appearanceStyle: String { t("Appearance", "外观") }
    static var appearanceStyleHint: String {
        t(
            "Defaults to matching the system. Switching updates the window, menu bar icon, and Dock icon together.",
            "默认跟随系统。切换后窗口、菜单栏图标与程序坞图标会一起更新。"
        )
    }
    static var appearanceSystem: String { t("System", "跟随系统") }
    static var appearanceLight: String { t("Light", "浅色") }
    static var appearanceDark: String { t("Dark", "深色") }
    static var languageTitle: String { t("Language", "语言") }
    static var languageHint: String {
        t("Defaults to English. The interface follows the selected language.", "未选择时默认英文。切换后界面文案跟随所选语言。")
    }
    static var languageEnglish: String { "English" }
    static var languageChinese: String { "中文" }
    static var hideNoise: String { t("Hide broadcast/multicast noise", "隐藏广播/组播噪点") }
    static var hideNoiseHint: String {
        t("Hide broadcast, multicast, and similar noise routes in the kernel routing table.", "在系统路由表中隐藏广播、组播等噪点路由。")
    }
    static var snapshotRetention: String { t("Snapshot retention count", "快照保留数量") }
    static var snapshotRetentionHint: String {
        t(
            "Older Config Snapshots beyond this count are cleaned up after the next write.",
            "超出数量后，较旧的配置快照会在下次写入后被清理。"
        )
    }
    static var openDataDir: String { t("Data Directory", "数据目录") }
    static var copyPath: String { t("Copy Path", "复制路径") }
    static var copiedPath: String { t("Copied", "已复制") }
    static var revealInFinder: String { t("Show in Finder", "在 Finder 中显示") }
    static var stubDataDirHint: String {
        t(
            "Stub debug mode writes to a temporary directory and does not change this Mac’s real configuration.",
            "当前为 Stub 调试模式，数据写入临时目录，不会改动本机真实配置。"
        )
    }
    static var settingsSectionInterface: String { t("Interface", "界面") }
    static var settingsSectionKernel: String { t("Kernel Routing Table", "系统路由表") }
    static var settingsSectionSnapshots: String { t("Snapshots & Audit", "快照与审计") }
    static var rollback: String { t("Roll Back", "回滚") }
    static var importJSON: String { t("Import JSON", "导入 JSON") }
    static var exportJSON: String { t("Export JSON", "导出 JSON") }
    static var quitApply: String { t("Apply and Quit", "应用并退出") }
    static var quitDiscard: String { t("Discard Changes and Quit", "放弃变更并退出") }
    static var pendingQuitMessage: String { t("There are unapplied route changes.", "仍有未应用的路由变更。") }
    static var pendingQuitInformative: String {
        t(
            "Unapplied system-level changes must be handled before closing the window or quitting.",
            "关闭窗口或退出前需要处理未应用的系统级变更。"
        )
    }
    static var restoreFromSnapshot: String {
        t("Restore local metadata from the latest verified snapshot", "从最近一份校验通过的快照恢复本地元数据")
    }
    static var reinitializeEmpty: String { t("Reinitialize with empty metadata", "以空白元数据重新初始化") }
    static var driftInterceptTitle: String {
        t("External Drift detected; blocked before authorization", "检测到外部漂移，已在授权前拦截")
    }
    static var refreshKeepExternal: String { t("Refresh and keep external routes", "刷新并保留外部路由") }
    static var search: String { t("Search", "搜索") }
    static var batchReplaceGateway: String { t("Batch Replace Gateway", "批量改网关") }
    static var batchRebindOrphans: String { t("Batch Rebind Orphaned Routes", "批量重绑孤儿路由") }
    static var editLocalMetadata: String { t("Edit Local Metadata", "编辑本地元数据") }
    static var name: String { t("Name", "名称") }
    static var note: String { t("Note", "备注") }
    static var duplicateConflictTitle: String { t("Same-prefix conflict", "同网段冲突") }
    static var disableOldEnableNew: String { t("Disable the old route and enable the new one", "禁用旧规则并启用新规则") }
    static var duplicateConflictMessage: String {
        t(
            "This prefix already exists in the enabled set for the same service. You can switch exclusively in one step.",
            "同一服务已启用集合中该网段已存在，可一键互斥切换。"
        )
    }
    static var singleIP: String { t("Single IP", "单个 IP") }
    static var target: String { t("Target", "目标") }
    static var prefixOrMask: String { t("Prefix or mask", "前缀或掩码") }
    static var gateway: String { t("Gateway", "网关") }
    static var networkService: String { t("Network Service", "网络服务") }
    static var cidr: String { t("CIDR", "网段") }
    static var service: String { t("Service", "服务") }
    static var status: String { t("Status", "状态") }
    static var actions: String { t("Actions", "操作") }
    static var destination: String { t("Destination", "目标") }
    static var interfaceName: String { t("Interface", "接口") }
    static var flags: String { t("Flags", "标志") }
    static var origin: String { t("Origin", "来源") }
    static var allInterfaces: String { t("All Interfaces", "全部接口") }
    static var kernelSearchPlaceholder: String {
        t("Search CIDR / gateway / interface / service", "搜索网段 / 网关 / 接口 / 服务")
    }
    static var disable: String { t("Disable", "禁用") }
    static var enable: String { t("Enable", "启用") }
    static var rebind: String { t("Rebind", "重绑") }
    static var useSystem: String { t("Use System", "以系统为准") }
    static var edit: String { t("Edit", "编辑") }
    static var editNote: String { t("Edit Note", "改备注") }
    static var delete: String { t("Delete", "删除") }
    static var previousGateway: String { t("Current gateway", "原网关") }
    static var newGateway: String { t("New gateway", "新网关") }
    static var replaceAndStage: String { t("Replace and Stage", "替换并暂存") }
    static var importExportTitle: String { t("JSON Import / Export", "JSON 导入导出") }
    static var pickImportFile: String { t("Choose Import File", "选择导入文件") }
    static var missingServiceMustMap: String {
        t("Missing services must be mapped to a local Network Service:", "缺失服务必须映射到本机已有服务：")
    }
    static var pleaseSelect: String { t("Please select", "请选择") }
    static var skip: String { t("Skip", "跳过") }
    static var importAdded: String { t("Added", "新增") }
    static var importChanged: String { t("Changed", "变更") }
    static var importUnchanged: String { t("Unchanged", "未变化") }
    static var confirmImportDisabled: String { t("Import as Disabled", "确认导入为禁用") }
    static var none: String { t("None", "无") }
    static var pendingMapping: String { t(" (needs mapping)", "（待映射）") }
    static var menuBarPendingHint: String {
        t("Unapplied changes exist. Return to the main window to handle them.", "存在未应用变更，请回到主窗口处理")
    }
    static var openMainWindow: String { t("Open Main Window", "打开主窗口") }
    static var quickLookup: String { t("Quick Lookup", "快速查表") }
    static var diagnose: String { t("Diagnose", "诊断") }
    static var defaultEgress: String { t("Default Egress", "默认出口") }
    static var disabledInSystem: String { t("Disabled", "已停用") }
    static var noneValue: String { t("none", "无") }
    static var diagStatus: String { t("Status", "状态") }
    static var diagTarget: String { t("Target", "目标") }
    static var diagHit: String { t("Match", "命中") }
    static var diagGateway: String { t("Gateway", "网关") }
    static var diagInterface: String { t("Interface", "接口") }
    static var diagService: String { t("Service", "服务") }
    static var diagManagedRoute: String { t("Managed Route", "托管路由") }
    static var snapshotBeforeRoutes: String { t("Before write (beforeSystemRoutes)", "写前 beforeSystemRoutes") }
    static var currentPersistentRoutes: String { t("Current Persistent Static Routes", "当前系统永久路由") }
    static var diff: String { t("Diff", "差异") }
    static var snapshotMatches: String {
        t("Current system routes match the snapshot’s pre-write set", "当前系统路由与快照写前集合一致")
    }
    static var selectSnapshotToCompare: String {
        t("Select a snapshot to compare with current system routes", "选择一份快照以对比当前系统路由")
    }
    static var auditLog: String { t("Audit Log", "审计日志") }
    static var emptyParen: String { t("(empty)", "（空）") }
    static var orphanRebindTitle: String { t("Batch Rebind Orphaned Routes", "批量重绑服务缺失路由") }
    static var orphanRebindHint: String {
        t(
            "These Managed Routes are bound to a Network Service that no longer exists and cannot be enabled directly. Choose a target service to rebind, or delete the records.",
            "这些托管路由绑定的网络服务已不存在，禁止直接启用。请选择目标服务后批量重绑，或删除记录。"
        )
    }
    static var rebindTo: String { t("Rebind to", "重绑到") }
    static var deleteSelected: String { t("Delete Selected", "删除所选") }
    static var batchRebind: String { t("Batch Rebind", "批量重绑") }
    static var dnsIPv4OnlyHint: String {
        t(
            "Only IPv6 was resolved, or domain resolution failed. This version supports IPv4 Route Diagnostics only.",
            "仅解析到 IPv6 或域名解析失败，当前版本仅支持 IPv4 路由诊断"
        )
    }
    static var dnsFailed: String { t("Domain resolution failed", "域名解析失败") }
    static var routeUnreachable: String { t("Route unreachable", "路由不可达") }
    static var probeFailed: String { t("Probe failed", "探测失败") }
    static var probeCancelled: String { t("Probe cancelled", "探测已取消") }
    static var probeNoResponse: String { t("No ICMP response", "无 ICMP 响应") }
    static var readAfterWriteFailed: String { t("Read-after-write verify failed", "读后校验失败") }
    static var readAfterWriteReadFailed: String { t("Read-after-write read failed", "读后校验读取失败") }
    static var writeFailed: String { t("Write failed", "写入失败") }
    static var groupNameEmpty: String { t("Group name cannot be empty", "分组名称不能为空") }
    static var groupNameExists: String { t("Group name already exists", "分组名称已存在") }
    static var noVerifiedSnapshot: String {
        t("No verified snapshot is available for recovery", "没有校验通过的快照可用于恢复")
    }

    static func defaultGroupName(_ index: Int) -> String {
        t("Group \(index)", "分组 \(index)")
    }

    static func snapshotCompareTitle(_ serviceName: String) -> String {
        t("Snapshot compare: \(serviceName)", "快照对比：\(serviceName)")
    }

    static func currentlyExtra(_ routes: String) -> String {
        t("Currently extra \(routes)", "当前多出 \(routes)")
    }

    static func currentlyMissing(_ routes: String) -> String {
        t("Currently missing \(routes)", "当前缺少 \(routes)")
    }

    static func gatewayChanged(_ routes: String) -> String {
        t("Gateway changed \(routes)", "网关变化 \(routes)")
    }

    static func driftAdded(_ routes: String) -> String {
        t("Added: \(routes)", "新增：\(routes)")
    }

    static func driftRemoved(_ routes: String) -> String {
        t("Removed: \(routes)", "删除：\(routes)")
    }

    static func driftModified(_ routes: String) -> String {
        t("Modified: \(routes)", "修改：\(routes)")
    }

    static func importSectionTitle(_ title: String, count: Int) -> String {
        t("\(title) (\(count))", "\(title)（\(count)）")
    }

    static func importPreviewRow(
        name: String,
        cidr: String,
        gateway: String,
        service: String,
        missing: Bool
    ) -> String {
        let suffix = missing ? pendingMapping : ""
        return t(
            "\(name) \(cidr) gateway \(gateway) → \(service)\(suffix)",
            "\(name) \(cidr) 网关 \(gateway) → \(service)\(suffix)"
        )
    }

    static func interfaceAddressLine(ip: String, gateway: String) -> String {
        t("IP \(ip)  Gateway \(gateway)", "IP \(ip)  网关 \(gateway)")
    }

    static func interfaceStatusLine(linkStatus: String, persistentRouteCount: Int) -> String {
        t(
            "Link \(linkStatus) · Persistent routes \(persistentRouteCount)",
            "连接态 \(linkStatus) · 永久路由 \(persistentRouteCount)"
        )
    }

    static func icmpBlockedHint(service: String, interface: String) -> String {
        t(
            "Route matched to \(service) (\(interface)), but the target did not respond to ICMP (ping may be blocked or filtered).",
            "路由已匹配至 \(service) (\(interface))，但目标无 ICMP 响应（可能禁 ping 或受防火墙限制）"
        )
    }

    static func probeReachable(received: Int, sent: Int, avg: String) -> String {
        t(
            "Reachable (\(received)/\(sent), avg \(avg) ms)",
            "可达（\(received)/\(sent)，平均 \(avg) ms）"
        )
    }

    static func configCorruptedWarning(_ path: String) -> String {
        t(
            "Local config is corrupted and was isolated to \(path). Restore local metadata from the latest verified snapshot, or reinitialize with empty metadata.",
            "本地配置损坏，已隔离到 \(path)。请选择从最近一份校验通过的快照恢复本地元数据，或以空白元数据重新初始化。"
        )
    }

    static func snapshotMissing(_ id: String) -> String {
        t("Snapshot not found: \(id)", "快照不存在: \(id)")
    }

    static func overlapWarning(_ cidr: String) -> String {
        t(
            "Overlaps enabled route \(cidr); longest prefix wins",
            "与已启用路由 \(cidr) 重叠，最长前缀优先"
        )
    }

    static func errorMessage(_ error: RouteKitError) -> String {
        switch error {
        case .invalidIPv4: return t("Invalid IPv4 address", "IPv4 地址不合法")
        case .nonzeroHostBits(_, let suggested):
            return t("Host bits are non-zero; suggested network is \(suggested)", "主机位非零，建议归零为 \(suggested)")
        case .defaultRouteForbidden: return t("Writing the default route is forbidden", "禁止写入默认路由")
        case .invalidGateway: return t("Invalid gateway", "网关不合法")
        case .duplicateEnabled: return t("Prefix already exists in the enabled set for this service", "同一服务已启用集合中网段重复")
        case .serviceMissing: return t("Network Service does not exist", "网络服务不存在")
        case .parseServiceListFailed: return t("Failed to parse the Network Service list", "解析网络服务列表失败")
        case .parseAdditionalRoutesUnexpected:
            return t("Failed to parse Persistent Static Routes; write aborted", "解析永久路由失败，已中止写入")
        case .parseKernelTableFailed: return t("Failed to parse the kernel routing table", "解析内核路由表失败")
        case .parseRouteLookupFailed: return t("Failed to parse the route lookup", "解析路由查表失败")
        case .parsePingFailed: return t("Failed to parse the probe result", "解析探测结果失败")
        case .externalDrift: return t("External Drift detected; blocked before authorization", "检测到外部漂移，已在授权前拦截")
        case .userCancelled: return t("Administrator authorization cancelled", "已取消管理员授权")
        case .privilegeExecutionFailed: return t("Privileged write failed", "提权写入失败")
        case .partialFailure: return t("Some services failed to write", "部分服务写入失败")
        case .snapshotWriteFailed: return t("Snapshot write failed; aborted", "快照写入失败，已中止")
        case .checksumMismatch: return t("Snapshot checksum mismatch; rollback refused", "快照校验和不匹配，拒绝回滚")
        case .unsupportedSchema: return t("Config schema is too new; overwrite refused", "配置版本过高，拒绝覆盖")
        case .dnsIPv6Only, .dnsFailed: return dnsIPv4OnlyHint
        case .routeUnreachable: return routeUnreachable
        case .io(let message): return localizedIOMessage(message)
        case .transactionBusy: return t("A write transaction is already running", "已有写入事务进行中")
        case .pendingConflict: return t("Unapplied changes exist; handle them in the main window first", "存在未应用变更，请先在主窗口处理")
        case .orphanedCannotEnable: return t("An Orphaned Route cannot be enabled directly", "服务缺失路由不能直接启用")
        case .configCorrupted(let path): return t("Local config is corrupted and isolated to \(path)", "本地配置损坏，已隔离到 \(path)")
        }
    }

    static func validationMessage(_ issue: ValidationIssue) -> String {
        switch issue.code {
        case "RK_VALID_INVALID_IPV4":
            return t("Target is not a valid IPv4 address", "目标地址不是合法 IPv4")
        case "RK_VALID_INVALID_MASK":
            return t("Invalid subnet mask", "子网掩码不合法")
        case "RK_VALID_INVALID_PREFIX":
            return t("Invalid prefix length", "前缀长度不合法")
        case "RK_VALID_NORMALIZE_FAILED":
            return t("Unable to normalize the network", "无法规范化网段")
        case "RK_VALID_NONZERO_HOST_BITS":
            let suggested = issue.suggestedNetwork ?? ""
            return t(
                "Non-zero host bits; suggested network is \(suggested)",
                "存在非零主机位，建议归零为 \(suggested)"
            )
        case "RK_VALID_DEFAULT_ROUTE_FORBIDDEN":
            return t("Writing default route 0.0.0.0/0 is forbidden", "禁止写入默认路由 0.0.0.0/0")
        case "RK_VALID_INVALID_GATEWAY":
            return t("Gateway must be a valid unicast IPv4 address", "网关须为合法单播 IPv4")
        case "RK_VALID_SERVICE_MISSING":
            return t("The bound Network Service does not exist on this Mac", "绑定的网络服务在本机不存在")
        case "RK_VALID_DUPLICATE_ENABLED":
            return t("This prefix already exists in the enabled set for the same service", "同一服务已启用集合中该网段已存在")
        case "RK_VALID_OVERLAP":
            return overlapWarning(issue.suggestedNetwork ?? "")
        default:
            return issue.message
        }
    }

    static func statusLabel(_ status: ReconcileStatus) -> String {
        switch status {
        case .active: return t("Active", "已生效")
        case .configuredInactive: return t("Waiting", "等待接口")
        case .disabled: return t("Disabled", "已禁用")
        case .unmanagedDiscovered: return t("System", "系统已有")
        case .drifted: return t("Drifted", "外部漂移")
        case .orphanedService: return t("Orphaned", "服务缺失")
        }
    }

    static func originLabel(_ origin: RouteOrigin) -> String {
        switch origin {
        case .staticManaged: return t("Managed static", "静态路由")
        case .systemDefault: return t("System default", "系统默认出口")
        case .interfaceDefault: return t("Interface default", "接口默认路由")
        case .vpnOrTunnel: return t("VPN / TUN", "VPN / TUN 路由")
        case .direct: return t("Direct / loopback", "直连 / 环回网络")
        case .staticUnmanaged: return t("Other static", "其他静态路由")
        case .other: return t("System route", "系统路由")
        }
    }

    static func linkStatusLabel(_ status: LinkStatus) -> String {
        switch status {
        case .connected: return t("Connected", "已连接")
        case .disconnected: return t("Disconnected", "未连接")
        case .unavailable: return t("Unavailable", "不可用")
        }
    }

    static func diagnosticStatusLabel(_ status: String) -> String {
        switch status {
        case "matched": return t("Matched", "已命中")
        case "unreachable": return t("Unreachable", "不可达")
        case "ipv6_only": return t("IPv6 only", "仅 IPv6")
        case "dns_failed": return t("DNS failed", "解析失败")
        case "error": return t("Error", "错误")
        default: return status
        }
    }

    static func diagnosticMessage(_ result: RouteDiagnosticResult) -> String? {
        switch result.status {
        case "ipv6_only":
            return dnsIPv4OnlyHint
        case "dns_failed":
            return result.message == "域名解析失败" ? dnsFailed : dnsIPv4OnlyHint
        case "unreachable":
            return routeUnreachable
        case "matched":
            return result.isProxyFakeIP ? fakeIPWarning : nil
        default:
            return result.message.map(localizedCoreMessage)
        }
    }

    static func probeSummary(_ probe: ConnectivityProbe) -> String {
        switch probe.state {
        case .cancelled:
            return probeCancelled
        case .noResponse:
            return probeNoResponse
        case .completed:
            let avg = probe.avgLatencyMs.map { String(format: "%.1f", $0) } ?? "-"
            return probeReachable(received: probe.received, sent: probe.sent, avg: avg)
        case .idle, .running:
            return localizedCoreMessage(probe.summary)
        }
    }

    static func applyServiceMessage(_ message: String) -> String {
        localizedCoreMessage(message)
    }

    static func localizedCoreMessage(_ message: String) -> String {
        switch message {
        case "仅解析到 IPv6 或域名解析失败，当前版本仅支持 IPv4 路由诊断":
            return dnsIPv4OnlyHint
        case "域名解析失败":
            return dnsFailed
        case "路由不可达":
            return routeUnreachable
        case "探测失败":
            return probeFailed
        case "探测已取消":
            return probeCancelled
        case "无 ICMP 响应":
            return probeNoResponse
        case "可达":
            return t("Reachable", "可达")
        case "读后校验失败":
            return readAfterWriteFailed
        case "读后校验读取失败":
            return readAfterWriteReadFailed
        case "写入失败":
            return writeFailed
        case "部分服务写入失败":
            return t("Some services failed to write", "部分服务写入失败")
        case "疑似命中代理 Fake-IP，流量由代理虚拟网卡接管":
            return fakeIPWarning
        default:
            if message.hasPrefix("可达（") { return localizedProbeReachable(message) }
            return localizedIOMessage(message)
        }
    }

    static func localizedIOMessage(_ message: String) -> String {
        switch message {
        case "分组名称不能为空": return groupNameEmpty
        case "分组名称已存在": return groupNameExists
        case "没有校验通过的快照可用于恢复": return noVerifiedSnapshot
        default:
            if message.hasPrefix("快照不存在: ") {
                return snapshotMissing(String(message.dropFirst("快照不存在: ".count)))
            }
            return message
        }
    }

    private static func localizedProbeReachable(_ message: String) -> String {
        // 可达（3/3，平均 4.2 ms）
        let trimmed = message.dropFirst("可达（".count).dropLast(message.hasSuffix("）") ? 1 : 0)
        let parts = trimmed.split(separator: "，")
        guard parts.count == 2 else { return language == .chinese ? message : message }
        let counts = parts[0].split(separator: "/")
        guard counts.count == 2, let received = Int(counts[0]), let sent = Int(counts[1]) else {
            return message
        }
        let avg = parts[1].replacingOccurrences(of: "平均 ", with: "").replacingOccurrences(of: " ms", with: "")
        return probeReachable(received: received, sent: sent, avg: avg)
    }
}
