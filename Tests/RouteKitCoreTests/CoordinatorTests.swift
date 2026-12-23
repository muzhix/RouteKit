import Foundation
import Testing
@testable import RouteKitCore
import RouteKitDomain
import RouteKitStorage

struct CoordinatorTests {
    @Test func applyAndDriftAndPartialFailure() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-core-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()

        let route = ManagedRoute(
            id: "rt_new",
            name: "lab",
            spec: RouteSpec(
                network: try IPv4Address("10.20.0.0"),
                prefixLength: 16,
                subnetMask: try IPv4Address("255.255.0.0"),
                gateway: try IPv4Address("10.0.10.254"),
                serviceName: "DL-DOCK"
            ),
            desiredEnabled: true,
            createdAt: "2026-12-23T00:00:00Z",
            updatedAt: "2026-12-23T00:00:00Z"
        )
        try await facade.stageNewRoute(route)
        let ok = await facade.applyPendingChanges()
        #expect(ok.error == nil)
        #expect(await privilege.callCount == 1)

        // drift
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_new2",
                name: "lab2",
                spec: RouteSpec(
                    network: try IPv4Address("10.21.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: true,
                createdAt: "2026-12-23T00:00:00Z",
                updatedAt: "2026-12-23T00:00:00Z"
            )
        )
        await reader.replacePersistent(
            service: "DL-DOCK",
            routes: (await reader.persistent["DL-DOCK"] ?? []) + [
                SystemPersistentRoute(
                    network: try IPv4Address("10.99.0.0"),
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254")
                ),
            ]
        )
        let drifted = await facade.applyPendingChanges()
        #expect(drifted.preflightFailed)
        #expect(await privilege.callCount == 1)

        await facade.discardPendingChanges()
        await facade.refresh()
    }

    @Test func parseFailureDoesNotPrivilege() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        await reader.setFail(true)
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-fail-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        try? await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_x",
                name: "x",
                spec: RouteSpec(
                    network: try IPv4Address("10.22.0.0"),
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
        let report = await facade.applyPendingChanges()
        #expect(report.preflightFailed)
        #expect(await privilege.callCount == 0)
    }

    @Test func diagnosticsFakeIP() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-diag-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        let result = await facade.resolveAndLookup("fake.example.test")
        #expect(result.isProxyFakeIP)
    }
}

extension StubSystemReadAdapter {
    func setFail(_ value: Bool) {
        failPersistentRead = value
    }
}
