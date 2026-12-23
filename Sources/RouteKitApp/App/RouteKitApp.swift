import SwiftUI
import RouteKitCore
import RouteKitDomain

@main
struct RouteKitAppMain: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup(windowTitle) {
            ShellView(model: model)
                .frame(minWidth: 960, minHeight: 600)
                .task { await model.start() }
                .onAppear {
                    appDelegate.hasPending = { model.hasPending }
                    appDelegate.applyThenQuit = { await model.applyPendingForQuit() }
                    appDelegate.discardPending = { await model.discardPending() }
                }
        }
    }

    private var windowTitle: String {
        model.stubMode ? "\(Strings.appName) \(Strings.stubBadge)" : Strings.appName
    }
}

@MainActor
@Observable
final class AppModel {
    var facade: RouteKitFacade?
    var stubMode = false
    var services: [NetworkService] = []
    var routes: [ReconciledRoute] = []
    var kernel: [KernelRouteEntry] = []
    var hasPending = false
    var lastError: String?
    var hideNoise = true
    var selection: SidebarItem = .staticRoutes
    var groups: [RouteGroup] = []
    var driftDiffs: [ExternalDriftDiff] = []
    var showDrift = false
    var showOrphanRebind = false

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
        routes = await facade.reconciledRoutes()
        kernel = await facade.kernelRoutes
        hasPending = await facade.hasPendingChanges()
        lastError = await facade.lastError
        hideNoise = await facade.config.preferences.hideNoiseKernelRoutes
        groups = await facade.config.groups
    }

    func applyPending() async {
        _ = await applyPendingForQuit()
    }

    func applyPendingForQuit() async -> Bool {
        guard let facade else { return false }
        let report = await facade.applyPendingChanges()
        if !report.drift.isEmpty {
            driftDiffs = report.drift
            showDrift = true
        }
        if let error = report.error { lastError = Strings.errorMessage(error) }
        await reload()
        return QuitApplyPolicy.shouldCompleteQuit(
            userCancelled: report.userCancelled,
            preflightFailed: report.preflightFailed,
            serviceFailed: report.services.contains(where: { !$0.succeeded }),
            hasError: report.error != nil
        )
    }

    func discardPending() async {
        guard let facade else { return }
        await facade.discardPendingChanges()
        await facade.refresh()
        await reload()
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
