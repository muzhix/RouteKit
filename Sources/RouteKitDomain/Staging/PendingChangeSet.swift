import Foundation

public struct PendingChangeSet: Sendable, Equatable {
    public var desiredEnabledByService: [String: [SystemPersistentRoute]]
    public var baselineByService: [String: [SystemPersistentRoute]]
    public var stagedRoutes: [ManagedRoute]
    public var createdAt: String

    public init(
        desiredEnabledByService: [String: [SystemPersistentRoute]] = [:],
        baselineByService: [String: [SystemPersistentRoute]] = [:],
        stagedRoutes: [ManagedRoute] = [],
        createdAt: String = ""
    ) {
        self.desiredEnabledByService = desiredEnabledByService
        self.baselineByService = baselineByService
        self.stagedRoutes = stagedRoutes
        self.createdAt = createdAt
    }

    public var isEmpty: Bool { desiredEnabledByService.isEmpty && stagedRoutes.isEmpty }

    public var involvedServices: [String] { Array(desiredEnabledByService.keys).sorted() }

    public mutating func stage(
        service: String, desired: [SystemPersistentRoute], baseline: [SystemPersistentRoute], routes: [ManagedRoute]
    ) {
        if baselineByService[service] == nil {
            baselineByService[service] = baseline
        }
        desiredEnabledByService[service] = desired
        for route in routes {
            if let idx = stagedRoutes.firstIndex(where: { $0.id == route.id }) {
                stagedRoutes[idx] = route
            } else {
                stagedRoutes.append(route)
            }
        }
    }

    public mutating func replaceStagedRoutes(_ routes: [ManagedRoute]) {
        stagedRoutes = routes
    }

    public mutating func updateDesired(service: String, desired: [SystemPersistentRoute]) {
        desiredEnabledByService[service] = desired
    }

    public mutating func discard(serviceName: String? = nil) {
        if let serviceName {
            desiredEnabledByService.removeValue(forKey: serviceName)
            baselineByService.removeValue(forKey: serviceName)
            stagedRoutes.removeAll { $0.spec.serviceName == serviceName }
        } else {
            desiredEnabledByService.removeAll()
            baselineByService.removeAll()
            stagedRoutes.removeAll()
        }
    }
}

public struct ExternalDriftDiff: Sendable, Equatable {
    public var serviceName: String
    public var added: [SystemPersistentRoute]
    public var removed: [SystemPersistentRoute]
    public var modified: [SystemPersistentRoute]

    public init(
        serviceName: String, added: [SystemPersistentRoute], removed: [SystemPersistentRoute],
        modified: [SystemPersistentRoute]
    ) {
        self.serviceName = serviceName
        self.added = added
        self.removed = removed
        self.modified = modified
    }
}

public enum DriftDetector {
    public static func diff(baseline: [SystemPersistentRoute], current: [SystemPersistentRoute], serviceName: String)
        -> ExternalDriftDiff?
    {
        func key(_ r: SystemPersistentRoute) -> String { "\(r.network.dotted)/\(r.prefixLength)" }
        let baseMap = Dictionary(uniqueKeysWithValues: baseline.map { (key($0), $0) })
        let curMap = Dictionary(uniqueKeysWithValues: current.map { (key($0), $0) })
        var added: [SystemPersistentRoute] = []
        var removed: [SystemPersistentRoute] = []
        var modified: [SystemPersistentRoute] = []
        for (k, route) in curMap {
            if let old = baseMap[k] {
                if old.gateway != route.gateway { modified.append(route) }
            } else {
                added.append(route)
            }
        }
        for (k, route) in baseMap where curMap[k] == nil {
            removed.append(route)
        }
        if added.isEmpty && removed.isEmpty && modified.isEmpty { return nil }
        return ExternalDriftDiff(serviceName: serviceName, added: added, removed: removed, modified: modified)
    }
}
