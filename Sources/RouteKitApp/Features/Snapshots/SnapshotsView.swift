import RouteKitCore
import RouteKitDomain
import SwiftUI

struct SnapshotsView: View {
    @Bindable var model: AppModel
    @State private var selected: ConfigSnapshot?
    @State private var compare: SnapshotCompareResult?

    var body: some View {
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
                    Text("快照对比：\(selected.serviceName)").font(.title2)
                    Text("写前 beforeSystemRoutes").font(.headline)
                    routeList(selected.beforeSystemRoutes)
                    Text("当前系统永久路由").font(.headline)
                    routeList(compare?.currentSystemRoutes ?? [])
                    if let diff = compare?.diff {
                        Text("差异").font(.headline)
                        if !diff.added.isEmpty { Text("当前多出 \(format(diff.added))").font(RouteKitTypography.mono) }
                        if !diff.removed.isEmpty { Text("当前缺少 \(format(diff.removed))").font(RouteKitTypography.mono) }
                        if !diff.modified.isEmpty {
                            Text("网关变化 \(format(diff.modified))").font(RouteKitTypography.mono)
                        }
                    } else if compare != nil {
                        Text("当前系统路由与快照写前集合一致")
                    }
                } else {
                    EmptyStateView(text: "选择一份快照以对比当前系统路由")
                }
                Divider()
                Text("审计日志").font(.headline)
                List(model.audit) { entry in
                    VStack(alignment: .leading) {
                        Text("\(entry.timestamp) \(entry.operation) \(entry.outcome.rawValue)")
                        if let service = entry.serviceName { Text(service).font(.caption) }
                        if let err = entry.errorSummary {
                            Text(err).font(.caption).foregroundStyle(RouteKitColor.orphanedService)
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
                Text("（空）").foregroundStyle(.secondary)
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
