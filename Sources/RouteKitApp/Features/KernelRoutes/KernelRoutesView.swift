import RouteKitDomain
import SwiftUI

struct KernelRoutesView: View {
    @Bindable var model: AppModel
    @State private var search = ""
    @State private var origin: RouteOrigin?
    @State private var interfaceName: String?

    var body: some View {
        let _ = model.language
        VStack {
            HStack {
                TextField(Strings.kernelSearchPlaceholder, text: $search)
                Picker(Strings.origin, selection: $origin) {
                    Text(Strings.allGroups).tag(Optional<RouteOrigin>.none)
                    ForEach(RouteOrigin.allCases, id: \.self) { item in
                        Text(Strings.originLabel(item)).tag(Optional(item))
                    }
                }
                Picker(Strings.interfaceName, selection: $interfaceName) {
                    Text(Strings.allInterfaces).tag(Optional<String>.none)
                    ForEach(interfaces, id: \.self) { name in
                        Text(name).tag(Optional(name))
                    }
                }
                Toggle(Strings.hideNoise, isOn: $model.hideNoise)
                    .onChange(of: model.hideNoise) { _, value in
                        Task { await persistNoise(value) }
                    }
            }
            .padding()
            Table(filtered) {
                TableColumn(Strings.destination) { Text($0.destination).font(RouteKitTypography.mono) }
                TableColumn(Strings.gateway) { Text($0.gateway).font(RouteKitTypography.mono) }
                TableColumn(Strings.interfaceName) { Text($0.interfaceName) }
                TableColumn(Strings.service) { Text($0.serviceName ?? "-") }
                TableColumn(Strings.flags) { Text($0.flags.joined()) }
                TableColumn(Strings.origin) { Text(Strings.originLabel($0.origin)) }
            }
        }
    }

    private var interfaces: [String] {
        Array(Set(model.kernel.map(\.interfaceName))).sorted()
    }

    private var filtered: [KernelRouteEntry] {
        KernelRouteFilter(
            keyword: search,
            origin: origin,
            interfaceName: interfaceName,
            hideNoise: model.hideNoise
        ).apply(model.kernel)
    }

    private func persistNoise(_ value: Bool) async {
        guard let facade = model.facade else { return }
        var prefs = await facade.config.preferences
        prefs.hideNoiseKernelRoutes = value
        try? await facade.updatePreferences(prefs)
    }
}
