import Foundation
import RouteKitDomain

public struct MacOSSystemReadAdapter: SystemReadAdapter {
    public init() {}

    public func listNetworkServices() async throws -> [NetworkService] {
        let order = try await ProcessRunner.run(
            executable: "/usr/sbin/networksetup",
            arguments: ["-listnetworkserviceorder"]
        )
        guard order.exitCode == 0 else {
            throw RouteKitError.parseServiceListFailed(snippet: String(order.stdout.prefix(400)))
        }
        let parsed: [NetworkSetupParser.ServiceOrderEntry]
        switch NetworkSetupParser.parseServiceOrder(order.stdout) {
        case .success(let entries): parsed = entries
        case .parseFailure(let error): throw error
        }

        var services: [NetworkService] = []
        for entry in parsed {
            let info = try await ProcessRunner.run(
                executable: "/usr/sbin/networksetup",
                arguments: ["-getinfo", entry.serviceName]
            )
            let snapshot: InterfaceSnapshot
            if info.exitCode == 0 {
                switch NetworkSetupParser.parseGetInfo(info.stdout) {
                case .success(let snap): snapshot = snap
                case .parseFailure:
                    snapshot = InterfaceSnapshot(linkStatus: .unavailable)
                }
            } else {
                snapshot = InterfaceSnapshot(linkStatus: .unavailable)
            }

            var count = 0
            let routes = try await ProcessRunner.run(
                executable: "/usr/sbin/networksetup",
                arguments: ["-getadditionalroutes", entry.serviceName]
            )
            switch NetworkSetupParser.parseAdditionalRoutes(routes.stdout, exitCode: routes.exitCode) {
            case .success(let list): count = list.count
            case .parseFailure: count = 0
            }

            services.append(
                NetworkService(
                    serviceName: entry.serviceName,
                    hardwarePort: entry.hardwarePort,
                    deviceName: entry.deviceName,
                    serviceOrder: entry.serviceOrder,
                    isEnabledInSystem: entry.isEnabledInSystem,
                    interfaceSnapshot: snapshot,
                    persistentRouteCount: count
                )
            )
        }

        if let kernel = try? await getKernelRoutes() {
            let defaults = kernel.filter { $0.destination == "default" || $0.destination == "0.0.0.0/0" }
            if let primary = defaults.first {
                services = services.map { service in
                    var copy = service
                    copy.interfaceSnapshot.isDefaultEgress = service.deviceName == primary.interfaceName
                    return copy
                }
            }
        }
        return services
    }

    public func getPersistentRoutes(serviceName: String) async throws -> [SystemPersistentRoute] {
        let result = try await ProcessRunner.run(
            executable: "/usr/sbin/networksetup",
            arguments: ["-getadditionalroutes", serviceName]
        )
        switch NetworkSetupParser.parseAdditionalRoutes(result.stdout + result.stderr, exitCode: result.exitCode) {
        case .success(let routes): return routes
        case .parseFailure(let error): throw error
        }
    }

    public func getKernelRoutes() async throws -> [KernelRouteEntry] {
        let result = try await ProcessRunner.run(
            executable: "/usr/sbin/netstat",
            arguments: ["-rn", "-f", "inet"]
        )
        switch NetstatParser.parse(result.stdout, exitCode: result.exitCode) {
        case .success(let entries): return entries
        case .parseFailure(let error): throw error
        }
    }

    public func resolveHostIPv4(_ host: String) async throws -> DNSResolution {
        DNSResolver.resolve(host)
    }

    public func lookupRoute(_ ip: IPv4Address) async throws -> RouteLookupRaw {
        let result = try await ProcessRunner.run(
            executable: "/sbin/route",
            arguments: ["-n", "get", ip.dotted]
        )
        switch RouteLookupParser.parse(result.stdout + result.stderr, exitCode: result.exitCode) {
        case .success(let raw): return raw
        case .parseFailure(let error): throw error
        }
    }

    public func probeICMP(_ ip: IPv4Address, count: Int, timeoutMs: Int) async throws -> ConnectivityProbe {
        let result = try await ProcessRunner.run(
            executable: "/sbin/ping",
            arguments: ["-n", "-c", "\(count)", "-W", "\(timeoutMs)", ip.dotted],
            timeoutSeconds: 4
        )
        switch PingParser.parse(result.stdout + result.stderr, exitCode: result.exitCode) {
        case .success(let probe): return probe
        case .parseFailure(let error): throw error
        }
    }
}
