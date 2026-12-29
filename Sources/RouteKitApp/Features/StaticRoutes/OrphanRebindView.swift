import RouteKitDomain
import SwiftUI

struct OrphanRebindView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []
    @State private var target = ""

    var body: some View {
        let _ = model.language
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            Text(Strings.orphanRebindTitle).font(.title2)
            Text(Strings.orphanRebindHint)
                .foregroundStyle(.secondary)
            List(orphans, selection: $selected) { row in
                HStack {
                    Text(row.displayName)
                    Spacer()
                    Text(row.serviceName).foregroundStyle(.secondary)
                    RouteStatusBadge(status: row.status)
                }
                .tag(row.id)
            }
            Picker(Strings.rebindTo, selection: $target) {
                ForEach(model.services) { Text($0.serviceName).tag($0.serviceName) }
            }
            HStack {
                Button(Strings.cancel) { dismiss() }
                Spacer()
                Button(Strings.deleteSelected) {
                    Task { await deleteSelected() }
                }
                .disabled(selected.isEmpty)
                Button(Strings.batchRebind) {
                    Task { await rebindSelected() }
                }
                .disabled(selected.isEmpty || target.isEmpty)
            }
        }
        .padding()
        .frame(width: 520, height: 420)
        .onAppear {
            selected = Set(orphans.map(\.id))
            target = model.services.first?.serviceName ?? ""
        }
    }

    private var orphans: [ReconciledRoute] {
        model.routes.filter { $0.status == .orphanedService }
    }

    private func rebindSelected() async {
        try? await model.facade?.rebindOrphans(routeIds: Array(selected), targetService: target)
        await model.reload()
        dismiss()
    }

    private func deleteSelected() async {
        try? await model.facade?.deleteRoutes(ids: Array(selected))
        await model.reload()
        dismiss()
    }
}
