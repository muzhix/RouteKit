import Foundation

public enum AddressFamily: String, Sendable, Codable {
    case ipv4
    case ipv6
}

public enum TargetMode: String, Sendable, Codable {
    case cidr
    case host
}

public enum RouteOriginKind: String, Sendable, Codable {
    case userCreated = "user_created"
    case imported
    case implicitAdopted = "implicit_adopted"
}

public struct RouteSpec: Hashable, Sendable, Codable, Equatable {
    public var addressFamily: AddressFamily
    public var targetMode: TargetMode
    public var network: IPv4Address
    public var prefixLength: UInt8
    public var subnetMask: IPv4Address
    public var gateway: IPv4Address
    public var serviceName: String

    public init(
        addressFamily: AddressFamily = .ipv4,
        targetMode: TargetMode = .cidr,
        network: IPv4Address,
        prefixLength: UInt8,
        subnetMask: IPv4Address,
        gateway: IPv4Address,
        serviceName: String
    ) {
        self.addressFamily = addressFamily
        self.targetMode = targetMode
        self.network = network
        self.prefixLength = prefixLength
        self.subnetMask = subnetMask
        self.gateway = gateway
        self.serviceName = serviceName
    }

    public var cidr: CIDRBlock? {
        try? CIDRBlock(network: network, prefixLength: prefixLength)
    }

    public var persistentTriple: SystemPersistentRoute {
        SystemPersistentRoute(network: network, subnetMask: subnetMask, gateway: gateway)
    }
}

public struct ManagedRoute: Hashable, Sendable, Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var spec: RouteSpec
    public var desiredEnabled: Bool
    public var groupId: String?
    public var note: String
    public var origin: RouteOriginKind
    public var createdAt: String
    public var updatedAt: String

    public init(
        id: String,
        name: String,
        spec: RouteSpec,
        desiredEnabled: Bool,
        groupId: String? = nil,
        note: String = "",
        origin: RouteOriginKind = .userCreated,
        createdAt: String,
        updatedAt: String
    ) {
        self.id = id
        self.name = name
        self.spec = spec
        self.desiredEnabled = desiredEnabled
        self.groupId = groupId
        self.note = note
        self.origin = origin
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct RouteGroup: Hashable, Sendable, Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var sortOrder: Int
    public var colorTag: String

    public init(id: String, name: String, sortOrder: Int, colorTag: String = "blue") {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
        self.colorTag = colorTag
    }
}

public struct AppPreferences: Hashable, Sendable, Codable, Equatable {
    public var schemaVersion: Int
    public var showMenuBarItem: Bool
    public var hideNoiseKernelRoutes: Bool
    public var snapshotRetentionCount: Int

    public init(
        schemaVersion: Int = 1,
        showMenuBarItem: Bool = false,
        hideNoiseKernelRoutes: Bool = true,
        snapshotRetentionCount: Int = 50
    ) {
        self.schemaVersion = schemaVersion
        self.showMenuBarItem = showMenuBarItem
        self.hideNoiseKernelRoutes = hideNoiseKernelRoutes
        self.snapshotRetentionCount = snapshotRetentionCount
    }
}

public struct LocalConfig: Hashable, Sendable, Codable, Equatable {
    public var schemaVersion: Int
    public var routes: [ManagedRoute]
    public var groups: [RouteGroup]
    public var preferences: AppPreferences

    public init(
        schemaVersion: Int = 1,
        routes: [ManagedRoute] = [],
        groups: [RouteGroup] = [],
        preferences: AppPreferences = AppPreferences()
    ) {
        self.schemaVersion = schemaVersion
        self.routes = routes
        self.groups = groups
        self.preferences = preferences
    }
}
