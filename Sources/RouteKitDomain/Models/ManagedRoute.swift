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

public enum AppearanceStyle: String, Sendable, Codable, Equatable, CaseIterable, Hashable {
    case system
    case light
    case dark
}

public enum AppLanguage: String, Sendable, Codable, Equatable, CaseIterable, Hashable {
    case english
    case chinese
}

public struct AppPreferences: Hashable, Sendable, Codable, Equatable {
    public var schemaVersion: Int
    public var showMenuBarItem: Bool
    public var hideNoiseKernelRoutes: Bool
    public var snapshotRetentionCount: Int
    public var appearanceStyle: AppearanceStyle
    public var language: AppLanguage

    public init(
        schemaVersion: Int = 1,
        showMenuBarItem: Bool = false,
        hideNoiseKernelRoutes: Bool = true,
        snapshotRetentionCount: Int = 50,
        appearanceStyle: AppearanceStyle = .system,
        language: AppLanguage = .english
    ) {
        self.schemaVersion = schemaVersion
        self.showMenuBarItem = showMenuBarItem
        self.hideNoiseKernelRoutes = hideNoiseKernelRoutes
        self.snapshotRetentionCount = snapshotRetentionCount
        self.appearanceStyle = appearanceStyle
        self.language = language
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case showMenuBarItem
        case hideNoiseKernelRoutes
        case snapshotRetentionCount
        case appearanceStyle
        case language
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        showMenuBarItem = try container.decodeIfPresent(Bool.self, forKey: .showMenuBarItem) ?? false
        hideNoiseKernelRoutes = try container.decodeIfPresent(Bool.self, forKey: .hideNoiseKernelRoutes) ?? true
        snapshotRetentionCount = try container.decodeIfPresent(Int.self, forKey: .snapshotRetentionCount) ?? 50
        if let raw = try container.decodeIfPresent(String.self, forKey: .appearanceStyle),
            let style = AppearanceStyle(rawValue: raw)
        {
            appearanceStyle = style
        } else {
            appearanceStyle = .system
        }
        if let raw = try container.decodeIfPresent(String.self, forKey: .language),
            let language = AppLanguage(rawValue: raw)
        {
            self.language = language
        } else {
            language = .english
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(showMenuBarItem, forKey: .showMenuBarItem)
        try container.encode(hideNoiseKernelRoutes, forKey: .hideNoiseKernelRoutes)
        try container.encode(snapshotRetentionCount, forKey: .snapshotRetentionCount)
        try container.encode(appearanceStyle, forKey: .appearanceStyle)
        try container.encode(language, forKey: .language)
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
