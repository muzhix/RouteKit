import Darwin
import Foundation
import RouteKitDomain

enum DNSResolver {
    static func resolve(_ host: String) -> DNSResolution {
        if let ip = IPv4Address.parse(host) {
            return DNSResolution(status: .resolved, ipv4s: [ip])
        }

        let ipv4s = lookup(host, family: AF_INET)
        if !ipv4s.isEmpty {
            return DNSResolution(status: .resolved, ipv4s: ipv4s)
        }
        let ipv6 = lookupIPv6Exists(host)
        if ipv6 {
            return DNSResolution(status: .ipv6Only, ipv4s: [], message: "仅解析到 IPv6")
        }
        return DNSResolution(status: .failed, ipv4s: [], message: "域名解析失败")
    }

    private static func lookup(_ host: String, family: Int32) -> [IPv4Address] {
        var hints = addrinfo(
            ai_flags: AI_ADDRCONFIG,
            ai_family: family,
            ai_socktype: SOCK_STREAM,
            ai_protocol: 0,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var result: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, nil, &hints, &result)
        guard status == 0, let first = result else { return [] }
        defer { freeaddrinfo(first) }

        var addresses: [IPv4Address] = []
        var seen = Set<UInt32>()
        var ptr: UnsafeMutablePointer<addrinfo>? = first
        while let current = ptr {
            if current.pointee.ai_family == AF_INET, let addr = current.pointee.ai_addr {
                addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { sin in
                    let raw = UInt32(bigEndian: sin.pointee.sin_addr.s_addr)
                    if seen.insert(raw).inserted {
                        addresses.append(IPv4Address(rawValue: raw))
                    }
                }
            }
            ptr = current.pointee.ai_next
        }
        return addresses
    }

    private static func lookupIPv6Exists(_ host: String) -> Bool {
        var hints = addrinfo(
            ai_flags: AI_ADDRCONFIG,
            ai_family: AF_INET6,
            ai_socktype: SOCK_STREAM,
            ai_protocol: 0,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var result: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, nil, &hints, &result)
        if let result { freeaddrinfo(result) }
        return status == 0
    }
}
