import Foundation
import RouteKitDomain

public enum NetstatParser {
    public static func parse(_ stdout: String, exitCode: Int32 = 0) -> ParseOutcome<[KernelRouteEntry]> {
        if exitCode != 0 {
            return .parseFailure(.parseKernelTableFailed(snippet: clip(stdout)))
        }
        let lines = stdout.split(whereSeparator: \.isNewline).map(String.init)
        guard lines.contains(where: { $0.contains("Destination") && $0.contains("Gateway") }) else {
            return .parseFailure(.parseKernelTableFailed(snippet: clip(stdout)))
        }

        var entries: [KernelRouteEntry] = []
        var inInternet = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "Internet:" {
                inInternet = true
                continue
            }
            if trimmed.hasPrefix("Internet6") { break }
            if !inInternet { continue }
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("Destination") { continue }

            let cols = splitColumns(line)
            guard cols.count >= 4 else {
                return .parseFailure(.parseKernelTableFailed(snippet: clip(line)))
            }
            let destRaw = cols[0]
            let gateway = cols[1]
            let flags = cols[2]
            let netif = cols[3]

            let parsedDest = parseDestination(destRaw)
            guard let parsedDest else {
                return .parseFailure(.parseKernelTableFailed(snippet: clip(line)))
            }

            entries.append(
                KernelRouteEntry(
                    destination: parsedDest.display,
                    gateway: gateway,
                    interfaceName: netif,
                    flags: flags.map(String.init),
                    cidr: parsedDest.cidr
                )
            )
        }
        return .success(entries)
    }

    public struct ParsedDestination: Equatable {
        public var display: String
        public var cidr: CIDRBlock?
        public var isDefault: Bool
    }

    public static func parseDestination(_ raw: String) -> ParsedDestination? {
        if raw == "default" {
            return ParsedDestination(
                display: "default", cidr: try? CIDRBlock(network: IPv4Address(rawValue: 0), prefixLength: 0),
                isDefault: true)
        }

        var host = raw
        var explicitPrefix: UInt8?
        if let slash = raw.firstIndex(of: "/") {
            host = String(raw[..<slash])
            let prefixText = String(raw[raw.index(after: slash)...])
            guard let prefix = UInt8(prefixText), prefix <= 32 else { return nil }
            explicitPrefix = prefix
        }

        guard let expanded = expandBSD(host) else { return nil }
        let prefix: UInt8
        if let explicitPrefix {
            prefix = explicitPrefix
        } else {
            prefix = inferredPrefix(host)
        }
        guard let cidr = try? CIDRBlock.normalize(address: expanded, prefixLength: prefix).block else { return nil }
        return ParsedDestination(display: cidr.description, cidr: cidr, isDefault: false)
    }

    /// BSD inet_network: omitted trailing octets are zero.
    public static func expandBSD(_ host: String) -> IPv4Address? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard (1...4).contains(parts.count) else { return nil }
        var octets: [UInt32] = []
        for part in parts {
            guard let value = UInt32(part), value <= 255 else { return nil }
            if part.count > 1 && part.first == "0" { return nil }
            octets.append(value)
        }
        while octets.count < 4 { octets.append(0) }
        let raw = (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3]
        return IPv4Address(rawValue: raw)
    }

    public static func inferredPrefix(_ host: String) -> UInt8 {
        let count = host.split(separator: ".", omittingEmptySubsequences: false).count
        switch count {
        case 1: return 8
        case 2: return 16
        case 3: return 24
        default: return 32
        }
    }

    private static func splitColumns(_ line: String) -> [String] {
        line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    private static func clip(_ text: String) -> String {
        String(text.prefix(400))
    }
}
