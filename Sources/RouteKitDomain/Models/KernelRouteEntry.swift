import Foundation

public enum RouteOrigin: String, Sendable, Codable, Equatable, CaseIterable {
    case staticManaged = "static_managed"
    case systemDefault = "system_default"
    case interfaceDefault = "interface_default"
    case vpnOrTunnel = "vpn_or_tunnel"
    case direct
    case staticUnmanaged = "static_unmanaged"
    case other
}

public struct KernelRouteEntry: Hashable, Sendable, Codable, Equatable, Identifiable {
    public var id: String { "\(destination)|\(gateway)|\(interfaceName)|\(flags.joined())" }
    public var destination: String
    public var gateway: String
    public var interfaceName: String
    public var serviceName: String?
    public var flags: [String]
    public var origin: RouteOrigin
    public var matchedManagedRouteId: String?
    public var cidr: CIDRBlock?

    public init(
        destination: String,
        gateway: String,
        interfaceName: String,
        serviceName: String? = nil,
        flags: [String],
        origin: RouteOrigin = .other,
        matchedManagedRouteId: String? = nil,
        cidr: CIDRBlock? = nil
    ) {
        self.destination = destination
        self.gateway = gateway
        self.interfaceName = interfaceName
        self.serviceName = serviceName
        self.flags = flags
        self.origin = origin
        self.matchedManagedRouteId = matchedManagedRouteId
        self.cidr = cidr
    }

    public var isNoise: Bool {
        flags.contains("b") || flags.contains("m") || destination.hasPrefix("224.")
            || destination.hasPrefix("255.255.255.255")
    }
}

public struct RouteLookupRaw: Hashable, Sendable, Equatable {
    public var destination: String
    public var mask: String?
    public var gateway: String?
    public var interfaceName: String
    public var flags: [String]
    public var unreachable: Bool

    public init(
        destination: String,
        mask: String? = nil,
        gateway: String? = nil,
        interfaceName: String,
        flags: [String],
        unreachable: Bool = false
    ) {
        self.destination = destination
        self.mask = mask
        self.gateway = gateway
        self.interfaceName = interfaceName
        self.flags = flags
        self.unreachable = unreachable
    }
}

public struct ConnectivityProbe: Hashable, Sendable, Codable, Equatable {
    public enum State: String, Sendable, Codable {
        case idle
        case running
        case completed
        case cancelled
        case noResponse
    }

    public var state: State
    public var sent: Int
    public var received: Int
    public var avgLatencyMs: Double?
    public var summary: String

    public init(state: State, sent: Int, received: Int, avgLatencyMs: Double?, summary: String) {
        self.state = state
        self.sent = sent
        self.received = received
        self.avgLatencyMs = avgLatencyMs
        self.summary = summary
    }
}
