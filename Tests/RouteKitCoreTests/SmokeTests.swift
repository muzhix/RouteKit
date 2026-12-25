import Foundation
import RouteKitStorage
import Testing

@testable import RouteKitCore

struct SmokeTests {
    @Test func stubScenarioBuildsDualNIC() {
        let (_, services) = StubScenarios.dualNIC()
        #expect(services.count == 2)
        #expect(services.contains { $0.interfaceSnapshot.isDefaultEgress })
    }

    @Test func exportUsesCurrentAppVersion() async {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-ver-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        #expect(await facade.exportBundle().appVersion == AppVersion.marketing)
    }
}
