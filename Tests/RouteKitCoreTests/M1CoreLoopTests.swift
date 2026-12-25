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
        let remaining = await reader.persistent["DL-DOCK"] ?? []
        #expect(remaining.contains { $0.network.dotted == "172.18.0.0" && $0.prefixLength == 16 })
        #expect(remaining.contains { $0.network.dotted == "172.19.0.0" && $0.prefixLength == 16 })
    }

    @Test func addingRoutePreservesUnmanagedSystemRouteInPreviewAndApply() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m1-keep-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_keep",
                name: "CW",
                spec: RouteSpec(
                    network: try IPv4Address("10.76.203.37"),
                    prefixLength: 32,
                    subnetMask: try IPv4Address("255.255.255.255"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )

        let preview = await facade.pendingPreview()
        let dock = try #require(preview.first { $0.serviceName == "DL-DOCK" })
        #expect(dock.desired.contains { $0.network.dotted == "172.18.0.0" && $0.prefixLength == 16 })
        #expect(dock.desired.contains { $0.network.dotted == "10.76.203.37" && $0.prefixLength == 32 })
        #expect(dock.diff?.added.contains { $0.network.dotted == "10.76.203.37" } == true)
        #expect(dock.diff?.removed.isEmpty != false)
        #expect(dock.diff?.removed.contains { $0.network.dotted == "172.18.0.0" } != true)

        let report = await facade.applyPendingChanges()
        #expect(report.services.contains { $0.succeeded && $0.serviceName == "DL-DOCK" })
        let remaining = await reader.persistent["DL-DOCK"] ?? []
        #expect(remaining.contains { $0.network.dotted == "172.18.0.0" && $0.prefixLength == 16 })
        #expect(remaining.contains { $0.network.dotted == "10.76.203.37" && $0.prefixLength == 32 })
    }

    @Test func deletingUnmanagedRouteKeepsOtherSystemRoutes() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m1-del-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_extra",
                name: "extra",
                spec: RouteSpec(
                    network: try IPv4Address("10.76.203.37"),
                    prefixLength: 32,
                    subnetMask: try IPv4Address("255.255.255.255"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        _ = await facade.applyPendingChanges()

        let unmanaged = await facade.reconciledRoutes().first {
            $0.status == .unmanagedDiscovered && $0.systemRoute?.network.dotted == "172.18.0.0"
        }
        let unmanagedId = try #require(unmanaged?.id)
        try await facade.stageDelete(routeId: unmanagedId)

        let preview = await facade.pendingPreview()
        let dock = try #require(preview.first { $0.serviceName == "DL-DOCK" })
        #expect(dock.diff?.removed.contains { $0.network.dotted == "172.18.0.0" } == true)
        #expect(dock.desired.contains { $0.network.dotted == "10.76.203.37" && $0.prefixLength == 32 })
        #expect(dock.desired.contains { $0.network.dotted == "172.18.0.0" } != true)

        let report = await facade.applyPendingChanges()
        #expect(report.services.contains { $0.succeeded && $0.serviceName == "DL-DOCK" })
        let remaining = await reader.persistent["DL-DOCK"] ?? []
        #expect(remaining.contains { $0.network.dotted == "172.18.0.0" } != true)
        #expect(remaining.contains { $0.network.dotted == "10.76.203.37" && $0.prefixLength == 32 })
    }

    @Test func cancelingOnePendingChangeKeepsTheOther() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m1-cancel-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_a",
                name: "A",
                spec: RouteSpec(
                    network: try IPv4Address("10.76.203.37"),
                    prefixLength: 32,
                    subnetMask: try IPv4Address("255.255.255.255"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_b",
                name: "B",
                spec: RouteSpec(
                    network: try IPv4Address("10.76.203.38"),
                    prefixLength: 32,
                    subnetMask: try IPv4Address("255.255.255.255"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )

        let preview = await facade.pendingPreview()
        let dock = try #require(preview.first { $0.serviceName == "DL-DOCK" })
        let addedA = try #require(dock.changes.first { $0.kind == .added && $0.route.network.dotted == "10.76.203.37" })
        await facade.discardPendingChange(addedA)

        #expect(await facade.hasPendingChanges())
        let after = try #require(await facade.pendingPreview().first { $0.serviceName == "DL-DOCK" })
        #expect(after.changes.contains { $0.kind == .added && $0.route.network.dotted == "10.76.203.38" })
        #expect(after.changes.contains { $0.route.network.dotted == "10.76.203.37" } != true)
        #expect(after.desired.contains { $0.network.dotted == "172.18.0.0" && $0.prefixLength == 16 })
        #expect(await facade.config.routes.contains { $0.id == "rt_a" } != true)
        #expect(await facade.config.routes.contains { $0.id == "rt_b" })

        let last = try #require(after.changes.first { $0.kind == .added && $0.route.network.dotted == "10.76.203.38" })
        await facade.discardPendingChange(last)
        #expect(await facade.hasPendingChanges() == false)
        #expect(await facade.config.routes.isEmpty)
        let remaining = await reader.persistent["DL-DOCK"] ?? []
        #expect(remaining.contains { $0.network.dotted == "172.18.0.0" && $0.prefixLength == 16 })
        #expect(remaining.contains { $0.network.dotted == "10.76.203.37" } != true)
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
