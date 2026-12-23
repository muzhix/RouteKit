import AppKit
import SwiftUI
import RouteKitDomain

struct ShellView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $model.selection) { item in
                Label(item.title, systemImage: item.symbol)
                    .tag(item)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            VStack(spacing: 0) {
                if model.hasPending {
                    PendingBanner(
                        onPreview: { model.showPendingPreview = true },
                        onApply: { Task { await model.applyPending() } },
                        onDiscard: { Task { await model.discardPending() } }
                    )
                }
                if let error = model.lastError {
                    Text(error).foregroundStyle(RouteKitColor.orphanedService).padding(RouteKitSpacing.sm)
                }
                detail
            }
            .sheet(isPresented: $model.showDrift) {
                DriftDiffView(diffs: model.driftDiffs) {
                    model.showDrift = false
                    Task { await model.reload() }
                }
            }
            .sheet(isPresented: $model.showOrphanRebind) {
                OrphanRebindView(model: model)
            }
            .toolbar {
                ToolbarItem {
                    Button(Strings.refresh) { Task { await model.reload() } }
                }
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.selection {
        case .staticRoutes: StaticRoutesView(model: model)
        case .kernel: KernelRoutesView(model: model)
        case .interfaces: NetworkInterfacesView(model: model)
        case .diagnostics: DiagnosticsView(model: model)
        case .settings: SettingsView(model: model)
        }
    }
}
