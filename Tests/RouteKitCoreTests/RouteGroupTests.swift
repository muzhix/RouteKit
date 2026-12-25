import Foundation
import RouteKitDomain
import RouteKitStorage
import Testing

@testable import RouteKitCore

struct RouteGroupTests {
    @Test func addGroupPersistsWithoutPrivilege() async throws {
        let (facade, privilege, store) = try await makeFacade()
        let group = try await facade.addGroup(name: "  办公网  ")
        #expect(group.name == "办公网")
        #expect(await privilege.callCount == 0)
        #expect(await facade.hasPendingChanges() == false)
        let loaded = try await store.loadConfig()
        #expect(loaded.groups.map(\.name) == ["办公网"])
        #expect(loaded.groups.first?.id == group.id)
    }

    @Test func addGroupRejectsEmptyAndDuplicateNames() async throws {
        let (facade, _, _) = try await makeFacade()
        await #expect(throws: RouteKitError.self) {
            try await facade.addGroup(name: "   ")
        }
        _ = try await facade.addGroup(name: "办公网")
        await #expect(throws: RouteKitError.self) {
            try await facade.addGroup(name: "办公网")
        }
        #expect(await facade.config.groups.count == 1)
    }

    @Test func assignAndDeleteGroupClearsRouteMembership() async throws {
        let (facade, privilege, store) = try await makeFacade()
        let group = try await facade.addGroup(name: "办公网")
        try await facade.stageNewRoute(
            ManagedRoute(
                id: "rt_group",
                name: "内网",
                spec: RouteSpec(
                    network: try IPv4Address("10.8.0.0"),
                    prefixLength: 16,
                    subnetMask: try IPv4Address("255.255.0.0"),
                    gateway: try IPv4Address("10.0.10.254"),
                    serviceName: "DL-DOCK"
                ),
                desiredEnabled: false,
                groupId: group.id,
                createdAt: "t",
                updatedAt: "t"
            )
        )
        try await facade.saveLocalMetadata(routeId: "rt_group", name: "内网", groupId: group.id, note: "")
        #expect(await facade.config.routes.first?.groupId == group.id)

        try await facade.deleteGroup(id: group.id)
        #expect(await privilege.callCount == 0)
        let loaded = try await store.loadConfig()
        #expect(loaded.groups.isEmpty)
        #expect(loaded.routes.first?.groupId == nil)
    }

    private func makeFacade() async throws -> (RouteKitFacade, StubPrivilegeExecutor, FileLocalStore) {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        await privilege.attach(reader: reader)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-group-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        return (facade, privilege, store)
    }
}
