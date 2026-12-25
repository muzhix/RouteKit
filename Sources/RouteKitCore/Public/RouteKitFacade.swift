import Foundation
import RouteKitDomain

public struct ApplyServiceReport: Sendable, Equatable {
    public var serviceName: String
    public var succeeded: Bool
    public var snapshotId: String?
    public var message: String?

    public init(serviceName: String, succeeded: Bool, snapshotId: String? = nil, message: String? = nil) {
        self.serviceName = serviceName
        self.succeeded = succeeded
        self.snapshotId = snapshotId
        self.message = message
    }
}

public struct MultiServiceApplyReport: Sendable, Equatable {
    public var userCancelled: Bool
    public var preflightFailed: Bool
    public var drift: [ExternalDriftDiff]
    public var services: [ApplyServiceReport]
    public var error: RouteKitError?

    public init(
        userCancelled: Bool = false,
        preflightFailed: Bool = false,
        drift: [ExternalDriftDiff] = [],
        services: [ApplyServiceReport] = [],
        error: RouteKitError? = nil
    ) {
        self.userCancelled = userCancelled
        self.preflightFailed = preflightFailed
        self.drift = drift
        self.services = services
        self.error = error
    }
}

public struct RouteDiagnosticResult: Sendable, Equatable {
    public var rawInput: String
    public var inputType: String
    public var resolvedIPv4s: [IPv4Address]
    public var selectedIPv4: IPv4Address?
    public var isProxyFakeIP: Bool
    public var status: String
    public var matchedDestination: String?
    public var gateway: String?
    public var interfaceName: String?
    public var serviceName: String?
    public var localInterfaceIP: String?
    public var matchedManagedRouteId: String?
    public var matchedManagedRouteName: String?
    public var flags: [String]
    public var message: String?
    public var probe: ConnectivityProbe?

    public init(
        rawInput: String,
        inputType: String,
        resolvedIPv4s: [IPv4Address] = [],
        selectedIPv4: IPv4Address? = nil,
        isProxyFakeIP: Bool = false,
        status: String,
        matchedDestination: String? = nil,
        gateway: String? = nil,
        interfaceName: String? = nil,
        serviceName: String? = nil,
        localInterfaceIP: String? = nil,
        matchedManagedRouteId: String? = nil,
        matchedManagedRouteName: String? = nil,
        flags: [String] = [],
        message: String? = nil,
        probe: ConnectivityProbe? = nil
    ) {
        self.rawInput = rawInput
        self.inputType = inputType
        self.resolvedIPv4s = resolvedIPv4s
        self.selectedIPv4 = selectedIPv4
        self.isProxyFakeIP = isProxyFakeIP
        self.status = status
        self.matchedDestination = matchedDestination
        self.gateway = gateway
        self.interfaceName = interfaceName
        self.serviceName = serviceName
        self.localInterfaceIP = localInterfaceIP
        self.matchedManagedRouteId = matchedManagedRouteId
        self.matchedManagedRouteName = matchedManagedRouteName
        self.flags = flags
        self.message = message
        self.probe = probe
    }
}

