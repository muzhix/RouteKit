import Foundation
import RouteKitDomain
import RouteKitStorage
import Testing

@testable import RouteKitCore
@testable import RouteKitSystem

struct M1CoreLoopTests {
    @Test func unmanagedSystemRouteIsNotPersistedOnRefresh() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m1-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        let rows = await facade.reconciledRoutes()
        #expect(rows.contains { $0.status == .unmanagedDiscovered })
        let config = try await store.loadConfig()
        #expect(config.routes.isEmpty)
    }

    @Test func stagedApplyWritesSnapshotThenPrivilegeOnce() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m1b-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_m1",
                name: "lab",
                spec: RouteSpec(
                    network: try IPv4Address("172.19.0.0"),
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
        #expect(await facade.hasPendingChanges())
        let report = await facade.applyPendingChanges()
        #expect(report.services.contains { $0.succeeded && $0.serviceName == "DL-DOCK" })
        #expect(await privilege.callCount == 1)
        let snaps = try await store.listSnapshots(serviceName: "DL-DOCK")
        #expect(!snaps.isEmpty)
        #expect(await facade.hasPendingChanges() == false)
    }

    @Test func privilegeScriptRebuildsNumericTriples() throws {
        let plan = ServiceWritePlan(
            serviceName: "DL-DOCK",
            routes: [
                SystemPersistentRoute(
                    network: try IPv4Address("172.18.0.0"),
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254")
                )
            ]
        )
        let shell = try AppleScriptPrivilegeExecutor.buildShellCommand(plans: [plan])
        #expect(
            shell.contains("/usr/sbin/networksetup -setadditionalroutes 'DL-DOCK' 172.18.0.0 255.255.0.0 10.0.10.254"))
        #expect(shell.contains("__RK_OK__:0"))
        let empty = try AppleScriptPrivilegeExecutor.buildShellCommand(
            plans: [ServiceWritePlan(serviceName: "Wi-Fi", routes: [])]
        )
        #expect(empty.contains("-setadditionalroutes 'Wi-Fi'"))
        #expect(!empty.contains("172.18"))
    }
}
