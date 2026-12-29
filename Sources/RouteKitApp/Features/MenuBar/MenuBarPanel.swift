import RouteKitDomain
import SwiftUI

struct MenuBarPanel: View {
    @Bindable var model: AppModel
    @State private var lookup = ""

    var body: some View {
        let _ = model.language
        VStack(alignment: .leading, spacing: RouteKitSpacing.sm) {
            if model.hasPending {
                Text(Strings.menuBarPendingHint)
                Button(Strings.openMainWindow) {
                    model.showPendingPreview = true
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first { $0.isVisible || $0.contentView != nil }?.makeKeyAndOrderFront(nil)
                }
            } else {
                ForEach(model.routes.prefix(8)) { row in
                    Button("\(row.displayName) · \(Strings.statusLabel(row.status))") {
                        Task {
                            let enable = !(row.managed?.desiredEnabled ?? true)
                            if let managed = row.managed {
                                _ = await model.facade?.applySingleImmediate(
                                    ManagedRoute(
                                        id: managed.id,
                                        name: managed.name,
                                        spec: managed.spec,
                                        desiredEnabled: enable,
                                        groupId: managed.groupId,
                                        note: managed.note,
                                        origin: managed.origin,
                                        createdAt: managed.createdAt,
                                        updatedAt: managed.updatedAt
                                    )
                                )
                            } else {
                                try? await model.facade?.stageToggle(routeId: row.id, enabled: false)
                                await model.applyPending()
                            }
                            await model.reload()
                        }
                    }
                }
            }
            Divider()
            TextField(Strings.quickLookup, text: $lookup)
            Button(Strings.diagnose) {
                Task { model.diagnostic = await model.facade?.resolveAndLookup(lookup) }
            }
        }
        .padding()
        .frame(width: 280)
    }
}
