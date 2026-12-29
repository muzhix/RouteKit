import RouteKitDomain
import SwiftUI

struct RouteStatusBadge: View {
    let status: ReconcileStatus

    var body: some View {
        Text(Strings.statusLabel(status))
            .font(.caption)
            .padding(.horizontal, RouteKitSpacing.sm)
            .padding(.vertical, RouteKitSpacing.xs)
            .background(RouteKitColor.status(status).opacity(0.18))
            .foregroundStyle(RouteKitColor.status(status))
            .clipShape(Capsule())
    }
}

struct EmptyStateView: View {
    let text: String
    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PendingBanner: View {
    var onPreview: () -> Void
    var onApply: () -> Void
    var onDiscard: () -> Void

    var body: some View {
        HStack {
            Text(Strings.pendingBanner)
            Spacer()
            Button(Strings.viewDiff, action: onPreview)
            Button(Strings.discardChanges, action: onDiscard)
            Button(Strings.applyChanges, action: onApply)
                .keyboardShortcut(.defaultAction)
        }
        .padding(RouteKitSpacing.md)
        .background(RouteKitColor.pending.opacity(0.12))
    }
}

struct ConfigRecoveryBanner: View {
    let message: String
    var onRestore: () -> Void
    var onReinitialize: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.sm) {
            Text(message)
            HStack {
                Button(Strings.restoreFromSnapshot, action: onRestore)
                Button(Strings.reinitializeEmpty, action: onReinitialize)
            }
        }
        .padding(RouteKitSpacing.md)
        .background(RouteKitColor.drifted.opacity(0.12))
    }
}
