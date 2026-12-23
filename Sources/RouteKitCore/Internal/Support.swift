import Foundation
import RouteKitDomain

public struct ULIDGenerator: IDGenerator {
    public init() {}
    public func next(prefix: String) -> String {
        let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        var time = UInt64(Date().timeIntervalSince1970 * 1000)
        var chars = Array(repeating: Character("0"), count: 26)
        for i in (0..<10).reversed() {
            chars[i] = alphabet[Int(time & 31)]
            time >>= 5
        }
        for i in 10..<26 {
            chars[i] = alphabet[Int.random(in: 0..<31)]
        }
        return prefix + String(chars)
    }
}

struct FixedClock: Clock {
    var date: Date
    func now() -> Date { date }
    func nowISO8601() -> String { RouteKitTime.iso8601(date) }
}

enum RouteOriginClassifier {
    static func classify(
        entry: KernelRouteEntry,
        managed: [ManagedRoute],
        system: [String: [SystemPersistentRoute]],
        services: [NetworkService],
        primaryDefaultInterface: String?
    ) -> KernelRouteEntry {
        var copy = entry
        if let service = services.first(where: { $0.deviceName == entry.interfaceName }) {
            copy.serviceName = service.serviceName
        }

        if let cidr = entry.cidr {
            if let match = managed.first(where: {
                $0.desiredEnabled && $0.spec.network == cidr.network && $0.spec.prefixLength == cidr.prefixLength
            }) {
                copy.origin = .staticManaged
                copy.matchedManagedRouteId = match.id
                return copy
            }
            for (_, routes) in system {
                if routes.contains(where: { $0.network == cidr.network && $0.prefixLength == cidr.prefixLength }) {
                    copy.origin = .staticManaged
                    return copy
                }
            }
        }

        if entry.destination == "default" || entry.destination == "0.0.0.0/0" {
            copy.origin = entry.interfaceName == primaryDefaultInterface ? .systemDefault : .interfaceDefault
            return copy
        }
        if entry.interfaceName.hasPrefix("utun") || entry.interfaceName.hasPrefix("ppp")
            || entry.interfaceName.hasPrefix("ipsec")
        {
            copy.origin = .vpnOrTunnel
            return copy
        }
        if entry.gateway.hasPrefix("link#") || entry.interfaceName == "lo0" {
            copy.origin = .direct
            return copy
        }
        if entry.flags.contains("S") {
            copy.origin = .staticUnmanaged
            return copy
        }
        copy.origin = .other
        return copy
    }
}
