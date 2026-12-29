import RouteKitCore
import RouteKitDomain
import SwiftUI

struct SnapshotsView: View {
    @Bindable var model: AppModel
    @State private var selected: ConfigSnapshot?
    @State private var compare: SnapshotCompareResult?

    var body: some View {
        let _ = model.language
        HSplitView {
            List(
                model.snapshots,
                selection: Binding(
                    get: { selected?.snapshotId },
                    set: { id in
                        selected = model.snapshots.first { $0.snapshotId == id }
                        Task { await loadCompare() }
                    }
                )
            ) { snap in
                VStack(alignment: .leading) {
                    Text(snap.serviceName).font(.headline)
                    Text(snap.createdAt).font(.caption)
                    Text(snap.triggerAction.rawValue).font(.caption)
                    Button(Strings.rollback) {
                        Task {
                            _ = await model.facade?.rollback(snapshotId: snap.snapshotId)
                            await model.reload()
                        }
                    }
                }
                .tag(snap.snapshotId)
            }
            VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
                if let selected {
                    Text(Strings.snapshotCompareTitle(selected.serviceName)).font(.title2)
                    Text(Strings.snapshotBeforeRoutes).font(.headline)
                    routeList(selected.beforeSystemRoutes)
                    Text(Strings.currentPersistentRoutes).font(.headline)
                    routeList(compare?.currentSystemRoutes ?? [])
                    if let diff = compare?.diff {
                        Text(Strings.diff).font(.headline)
                        if !diff.added.isEmpty { Text(Strings.currentlyExtra(format(diff.added))).font(RouteKitTypography.mono) }
                        if !diff.removed.isEmpty { Text(Strings.currentlyMissing(format(diff.removed))).font(RouteKitTypography.mono) }
                        if !diff.modified.isEmpty {
                            Text(Strings.gatewayChanged(format(diff.modified))).font(RouteKitTypography.mono)
                        }
                    } else if compare != nil {
                        Text(Strings.snapshotMatches)
                    }
                } else {
                    EmptyStateView(text: Strings.selectSnapshotToCompare)
                }
                Divider()
                Text(Strings.auditLog).font(.headline)
                List(model.audit) { entry in
                    VStack(alignment: .leading) {
                        Text("\(entry.timestamp) \(entry.operation) \(entry.outcome.rawValue)")
                        if let service = entry.serviceName { Text(service).font(.caption) }
                        if let err = entry.errorSummary {
                            Text(Strings.localizedCoreMessage(err)).font(.caption).foregroundStyle(RouteKitColor.orphanedService)
                        }
                    }
                }
            }
            .padding()
        }
    }

    private func routeList(_ routes: [SystemPersistentRoute]) -> some View {
        VStack(alignment: .leading) {
            if routes.isEmpty {
                Text(Strings.emptyParen).foregroundStyle(.secondary)
            } else {
                ForEach(Array(routes.enumerated()), id: \.offset) { _, route in
                    Text("\(route.network.dotted)/\(route.prefixLength) -> \(route.gateway.dotted)")
                        .font(RouteKitTypography.mono)
                }
            }
        }
    }

    private func format(_ routes: [SystemPersistentRoute]) -> String {
        routes.map { "\($0.network.dotted)/\($0.prefixLength)" }.joined(separator: ", ")
    }

    private func loadCompare() async {
        guard let selected else {
            compare = nil
            return
        }
        compare = try? await model.facade?.compareSnapshot(snapshotId: selected.snapshotId)
    }
}
