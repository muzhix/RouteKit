import RouteKitCore
import RouteKitDomain
import SwiftUI

struct DiagnosticsView: View {
    @Bindable var model: AppModel
    @State private var input = ""
    @State private var probing = false

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            HStack {
                TextField(Strings.diagnosticsPlaceholder, text: $input)
                Button("查表") { Task { await lookup() } }
                Button(Strings.probe) { Task { await probe() } }
                    .disabled(model.diagnostic?.selectedIPv4 == nil || probing)
                if probing {
                    Button("取消探测") {
                        Task { await model.facade?.cancelProbe() }
                    }
                }
            }
            if let result = model.diagnostic {
                if result.isProxyFakeIP {
                    Text(Strings.fakeIPWarning)
                        .padding(RouteKitSpacing.sm)
                        .background(RouteKitColor.fakeIP.opacity(0.15))
                }
                if result.resolvedIPv4s.count > 1 {
                    HStack {
                        ForEach(result.resolvedIPv4s, id: \.rawValue) { ip in
                            Button(ip.dotted) {
                                Task { await select(ip, result: result) }
                            }
                        }
                    }
                }
                if let message = result.message { Text(message) }
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                    row("状态", result.status)
                    row("目标", result.selectedIPv4?.dotted ?? "-")
                    row("命中", result.matchedDestination ?? "-")
                    row("网关", result.gateway ?? "-")
                    row("接口", result.interfaceName ?? "-")
                    row("服务", result.serviceName ?? "-")
                    row("托管路由", result.matchedManagedRouteName ?? "-")
                }
                if let probe = result.probe {
                    Text(probe.summary)
                    if probe.received == 0 && result.status == "matched" {
                        Text(
                            "路由已匹配至 \(result.serviceName ?? "-") (\(result.interfaceName ?? "-"))，但目标无 ICMP 响应（可能禁 ping 或受防火墙限制）"
                        )
                    }
                }
            }
            Spacer()
        }
        .padding(RouteKitSpacing.lg)
    }

    private func row(_ k: String, _ v: String) -> some View {
        GridRow {
            Text(k).foregroundStyle(.secondary)
            Text(v).font(RouteKitTypography.mono)
        }
    }

    private func lookup() async {
        model.diagnostic = await model.facade?.resolveAndLookup(input)
    }

    private func select(_ ip: IPv4Address, result: RouteDiagnosticResult) async {
        model.diagnostic = await model.facade?.lookupSelected(
            ip: ip, raw: result.rawInput, resolved: result.resolvedIPv4s)
    }

    private func probe() async {
        guard let ip = model.diagnostic?.selectedIPv4, let facade = model.facade else { return }
        probing = true
        let probe = await facade.probe(ip)
        model.diagnostic?.probe = probe
        probing = false
    }
}
