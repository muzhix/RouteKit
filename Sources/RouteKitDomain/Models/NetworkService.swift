import Foundation

public enum LinkStatus: String, Sendable, Codable, Equatable {
    case connected
    case disconnected
    case unavailable
}

public struct InterfaceSnapshot: Hashable, Sendable, Codable, Equatable {
    public var linkStatus: LinkStatus
    public var ipv4Address: IPv4Address?
    public var subnetMask: IPv4Address?
    public var routerGateway: IPv4Address?
    public var isDefaultEgress: Bool

    public init(
        linkStatus: LinkStatus,
        ipv4Address: IPv4Address? = nil,
        subnetMask: IPv4Address? = nil,
        routerGateway: IPv4Address? = nil,
        isDefaultEgress: Bool = false
    ) {
        self.linkStatus = linkStatus
        self.ipv4Address = ipv4Address
        self.subnetMask = subnetMask
        self.routerGateway = routerGateway
        self.isDefaultEgress = isDefaultEgress
    }
}

public struct NetworkService: Hashable, Sendable, Codable, Equatable, Identifiable {
    public var id: String { serviceName }
    public var serviceName: String
    public var hardwarePort: String
    public var deviceName: String
    public var serviceOrder: Int
    public var isEnabledInSystem: Bool
    public var interfaceSnapshot: InterfaceSnapshot
    public var persistentRouteCount: Int

    public init(
        serviceName: String,
        hardwarePort: String,
        deviceName: String,
        serviceOrder: Int,
        isEnabledInSystem: Bool,
        interfaceSnapshot: InterfaceSnapshot,
        persistentRouteCount: Int = 0
    ) {
        self.serviceName = serviceName
        self.hardwarePort = hardwarePort
        self.deviceName = deviceName
        self.serviceOrder = serviceOrder
        self.isEnabledInSystem = isEnabledInSystem
        self.interfaceSnapshot = interfaceSnapshot
        self.persistentRouteCount = persistentRouteCount
    }
}

public struct SystemPersistentRoute: Hashable, Sendable, Codable, Equatable {
    public var network: IPv4Address
    public var subnetMask: IPv4Address
    public var gateway: IPv4Address

    public init(network: IPv4Address, subnetMask: IPv4Address, gateway: IPv4Address) {
        self.network = network
        self.subnetMask = subnetMask
        self.gateway = gateway
    }

    public var prefixLength: UInt8 {
        (try? CIDRBlock.prefixLength(fromSubnetMask: subnetMask)) ?? 32
    }

    public var cidr: CIDRBlock? {
        try? CIDRBlock(network: network, prefixLength: prefixLength)
    }
}
