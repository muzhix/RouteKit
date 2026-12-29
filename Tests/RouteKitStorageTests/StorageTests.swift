import Foundation
import RouteKitDomain
import Testing

@testable import RouteKitStorage

struct StorageTests {
    @Test func atomicRoundTripAndPermissions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-store-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        var config = LocalConfig()
        config.groups = [RouteGroup(id: "grp_1", name: "g", sortOrder: 0)]
        try await store.saveConfig(config)
        let loaded = try await store.loadConfig()
        #expect(loaded.groups.count == 1)
        let attrs = try FileManager.default.attributesOfItem(atPath: root.appendingPathComponent("config.json").path)
        let perm = attrs[.posixPermissions] as? NSNumber
        #expect(perm?.intValue == 0o600)
        let dirPerm = try FileManager.default.attributesOfItem(atPath: root.path)[.posixPermissions] as? NSNumber
        #expect(dirPerm?.intValue == 0o700)
    }

    @Test func corruptedConfigIsolated() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-bad-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("{not-json".utf8).write(to: root.appendingPathComponent("config.json"))
        let store = FileLocalStore(rootDirectory: root)
        do {
            _ = try await store.loadConfig()
            Issue.record("should throw")
        } catch let error as RouteKitError {
            guard case .configCorrupted = error else {
                Issue.record("wrong error \(error)")
                return
            }
        }
    }

    @Test func snapshotChecksum() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-snap-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        let snap = ConfigSnapshot(
            snapshotId: "snap_1",
            createdAt: "2026-12-23T05:30:00Z",
            triggerAction: .apply,
            serviceName: "DL-DOCK",
            beforeSystemRoutes: [],
            afterSystemRoutes: [],
            localMetadataCopy: [],
            checksum: ""
        )
        try await store.writeSnapshot(snap)
        let loaded = try await store.loadSnapshot(id: "snap_1")
        #expect(!loaded.checksum.isEmpty)
    }

    @Test func contractDecode() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/Contracts/config.v1.json")
        let data = try Data(contentsOf: url)
        let config = try JSONDecoder().decode(LocalConfig.self, from: data)
        #expect(config.schemaVersion == 1)
        #expect(config.routes.first?.spec.network.dotted == "172.18.0.0")
        #expect(config.preferences.appearanceStyle == .system)
        #expect(config.preferences.language == .english)
    }

    @Test func languagePreferencePersists() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rk-lang-\(UUID().uuidString)")
        let store = FileLocalStore(rootDirectory: root)
        var config = LocalConfig()
        config.preferences.language = .chinese
        try await store.saveConfig(config)
        let loaded = try await store.loadConfig()
        #expect(loaded.preferences.language == .chinese)
    }
}
