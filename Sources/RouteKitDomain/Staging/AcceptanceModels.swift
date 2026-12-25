import Foundation

public enum PendingChangeKind: String, Sendable, Equatable {
    case added
    case removed
    case modified
}

public struct PendingChangeItem: Sendable, Equatable, Identifiable {
    public var id: String {
        "\(serviceName)|\(kind.rawValue)|\(route.network.dotted)/\(route.prefixLength)"
    }
    public var serviceName: String
    public var kind: PendingChangeKind
    public var route: SystemPersistentRoute
    public var previous: SystemPersistentRoute?

    public init(
        serviceName: String,
        kind: PendingChangeKind,
        route: SystemPersistentRoute,
        previous: SystemPersistentRoute? = nil
    ) {
        self.serviceName = serviceName
        self.kind = kind
        self.route = route
        self.previous = previous
    }
}

public struct PendingServicePreview: Sendable, Equatable, Identifiable {
    public var id: String { serviceName }
    public var serviceName: String
    public var baseline: [SystemPersistentRoute]
    public var desired: [SystemPersistentRoute]
    public var diff: ExternalDriftDiff?
    public var changes: [PendingChangeItem]

    public init(serviceName: String, baseline: [SystemPersistentRoute], desired: [SystemPersistentRoute]) {
        self.serviceName = serviceName
        self.baseline = baseline
        self.desired = desired
        let diff = DriftDetector.diff(baseline: baseline, current: desired, serviceName: serviceName)
        self.diff = diff
        self.changes = Self.makeChanges(serviceName: serviceName, baseline: baseline, diff: diff)
    }

    private static func makeChanges(
        serviceName: String, baseline: [SystemPersistentRoute], diff: ExternalDriftDiff?
    ) -> [PendingChangeItem] {
        guard let diff else { return [] }
        func key(_ route: SystemPersistentRoute) -> String { "\(route.network.dotted)/\(route.prefixLength)" }
        let baselineByKey = Dictionary(uniqueKeysWithValues: baseline.map { (key($0), $0) })
        var items: [PendingChangeItem] = []
        items.append(
            contentsOf: diff.added.map {
                PendingChangeItem(serviceName: serviceName, kind: .added, route: $0)
            })
        items.append(
            contentsOf: diff.removed.map {
                PendingChangeItem(serviceName: serviceName, kind: .removed, route: $0)
            })
        items.append(
            contentsOf: diff.modified.map {
                PendingChangeItem(
                    serviceName: serviceName, kind: .modified, route: $0, previous: baselineByKey[key($0)]
                )
            })
        return items
    }
}

public enum ImportRouteChangeKind: String, Sendable, Equatable {
    case added
    case changed
    case unchanged
}

public struct ImportRoutePreview: Sendable, Equatable, Identifiable {
    public var id: String
    public var kind: ImportRouteChangeKind
    public var incoming: ManagedRoute
    public var existing: ManagedRoute?
    public var mappedServiceName: String
    public var missingService: Bool

    public init(
        id: String,
        kind: ImportRouteChangeKind,
        incoming: ManagedRoute,
        existing: ManagedRoute?,
        mappedServiceName: String,
        missingService: Bool
    ) {
        self.id = id
        self.kind = kind
        self.incoming = incoming
        self.existing = existing
        self.mappedServiceName = mappedServiceName
        self.missingService = missingService
    }
}

public struct ImportDiffPreview: Sendable, Equatable {
    public var added: [ImportRoutePreview]
    public var changed: [ImportRoutePreview]
    public var unchanged: [ImportRoutePreview]
    public var missingServices: [String]
    public var unresolvedMissingServices: [String]

    public init(
        added: [ImportRoutePreview] = [],
        changed: [ImportRoutePreview] = [],
        unchanged: [ImportRoutePreview] = [],
        missingServices: [String] = [],
        unresolvedMissingServices: [String] = []
    ) {
        self.added = added
        self.changed = changed
        self.unchanged = unchanged
        self.missingServices = missingServices
        self.unresolvedMissingServices = unresolvedMissingServices
    }
}

