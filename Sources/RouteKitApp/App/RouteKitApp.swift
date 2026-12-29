import RouteKitCore
import RouteKitDomain
import SwiftUI

@main
struct RouteKitAppMain: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup(windowTitle) {
            ShellView(model: model)
                .frame(minWidth: 960, minHeight: 600)
                .preferredColorScheme(model.appearanceStyle.preferredColorScheme)
                .task { await model.start() }
                .onAppear {
                    appDelegate.hasPending = { model.hasPending }
                    appDelegate.applyThenQuit = { await model.applyPendingForQuit() }
                    appDelegate.discardPending = { await model.discardPending() }
                    appDelegate.showMenuBar = model.showMenuBar
                    appDelegate.attachWindowDelegates()
                }
                .onChange(of: model.appearanceStyle) { _, style in
                    AppearanceController.apply(style)
                }
        }
        #if DEBUG
            MenuBarExtra(isInserted: $model.showMenuBar) {
                MenuBarPanel(model: model)
                    .preferredColorScheme(model.appearanceStyle.preferredColorScheme)
                    .id(model.language)
            } label: {
                MenuBarBrandLabel()
            }
        #else
            MenuBarExtra(isInserted: $model.showMenuBar) {
                MenuBarPanel(model: model)
                    .preferredColorScheme(model.appearanceStyle.preferredColorScheme)
                    .id(model.language)
            } label: {
                MenuBarBrandLabel()
            }
        #endif
    }

    private var windowTitle: String {
        _ = model.language
        return model.stubMode ? "\(Strings.appName) \(Strings.stubBadge)" : Strings.appName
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
    var pendingCount = 0
    var hasPending = false
    var lastError: String?
    var warning: String?
    var showMenuBar = false
    var hideNoise = true
    var snapshotRetentionCount = 50
    var appearanceStyle: AppearanceStyle = .system
    var language: AppLanguage = .english
    var selection: SidebarItem = .staticRoutes
    var diagnostic: RouteDiagnosticResult?
    var snapshots: [ConfigSnapshot] = []
    var audit: [AuditEntry] = []
    var dataDir = ""
    var groups: [RouteGroup] = []
    var driftDiffs: [ExternalDriftDiff] = []
    var showDrift = false
    var needsConfigRecovery = false
    var pendingPreview: [PendingServicePreview] = []
    var lastApplyReport: MultiServiceApplyReport?
    var showPendingPreview = false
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
        pendingCount = hasPending ? 1 : 0
        lastError = await facade.lastError
        warning = await facade.configWarning
        needsConfigRecovery = await facade.needsConfigRecovery
        pendingPreview = await facade.pendingPreview()
        lastApplyReport = await facade.lastApplyReport
        let config = await facade.config
        showMenuBar = config.preferences.showMenuBarItem
        hideNoise = config.preferences.hideNoiseKernelRoutes
        snapshotRetentionCount = config.preferences.snapshotRetentionCount
        appearanceStyle = config.preferences.appearanceStyle
        applyLanguage(config.preferences.language)
        AppearanceController.apply(appearanceStyle)
        groups = config.groups
        dataDir = await facade.dataDirectoryPath()
        snapshots = (try? await facade.listSnapshots(serviceName: nil)) ?? []
        audit = (try? await facade.listAudit(limit: 100)) ?? []
        if needsConfigRecovery, let path = await facade.corruptedBackupPath {
            warning = Strings.configCorruptedWarning(path)
        }
        if let lastError, lastError.hasPrefix("RK_") == false {
            self.lastError = Strings.localizedCoreMessage(lastError)
        }
    }

    func applyLanguage(_ language: AppLanguage) {
        self.language = language
        Strings.language = language
    }

    func applyPending() async {
        _ = await applyPendingForQuit()
    }

    func applyPendingForQuit() async -> Bool {
        guard let facade else { return false }
        let report = await facade.applyPendingChanges()
        lastApplyReport = report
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

    func recoverFromSnapshot() async {
        do {
            try await facade?.recoverMetadataFromLatestSnapshot()
        } catch {
            lastError = (error as? RouteKitError).map(Strings.errorMessage) ?? String(describing: error)
        }
        await reload()
    }

    func reinitializeMetadata() async {
        try? await facade?.reinitializeEmptyMetadata()
        await reload()
    }

    func discardPending() async {
        guard let facade else { return }
        await facade.discardPendingChanges()
        await facade.refresh()
        await reload()
    }

    func discardPendingItem(_ item: PendingChangeItem) async {
        guard let facade else { return }
        await facade.discardPendingChange(item)
        await reload()
    }
}

enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case staticRoutes
    case kernel
    case interfaces
    case diagnostics
    case snapshots
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .staticRoutes: return Strings.sidebarStaticRoutes
        case .kernel: return Strings.sidebarKernel
        case .interfaces: return Strings.sidebarInterfaces
        case .diagnostics: return Strings.sidebarDiagnostics
        case .snapshots: return Strings.sidebarSnapshots
        case .settings: return Strings.sidebarSettings
        }
    }

    var symbol: String {
        switch self {
        case .staticRoutes: return "arrow.triangle.branch"
        case .kernel: return "tablecells"
        case .interfaces: return "network"
        case .diagnostics: return "stethoscope"
        case .snapshots: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
}