public actor RouteKitFacade {
    public let reader: any SystemReadAdapter
    public let privilege: any PrivilegeExecutor
    public let store: any LocalStorePort
    public let clock: any Clock
    public let ids: any IDGenerator

    public private(set) var config: LocalConfig
    public private(set) var services: [NetworkService] = []
    public private(set) var kernelRoutes: [KernelRouteEntry] = []
    public private(set) var systemRoutes: [String: [SystemPersistentRoute]] = [:]
    public private(set) var pending = PendingChangeSet()
    private var pendingConfigSnapshot: [ManagedRoute]?
    public private(set) var lastError: String?
    public private(set) var configWarning: String?
    public private(set) var needsConfigRecovery = false
    public private(set) var corruptedBackupPath: String?
    public private(set) var lastApplyReport: MultiServiceApplyReport?

    private var transactionActive = false
    private var probeCancelled = false
    private var probeTask: Task<ConnectivityProbe, Never>?

    public init(
        reader: any SystemReadAdapter,
        privilege: any PrivilegeExecutor,
        store: any LocalStorePort,
        clock: any Clock = SystemClock(),
        ids: any IDGenerator = ULIDGenerator()
    ) {
        self.reader = reader
        self.privilege = privilege
        self.store = store
        self.clock = clock
        self.ids = ids
        self.config = LocalConfig()
    }

    public func bootstrap() async {
        do {
            config = try await store.loadConfig()
        } catch let error as RouteKitError {
            if case .configCorrupted(let path) = error {
                needsConfigRecovery = true
                corruptedBackupPath = path
                configWarning = "本地配置损坏，已隔离到 \(path)。请选择从最近一份校验通过的快照恢复本地元数据，或以空白元数据重新初始化。"
                config = LocalConfig()
            } else {
                lastError = error.code
            }
        } catch {
            lastError = String(describing: error)
        }
        await refresh()
    }

    public func refresh() async {
        do {
            services = try await reader.listNetworkServices()
            var map: [String: [SystemPersistentRoute]] = [:]
            for service in services {
                map[service.serviceName] = try await reader.getPersistentRoutes(serviceName: service.serviceName)
            }
            systemRoutes = map
            let rawKernel = try await reader.getKernelRoutes()
            let primary = rawKernel.first(where: { $0.destination == "default" || $0.destination.hasPrefix("0.0.0.0") }
            )?.interfaceName
            kernelRoutes = rawKernel.map {
                RouteOriginClassifier.classify(
                    entry: $0,
                    managed: config.routes,
                    system: systemRoutes,
                    services: services,
                    primaryDefaultInterface: primary
                )
            }
            lastError = nil
        } catch {
            lastError = (error as? RouteKitError)?.code ?? String(describing: error)
        }
    }

    public func reconciledRoutes() -> [ReconciledRoute] {
        RouteReconciler.reconcile(
            localRoutes: config.routes,
            systemPersistentByService: systemRoutes,
            kernelRoutes: kernelRoutes,
            services: services
        )
    }

    public func validate(_ draft: RouteDraft) -> ValidationResult {
        RouteValidator.normalizeAndValidate(draft: draft, existing: config.routes, services: services)
    }

    public func saveLocalMetadata(routeId: String, name: String, groupId: String?, note: String) async throws {
        guard let idx = config.routes.firstIndex(where: { $0.id == routeId }) else { return }
        config.routes[idx].name = name
        config.routes[idx].groupId = groupId
        config.routes[idx].note = note
        config.routes[idx].updatedAt = clock.nowISO8601()
        try await store.saveConfig(config)
    }

    public func stageNewRoute(_ route: ManagedRoute) async throws {
        var next = route
        if next.id.isEmpty { next.id = ids.next(prefix: "rt_") }
        next.createdAt = clock.nowISO8601()
        next.updatedAt = next.createdAt
        if next.desiredEnabled {
            capturePendingConfigSnapshotIfNeeded()
            try stageSystemChange(upserting: next)
        } else {
            config.routes.append(next)
            try await store.saveConfig(config)
        }
    }

    public func saveRouteEdit(_ route: ManagedRoute) async throws {
        var next = route
        next.updatedAt = clock.nowISO8601()
        let existing = config.routes.first(where: { $0.id == next.id })
        if next.desiredEnabled || existing?.desiredEnabled == true {
            capturePendingConfigSnapshotIfNeeded()
            try stageSystemChange(upserting: next)
            return
        }
        if let idx = config.routes.firstIndex(where: { $0.id == next.id }) {
            config.routes[idx] = next
        } else {
            config.routes.append(next)
        }
        try await store.saveConfig(config)
    }

    public func stageDelete(routeId: String) async throws {
        if let managed = config.routes.first(where: { $0.id == routeId }) {
            if managed.desiredEnabled {
                var disabled = managed
                disabled.desiredEnabled = false
                disabled.updatedAt = clock.nowISO8601()
                capturePendingConfigSnapshotIfNeeded()
                try stageSystemChange(upserting: disabled)
                config.routes.removeAll { $0.id == routeId }
            } else {
                config.routes.removeAll { $0.id == routeId }
                try await store.saveConfig(config)
            }
            return
        }
        if let discovered = reconciledRoutes().first(where: { $0.id == routeId && $0.status == .unmanagedDiscovered }),
            let sys = discovered.systemRoute
        {
            let adopted = ManagedRoute(
                id: ids.next(prefix: "rt_"),
                name: discovered.displayName,
                spec: RouteSpec(
                    network: sys.network,
                    prefixLength: sys.prefixLength,
                    subnetMask: sys.subnetMask,
                    gateway: sys.gateway,
                    serviceName: discovered.serviceName
                ),
                desiredEnabled: false,
                origin: .implicitAdopted,
                createdAt: clock.nowISO8601(),
                updatedAt: clock.nowISO8601()
            )
            capturePendingConfigSnapshotIfNeeded()
            try stageSystemChange(upserting: adopted)
            config.routes.removeAll { $0.id == adopted.id }
        }
    }

    public func stageToggle(routeId: String, enabled: Bool) async throws {
        if var managed = config.routes.first(where: { $0.id == routeId }) {
            managed.desiredEnabled = enabled
            managed.updatedAt = clock.nowISO8601()
            capturePendingConfigSnapshotIfNeeded()
            try stageSystemChange(upserting: managed)
            return
        }
        // implicit adopt discovered
        if let discovered = reconciledRoutes().first(where: { $0.id == routeId && $0.status == .unmanagedDiscovered }),
            let sys = discovered.systemRoute
        {
            let adopted = ManagedRoute(
                id: ids.next(prefix: "rt_"),
                name: discovered.displayName,
                spec: RouteSpec(
                    network: sys.network,
                    prefixLength: sys.prefixLength,
                    subnetMask: sys.subnetMask,
                    gateway: sys.gateway,
                    serviceName: discovered.serviceName
                ),
                desiredEnabled: enabled,
                origin: .implicitAdopted,
                createdAt: clock.nowISO8601(),
                updatedAt: clock.nowISO8601()
            )
            capturePendingConfigSnapshotIfNeeded()
            try stageSystemChange(upserting: adopted)
        }
    }

    public func applyPendingChanges() async -> MultiServiceApplyReport {
        let report = await apply(plansFrom: pending)
        lastApplyReport = report
        return report
    }

    public func pendingPreview() -> [PendingServicePreview] {
        pending.involvedServices.map { service in
            PendingServicePreview(
                serviceName: service,
                baseline: pending.baselineByService[service] ?? [],
                desired: pending.desiredEnabledByService[service] ?? []
            )
        }
    }

    public func recoverMetadataFromLatestSnapshot() async throws {
        let snapshots = try await store.listSnapshots(serviceName: nil)
        var restored: [ManagedRoute] = []
        var seenServices = Set<String>()
        var recoveredAny = false
        for meta in snapshots {
            guard let valid = try? await store.loadSnapshot(id: meta.snapshotId) else { continue }
            recoveredAny = true
            if seenServices.insert(valid.serviceName).inserted {
                restored.append(contentsOf: valid.localMetadataCopy)
            }
        }
        guard recoveredAny else {
            throw RouteKitError.io("没有校验通过的快照可用于恢复")
        }
        config = LocalConfig(routes: restored)
        try await store.saveConfig(config)
        needsConfigRecovery = false
        configWarning = nil
        await refresh()
    }

    public func reinitializeEmptyMetadata() async throws {
        config = LocalConfig()
        try await store.saveConfig(config)
        needsConfigRecovery = false
        configWarning = nil
        await refresh()
    }

    public func previewImport(
        _ bundle: ExportBundle,
        serviceMap: [String: String],
        skippedServices: Set<String> = []
    ) -> ImportDiffPreview {
        ImportPreviewBuilder.preview(
            bundle: bundle,
            localRoutes: config.routes,
            localServices: services.map(\.serviceName),
            serviceMap: serviceMap,
            skippedServices: skippedServices
        )
    }

    public func compareSnapshot(snapshotId: String) async throws -> SnapshotCompareResult {
        let snapshot = try await store.loadSnapshot(id: snapshotId)
        let current = try await reader.getPersistentRoutes(serviceName: snapshot.serviceName)
        return SnapshotCompareResult(snapshot: snapshot, currentSystemRoutes: current)
    }

    public func applySingleImmediate(_ route: ManagedRoute) async -> MultiServiceApplyReport {
        if !pending.isEmpty {
            return MultiServiceApplyReport(preflightFailed: true, error: .pendingConflict)
        }
        do {
            capturePendingConfigSnapshotIfNeeded()
            try stageSystemChange(upserting: route)
        } catch {
            return MultiServiceApplyReport(preflightFailed: true, error: error as? RouteKitError)
        }
        return await applyPendingChanges()
    }

    public func discardPendingChanges(serviceName: String? = nil) {
        if let serviceName {
            restoreSnapshotRoutes(for: serviceName)
            pending.discard(serviceName: serviceName)
        } else {
            restoreAllSnapshotRoutes()
            pending.discard()
        }
        if pending.isEmpty {
            pendingConfigSnapshot = nil
        }
    }

    public func discardPendingChange(_ item: PendingChangeItem) {
        capturePendingConfigSnapshotIfNeeded()
        revertPendingChange(item)
        refreshPendingService(item.serviceName)
        if pending.isEmpty {
            pendingConfigSnapshot = nil
        }
    }

    public func hasPendingChanges() -> Bool { !pending.isEmpty }

    public func dataDirectoryPath() -> String { store.dataDirectoryPath() }

    public func updatePreferences(_ prefs: AppPreferences) async throws {
        config.preferences = prefs
        try await store.saveConfig(config)
    }

    public func listSnapshots(serviceName: String?) async throws -> [ConfigSnapshot] {
        try await store.listSnapshots(serviceName: serviceName)
    }

    public func listAudit(limit: Int) async throws -> [AuditEntry] {
        try await store.listAudit(limit: limit)
    }

    public func rollback(snapshotId: String) async -> MultiServiceApplyReport {
        do {
            let snapshot = try await store.loadSnapshot(id: snapshotId)
            var temp = PendingChangeSet()
            let current = try await reader.getPersistentRoutes(serviceName: snapshot.serviceName)
            temp.stage(
                service: snapshot.serviceName,
                desired: snapshot.beforeSystemRoutes,
                baseline: current,
                routes: snapshot.localMetadataCopy
            )
            pending = temp
            let report = await apply(plansFrom: pending, trigger: .rollback)
            lastApplyReport = report
            return report
        } catch let error as RouteKitError {
            return MultiServiceApplyReport(preflightFailed: true, error: error)
        } catch {
            return MultiServiceApplyReport(preflightFailed: true, error: .io(String(describing: error)))
        }
    }

    public func resolveAndLookup(_ input: String) async -> RouteDiagnosticResult {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let ip = IPv4Address.parse(trimmed) {
            return await lookup(ip: ip, raw: trimmed, type: "ipv4", resolved: [ip])
        }
        do {
            let dns = try await reader.resolveHostIPv4(trimmed)
            switch dns.status {
            case .ipv6Only:
                return RouteDiagnosticResult(
                    rawInput: trimmed, inputType: "domain", status: "ipv6_only",
                    message: "仅解析到 IPv6 或域名解析失败，当前版本仅支持 IPv4 路由诊断")
            case .failed:
                return RouteDiagnosticResult(
                    rawInput: trimmed, inputType: "domain", status: "dns_failed",
                    message: "仅解析到 IPv6 或域名解析失败，当前版本仅支持 IPv4 路由诊断")
            case .resolved:
                guard let first = dns.ipv4s.first else {
                    return RouteDiagnosticResult(
                        rawInput: trimmed, inputType: "domain", status: "dns_failed", message: "域名解析失败")
                }
                return await lookup(ip: first, raw: trimmed, type: "domain", resolved: dns.ipv4s)
            }
        } catch {
            return RouteDiagnosticResult(
                rawInput: trimmed, inputType: "domain", status: "dns_failed", message: "域名解析失败")
        }
    }

    public func lookupSelected(ip: IPv4Address, raw: String, resolved: [IPv4Address]) async -> RouteDiagnosticResult {
        await lookup(ip: ip, raw: raw, type: "domain", resolved: resolved)
    }

    public func probe(_ ip: IPv4Address) async -> ConnectivityProbe {
        probeCancelled = false
        let reader = self.reader
        let task = Task {
            (try? await reader.probeICMP(ip, count: 3, timeoutMs: 1000))
                ?? ConnectivityProbe(state: .noResponse, sent: 3, received: 0, avgLatencyMs: nil, summary: "探测失败")
        }
        probeTask = task
        let timeout = Task {
            try? await Task.sleep(for: .seconds(4))
            task.cancel()
        }
        let result = await task.value
        timeout.cancel()
        probeTask = nil
        if probeCancelled || task.isCancelled {
            return ConnectivityProbe(
                state: .cancelled,
                sent: result.sent,
                received: result.received,
                avgLatencyMs: result.avgLatencyMs,
                summary: "探测已取消"
            )
        }
        return result
    }

    public func cancelProbe() {
        probeCancelled = true
        probeTask?.cancel()
    }

    public func batchReplaceGateway(service: String, from: IPv4Address, to: IPv4Address) async throws {
        capturePendingConfigSnapshotIfNeeded()
        for idx in config.routes.indices {
            if config.routes[idx].spec.serviceName == service && config.routes[idx].spec.gateway == from {
                config.routes[idx].spec.gateway = to
                config.routes[idx].updatedAt = clock.nowISO8601()
                if config.routes[idx].desiredEnabled {
                    try stageSystemChange(upserting: config.routes[idx])
                }
            }
        }
        try await store.saveConfig(config)
    }

    public func deleteRoutes(ids: [String]) async throws {
        capturePendingConfigSnapshotIfNeeded()
        let removing = config.routes.filter { ids.contains($0.id) }
        config.routes.removeAll { ids.contains($0.id) }
        for route in removing where route.desiredEnabled {
            try stageSystemChange(
                upserting: ManagedRoute(
                    id: route.id,
                    name: route.name,
                    spec: route.spec,
                    desiredEnabled: false,
                    groupId: route.groupId,
                    note: route.note,
                    origin: route.origin,
                    createdAt: route.createdAt,
                    updatedAt: clock.nowISO8601()
                ))
            config.routes.removeAll { $0.id == route.id }
        }
        try await store.saveConfig(config)
    }

    public func rebindOrphans(routeIds: [String], targetService: String) async throws {
        for id in routeIds {
            guard let idx = config.routes.firstIndex(where: { $0.id == id }) else { continue }
            config.routes[idx].spec.serviceName = targetService
            config.routes[idx].updatedAt = clock.nowISO8601()
        }
        try await store.saveConfig(config)
    }

    public func exportBundle() -> ExportBundle {
        ExportBundle(
            exportedAt: clock.nowISO8601(),
            appVersion: AppVersion.marketing,
            groups: config.groups,
            routes: config.routes
        )
    }

    public func importDisabled(
        _ bundle: ExportBundle,
        serviceMap: [String: String],
        skippedServices: Set<String> = []
    ) async throws {
        for group in bundle.groups where !config.groups.contains(where: { $0.id == group.id }) {
            config.groups.append(group)
        }
        for route in bundle.routes {
            if skippedServices.contains(route.spec.serviceName) { continue }
            var copy = route
            copy.id = ids.next(prefix: "rt_")
            copy.desiredEnabled = false
            copy.origin = .imported
            if let mapped = serviceMap[route.spec.serviceName] {
                copy.spec.serviceName = mapped
            }
            copy.updatedAt = clock.nowISO8601()
            config.routes.append(copy)
        }
        try await store.saveConfig(config)
    }

    @discardableResult
    public func addGroup(name: String) async throws -> RouteGroup {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RouteKitError.io("分组名称不能为空") }
        if config.groups.contains(where: { $0.name == trimmed }) {
            throw RouteKitError.io("分组名称已存在")
        }
        let group = RouteGroup(id: ids.next(prefix: "grp_"), name: trimmed, sortOrder: config.groups.count)
        config.groups.append(group)
        try await store.saveConfig(config)
        return group
    }

    public func deleteGroup(id: String) async throws {
        guard config.groups.contains(where: { $0.id == id }) else { return }
        config.groups.removeAll { $0.id == id }
        let now = clock.nowISO8601()
        for idx in config.routes.indices where config.routes[idx].groupId == id {
            config.routes[idx].groupId = nil
            config.routes[idx].updatedAt = now
        }
        try await store.saveConfig(config)
    }

    public func exclusiveSwitch(disableId: String, enableId: String) async throws {
        try await stageToggle(routeId: disableId, enabled: false)
        try await stageToggle(routeId: enableId, enabled: true)
    }

    // MARK: - internals

    private func lookup(ip: IPv4Address, raw: String, type: String, resolved: [IPv4Address]) async
        -> RouteDiagnosticResult
    {
        do {
            let rawLookup = try await reader.lookupRoute(ip)
            if rawLookup.unreachable {
                return RouteDiagnosticResult(
                    rawInput: raw,
                    inputType: type,
                    resolvedIPv4s: resolved,
                    selectedIPv4: ip,
                    isProxyFakeIP: ip.isProxyFakeIP,
                    status: "unreachable",
                    message: "路由不可达"
                )
            }
            let service = services.first(where: { $0.deviceName == rawLookup.interfaceName })
            let matched = config.routes.first { route in
                route.desiredEnabled && route.spec.cidr?.contains(ip) == true
            }
            return RouteDiagnosticResult(
                rawInput: raw,
                inputType: type,
                resolvedIPv4s: resolved,
                selectedIPv4: ip,
                isProxyFakeIP: ip.isProxyFakeIP,
                status: "matched",
                matchedDestination: rawLookup.destination,
                gateway: rawLookup.gateway,
                interfaceName: rawLookup.interfaceName,
                serviceName: service?.serviceName,
                localInterfaceIP: service?.interfaceSnapshot.ipv4Address?.dotted,
                matchedManagedRouteId: matched?.id,
                matchedManagedRouteName: matched?.name,
                flags: rawLookup.flags,
                message: ip.isProxyFakeIP ? "疑似命中代理 Fake-IP，流量由代理虚拟网卡接管" : nil
            )
        } catch {
            return RouteDiagnosticResult(
                rawInput: raw, inputType: type, selectedIPv4: ip, status: "error", message: String(describing: error))
        }
    }

    private func capturePendingConfigSnapshotIfNeeded() {
        if pending.isEmpty && pendingConfigSnapshot == nil {
            pendingConfigSnapshot = config.routes
        }
    }

    private func restoreAllSnapshotRoutes() {
        guard let snapshot = pendingConfigSnapshot else { return }
        config.routes = snapshot
    }

    private func restoreSnapshotRoutes(for serviceName: String) {
        guard let snapshot = pendingConfigSnapshot else { return }
        config.routes.removeAll { $0.spec.serviceName == serviceName }
        config.routes.append(contentsOf: snapshot.filter { $0.spec.serviceName == serviceName })
    }

    private func revertPendingChange(_ item: PendingChangeItem) {
        let snapshot = pendingConfigSnapshot ?? []
        let service = item.serviceName
        let key = Self.persistentRouteKey(item.route)

        func matches(_ route: ManagedRoute) -> Bool {
            route.spec.serviceName == service && Self.managedRouteKey(route) == key
        }

        let relatedIds = Set(
            (config.routes + pending.stagedRoutes + snapshot)
                .filter { route in
                    guard route.spec.serviceName == service else { return false }
                    if matches(route) { return true }
                    if let original = snapshot.first(where: { $0.id == route.id }) {
                        return Self.managedRouteKey(original) == key
                    }
                    return false
                }
                .map(\.id)
        )

        for id in relatedIds {
            if let original = snapshot.first(where: { $0.id == id }) {
                if let idx = config.routes.firstIndex(where: { $0.id == id }) {
                    config.routes[idx] = original
                } else {
                    config.routes.append(original)
                }
            } else {
                config.routes.removeAll { $0.id == id }
            }
        }
    }

    private func refreshPendingService(_ service: String) {
        rebuildStagedRoutes(for: service)
        let desired = desiredPersistentRoutes(for: service)
        let baseline = pending.baselineByService[service] ?? systemRoutes[service] ?? []
        if DriftDetector.diff(baseline: baseline, current: desired, serviceName: service) == nil {
            pending.discard(serviceName: service)
            restoreSnapshotRoutes(for: service)
            return
        }
        pending.updateDesired(service: service, desired: desired)
    }

    private func rebuildStagedRoutes(for service: String) {
        let snapshot = pendingConfigSnapshot ?? []
        var next = pending.stagedRoutes.filter { $0.spec.serviceName != service }
        for route in config.routes where route.spec.serviceName == service {
            let original = snapshot.first { $0.id == route.id }
            if original != route {
                next.append(route)
            }
        }
        for original in snapshot where original.spec.serviceName == service {
            if !config.routes.contains(where: { $0.id == original.id }) {
                var disabled = original
                disabled.desiredEnabled = false
                next.append(disabled)
            }
        }
        pending.replaceStagedRoutes(next)
    }

    private func stageSystemChange(upserting route: ManagedRoute) throws {
        capturePendingConfigSnapshotIfNeeded()
        if let idx = config.routes.firstIndex(where: { $0.id == route.id }) {
            config.routes[idx] = route
        } else {
            config.routes.append(route)
        }
        let service = route.spec.serviceName
        let desired = desiredPersistentRoutes(for: service)
        let baseline = pending.baselineByService[service] ?? systemRoutes[service] ?? []
        pending.stage(service: service, desired: desired, baseline: baseline, routes: [route])
        if pending.createdAt.isEmpty { pending.createdAt = clock.nowISO8601() }
    }

    /// 目标集合 = 基线中的系统已有路由，叠加本地托管意图。
    /// macOS 按网络服务全量覆盖写入，未编辑/禁用的系统已有路由必须保留。
    private func desiredPersistentRoutes(for service: String) -> [SystemPersistentRoute] {
        let baseline = pending.baselineByService[service] ?? systemRoutes[service] ?? []
        var desiredByKey: [String: SystemPersistentRoute] = [:]
        for route in baseline {
            desiredByKey[Self.persistentRouteKey(route)] = route
        }

        var intentsById: [String: ManagedRoute] = [:]
        for route in pending.stagedRoutes where route.spec.serviceName == service {
            intentsById[route.id] = route
        }
        for route in config.routes where route.spec.serviceName == service {
            intentsById[route.id] = route
        }

        var enabledByKey: [String: ManagedRoute] = [:]
        var managedKeys = Set<String>()
        for route in intentsById.values {
            let key = Self.managedRouteKey(route)
            managedKeys.insert(key)
            if route.desiredEnabled {
                enabledByKey[key] = route
            }
        }

        for key in managedKeys where enabledByKey[key] == nil {
            desiredByKey.removeValue(forKey: key)
        }
        for (key, route) in enabledByKey {
            desiredByKey[key] = route.spec.persistentTriple
        }

        return desiredByKey.values.sorted { lhs, rhs in
            if lhs.network.rawValue != rhs.network.rawValue {
                return lhs.network.rawValue < rhs.network.rawValue
            }
            if lhs.prefixLength != rhs.prefixLength {
                return lhs.prefixLength < rhs.prefixLength
            }
            return lhs.gateway.rawValue < rhs.gateway.rawValue
        }
    }

    private static func persistentRouteKey(_ route: SystemPersistentRoute) -> String {
        "\(route.network.dotted)/\(route.prefixLength)"
    }

    private static func managedRouteKey(_ route: ManagedRoute) -> String {
        "\(route.spec.network.dotted)/\(route.spec.prefixLength)"
    }

    private func apply(plansFrom pendingSet: PendingChangeSet, trigger: SnapshotTrigger = .apply) async
        -> MultiServiceApplyReport
    {
        if transactionActive {
            return MultiServiceApplyReport(preflightFailed: true, error: .transactionBusy)
        }
        transactionActive = true
        defer { transactionActive = false }

        var drift: [ExternalDriftDiff] = []
        var currentByService: [String: [SystemPersistentRoute]] = [:]
        for service in pendingSet.involvedServices {
            do {
                let current = try await reader.getPersistentRoutes(serviceName: service)
                currentByService[service] = current
                let baseline = pendingSet.baselineByService[service] ?? []
                if let diff = DriftDetector.diff(baseline: baseline, current: current, serviceName: service) {
                    drift.append(diff)
                }
            } catch {
                return MultiServiceApplyReport(
                    preflightFailed: true,
                    error: error as? RouteKitError
                        ?? .parseAdditionalRoutesUnexpected(snippet: String(describing: error)))
            }
        }
        if !drift.isEmpty {
            return MultiServiceApplyReport(
                preflightFailed: true, drift: drift, error: .externalDrift(services: drift.map(\.serviceName)))
        }

        var snapshotIds: [String: String] = [:]
        for service in pendingSet.involvedServices {
            let before = currentByService[service] ?? []
            let after = pendingSet.desiredEnabledByService[service] ?? []
            let snapshot = ConfigSnapshot(
                snapshotId: ids.next(prefix: "snap_"),
                createdAt: clock.nowISO8601(),
                triggerAction: trigger,
                serviceName: service,
                beforeSystemRoutes: before,
                afterSystemRoutes: after,
                localMetadataCopy: config.routes.filter { $0.spec.serviceName == service },
                checksum: ""
            )
            do {
                try await store.writeSnapshot(snapshot)
                snapshotIds[service] = snapshot.snapshotId
            } catch {
                return MultiServiceApplyReport(
                    preflightFailed: true, error: .snapshotWriteFailed(String(describing: error)))
            }
        }

        let plans = pendingSet.involvedServices.map {
            ServiceWritePlan(serviceName: $0, routes: pendingSet.desiredEnabledByService[$0] ?? [])
        }
        let allowed = Set(services.map(\.serviceName))
        let privilegeResult: BatchPrivilegeResult
        do {
            privilegeResult = try await privilege.setPersistentRoutesBatch(plans: plans, allowedServices: allowed)
        } catch {
            return MultiServiceApplyReport(error: .privilegeExecutionFailed(String(describing: error)))
        }
        if privilegeResult.userCancelled {
            try? await store.appendAudit(
                AuditEntry(
                    auditId: ids.next(prefix: "aud_"),
                    timestamp: clock.nowISO8601(),
                    operation: trigger.rawValue,
                    outcome: .cancelled
                )
            )
            return MultiServiceApplyReport(userCancelled: true, error: .userCancelled)
        }

        var reports: [ApplyServiceReport] = []
        for plan in plans {
            let priv = privilegeResult.services.first(where: { $0.serviceName == plan.serviceName })
            var ok = priv?.succeeded == true
            var message = priv?.message
            if ok {
                do {
                    let after = try await reader.getPersistentRoutes(serviceName: plan.serviceName)
                    if Set(after.map { "\($0.network.dotted)|\($0.subnetMask.dotted)|\($0.gateway.dotted)" })
                        != Set(plan.routes.map { "\($0.network.dotted)|\($0.subnetMask.dotted)|\($0.gateway.dotted)" })
                    {
                        ok = false
                        message = "读后校验失败"
                    }
                } catch {
                    ok = false
                    message = "读后校验读取失败"
                }
            }
            reports.append(
                ApplyServiceReport(
                    serviceName: plan.serviceName, succeeded: ok, snapshotId: snapshotIds[plan.serviceName],
                    message: message))
            try? await store.appendAudit(
                AuditEntry(
                    auditId: ids.next(prefix: "aud_"),
                    timestamp: clock.nowISO8601(),
                    operation: trigger.rawValue,
                    serviceName: plan.serviceName,
                    snapshotId: snapshotIds[plan.serviceName],
                    outcome: ok ? (trigger == .rollback ? .rolledBack : .succeeded) : .failed,
                    errorSummary: message
                )
            )
            if ok {
                pending.discard(serviceName: plan.serviceName)
            }
        }
        if pending.isEmpty {
            pendingConfigSnapshot = nil
        }
        try? await store.saveConfig(config)
        try? await store.pruneSnapshots(retention: config.preferences.snapshotRetentionCount)
        await refresh()
        let anyFail = reports.contains { !$0.succeeded }
        let report = MultiServiceApplyReport(services: reports, error: anyFail ? .partialFailure("部分服务写入失败") : nil)
        lastApplyReport = report
        return report
    }
}
