import Foundation
import Testing
@testable import RouteKitCore
import RouteKitDomain
import RouteKitStorage

struct M2ReconcileImportTests {
    @Test func localMetadataDoesNotPrivilege() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m2-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_meta",
                name: "n",
                spec: RouteSpec(
                    network: try IPv4Address("10.8.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: false,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        try await facade.saveLocalMetadata(routeId: "rt_meta", name: "新名称", groupId: nil, note: "备注")
        #expect(await privilege.callCount == 0)
        #expect(await facade.hasPendingChanges() == false)
        let loaded = try await store.loadConfig()
        #expect(loaded.routes.first?.name == "新名称")
    }

    @Test func exclusiveSwitchAndCrossServiceSingleAuth() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m2b-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()

        let office = ManagedRoute(
            id: "rt_office",
            name: "office",
            spec: RouteSpec(
                network: try IPv4Address("172.18.0.0"),
                prefixLength: 16,
                subnetMask: try IPv4Address("255.255.0.0"),
                gateway: try IPv4Address("10.0.10.254"),
                serviceName: "DL-DOCK"
            ),
            desiredEnabled: true,
            createdAt: "t",
            updatedAt: "t"
        )
        let lab = ManagedRoute(
            id: "rt_lab",
            name: "lab",
            spec: RouteSpec(
                network: try IPv4Address("172.18.0.0"),
                prefixLength: 16,
                subnetMask: try IPv4Address("255.255.0.0"),
                gateway: try IPv4Address("10.0.10.1"),
                serviceName: "DL-DOCK"
            ),
            desiredEnabled: false,
            createdAt: "t",
            updatedAt: "t"
        )
        try await facade.stageNewRoute(office)
        try await facade.stageNewRoute(lab)
        _ = await facade.applyPendingChanges()
        try await facade.exclusiveSwitch(disableId: "rt_office", enableId: "rt_lab")
        _ = await facade.applyPendingChanges()

        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_wifi",
                name: "wifi",
                spec: RouteSpec(
                    network: try IPv4Address("10.9.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("192.0.2.1"),
                    serviceName: "Wi-Fi"
                ),
                desiredEnabled: true,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_dock2",
                name: "dock2",
                spec: RouteSpec(
                    network: try IPv4Address("10.11.0.0"),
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
        let before = await privilege.callCount
        let report = await facade.applyPendingChanges()
        #expect(report.error == nil)
        #expect(await privilege.callCount == before + 1)
        #expect(await privilege.lastPlans.count == 2)
    }

    @Test func importMapsMissingServiceAndStaysDisabled() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m2c-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        let bundle = ExportBundle(
            exportedAt: "2026-12-23T00:00:00Z",
            appVersion: "0.1.0",
            groups: [],
            routes: [
                ManagedRoute(
                    id: "rt_imp",
                    name: "imp",
                    spec: RouteSpec(
                        network: try IPv4Address("10.12.0.0"),
                        prefixLength: 16,
                        subnetMask: try IPv4Address("255.255.0.0"),
                        gateway: try IPv4Address("10.0.10.1"),
                        serviceName: "OLD-DOCK"
                    ),
                    desiredEnabled: true,
                    origin: .imported,
                    createdAt: "t",
                    updatedAt: "t"
                ),
            ]
        )
        try await facade.importDisabled(bundle, serviceMap: ["OLD-DOCK": "DL-DOCK"])
        let loaded = try await store.loadConfig()
        #expect(loaded.routes.contains { $0.spec.serviceName == "DL-DOCK" && $0.desiredEnabled == false })
        #expect(await privilege.callCount == 0)
    }
}
