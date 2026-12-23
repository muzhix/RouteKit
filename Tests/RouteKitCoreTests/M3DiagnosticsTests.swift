import Foundation
import RouteKitDomain
import RouteKitStorage
import Testing

@testable import RouteKitCore

struct M3DiagnosticsTests {
    @Test func domainMultiIPAndIPv6Only() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m3-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()

        let multi = await facade.resolveAndLookup("gitlab.example.test")
        #expect(multi.resolvedIPv4s.count == 2)
        #expect(multi.selectedIPv4?.dotted == "172.18.177.132")

        let v6 = await facade.resolveAndLookup("v6.example.test")
        #expect(v6.status == "ipv6_only")
        #expect(v6.message?.contains("IPv4") == true)
    }

    @Test func probeNoResponseIsNotSystemError() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        await reader.setProbe(
            ConnectivityProbe(state: .noResponse, sent: 3, received: 0, avgLatencyMs: nil, summary: "无 ICMP 响应")
        )
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m3b-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        let probe = await facade.probe(try IPv4Address("172.18.177.132"))
        #expect(probe.state == .noResponse)
        #expect(probe.received == 0)
    }

    @Test func menuBarImmediateBlockedWhenPending() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m3c-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_pending",
                name: "p",
                spec: RouteSpec(
                    network: try IPv4Address("10.30.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        let report = await facade.applySingleImmediate(
            ManagedRoute(
                id: "rt_other",
                name: "o",
                spec: RouteSpec(
                    network: try IPv4Address("10.31.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        #expect(report.error == .pendingConflict)
        #expect(await privilege.callCount == 0)
    }
}

extension StubSystemReadAdapter {
    func setProbe(_ probe: ConnectivityProbe) {
        probeResult = probe
    }
}
