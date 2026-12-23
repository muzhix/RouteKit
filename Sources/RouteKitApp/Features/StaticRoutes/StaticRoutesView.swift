import SwiftUI
import RouteKitCore
import RouteKitDomain

struct StaticRoutesView: View {
    @Bindable var model: AppModel
    @State private var showEditor = false
    @State private var draft = RouteDraft()
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            HStack {
                TextField("搜索", text: $search)
                Button(Strings.addRoute) {
                    draft = RouteDraft(serviceName: model.services.first?.serviceName ?? "")
                    if let gw = model.services.first?.interfaceSnapshot.routerGateway {
                        draft.gateway = gw.dotted
                    }
                    showEditor = true
                }
            }
            .padding(.horizontal)

            let rows = filtered
            if rows.isEmpty {
                EmptyStateView(text: Strings.emptyRoutes)
            } else {
                Table(rows) {
                    TableColumn("名称") { row in Text(row.displayName) }
                    TableColumn("网段") { row in
                        Text(destination(row)).font(RouteKitTypography.mono)
                    }
                    TableColumn("网关") { row in
                        Text(gateway(row)).font(RouteKitTypography.mono)
                    }
                    TableColumn("服务") { row in Text(row.serviceName) }
                    TableColumn("状态") { row in RouteStatusBadge(status: row.status) }
                    TableColumn("操作") { row in
                        HStack {
                            if row.managed != nil || row.status == .unmanagedDiscovered {
                                Button(row.managed?.desiredEnabled == true || row.status == .unmanagedDiscovered ? "禁用" : "启用") {
                                    Task { await toggle(row) }
                                }
                            }
                            if let managed = row.managed {
                                Button("编辑") { beginEdit(managed) }
                                Button("删除") { Task { await delete(row) } }
                            } else if row.status == .unmanagedDiscovered {
                                Button("删除") { Task { await delete(row) } }
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showEditor) { editor }
    }

    private var filtered: [ReconciledRoute] {
        if search.isEmpty { return model.routes }
        return model.routes.filter {
            $0.displayName.localizedCaseInsensitiveContains(search)
                || $0.serviceName.localizedCaseInsensitiveContains(search)
                || destination($0).contains(search)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            Text(draft.editingRouteId == nil ? Strings.addRoute : "编辑路由").font(.title2)
            TextField("名称", text: $draft.name)
            Toggle("单个 IP", isOn: $draft.hostMode)
            TextField("目标", text: $draft.targetText)
            if !draft.hostMode {
                TextField("前缀或掩码", text: $draft.prefixOrMask)
            }
            TextField("网关", text: $draft.gateway)
            Picker("网络服务", selection: $draft.serviceName) {
                ForEach(model.services) { service in
                    Text(service.serviceName).tag(service.serviceName)
                }
            }
            TextField("备注", text: $draft.note)
            HStack {
                Button(Strings.cancel) { showEditor = false }
                Spacer()
                Button(Strings.saveToPending) { Task { await save(immediate: false) } }
                Button(Strings.saveAndApply) { Task { await save(immediate: true) } }
            }
        }
        .padding(RouteKitSpacing.xl)
        .frame(width: 420)
    }

    private func destination(_ row: ReconciledRoute) -> String {
        if let spec = row.managed?.spec { return "\(spec.network.dotted)/\(spec.prefixLength)" }
        if let sys = row.systemRoute { return "\(sys.network.dotted)/\(sys.prefixLength)" }
        return "-"
    }

    private func gateway(_ row: ReconciledRoute) -> String {
        row.managed?.spec.gateway.dotted ?? row.systemRoute?.gateway.dotted ?? "-"
    }

    private func save(immediate: Bool) async {
        guard let facade = model.facade else { return }
        let result = await facade.validate(draft)
        guard !result.hasError, let spec = result.normalizedSpec else {
            model.lastError = result.issues.first?.message
            return
        }
        let existing = draft.editingRouteId.flatMap { id in model.routes.first(where: { $0.id == id })?.managed }
        let route = ManagedRoute(
            id: existing?.id ?? "",
            name: draft.name.isEmpty ? spec.network.dotted : draft.name,
            spec: spec,
            desiredEnabled: existing?.desiredEnabled ?? true,
            groupId: existing?.groupId,
            note: draft.note,
            origin: existing?.origin ?? .userCreated,
            createdAt: existing?.createdAt ?? "",
            updatedAt: existing?.updatedAt ?? ""
        )
        if existing != nil {
            try? await facade.saveRouteEdit(route)
            if immediate, await facade.hasPendingChanges() {
                _ = await facade.applyPendingChanges()
            }
        } else if immediate {
            _ = await facade.applySingleImmediate(route)
        } else {
            try? await facade.stageNewRoute(route)
        }
        showEditor = false
        await model.reload()
    }

    private func toggle(_ row: ReconciledRoute) async {
        let enable = !(row.managed?.desiredEnabled ?? true)
        try? await model.facade?.stageToggle(routeId: row.id, enabled: enable)
        await model.reload()
    }

    private func beginEdit(_ managed: ManagedRoute) {
        draft = RouteDraft(
            name: managed.name,
            targetText: managed.spec.network.dotted,
            prefixOrMask: String(managed.spec.prefixLength),
            gateway: managed.spec.gateway.dotted,
            serviceName: managed.spec.serviceName,
            desiredEnabled: managed.desiredEnabled,
            note: managed.note,
            editingRouteId: managed.id
        )
        showEditor = true
    }

    private func delete(_ row: ReconciledRoute) async {
        try? await model.facade?.stageDelete(routeId: row.id)
        await model.reload()
    }
}
