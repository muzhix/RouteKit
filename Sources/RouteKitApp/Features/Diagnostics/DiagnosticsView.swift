import RouteKitCore
import RouteKitDomain
import SwiftUI

struct DiagnosticsView: View {
    @Bindable var model: AppModel
    @State private var input = ""
    @State private var probing = false

    var body: some View {
        let _ = model.language
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            HStack {
                TextField(Strings.diagnosticsPlaceholder, text: $input)
                Button(Strings.lookup) { Task { await lookup() } }
                Button(Strings.probe) { Task { await probe() } }
                    .disabled(model.diagnostic?.selectedIPv4 == nil || probing)
                if probing {
                    Button(Strings.cancelProbe) {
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
                if let message = Strings.diagnosticMessage(result) { Text(message) }
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                    row(Strings.diagStatus, Strings.diagnosticStatusLabel(result.status))
                    row(Strings.diagTarget, result.selectedIPv4?.dotted ?? "-")
                    row(Strings.diagHit, result.matchedDestination ?? "-")
                    row(Strings.diagGateway, result.gateway ?? "-")
                    row(Strings.diagInterface, result.interfaceName ?? "-")
                    row(Strings.diagService, result.serviceName ?? "-")
                    row(Strings.diagManagedRoute, result.matchedManagedRouteName ?? "-")
                }
                if let probe = result.probe {
                    Text(Strings.probeSummary(probe))
                    if probe.received == 0 && result.status == "matched" {
                        Text(
                            Strings.icmpBlockedHint(
                                service: result.serviceName ?? "-",
                                interface: result.interfaceName ?? "-"
                            )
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
