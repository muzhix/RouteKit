import SwiftUI
import RouteKitCore
import RouteKitDomain

@main
struct RouteKitAppMain: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup(Strings.appName) {
            ShellView(model: model)
                .frame(minWidth: 960, minHeight: 600)
                .task { await model.start() }
        }
    }
}

@MainActor
@Observable
final class AppModel {
    var facade: RouteKitFacade?
    var stubMode = false
    var services: [NetworkService] = []
    var kernel: [KernelRouteEntry] = []
    var lastError: String?
    var selection: SidebarItem = .staticRoutes

    func start() async {
        stubMode = DebugSupport.isStubRequested()
        let created = await AppContainer.makeFacade(stub: stubMode)
        facade = created
        await created.bootstrap()
        await reload()
    }

    func reload() async {
        guard let facade else { return }
        await facade.refresh()
        services = await facade.services
        kernel = await facade.kernelRoutes
        lastError = await facade.lastError
    }
}

enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case staticRoutes
    case kernel
    case interfaces

    var id: String { rawValue }

    var title: String {
        switch self {
        case .staticRoutes: return Strings.sidebarStaticRoutes
        case .kernel: return Strings.sidebarKernel
        case .interfaces: return Strings.sidebarInterfaces
        }
    }

    var symbol: String {
        switch self {
        case .staticRoutes: return "arrow.triangle.branch"
        case .kernel: return "tablecells"
        case .interfaces: return "network"
        }
    }
}
