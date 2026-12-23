import Foundation

public enum SnapshotTrigger: String, Sendable, Codable {
    case apply
    case rollback
}

public struct ConfigSnapshot: Hashable, Sendable, Codable, Equatable, Identifiable {
    public var id: String { snapshotId }
    public var snapshotId: String
    public var createdAt: String
    public var triggerAction: SnapshotTrigger
    public var serviceName: String
    public var beforeSystemRoutes: [SystemPersistentRoute]
    public var afterSystemRoutes: [SystemPersistentRoute]
    public var localMetadataCopy: [ManagedRoute]
    public var checksum: String

    public init(
        snapshotId: String,
        createdAt: String,
        triggerAction: SnapshotTrigger,
        serviceName: String,
        beforeSystemRoutes: [SystemPersistentRoute],
        afterSystemRoutes: [SystemPersistentRoute],
        localMetadataCopy: [ManagedRoute],
        checksum: String
    ) {
        self.snapshotId = snapshotId
        self.createdAt = createdAt
        self.triggerAction = triggerAction
        self.serviceName = serviceName
        self.beforeSystemRoutes = beforeSystemRoutes
        self.afterSystemRoutes = afterSystemRoutes
        self.localMetadataCopy = localMetadataCopy
        self.checksum = checksum
    }
}

public enum AuditOutcome: String, Sendable, Codable {
    case succeeded
    case cancelled
    case failed
    case rolledBack = "rolled_back"
}

public struct AuditEntry: Hashable, Sendable, Codable, Equatable, Identifiable {
    public var id: String { auditId }
    public var auditId: String
    public var timestamp: String
    public var operation: String
    public var serviceName: String?
    public var affectedRouteIds: [String]
    public var snapshotId: String?
    public var outcome: AuditOutcome
    public var errorSummary: String?

    public init(
        auditId: String,
        timestamp: String,
        operation: String,
        serviceName: String? = nil,
        affectedRouteIds: [String] = [],
        snapshotId: String? = nil,
        outcome: AuditOutcome,
        errorSummary: String? = nil
    ) {
        self.auditId = auditId
        self.timestamp = timestamp
        self.operation = operation
        self.serviceName = serviceName
        self.affectedRouteIds = affectedRouteIds
        self.snapshotId = snapshotId
        self.outcome = outcome
        self.errorSummary = errorSummary
    }
}

public struct ExportBundle: Hashable, Sendable, Codable, Equatable {
    public var schemaVersion: Int
    public var exportedAt: String
    public var appVersion: String
    public var groups: [RouteGroup]
    public var routes: [ManagedRoute]

    public init(
        schemaVersion: Int = 1,
        exportedAt: String,
        appVersion: String,
        groups: [RouteGroup],
        routes: [ManagedRoute]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.groups = groups
        self.routes = routes
    }
}
