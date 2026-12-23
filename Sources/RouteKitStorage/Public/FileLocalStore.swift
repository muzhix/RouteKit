import CryptoKit
import Foundation
import RouteKitDomain

public actor FileLocalStore: LocalStorePort {
    private let root: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(rootDirectory: URL? = nil) {
        if let rootDirectory {
            self.root = rootDirectory
        } else if let override = ProcessInfo.processInfo.environment["ROUTEKIT_DATA_DIR"], !override.isEmpty {
            self.root = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            let base =
                FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.root = base.appendingPathComponent("RouteKit", isDirectory: true)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder
        self.decoder = JSONDecoder()
    }

    nonisolated public func dataDirectoryPath() -> String { root.path }

    public func loadConfig() async throws -> LocalConfig {
        try prepare()
        let url = root.appendingPathComponent("config.json")
        if !FileManager.default.fileExists(atPath: url.path) {
            if let pending = latestCorruptedBackupPath() {
                throw RouteKitError.configCorrupted(backupPath: pending)
            }
            let empty = LocalConfig()
            try await saveConfig(empty)
            return empty
        }
        let data = try Data(contentsOf: url)
        do {
            let config = try decoder.decode(LocalConfig.self, from: data)
            if config.schemaVersion > 1 {
                throw RouteKitError.unsupportedSchema(config.schemaVersion)
            }
            return config
        } catch let error as RouteKitError {
            throw error
        } catch {
            let stamp = RouteKitTime.iso8601(Date()).replacingOccurrences(of: ":", with: "")
            let backupDir = root.appendingPathComponent("backups", isDirectory: true)
            try AtomicFileWriter.ensureDirectory(backupDir)
            let backup = backupDir.appendingPathComponent("config.corrupted.\(stamp).json")
            try? FileManager.default.moveItem(at: url, to: backup)
            throw RouteKitError.configCorrupted(backupPath: backup.path)
        }
    }

    public func saveConfig(_ config: LocalConfig) async throws {
        try prepare()
        let data = try encoder.encode(config)
        try AtomicFileWriter.write(data, to: root.appendingPathComponent("config.json"))
    }

    public func writeSnapshot(_ snapshot: ConfigSnapshot) async throws {
        try prepare()
        var copy = snapshot
        copy.checksum = try Self.checksum(for: snapshot)
        let data = try encoder.encode(copy)
        let dir = root.appendingPathComponent("snapshots", isDirectory: true)
        try AtomicFileWriter.ensureDirectory(dir)
        let name = "\(snapshot.createdAt.replacingOccurrences(of: ":", with: ""))_\(snapshot.snapshotId).json"
        try AtomicFileWriter.write(data, to: dir.appendingPathComponent(name))
    }

    public func loadSnapshot(id: String) async throws -> ConfigSnapshot {
        let all = try await listSnapshots(serviceName: nil)
        guard let found = all.first(where: { $0.snapshotId == id }) else {
            throw RouteKitError.io("快照不存在: \(id)")
        }
        let expected = try Self.checksum(for: found)
        if found.checksum != expected {
            throw RouteKitError.checksumMismatch(snapshotId: id)
        }
        return found
    }

    public func listSnapshots(serviceName: String?) async throws -> [ConfigSnapshot] {
        try prepare()
        let dir = root.appendingPathComponent("snapshots", isDirectory: true)
        guard FileManager.default.fileExists(atPath: dir.path) else { return [] }
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        var snapshots: [ConfigSnapshot] = []
        for file in files {
            let data = try Data(contentsOf: file)
            if let snap = try? decoder.decode(ConfigSnapshot.self, from: data) {
                if serviceName == nil || snap.serviceName == serviceName {
                    snapshots.append(snap)
                }
            }
        }
        return snapshots.sorted { $0.createdAt > $1.createdAt }
    }

    public func pruneSnapshots(retention: Int) async throws {
        let all = try await listSnapshots(serviceName: nil)
        guard all.count > retention else { return }
        let dir = root.appendingPathComponent("snapshots", isDirectory: true)
        let extra = all.suffix(from: retention)
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        for snap in extra {
            if let file = files.first(where: { $0.lastPathComponent.contains(snap.snapshotId) }) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    public func appendAudit(_ entry: AuditEntry) async throws {
        try prepare()
        let url = root.appendingPathComponent("audit.jsonl")
        let line = try encoder.encode(entry)
        var data = line
        data.append(contentsOf: "\n".utf8)
        if FileManager.default.fileExists(atPath: url.path) {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } else {
            try AtomicFileWriter.write(data, to: url)
        }
        try trimAuditIfNeeded(url: url)
    }

    public func listAudit(limit: Int) async throws -> [AuditEntry] {
        try prepare()
        let url = root.appendingPathComponent("audit.jsonl")
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let text = try String(contentsOf: url, encoding: .utf8)
        let decoder = JSONDecoder()
        var entries: [AuditEntry] = []
        for line in text.split(whereSeparator: \.isNewline) {
            if let data = String(line).data(using: .utf8), let entry = try? decoder.decode(AuditEntry.self, from: data)
            {
                entries.append(entry)
            }
        }
        return Array(entries.suffix(limit).reversed())
    }

    public static func checksum(for snapshot: ConfigSnapshot) throws -> String {
        struct Payload: Codable {
            var snapshotId: String
            var createdAt: String
            var triggerAction: SnapshotTrigger
            var serviceName: String
            var beforeSystemRoutes: [SystemPersistentRoute]
            var afterSystemRoutes: [SystemPersistentRoute]
            var localMetadataCopy: [ManagedRoute]
        }
        let payload = Payload(
            snapshotId: snapshot.snapshotId,
            createdAt: snapshot.createdAt,
            triggerAction: snapshot.triggerAction,
            serviceName: snapshot.serviceName,
            beforeSystemRoutes: snapshot.beforeSystemRoutes,
            afterSystemRoutes: snapshot.afterSystemRoutes,
            localMetadataCopy: snapshot.localMetadataCopy
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(payload)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func latestCorruptedBackupPath() -> String? {
        let backupDir = root.appendingPathComponent("backups", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: nil)
        else {
            return nil
        }
        return
            files
            .filter { $0.lastPathComponent.hasPrefix("config.corrupted.") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .first?
            .path
    }

    private func prepare() throws {
        try AtomicFileWriter.ensureDirectory(root, mode: 0o700)
        try AtomicFileWriter.ensureDirectory(root.appendingPathComponent("snapshots"), mode: 0o700)
        try AtomicFileWriter.ensureDirectory(root.appendingPathComponent("backups"), mode: 0o700)
    }

    private func trimAuditIfNeeded(url: URL) throws {
        let text = try String(contentsOf: url, encoding: .utf8)
        let lines = text.split(whereSeparator: \.isNewline)
        let limit = 1000
        guard lines.count > limit else { return }
        let kept = lines.suffix(limit).joined(separator: "\n") + "\n"
        try AtomicFileWriter.write(Data(kept.utf8), to: url)
    }
}
