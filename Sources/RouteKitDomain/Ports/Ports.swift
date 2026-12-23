import Foundation

public protocol Clock: Sendable {
    func now() -> Date
    func nowISO8601() -> String
}

public protocol IDGenerator: Sendable {
    func next(prefix: String) -> String
}

public struct SystemClock: Clock {
    public init() {}
    public func now() -> Date { Date() }
    public func nowISO8601() -> String {
        RouteKitTime.iso8601(Date())
    }
}

public enum RouteKitTime {
    public static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }
}

public protocol SystemReadAdapter: Sendable {
    func listNetworkServices() async throws -> [NetworkService]
    func getPersistentRoutes(serviceName: String) async throws -> [SystemPersistentRoute]
    func getKernelRoutes() async throws -> [KernelRouteEntry]
    func resolveHostIPv4(_ host: String) async throws -> DNSResolution
    func lookupRoute(_ ip: IPv4Address) async throws -> RouteLookupRaw
    func probeICMP(_ ip: IPv4Address, count: Int, timeoutMs: Int) async throws -> ConnectivityProbe
}

public struct DNSResolution: Hashable, Sendable, Equatable {
    public enum Status: String, Sendable {
        case resolved
        case ipv6Only
        case failed
    }

    public var status: Status
    public var ipv4s: [IPv4Address]
    public var message: String?

    public init(status: Status, ipv4s: [IPv4Address], message: String? = nil) {
        self.status = status
        self.ipv4s = ipv4s
        self.message = message
    }
}

public struct ServiceWritePlan: Hashable, Sendable, Equatable {
    public var serviceName: String
    public var routes: [SystemPersistentRoute]

    public init(serviceName: String, routes: [SystemPersistentRoute]) {
        self.serviceName = serviceName
        self.routes = routes
    }
}

public struct ServicePrivilegeResult: Hashable, Sendable, Equatable {
    public var serviceName: String
    public var succeeded: Bool
    public var exitCode: Int
    public var message: String?

    public init(serviceName: String, succeeded: Bool, exitCode: Int, message: String? = nil) {
        self.serviceName = serviceName
        self.succeeded = succeeded
        self.exitCode = exitCode
        self.message = message
    }
}

public struct BatchPrivilegeResult: Hashable, Sendable, Equatable {
    public var userCancelled: Bool
    public var services: [ServicePrivilegeResult]

    public init(userCancelled: Bool, services: [ServicePrivilegeResult]) {
        self.userCancelled = userCancelled
        self.services = services
    }
}

public protocol PrivilegeExecutor: Sendable {
    func setPersistentRoutesBatch(plans: [ServiceWritePlan], allowedServices: Set<String>) async throws
        -> BatchPrivilegeResult
}

public protocol LocalStorePort: Sendable {
    func loadConfig() async throws -> LocalConfig
    func saveConfig(_ config: LocalConfig) async throws
    func writeSnapshot(_ snapshot: ConfigSnapshot) async throws
    func loadSnapshot(id: String) async throws -> ConfigSnapshot
    func listSnapshots(serviceName: String?) async throws -> [ConfigSnapshot]
    func pruneSnapshots(retention: Int) async throws
    func appendAudit(_ entry: AuditEntry) async throws
    func listAudit(limit: Int) async throws -> [AuditEntry]
    func dataDirectoryPath() -> String
}
