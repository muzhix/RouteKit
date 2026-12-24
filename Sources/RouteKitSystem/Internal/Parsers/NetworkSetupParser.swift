import Foundation
import RouteKitDomain

public enum NetworkSetupParser {
    public struct ServiceOrderEntry: Sendable, Equatable {
        public var serviceName: String
        public var hardwarePort: String
        public var deviceName: String
        public var serviceOrder: Int
        public var isEnabledInSystem: Bool
    }

    public static func parseServiceOrder(_ stdout: String) -> ParseOutcome<[ServiceOrderEntry]> {
        let lines = stdout.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        var entries: [ServiceOrderEntry] = []
        var pendingName: (name: String, order: Int, enabled: Bool)?
        var order = 0

        for line in lines {
            if line.isEmpty { continue }
            if line.hasPrefix("An asterisk") { continue }

            if line.hasPrefix("(Hardware Port:") {
                guard let pending = pendingName else {
                    return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
                }
                // (Hardware Port: Ethernet, Device: en0)
                let inner = line.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
                let parts = inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                var hardware = ""
                var device = ""
                for part in parts {
                    if part.hasPrefix("Hardware Port:") {
                        hardware = String(part.dropFirst("Hardware Port:".count).trimmingCharacters(in: .whitespaces))
                    } else if part.hasPrefix("Device:") {
                        device = String(part.dropFirst("Device:".count).trimmingCharacters(in: .whitespaces))
                    }
                }
                entries.append(
                    ServiceOrderEntry(
                        serviceName: pending.name,
                        hardwarePort: hardware,
                        deviceName: device,
                        serviceOrder: pending.order,
                        isEnabledInSystem: pending.enabled
                    )
                )
                pendingName = nil
                continue
            }

            if line.hasPrefix("(") {
                if pendingName != nil {
                    return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
                }
                guard let close = line.firstIndex(of: ")") else {
                    return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
                }
                let marker = String(line[line.index(after: line.startIndex)..<close])
                let name = line[line.index(after: close)...].trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else {
                    return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
                }
                let enabled = marker != "*"
                if enabled {
                    guard Int(marker) != nil else {
                        return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
                    }
                }
                order += 1
                pendingName = (name, order, enabled)
                continue
            }

            return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
        }

        if pendingName != nil {
            return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
        }
        return .success(entries)
    }

    public static func parseGetInfo(_ stdout: String) -> ParseOutcome<InterfaceSnapshot> {
        let lines = stdout.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        var ip: IPv4Address?
        var mask: IPv4Address?
        var router: IPv4Address?
        var sawIP = false

        for line in lines {
            if line.hasPrefix("IP address:") {
                sawIP = true
                let value = line.dropFirst("IP address:".count).trimmingCharacters(in: .whitespaces)
                if value == "none" || value.isEmpty {
                    ip = nil
                } else if let parsed = IPv4Address.parse(value) {
                    ip = parsed
                } else {
                    return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
                }
            } else if line.hasPrefix("Subnet mask:") {
                let value = line.dropFirst("Subnet mask:".count).trimmingCharacters(in: .whitespaces)
                if value == "none" || value.isEmpty {
                    mask = nil
                } else if let parsed = IPv4Address.parse(value) {
                    mask = parsed
                } else {
                    return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
                }
            } else if line.hasPrefix("Router:") {
                let value = line.dropFirst("Router:".count).trimmingCharacters(in: .whitespaces)
                if value == "none" || value.isEmpty {
                    router = nil
                } else if let parsed = IPv4Address.parse(value) {
                    router = parsed
                } else {
                    return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
                }
            }
        }

        if !sawIP {
            return .parseFailure(.parseServiceListFailed(snippet: clip(stdout)))
        }

        let status: LinkStatus = ip == nil ? .disconnected : .connected
        return .success(
            InterfaceSnapshot(
                linkStatus: status,
                ipv4Address: ip,
                subnetMask: mask,
                routerGateway: router,
                isDefaultEgress: false
            )
        )
    }

    /// Fail-Closed: only exact empty-state copy yields [].
    /// Disabled services prepend `(Please note: <service> is currently disabled)`.
    public static func parseAdditionalRoutes(_ stdout: String, exitCode: Int32) -> ParseOutcome<[SystemPersistentRoute]>
    {
        if exitCode != 0 {
            return .parseFailure(.parseAdditionalRoutesUnexpected(snippet: clip(stdout)))
        }
        let payload = droppingDisabledServiceNote(stdout)
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .parseFailure(.parseAdditionalRoutesUnexpected(snippet: clip(stdout)))
        }

        if isEmptyRoutesCopy(trimmed) {
            return .success([])
        }

        var routes: [SystemPersistentRoute] = []
        for rawLine in payload.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let parts = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard parts.count == 3,
                let network = IPv4Address.parse(parts[0]),
                let mask = IPv4Address.parse(parts[1]),
                let gateway = IPv4Address.parse(parts[2])
            else {
                return .parseFailure(.parseAdditionalRoutesUnexpected(snippet: clip(stdout)))
            }
            routes.append(SystemPersistentRoute(network: network, subnetMask: mask, gateway: gateway))
        }
        if routes.isEmpty {
            return .parseFailure(.parseAdditionalRoutesUnexpected(snippet: clip(stdout)))
        }
        return .success(routes)
    }

    public static func isEmptyRoutesCopy(_ text: String) -> Bool {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.contains("\n") { return false }
        // Observed on macOS 11–26:
        if line.hasPrefix("There are no additional IPv4 routes on ") && line.hasSuffix(".") {
            return true
        }
        // Documented historical copy in early landing notes:
        if line.hasPrefix("There aren't any additional routes set on ") {
            return true
        }
        return false
    }

    public static func isDisabledServiceNote(_ line: String) -> Bool {
        let prefix = "(Please note: "
        let suffix = " is currently disabled)"
        guard line.hasPrefix(prefix), line.hasSuffix(suffix) else { return false }
        let name = line.dropFirst(prefix.count).dropLast(suffix.count)
        return !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    static func droppingDisabledServiceNote(_ stdout: String) -> String {
        let lines = stdout.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard let firstIndex = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        else {
            return stdout
        }
        let first = String(lines[firstIndex]).trimmingCharacters(in: .whitespaces)
        guard isDisabledServiceNote(first) else { return stdout }
        return lines.enumerated().compactMap { index, line in
            index == firstIndex ? nil : String(line)
        }.joined(separator: "\n")
    }

    private static func clip(_ text: String) -> String {
        String(text.prefix(400))
    }
}