public enum ImportPreviewBuilder {
    public static func preview(
        bundle: ExportBundle,
        localRoutes: [ManagedRoute],
        localServices: [String],
        serviceMap: [String: String],
        skippedServices: Set<String> = []
    ) -> ImportDiffPreview {
        let localServiceSet = Set(localServices)
        var added: [ImportRoutePreview] = []
        var changed: [ImportRoutePreview] = []
        var unchanged: [ImportRoutePreview] = []
        var missing = Set<String>()

        for route in bundle.routes {
            if skippedServices.contains(route.spec.serviceName) { continue }
            let mapped = serviceMap[route.spec.serviceName] ?? route.spec.serviceName
            let missingService = !localServiceSet.contains(mapped)
            if !localServiceSet.contains(route.spec.serviceName) {
                missing.insert(route.spec.serviceName)
            }
            let existing =
                localRoutes.first {
                    $0.spec.serviceName == mapped
                        && $0.spec.network == route.spec.network
                        && $0.spec.prefixLength == route.spec.prefixLength
                        && $0.spec.gateway == route.spec.gateway
                }
                ?? localRoutes.first {
                    $0.spec.serviceName == mapped
                        && $0.spec.network == route.spec.network
                        && $0.spec.prefixLength == route.spec.prefixLength
                }
            let kind: ImportRouteChangeKind
            if let existing {
                if existing.spec.gateway == route.spec.gateway
                    && existing.name == route.name
                    && existing.note == route.note
                {
                    kind = .unchanged
                } else {
                    kind = .changed
                }
            } else {
                kind = .added
            }
            let item = ImportRoutePreview(
                id: route.id,
                kind: kind,
                incoming: route,
                existing: existing,
                mappedServiceName: mapped,
                missingService: missingService
            )
            switch kind {
            case .added: added.append(item)
            case .changed: changed.append(item)
            case .unchanged: unchanged.append(item)
            }
        }

        let unresolved = missing.filter { name in
            if skippedServices.contains(name) { return false }
            guard let mapped = serviceMap[name] else { return true }
            return !localServiceSet.contains(mapped)
        }.sorted()

        return ImportDiffPreview(
            added: added,
            changed: changed,
            unchanged: unchanged,
            missingServices: missing.sorted(),
            unresolvedMissingServices: unresolved
        )
    }
}

public struct SnapshotCompareResult: Sendable, Equatable {
    public var snapshot: ConfigSnapshot
    public var currentSystemRoutes: [SystemPersistentRoute]
    public var diff: ExternalDriftDiff?

    public init(snapshot: ConfigSnapshot, currentSystemRoutes: [SystemPersistentRoute]) {
        self.snapshot = snapshot
        self.currentSystemRoutes = currentSystemRoutes
        self.diff = DriftDetector.diff(
            baseline: snapshot.beforeSystemRoutes,
            current: currentSystemRoutes,
            serviceName: snapshot.serviceName
        )
    }
}

public struct KernelRouteFilter: Sendable, Equatable {
    public var keyword: String
    public var origin: RouteOrigin?
    public var interfaceName: String?
    public var hideNoise: Bool

    public init(
        keyword: String = "",
        origin: RouteOrigin? = nil,
        interfaceName: String? = nil,
        hideNoise: Bool = true
    ) {
        self.keyword = keyword
        self.origin = origin
        self.interfaceName = interfaceName
        self.hideNoise = hideNoise
    }

    public func apply(_ entries: [KernelRouteEntry]) -> [KernelRouteEntry] {
        entries.filter { entry in
            if hideNoise && entry.isNoise { return false }
            if let origin, entry.origin != origin { return false }
            if let interfaceName, !interfaceName.isEmpty, entry.interfaceName != interfaceName { return false }
            if keyword.isEmpty { return true }
            return entry.destination.localizedCaseInsensitiveContains(keyword)
                || entry.gateway.localizedCaseInsensitiveContains(keyword)
                || entry.interfaceName.localizedCaseInsensitiveContains(keyword)
                || (entry.serviceName?.localizedCaseInsensitiveContains(keyword) ?? false)
        }
    }
}

public enum QuitDecision: String, Sendable {
    case applyAndQuit
    case discardAndQuit
    case cancel
}

public enum QuitApplyOutcome: Sendable, Equatable {
    case succeeded
    case failed
}

public enum QuitApplyPolicy {
    public static func shouldCompleteQuit(
        userCancelled: Bool,
        preflightFailed: Bool,
        serviceFailed: Bool,
        hasError: Bool
    ) -> Bool {
        !(userCancelled || preflightFailed || serviceFailed || hasError)
    }
}
