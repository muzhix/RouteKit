import SwiftUI
import RouteKitDomain

struct KernelRoutesView: View {
    @Bindable var model: AppModel
    @State private var search = ""
    @State private var origin: RouteOrigin?
    @State private var interfaceName: String?

    var body: some View {
        VStack {
            HStack {
                TextField("搜索网段 / 网关 / 接口 / 服务", text: $search)
                Picker("来源", selection: $origin) {
                    Text("全部").tag(Optional<RouteOrigin>.none)
                    ForEach(RouteOrigin.allCases, id: \.self) { item in
                        Text(item.rawValue).tag(Optional(item))
                    }
                }
                Picker("接口", selection: $interfaceName) {
                    Text("全部接口").tag(Optional<String>.none)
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
                TableColumn("目标") { Text($0.destination).font(RouteKitTypography.mono) }
                TableColumn("网关") { Text($0.gateway).font(RouteKitTypography.mono) }
                TableColumn("接口") { Text($0.interfaceName) }
                TableColumn("服务") { Text($0.serviceName ?? "-") }
                TableColumn("标志") { Text($0.flags.joined()) }
                TableColumn("来源") { Text($0.origin.rawValue) }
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
