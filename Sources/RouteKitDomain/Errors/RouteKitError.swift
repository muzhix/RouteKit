import Foundation

public enum RouteKitError: Error, Sendable, Equatable {
    case invalidIPv4(String)
    case nonzeroHostBits(input: String, suggestedNetwork: String)
    case defaultRouteForbidden
    case invalidGateway(String)
    case duplicateEnabled(conflictingRouteId: String)
    case serviceMissing(String)
    case parseServiceListFailed(snippet: String)
    case parseAdditionalRoutesUnexpected(snippet: String)
    case parseKernelTableFailed(snippet: String)
    case parseRouteLookupFailed(snippet: String)
    case parsePingFailed(snippet: String)
    case externalDrift(services: [String])
    case userCancelled
    case privilegeExecutionFailed(String)
    case partialFailure(String)
    case snapshotWriteFailed(String)
    case checksumMismatch(snapshotId: String)
    case unsupportedSchema(Int)
    case dnsIPv6Only
    case dnsFailed(String)
    case routeUnreachable
    case io(String)
    case transactionBusy
    case pendingConflict
    case orphanedCannotEnable(String)
    case configCorrupted(backupPath: String)

    public var code: String {
        switch self {
        case .invalidIPv4: return "RK_VALID_INVALID_IPV4"
        case .nonzeroHostBits: return "RK_VALID_NONZERO_HOST_BITS"
        case .defaultRouteForbidden: return "RK_VALID_DEFAULT_ROUTE_FORBIDDEN"
        case .invalidGateway: return "RK_VALID_INVALID_GATEWAY"
        case .duplicateEnabled: return "RK_VALID_DUPLICATE_ENABLED"
        case .serviceMissing: return "RK_VALID_SERVICE_MISSING"
        case .parseServiceListFailed: return "RK_PARSE_SERVICE_LIST_FAILED"
        case .parseAdditionalRoutesUnexpected: return "RK_PARSE_ADDITIONAL_ROUTES_UNEXPECTED"
        case .parseKernelTableFailed: return "RK_PARSE_KERNEL_TABLE_FAILED"
        case .parseRouteLookupFailed: return "RK_PARSE_ROUTE_LOOKUP_FAILED"
        case .parsePingFailed: return "RK_PARSE_PING_FAILED"
        case .externalDrift: return "RK_DRIFT_EXTERNAL_MODIFIED"
        case .userCancelled: return "RK_PRIV_USER_CANCELLED"
        case .privilegeExecutionFailed: return "RK_PRIV_EXECUTION_FAILED"
        case .partialFailure: return "RK_PRIV_PARTIAL_FAILURE"
        case .snapshotWriteFailed: return "RK_IO_SNAPSHOT_WRITE_FAILED"
        case .checksumMismatch: return "RK_IO_CHECKSUM_MISMATCH"
        case .unsupportedSchema: return "RK_IO_UNSUPPORTED_SCHEMA"
        case .dnsIPv6Only: return "RK_DIAG_DNS_IPV6_ONLY"
        case .dnsFailed: return "RK_DIAG_DNS_FAILED"
        case .routeUnreachable: return "RK_DIAG_ROUTE_UNREACHABLE"
        case .io: return "RK_IO_GENERIC"
        case .transactionBusy: return "RK_PRIV_TRANSACTION_BUSY"
        case .pendingConflict: return "RK_VALID_PENDING_CONFLICT"
        case .orphanedCannotEnable: return "RK_VALID_ORPHANED_CANNOT_ENABLE"
        case .configCorrupted: return "RK_IO_CONFIG_CORRUPTED"
        }
    }
}

public enum ParseOutcome<Value: Sendable>: Sendable {
    case success(Value)
    case parseFailure(RouteKitError)
}
