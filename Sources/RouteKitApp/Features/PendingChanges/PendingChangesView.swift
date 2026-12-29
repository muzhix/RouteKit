import RouteKitCore
import RouteKitDomain
import SwiftUI

struct PendingChangesView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let _ = model.language
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: RouteKitSpacing.lg) {
                    if model.pendingPreview.isEmpty && model.lastApplyReport == nil {
                        EmptyStateView(text: Strings.pendingPreviewEmpty)
                            .frame(minHeight: 180)
                    }
                    ForEach(model.pendingPreview) { preview in
                        serviceCard(preview)
                    }
                    if let report = model.lastApplyReport {
                        applyReport(report)
                    }
                }
                .padding(RouteKitSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            footer
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 440, idealHeight: 520)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.xs) {
            Text(Strings.pendingPreviewTitle).font(.title2)
            Text(Strings.pendingPreviewHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(RouteKitSpacing.lg)
    }

    private var footer: some View {
        HStack(spacing: RouteKitSpacing.sm) {
            Button(Strings.cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Spacer()
            Button(Strings.discardChanges) {
                Task { await model.discardPending() }
            }
            .disabled(!model.hasPending)
            Button(Strings.applyChanges) {
                Task { await model.applyPending() }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!model.hasPending)
        }
        .padding(RouteKitSpacing.lg)
    }

    private func serviceCard(_ preview: PendingServicePreview) -> some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(preview.serviceName).font(.headline)
                Spacer()
                summaryBadges(preview)
            }

            if preview.changes.isEmpty {
                Text(Strings.pendingPreviewUnchanged).foregroundStyle(.secondary)
            } else {
                changeSection(
                    title: Strings.pendingAdded,
                    items: preview.changes.filter { $0.kind == .added },
                    color: RouteKitColor.active
                )
                changeSection(
                    title: Strings.pendingRemoved,
                    items: preview.changes.filter { $0.kind == .removed },
                    color: RouteKitColor.orphanedService
                )
                changeSection(
                    title: Strings.pendingModified,
                    items: preview.changes.filter { $0.kind == .modified },
                    color: RouteKitColor.drifted
                )
            }
        }
        .padding(RouteKitSpacing.md)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func summaryBadges(_ preview: PendingServicePreview) -> some View {
        HStack(spacing: RouteKitSpacing.sm) {
            let added = preview.changes.filter { $0.kind == .added }.count
            let removed = preview.changes.filter { $0.kind == .removed }.count
            let modified = preview.changes.filter { $0.kind == .modified }.count
            if added > 0 { countBadge(Strings.pendingAdded, added, RouteKitColor.active) }
            if removed > 0 { countBadge(Strings.pendingRemoved, removed, RouteKitColor.orphanedService) }
            if modified > 0 { countBadge(Strings.pendingModified, modified, RouteKitColor.drifted) }
        }
    }

    private func countBadge(_ title: String, _ count: Int, _ color: Color) -> some View {
        Text("\(title) \(count)")
            .font(.caption)
            .padding(.horizontal, RouteKitSpacing.sm)
            .padding(.vertical, RouteKitSpacing.xs)
            .background(color.opacity(0.16))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    @ViewBuilder
    private func changeSection(title: String, items: [PendingChangeItem], color: Color) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: RouteKitSpacing.xs) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(color)
                ForEach(items) { item in
                    changeRow(item)
                }
            }
        }
    }

    private func changeRow(_ item: PendingChangeItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: RouteKitSpacing.sm) {
            VStack(alignment: .leading, spacing: RouteKitSpacing.xs) {
                HStack(spacing: RouteKitSpacing.sm) {
                    Text("\(item.route.network.dotted)/\(item.route.prefixLength)")
                    Text("→").foregroundStyle(.secondary)
                    Text(item.route.gateway.dotted)
                }
                .font(RouteKitTypography.mono)
                .lineLimit(1)
                if let previous = item.previous {
                    Text("\(Strings.pendingPreviousGateway) \(previous.gateway.dotted)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(Strings.pendingCancelItem) {
                Task { await model.discardPendingItem(item) }
            }
            .buttonStyle(.borderless)
        }
    }

    private func applyReport(_ report: MultiServiceApplyReport) -> some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.sm) {
            Text(Strings.pendingApplyResult).font(.headline)
            if report.userCancelled {
                Text(Strings.pendingAuthCancelled)
            }
            if report.preflightFailed {
                Text(Strings.pendingPreflightFailed)
            }
            ForEach(report.services, id: \.serviceName) { item in
                HStack {
                    Text(item.serviceName)
                    Text(item.succeeded ? Strings.succeeded : Strings.failed)
                        .foregroundStyle(item.succeeded ? RouteKitColor.active : RouteKitColor.orphanedService)
                    if let message = item.message { Text(Strings.applyServiceMessage(message)).font(.caption) }
                    Spacer()
                    if !item.succeeded, let snapshotId = item.snapshotId {
                        Button(Strings.pendingRollbackService) {
                            Task {
                                _ = await model.facade?.rollback(snapshotId: snapshotId)
                                await model.reload()
                            }
                        }
                    }
                }
            }
        }
        .padding(RouteKitSpacing.md)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
