import Foundation

public struct IPv4Address: Hashable, Sendable, Codable, Comparable, CustomStringConvertible {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public init(_ dotted: String) throws {
        let parts = dotted.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { throw RouteKitError.invalidIPv4(dotted) }
        var value: UInt32 = 0
        for part in parts {
            guard !part.isEmpty, part.allSatisfy(\.isNumber) else { throw RouteKitError.invalidIPv4(dotted) }
            if part.count > 1 && part.first == "0" { throw RouteKitError.invalidIPv4(dotted) }
            guard let octet = UInt32(part), octet <= 255 else { throw RouteKitError.invalidIPv4(dotted) }
            value = (value << 8) | octet
        }
        self.rawValue = value
    }

    public static func parse(_ dotted: String) -> IPv4Address? {
        try? IPv4Address(dotted)
    }

    public var dotted: String {
        let a = (rawValue >> 24) & 0xFF
        let b = (rawValue >> 16) & 0xFF
        let c = (rawValue >> 8) & 0xFF
        let d = rawValue & 0xFF
        return "\(a).\(b).\(c).\(d)"
    }

    public var description: String { dotted }

    public var isUnspecified: Bool { rawValue == 0 }
    public var isBroadcast: Bool { rawValue == 0xFFFF_FFFF }
    public var isLoopback: Bool { (rawValue >> 24) == 127 }
    public var isMulticast: Bool { (rawValue >> 28) == 0xE }

    /// Fake-IP range 198.18.0.0/15
    public var isProxyFakeIP: Bool {
        (rawValue & 0xFFFE_0000) == 0xC612_0000
    }

    public static func < (lhs: IPv4Address, rhs: IPv4Address) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        try self.init(text)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(dotted)
    }
}

public struct CIDRBlock: Hashable, Sendable, Codable, CustomStringConvertible {
    public var network: IPv4Address
    public var prefixLength: UInt8

    public init(network: IPv4Address, prefixLength: UInt8) throws {
        guard prefixLength <= 32 else { throw RouteKitError.invalidIPv4("prefix \(prefixLength)") }
        self.network = network
        self.prefixLength = prefixLength
    }

    public static func mask(prefixLength: UInt8) -> UInt32 {
        if prefixLength == 0 { return 0 }
        return ~UInt32(0) << (32 - prefixLength)
    }

    public var mask: UInt32 { Self.mask(prefixLength: prefixLength) }

    public var subnetMask: IPv4Address { IPv4Address(rawValue: mask) }

    public var description: String { "\(network.dotted)/\(prefixLength)" }

    public var isDefaultRoute: Bool { prefixLength == 0 && network.rawValue == 0 }

    public func contains(_ address: IPv4Address) -> Bool {
        (address.rawValue & mask) == (network.rawValue & mask)
    }

    public func overlaps(_ other: CIDRBlock) -> Bool {
        let minPrefix = min(prefixLength, other.prefixLength)
        let minMask = Self.mask(prefixLength: minPrefix)
        return (network.rawValue & minMask) == (other.network.rawValue & minMask)
    }

    public static func normalize(address: IPv4Address, prefixLength: UInt8) throws -> (
        block: CIDRBlock, hadHostBits: Bool
    ) {
        let mask = Self.mask(prefixLength: prefixLength)
        let networkRaw = address.rawValue & mask
        let hadHostBits = (address.rawValue & ~mask) != 0
        let block = try CIDRBlock(network: IPv4Address(rawValue: networkRaw), prefixLength: prefixLength)
        return (block, hadHostBits)
    }

    public static func prefixLength(fromSubnetMask mask: IPv4Address) throws -> UInt8 {
        let value = mask.rawValue
        if value == 0 { return 0 }
        var prefix: UInt8 = 0
        var seenZero = false
        for bit in (0..<32).reversed() {
            let isOne = ((value >> bit) & 1) == 1
            if isOne {
                if seenZero { throw RouteKitError.invalidIPv4(mask.dotted) }
                prefix += 1
            } else {
                seenZero = true
            }
        }
        return prefix
    }
}
