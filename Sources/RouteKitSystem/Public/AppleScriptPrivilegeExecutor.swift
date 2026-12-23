import Foundation
import RouteKitDomain

public struct AppleScriptPrivilegeExecutor: PrivilegeExecutor {
    public init() {}

    public func setPersistentRoutesBatch(plans: [ServiceWritePlan], allowedServices: Set<String>) async throws
        -> BatchPrivilegeResult
    {
        for plan in plans {
            if ShellEscaping.containsForbiddenControl(plan.serviceName) {
                throw RouteKitError.privilegeExecutionFailed("服务名包含非法控制字符")
            }
            if !allowedServices.contains(plan.serviceName) {
                throw RouteKitError.privilegeExecutionFailed("服务名未命中白名单: \(plan.serviceName)")
            }
        }

        let script = try Self.buildAppleScript(plans: plans)
        let result = try await ProcessRunner.run(
            executable: "/usr/bin/osascript",
            arguments: ["-"],
            stdin: script,
            timeoutSeconds: 120
        )

        if result.stderr.contains("(-128)") || result.stdout.contains("(-128)")
            || result.stderr.contains("User canceled")
        {
            return BatchPrivilegeResult(userCancelled: true, services: [])
        }

        var services: [ServicePrivilegeResult] = []
        let combined = result.stdout + "\n" + result.stderr
        for (index, plan) in plans.enumerated() {
            if combined.contains("__RK_OK__:\(index)") {
                services.append(ServicePrivilegeResult(serviceName: plan.serviceName, succeeded: true, exitCode: 0))
            } else if let errRange = combined.range(of: "__RK_ERR__:\(index):") {
                let rest = combined[errRange.upperBound...]
                let codeText = rest.prefix(while: { $0.isNumber || $0 == "-" })
                let code = Int(codeText) ?? 1
                services.append(
                    ServicePrivilegeResult(
                        serviceName: plan.serviceName, succeeded: false, exitCode: code, message: "写入失败"))
            } else {
                services.append(
                    ServicePrivilegeResult(
                        serviceName: plan.serviceName,
                        succeeded: false,
                        exitCode: Int(result.exitCode),
                        message: String((result.stderr.isEmpty ? result.stdout : result.stderr).prefix(200))
                    )
                )
            }
        }
        return BatchPrivilegeResult(userCancelled: false, services: services)
    }

    public static func buildShellCommand(plans: [ServiceWritePlan]) throws -> String {
        var lines: [String] = []
        for (index, plan) in plans.enumerated() {
            var cmd = "/usr/sbin/networksetup -setadditionalroutes \(ShellEscaping.posixSingleQuote(plan.serviceName))"
            for route in plan.routes {
                cmd += " \(route.network.dotted) \(route.subnetMask.dotted) \(route.gateway.dotted)"
            }
            lines.append(
                "\(cmd); rc=$?; if [ $rc -eq 0 ]; then echo __RK_OK__:\(index); else echo __RK_ERR__:\(index):$rc; fi")
        }
        return lines.joined(separator: "\n")
    }

    public static func buildAppleScript(plans: [ServiceWritePlan]) throws -> String {
        let shell = try buildShellCommand(plans: plans)
        let escaped = ShellEscaping.appleScriptString(shell)
        return """
            do shell script "\(escaped)" with administrator privileges
            """
    }
}
