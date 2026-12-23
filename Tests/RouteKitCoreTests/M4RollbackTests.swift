import Foundation
import RouteKitDomain
import RouteKitStorage
import Testing

@testable import RouteKitCore

struct M4RollbackTests {
    @Test func rollbackCreatesNewSnapshotAndCanUndo() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m4-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_rb",
                name: "rb",
                spec: RouteSpec(
                    network: try IPv4Address("10.40.0.0"),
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
        _ = await facade.applyPendingChanges()
        let snaps = try await store.listSnapshots(serviceName: "DL-DOCK")
        #expect(snaps.count >= 1)
        let first = snaps.last!
        let report = await facade.rollback(snapshotId: first.snapshotId)
        #expect(report.services.contains { $0.succeeded })
        let after = try await store.listSnapshots(serviceName: "DL-DOCK")
        #expect(after.count > snaps.count)
        let undo = await facade.rollback(snapshotId: after.first!.snapshotId)
        #expect(undo.userCancelled == false)
    }

    @Test func partialFailureKeepsFailedServicePending() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        await privilege.setFail("Wi-Fi")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m4b-\(UUID().uuidString)")
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await facade.bootstrap()
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_wifi_fail",
                name: "w",
                spec: RouteSpec(
                    network: try IPv4Address("10.41.0.0"),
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
                id: "rt_dock_ok",
                name: "d",
                spec: RouteSpec(
                    network: try IPv4Address("10.42.0.0"),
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
        #expect(report.services.contains { $0.serviceName == "DL-DOCK" && $0.succeeded })
        #expect(report.services.contains { $0.serviceName == "Wi-Fi" && !$0.succeeded })
        #expect(await facade.hasPendingChanges())
    }

    @Test func checksumMismatchRejectsRollback() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-m4c-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let snap = ConfigSnapshot(
            snapshotId: "snap_bad",
            createdAt: "2026-12-23T05:30:00Z",
            triggerAction: .apply,
            serviceName: "DL-DOCK",
            beforeSystemRoutes: [],
            afterSystemRoutes: [],
            localMetadataCopy: [],
            checksum: ""
        )
        try await store.writeSnapshot(snap)
        let dir = root.appendingPathComponent("snapshots")
        let file = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).first!
        var text = try String(contentsOf: file, encoding: .utf8)
        text = text.replacingOccurrences(of: "DL-DOCK", with: "TAMPER")
        try text.write(to: file, atomically: true, encoding: .utf8)
        do {
            _ = try await store.loadSnapshot(id: "snap_bad")
            Issue.record("tamper should fail")
        } catch let error as RouteKitError {
            #expect(
                error == .checksumMismatch(snapshotId: "snap_bad") || error.code == "RK_IO_CHECKSUM_MISMATCH"
                    || error.code == "RK_IO_GENERIC")
        }
    }
}

extension StubPrivilegeExecutor {
    func setFail(_ service: String?) {
        failService = service
    }
}
