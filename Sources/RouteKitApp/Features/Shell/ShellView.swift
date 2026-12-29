import AppKit
import RouteKitCore
import RouteKitDomain
import SwiftUI

struct ShellView: View {
    @Bindable var model: AppModel

    var body: some View {
        let _ = model.language
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $model.selection) { item in
                Label(item.title, systemImage: item.symbol)
                    .tag(item)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            .safeAreaInset(edge: .top) {
                HStack(spacing: RouteKitSpacing.sm) {
                    BrandMarkView(size: 22)
                    Text(Strings.appName)
                        .font(.headline)
                    Spacer()
                }
                .padding(.horizontal, RouteKitSpacing.md)
                .padding(.vertical, RouteKitSpacing.sm)
            }
            .safeAreaInset(edge: .bottom) {
                SidebarVersionLabel()
            }
        } detail: {
            VStack(spacing: 0) {
                if model.hasPending {
                    PendingBanner(
                        onPreview: { model.showPendingPreview = true },
                        onApply: { Task { await model.applyPending() } },
                        onDiscard: { Task { await model.discardPending() } }
                    )
                }
                if model.needsConfigRecovery, let warning = model.warning {
                    ConfigRecoveryBanner(
                        message: warning,
                        onRestore: { Task { await model.recoverFromSnapshot() } },
                        onReinitialize: { Task { await model.reinitializeMetadata() } }
                    )
                } else if let warning = model.warning {
                    Text(warning).foregroundStyle(RouteKitColor.drifted).padding(RouteKitSpacing.sm)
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
            .sheet(isPresented: $model.showPendingPreview) {
                PendingChangesView(model: model)
            }
            .sheet(isPresented: $model.showOrphanRebind) {
                OrphanRebindView(model: model)
            }
            .onAppear {
                NSApp.delegate.flatMap { $0 as? AppDelegate }?.attachWindowDelegates()
            }
            .toolbar {
                ToolbarItem {
                    Button(Strings.refresh) { Task { await model.reload() } }
                }
            }
        }
        .preferredColorScheme(model.appearanceStyle.preferredColorScheme)
    }

    @ViewBuilder
    private var detail: some View {
        switch model.selection {
        case .staticRoutes: StaticRoutesView(model: model)
        case .kernel: KernelRoutesView(model: model)
        case .interfaces: NetworkInterfacesView(model: model)
        case .diagnostics: DiagnosticsView(model: model)
        case .snapshots: SnapshotsView(model: model)
        case .settings: SettingsView(model: model)
        }
    }
}

/// 主窗口侧边栏左下角的当前应用版本。版本号本身与界面语言无关。
private struct SidebarVersionLabel: View {
    var body: some View {
        HStack {
            Text(AppVersion.displayedMarketing)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, RouteKitSpacing.md)
        .padding(.vertical, RouteKitSpacing.sm)
        .accessibilityLabel(AppVersion.displayedMarketing)
    }
}
