import Foundation
import RouteKitDomain
import RouteKitStorage

public actor StubSystemReadAdapter: SystemReadAdapter {
    public var services: [NetworkService]
    public var persistent: [String: [SystemPersistentRoute]]
    public var kernel: [KernelRouteEntry]
    public var dns: [String: DNSResolution]
    public var lookups: [UInt32: RouteLookupRaw]
    public var probeResult: ConnectivityProbe
    public var failPersistentRead: Bool
    public var probeDelayMs: Int

    public init(
        services: [NetworkService] = [],
        persistent: [String: [SystemPersistentRoute]] = [:],
        kernel: [KernelRouteEntry] = [],
        dns: [String: DNSResolution] = [:],
        lookups: [UInt32: RouteLookupRaw] = [:],
        probeResult: ConnectivityProbe = ConnectivityProbe(
            state: .completed, sent: 3, received: 3, avgLatencyMs: 1.0, summary: "可达"),
        failPersistentRead: Bool = false,
        probeDelayMs: Int = 0
    ) {
        self.services = services
        self.persistent = persistent
        self.kernel = kernel
        self.dns = dns
        self.lookups = lookups
        self.probeResult = probeResult
        self.failPersistentRead = failPersistentRead
        self.probeDelayMs = probeDelayMs
    }

    public func listNetworkServices() async throws -> [NetworkService] { services }

    public func getPersistentRoutes(serviceName: String) async throws -> [SystemPersistentRoute] {
        if failPersistentRead {
            throw RouteKitError.parseAdditionalRoutesUnexpected(snippet: "injected parse failure")
        }
        return persistent[serviceName] ?? []
    }

    public func getKernelRoutes() async throws -> [KernelRouteEntry] { kernel }

    public func resolveHostIPv4(_ host: String) async throws -> DNSResolution {
        if let ip = IPv4Address.parse(host) {
            return DNSResolution(status: .resolved, ipv4s: [ip])
        }
        return dns[host] ?? DNSResolution(status: .failed, ipv4s: [], message: "stub miss")
    }

    public func lookupRoute(_ ip: IPv4Address) async throws -> RouteLookupRaw {
        lookups[ip.rawValue]
            ?? RouteLookupRaw(
                destination: "default", mask: "default", gateway: "10.0.10.1", interfaceName: "en0",
                flags: ["UP", "GATEWAY"])
    }

    public func probeICMP(_ ip: IPv4Address, count: Int, timeoutMs: Int) async throws -> ConnectivityProbe {
        if probeDelayMs > 0 {
            try await Task.sleep(for: .milliseconds(probeDelayMs))
        }
        return probeResult
    }

    public func setProbeDelay(_ ms: Int) {
        probeDelayMs = ms
    }

    public func replacePersistent(service: String, routes: [SystemPersistentRoute]) {
        persistent[service] = routes
    }
}

public actor StubPrivilegeExecutor: PrivilegeExecutor {
    public var userCancelled = false
    public var failService: String?
    public private(set) var callCount = 0
    public private(set) var lastPlans: [ServiceWritePlan] = []
    public weak var reader: StubSystemReadAdapter?

    public init(reader: StubSystemReadAdapter? = nil) {
        self.reader = reader
    }

    public func attach(reader: StubSystemReadAdapter) {
        self.reader = reader
    }

    public func setPersistentRoutesBatch(plans: [ServiceWritePlan], allowedServices: Set<String>) async throws
        -> BatchPrivilegeResult
    {
        callCount += 1
        lastPlans = plans
        for plan in plans where !allowedServices.contains(plan.serviceName) {
            throw RouteKitError.privilegeExecutionFailed("whitelist")
        }
        if userCancelled {
            return BatchPrivilegeResult(userCancelled: true, services: [])
        }
        var results: [ServicePrivilegeResult] = []
        for plan in plans {
            if plan.serviceName == failService {
                results.append(
                    ServicePrivilegeResult(
                        serviceName: plan.serviceName, succeeded: false, exitCode: 1, message: "injected"))
            } else {
                await reader?.replacePersistent(service: plan.serviceName, routes: plan.routes)
                results.append(ServicePrivilegeResult(serviceName: plan.serviceName, succeeded: true, exitCode: 0))
            }
        }
        return BatchPrivilegeResult(userCancelled: false, services: results)
    }
}

public enum StubScenarios {
    public static func dualNIC() -> (StubSystemReadAdapter, [NetworkService]) {
        let wifi = NetworkService(
            serviceName: "Wi-Fi",
            hardwarePort: "Wi-Fi",
            deviceName: "en0",
            serviceOrder: 1,
            isEnabledInSystem: true,
            interfaceSnapshot: InterfaceSnapshot(
                linkStatus: .connected,
                ipv4Address: IPv4Address.parse("192.0.2.10"),
                subnetMask: IPv4Address.parse("255.255.255.0"),
                routerGateway: IPv4Address.parse("192.0.2.1"),
                isDefaultEgress: true
            )
        )
        let dock = NetworkService(
            serviceName: "DL-DOCK",
            hardwarePort: "USB Ethernet",
            deviceName: "en12",
            serviceOrder: 2,
            isEnabledInSystem: true,
            interfaceSnapshot: InterfaceSnapshot(
                linkStatus: .connected,
                ipv4Address: IPv4Address.parse("10.0.10.80"),
                subnetMask: IPv4Address.parse("255.255.255.0"),
                routerGateway: IPv4Address.parse("10.0.10.254"),
                isDefaultEgress: false
            )
        )
        let reader = StubSystemReadAdapter(
            services: [wifi, dock],
            persistent: [
                "Wi-Fi": [],
                "DL-DOCK": [
                    SystemPersistentRoute(
                        network: IPv4Address.parse("172.18.0.0")!,
                        subnetMask: IPv4Address.parse("255.255.0.0")!,
                        gateway: IPv4Address.parse("10.0.10.254")!
                    )
                ],
            ],
            kernel: [
                KernelRouteEntry(
                    destination: "default", gateway: "192.0.2.1", interfaceName: "en0", flags: ["U", "G", "S"],
                    cidr: try? CIDRBlock(network: IPv4Address(rawValue: 0), prefixLength: 0)),
                KernelRouteEntry(
                    destination: "172.18.0.0/16", gateway: "10.0.10.254", interfaceName: "en12",
                    flags: ["U", "G", "S"],
                    cidr: try? CIDRBlock(network: IPv4Address.parse("172.18.0.0")!, prefixLength: 16)),
            ],
            dns: [
                "gitlab.example.test": DNSResolution(
                    status: .resolved,
                    ipv4s: [IPv4Address.parse("172.18.177.132")!, IPv4Address.parse("172.18.177.133")!]),
                "fake.example.test": DNSResolution(status: .resolved, ipv4s: [IPv4Address.parse("198.18.0.42")!]),
                "v6.example.test": DNSResolution(status: .ipv6Only, ipv4s: []),
            ],
            lookups: [
                IPv4Address.parse("172.18.177.132")!.rawValue: RouteLookupRaw(
                    destination: "172.18.0.0",
                    mask: "255.255.0.0",
                    gateway: "10.0.10.254",
                    interfaceName: "en12",
                    flags: ["UP", "GATEWAY"]
                )
            ]
        )
        return (reader, [wifi, dock])
    }
}

public enum DebugBootstrap {
    public static func makeStubFacade() async -> RouteKitFacade {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(
            "RouteKitStub-\(UUID().uuidString)", isDirectory: true)
        let store = FileLocalStore(rootDirectory: tmp)
        return RouteKitFacade(reader: reader, privilege: privilege, store: store)
    }
}
