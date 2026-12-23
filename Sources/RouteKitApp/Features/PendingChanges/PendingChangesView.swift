import SwiftUI
import RouteKitCore
import RouteKitDomain

struct PendingChangesView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            Text("待应用变更差异预览").font(.title2)
            if model.pendingPreview.isEmpty && model.lastApplyReport == nil {
                EmptyStateView(text: "当前没有待应用变更")
            }
            ForEach(model.pendingPreview) { preview in
                VStack(alignment: .leading, spacing: RouteKitSpacing.xs) {
                    Text(preview.serviceName).font(.headline)
                    describe(title: "基线", routes: preview.baseline)
                    describe(title: "目标", routes: preview.desired)
                    if let diff = preview.diff {
                        if !diff.added.isEmpty { Text("新增 \(format(diff.added))").font(RouteKitTypography.mono) }
                        if !diff.removed.isEmpty { Text("移除 \(format(diff.removed))").font(RouteKitTypography.mono) }
                        if !diff.modified.isEmpty { Text("修改 \(format(diff.modified))").font(RouteKitTypography.mono) }
                    } else {
                        Text("该服务目标集合与基线一致").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, RouteKitSpacing.xs)
            }

            if let report = model.lastApplyReport {
                Divider()
                Text("最近一次应用结果").font(.headline)
                if report.userCancelled {
                    Text("用户取消授权，待应用变更已保留")
                }
                if report.preflightFailed {
                    Text("预检失败，未触发授权")
                }
                ForEach(report.services, id: \.serviceName) { item in
                    HStack {
                        Text(item.serviceName)
                        Text(item.succeeded ? "成功" : "失败")
                            .foregroundStyle(item.succeeded ? RouteKitColor.active : RouteKitColor.orphanedService)
                        if let message = item.message { Text(message).font(.caption) }
                        Spacer()
                        if !item.succeeded, let snapshotId = item.snapshotId {
                            Button("回滚该服务") {
                                Task {
                                    _ = await model.facade?.rollback(snapshotId: snapshotId)
                                    await model.reload()
                                }
                            }
                        }
                    }
                }
            }

            HStack {
                Button(Strings.discardChanges) { Task { await model.discardPending() } }
                    .disabled(!model.hasPending)
                Spacer()
                Button(Strings.applyChanges) { Task { await model.applyPending() } }
                    .disabled(!model.hasPending)
            }
        }
        .padding(RouteKitSpacing.lg)
    }

    private func describe(title: String, routes: [SystemPersistentRoute]) -> some View {
        Text("\(title)：\(routes.isEmpty ? "（空）" : format(routes))")
            .font(RouteKitTypography.mono)
    }

    private func format(_ routes: [SystemPersistentRoute]) -> String {
        routes.map { "\($0.network.dotted)/\($0.prefixLength) -> \($0.gateway.dotted)" }.joined(separator: "；")
    }
}
