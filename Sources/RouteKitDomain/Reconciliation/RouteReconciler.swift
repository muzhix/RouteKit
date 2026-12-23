import Foundation

public enum ReconcileStatus: String, Sendable, Codable, Equatable {
    case active
    case configuredInactive = "configured_inactive"
    case disabled
    case unmanagedDiscovered = "unmanaged_discovered"
    case drifted
    case orphanedService = "orphaned_service"
}

public struct ReconciledRoute: Hashable, Sendable, Equatable, Identifiable {
    public var id: String
    public var managed: ManagedRoute?
    public var systemRoute: SystemPersistentRoute?
    public var status: ReconcileStatus
    public var serviceName: String
    public var displayName: String

    public init(
        id: String,
        managed: ManagedRoute?,
        systemRoute: SystemPersistentRoute?,
        status: ReconcileStatus,
        serviceName: String,
        displayName: String
    ) {
        self.id = id
        self.managed = managed
        self.systemRoute = systemRoute
        self.status = status
        self.serviceName = serviceName
        self.displayName = displayName
    }
}

public enum RouteReconciler {
    public static func reconcile(
        localRoutes: [ManagedRoute],
        systemPersistentByService: [String: [SystemPersistentRoute]],
        kernelRoutes: [KernelRouteEntry],
        services: [NetworkService]
    ) -> [ReconciledRoute] {
        let serviceNames = Set(services.map(\.serviceName))
        var results: [ReconciledRoute] = []
        var matchedSystem = Set<String>()

        for route in localRoutes {
            let service = route.spec.serviceName
            if !serviceNames.contains(service) {
                results.append(
                    ReconciledRoute(
                        id: route.id,
                        managed: route,
                        systemRoute: nil,
                        status: .orphanedService,
                        serviceName: service,
                        displayName: route.name
                    )
                )
                continue
            }

            let systemList = systemPersistentByService[service] ?? []
            let match = systemList.first {
                $0.network == route.spec.network && $0.prefixLength == route.spec.prefixLength
            }
            if let match {
                matchedSystem.insert(systemKey(service, match))
            }

            if route.desiredEnabled {
                if let match, match.gateway == route.spec.gateway {
                    let kernelHit = kernelContains(route.spec, kernelRoutes: kernelRoutes)
                    results.append(
                        ReconciledRoute(
                            id: route.id,
                            managed: route,
                            systemRoute: match,
                            status: kernelHit ? .active : .configuredInactive,
                            serviceName: service,
                            displayName: route.name
                        )
                    )
                } else {
                    results.append(
                        ReconciledRoute(
                            id: route.id,
                            managed: route,
                            systemRoute: match,
                            status: .drifted,
                            serviceName: service,
                            displayName: route.name
                        )
                    )
                }
            } else {
                let enabledSibling = localRoutes.contains {
                    $0.id != route.id && $0.desiredEnabled && $0.spec.serviceName == service
                        && $0.spec.network == route.spec.network && $0.spec.prefixLength == route.spec.prefixLength
                }
                if match != nil && !enabledSibling {
                    results.append(
                        ReconciledRoute(
                            id: route.id,
                            managed: route,
                            systemRoute: match,
                            status: .drifted,
                            serviceName: service,
                            displayName: route.name
                        )
                    )
                } else {
                    results.append(
                        ReconciledRoute(
                            id: route.id,
                            managed: route,
                            systemRoute: match,
                            status: .disabled,
                            serviceName: service,
                            displayName: route.name
                        )
                    )
                }
            }
        }

        for (service, list) in systemPersistentByService {
            for sys in list {
                let key = systemKey(service, sys)
                if matchedSystem.contains(key) { continue }
                let unmanagedId = "sys_\(service)_\(sys.network.dotted)_\(sys.prefixLength)"
                results.append(
                    ReconciledRoute(
                        id: unmanagedId,
                        managed: nil,
                        systemRoute: sys,
                        status: .unmanagedDiscovered,
                        serviceName: service,
                        displayName: "\(sys.network.dotted)/\(sys.prefixLength)"
                    )
                )
            }
        }
        return results
    }

    public static func kernelContains(_ spec: RouteSpec, kernelRoutes: [KernelRouteEntry]) -> Bool {
        kernelRoutes.contains { entry in
            guard let cidr = entry.cidr else { return false }
            return cidr.network == spec.network && cidr.prefixLength == spec.prefixLength
        }
    }

    private static func systemKey(_ service: String, _ route: SystemPersistentRoute) -> String {
        "\(service)|\(route.network.dotted)|\(route.prefixLength)|\(route.gateway.dotted)"
    }
}
