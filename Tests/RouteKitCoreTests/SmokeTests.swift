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

    @Test func languagePreferencePersistsThroughFacade() async throws {
        let (reader, _) = StubScenarios.dualNIC()
        let privilege = StubPrivilegeExecutor()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-lang-core-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let facade = RouteKitFacade(reader: reader, privilege: privilege, store: store)
        await facade.bootstrap()
        #expect(await facade.config.preferences.language == .english)

        var prefs = await facade.config.preferences
        prefs.language = .chinese
        try await facade.updatePreferences(prefs)

        let reloaded = RouteKitFacade(reader: reader, privilege: privilege, store: FileLocalStore(rootDirectory: root))
        await reloaded.bootstrap()
        #expect(await reloaded.config.preferences.language == .chinese)
    }
}
