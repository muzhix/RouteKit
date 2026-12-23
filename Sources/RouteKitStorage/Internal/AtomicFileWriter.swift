import Foundation

enum AtomicFileWriter {
    static func ensureDirectory(_ url: URL, mode: Int16 = 0o700) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
        }
        try fm.setAttributes([.posixPermissions: NSNumber(value: mode)], ofItemAtPath: url.path)
    }

    static func write(_ data: Data, to url: URL) throws {
        guard !data.isEmpty else { throw RouteKitStorageError.emptyPayload }
        let directory = url.deletingLastPathComponent()
        try ensureDirectory(directory)
        let tmp = directory.appendingPathComponent(".\(url.lastPathComponent).tmp.\(UUID().uuidString)")
        try data.write(to: tmp, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: tmp.path)
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
        } else {
            try FileManager.default.moveItem(at: tmp, to: url)
        }
        try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: url.path)
    }
}

enum RouteKitStorageError: Error {
    case emptyPayload
}
