import Foundation

public struct RouteDraft: Hashable, Sendable, Equatable {
    public var name: String
    public var targetText: String
    public var prefixOrMask: String
    public var hostMode: Bool
    public var gateway: String
    public var serviceName: String
    public var desiredEnabled: Bool
    public var groupId: String?
    public var note: String
    public var editingRouteId: String?

    public init(
        name: String = "",
        targetText: String = "",
        prefixOrMask: String = "",
        hostMode: Bool = false,
        gateway: String = "",
        serviceName: String = "",
        desiredEnabled: Bool = true,
        groupId: String? = nil,
        note: String = "",
        editingRouteId: String? = nil
    ) {
        self.name = name
        self.targetText = targetText
        self.prefixOrMask = prefixOrMask
        self.hostMode = hostMode
        self.gateway = gateway
        self.serviceName = serviceName
        self.desiredEnabled = desiredEnabled
        self.groupId = groupId
        self.note = note
        self.editingRouteId = editingRouteId
    }
}

public enum ValidationSeverity: String, Sendable {
    case error
    case warning
}

public struct ValidationIssue: Hashable, Sendable, Equatable {
    public var code: String
    public var severity: ValidationSeverity
    public var message: String
    public var suggestedNetwork: String?

    public init(code: String, severity: ValidationSeverity, message: String, suggestedNetwork: String? = nil) {
        self.code = code
        self.severity = severity
        self.message = message
        self.suggestedNetwork = suggestedNetwork
    }
}

public struct ValidationResult: Sendable, Equatable {
    public var normalizedSpec: RouteSpec?
    public var issues: [ValidationIssue]
    public var conflictingEnabledRouteId: String?

    public init(normalizedSpec: RouteSpec?, issues: [ValidationIssue], conflictingEnabledRouteId: String?) {
        self.normalizedSpec = normalizedSpec
        self.issues = issues
        self.conflictingEnabledRouteId = conflictingEnabledRouteId
    }

    public var hasError: Bool { issues.contains { $0.severity == .error } }
}

public enum RouteValidator {
    public static func normalizeAndValidate(
        draft: RouteDraft,
        existing: [ManagedRoute],
        services: [NetworkService]
    ) -> ValidationResult {
        var issues: [ValidationIssue] = []
        var conflicting: String?

        let target = draft.targetText.trimmingCharacters(in: .whitespaces)
        guard let address = IPv4Address.parse(target) else {
            issues.append(.init(code: "RK_VALID_INVALID_IPV4", severity: .error, message: "目标地址不是合法 IPv4"))
            return ValidationResult(normalizedSpec: nil, issues: issues, conflictingEnabledRouteId: nil)
        }

        var prefix: UInt8 = 32
        var hostMode = draft.hostMode
        if hostMode || draft.prefixOrMask.trimmingCharacters(in: .whitespaces).isEmpty && !target.contains("/") {
            prefix = 32
            hostMode = true
        } else {
            let maskText = draft.prefixOrMask.trimmingCharacters(in: .whitespaces)
            if maskText.contains(".") {
                if let mask = IPv4Address.parse(maskText), let p = try? CIDRBlock.prefixLength(fromSubnetMask: mask) {
                    prefix = p
                } else {
                    issues.append(.init(code: "RK_VALID_INVALID_MASK", severity: .error, message: "子网掩码不合法"))
                    return ValidationResult(normalizedSpec: nil, issues: issues, conflictingEnabledRouteId: nil)
                }
            } else if let p = UInt8(maskText), p <= 32 {
                prefix = p
            } else {
                issues.append(.init(code: "RK_VALID_INVALID_PREFIX", severity: .error, message: "前缀长度不合法"))
                return ValidationResult(normalizedSpec: nil, issues: issues, conflictingEnabledRouteId: nil)
            }
        }

        let normalized = try? CIDRBlock.normalize(address: address, prefixLength: prefix)
        guard let normalized else {
            issues.append(.init(code: "RK_VALID_NORMALIZE_FAILED", severity: .error, message: "无法规范化网段"))
            return ValidationResult(normalizedSpec: nil, issues: issues, conflictingEnabledRouteId: nil)
        }
        if normalized.hadHostBits {
            issues.append(
                .init(
                    code: "RK_VALID_NONZERO_HOST_BITS",
                    severity: .error,
                    message: "存在非零主机位，建议归零为 \(normalized.block.description)",
                    suggestedNetwork: normalized.block.network.dotted
                )
            )
        }
        if normalized.block.isDefaultRoute {
            issues.append(
                .init(code: "RK_VALID_DEFAULT_ROUTE_FORBIDDEN", severity: .error, message: "禁止写入默认路由 0.0.0.0/0"))
        }

        guard let gateway = IPv4Address.parse(draft.gateway.trimmingCharacters(in: .whitespaces)),
            !gateway.isUnspecified, !gateway.isBroadcast
        else {
            issues.append(.init(code: "RK_VALID_INVALID_GATEWAY", severity: .error, message: "网关须为合法单播 IPv4"))
            return ValidationResult(normalizedSpec: nil, issues: issues, conflictingEnabledRouteId: nil)
        }

        if draft.desiredEnabled {
            if !services.contains(where: { $0.serviceName == draft.serviceName }) {
                issues.append(.init(code: "RK_VALID_SERVICE_MISSING", severity: .error, message: "绑定的网络服务在本机不存在"))
            }
        }

        if draft.desiredEnabled {
            for route in existing
            where route.id != draft.editingRouteId && route.desiredEnabled
                && route.spec.serviceName == draft.serviceName
            {
                if route.spec.network == normalized.block.network && route.spec.prefixLength == prefix {
                    conflicting = route.id
                    issues.append(
                        .init(code: "RK_VALID_DUPLICATE_ENABLED", severity: .error, message: "同一服务已启用集合中该网段已存在"))
                } else if let a = route.spec.cidr,
                    let b = try? CIDRBlock(network: normalized.block.network, prefixLength: prefix), a.overlaps(b)
                {
                    issues.append(
                        .init(
                            code: "RK_VALID_OVERLAP", severity: .warning,
                            message: "与已启用路由 \(route.spec.network.dotted)/\(route.spec.prefixLength) 重叠，最长前缀优先",
                            suggestedNetwork: "\(route.spec.network.dotted)/\(route.spec.prefixLength)"))
                }
            }
        }

        let spec = RouteSpec(
            targetMode: hostMode ? .host : .cidr,
            network: normalized.block.network,
            prefixLength: prefix,
            subnetMask: normalized.block.subnetMask,
            gateway: gateway,
            serviceName: draft.serviceName
        )
        return ValidationResult(normalizedSpec: spec, issues: issues, conflictingEnabledRouteId: conflicting)
    }
}
