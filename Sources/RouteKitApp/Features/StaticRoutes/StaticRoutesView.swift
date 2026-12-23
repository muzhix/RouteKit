import RouteKitCore
import RouteKitDomain
import SwiftUI

struct StaticRoutesView: View {
    @Bindable var model: AppModel
    @State private var showEditor = false
    @State private var draft = RouteDraft()
    @State private var search = ""
    @State private var conflict: ValidationResult?
    @State private var pendingEnableId: String?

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
                Button("批量改网关") { showBatch = true }
                Button(Strings.exportJSON) { exportBundle() }
                Button(Strings.importJSON) { showImport = true }
                Button("新建分组") { Task { await addGroup() } }
                if model.routes.contains(where: { $0.status == .orphanedService }) {
                    Button("批量重绑孤儿路由") { model.showOrphanRebind = true }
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
                            if row.status == .unmanagedDiscovered || row.status == .disabled || row.status == .active
                                || row.status == .configuredInactive
                            {
                                Button(
                                    row.managed?.desiredEnabled == true || row.status == .unmanagedDiscovered
                                        ? "禁用" : "启用"
                                ) {
                                    Task { await toggle(row) }
                                }
                            }
                            if row.status == .orphanedService {
                                Button("重绑") { Task { await rebind(row) } }
                            }
                            if row.status == .drifted {
                                Button("以系统为准") { Task { await model.reload() } }
                            }
                            if let managed = row.managed {
                                Button("编辑") { beginEdit(managed) }
                                Button("改备注") {
                                    metadataRoute = managed
                                    metadataNote = managed.note
                                    metadataName = managed.name
                                }
                                Button("删除") { Task { await delete(row) } }
                            } else if row.status == .unmanagedDiscovered {
                                Button("编辑") { beginAdopt(row) }
                                Button("删除") { Task { await delete(row) } }
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showEditor) { editor }
        .sheet(isPresented: $showBatch) { batchSheet }
        .sheet(isPresented: $showImport) { ImportExportView(model: model) }
        .sheet(item: $metadataRoute) { route in
            VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
                Text("编辑本地元数据").font(.title2)
                TextField("名称", text: $metadataName)
                TextField("备注", text: $metadataNote)
                HStack {
                    Button(Strings.cancel) { metadataRoute = nil }
                    Spacer()
                    Button("保存") {
                        Task {
                            try? await model.facade?.saveLocalMetadata(
                                routeId: route.id,
                                name: metadataName,
                                groupId: route.groupId,
                                note: metadataNote
                            )
                            metadataRoute = nil
                            await model.reload()
                        }
                    }
                }
            }
            .padding()
            .frame(width: 360)
        }
        .alert("同网段冲突", isPresented: Binding(get: { conflict != nil }, set: { if !$0 { conflict = nil } })) {
            Button(Strings.cancel, role: .cancel) { conflict = nil }
            Button("禁用旧规则并启用新规则") {
                Task { await confirmSwitch() }
            }
        } message: {
            Text("同一服务已启用集合中该网段已存在，可一键互斥切换。")
        }
    }

    @State private var metadataRoute: ManagedRoute?
    @State private var metadataName = ""
    @State private var metadataNote = ""
    @State private var showBatch = false
    @State private var showImport = false
    @State private var batchFrom = ""
    @State private var batchTo = ""
    @State private var batchService = ""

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
            .onChange(of: draft.serviceName) { _, newValue in
                if let gw = model.services.first(where: { $0.serviceName == newValue })?.interfaceSnapshot.routerGateway
                {
                    draft.gateway = gw.dotted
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

    private var batchSheet: some View {
        VStack(alignment: .leading) {
            Picker("服务", selection: $batchService) {
                ForEach(model.services) { Text($0.serviceName).tag($0.serviceName) }
            }
            TextField("原网关", text: $batchFrom)
            TextField("新网关", text: $batchTo)
            Button("替换并暂存") {
                Task {
                    guard let from = IPv4Address.parse(batchFrom), let to = IPv4Address.parse(batchTo) else { return }
                    try? await model.facade?.batchReplaceGateway(service: batchService, from: from, to: to)
                    await model.reload()
                    showBatch = false
                }
            }
        }
        .padding()
        .frame(width: 360)
        .onAppear { batchService = model.services.first?.serviceName ?? "" }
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
        if let conflictId = result.conflictingEnabledRouteId {
            conflict = result
            pendingEnableId = conflictId
            return
        }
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
        if enable, let managed = row.managed {
            let draft = RouteDraft(
                name: managed.name,
                targetText: managed.spec.network.dotted,
                prefixOrMask: String(managed.spec.prefixLength),
                gateway: managed.spec.gateway.dotted,
                serviceName: managed.spec.serviceName,
                desiredEnabled: true,
                editingRouteId: managed.id
            )
            if let facade = model.facade {
                let result = await facade.validate(draft)
                if result.conflictingEnabledRouteId != nil {
                    conflict = result
                    pendingEnableId = managed.id
                    return
                }
            }
        }
        try? await model.facade?.stageToggle(routeId: row.id, enabled: enable)
        await model.reload()
    }

    private func confirmSwitch() async {
        guard let enableId = pendingEnableId, let disableId = conflict?.conflictingEnabledRouteId else { return }
        try? await model.facade?.exclusiveSwitch(disableId: disableId, enableId: enableId)
        conflict = nil
        await model.reload()
    }

    private func rebind(_ row: ReconciledRoute) async {
        guard let target = model.services.first?.serviceName else { return }
        try? await model.facade?.rebindOrphans(routeIds: [row.id], targetService: target)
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
            groupId: managed.groupId,
            note: managed.note,
            editingRouteId: managed.id
        )
        showEditor = true
    }

    private func beginAdopt(_ row: ReconciledRoute) {
        guard let sys = row.systemRoute else { return }
        draft = RouteDraft(
            name: row.displayName,
            targetText: sys.network.dotted,
            prefixOrMask: String(sys.prefixLength),
            gateway: sys.gateway.dotted,
            serviceName: row.serviceName,
            desiredEnabled: true
        )
        showEditor = true
    }

    private func delete(_ row: ReconciledRoute) async {
        try? await model.facade?.stageDelete(routeId: row.id)
        await model.reload()
    }

    private func addGroup() async {
        try? await model.facade?.addGroup(name: "分组 \(model.groups.count + 1)")
        await model.reload()
    }

    private func exportBundle() {
        // Export is handled through Core; UI writes via save panel in ImportExport. Here we just switch.
        showImport = true
    }
}
