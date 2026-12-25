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
    @State private var groupFilter: GroupFilter = .all
    @State private var showNewGroup = false
    @State private var newGroupName = ""
    @State private var confirmDeleteGroup = false
    @State private var metadataGroupId: String?

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            toolbar
                .padding(.horizontal)
                .padding(.top)

            let rows = filtered
            if rows.isEmpty {
                EmptyStateView(text: emptyRoutesText)
            } else {
                Table(rows) {
                    TableColumn("名称") { row in
                        Text(row.displayName).lineLimit(1)
                    }
                    .width(min: RouteKitTable.routeNameMin, ideal: RouteKitTable.routeNameIdeal)
                    TableColumn("网段") { row in
                        Text(destination(row)).font(RouteKitTypography.mono).lineLimit(1)
                    }
                    .width(
                        min: RouteKitTable.routeCIDRMin,
                        ideal: RouteKitTable.routeCIDRIdeal,
                        max: RouteKitTable.routeCIDRMax
                    )
                    TableColumn("网关") { row in
                        Text(gateway(row)).font(RouteKitTypography.mono).lineLimit(1)
                    }
                    .width(
                        min: RouteKitTable.routeGatewayMin,
                        ideal: RouteKitTable.routeGatewayIdeal,
                        max: RouteKitTable.routeGatewayMax
                    )
                    TableColumn("服务") { row in
                        Text(row.serviceName).lineLimit(1)
                    }
                    .width(
                        min: RouteKitTable.routeServiceMin,
                        ideal: RouteKitTable.routeServiceIdeal,
                        max: RouteKitTable.routeServiceMax
                    )
                    TableColumn(Strings.group) { row in
                        Text(groupName(row)).lineLimit(1)
                    }
                    .width(
                        min: RouteKitTable.routeGroupMin,
                        ideal: RouteKitTable.routeGroupIdeal,
                        max: RouteKitTable.routeGroupMax
                    )
                    TableColumn("状态") { row in
                        RouteStatusBadge(status: row.status)
                    }
                    .width(
                        min: RouteKitTable.routeStatusMin,
                        ideal: RouteKitTable.routeStatusIdeal,
                        max: RouteKitTable.routeStatusMax
                    )
                    TableColumn("操作") { row in
                        routeActions(row)
                    }
                    .width(
                        min: RouteKitTable.routeActionsMin,
                        ideal: RouteKitTable.routeActionsIdeal,
                        max: RouteKitTable.routeActionsMax
                    )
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
                Picker(Strings.group, selection: $metadataGroupId) {
                    Text(Strings.ungrouped).tag(String?.none)
                    ForEach(sortedGroups) { group in
                        Text(group.name).tag(Optional(group.id))
                    }
                }
                TextField("备注", text: $metadataNote)
                HStack {
                    Button(Strings.cancel) { metadataRoute = nil }
                    Spacer()
                    Button("保存") {
                        Task {
                            try? await model.facade?.saveLocalMetadata(
                                routeId: route.id,
                                name: metadataName,
                                groupId: metadataGroupId,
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
        .sheet(isPresented: $showNewGroup) { newGroupSheet }
        .alert(Strings.deleteGroup, isPresented: $confirmDeleteGroup) {
            Button(Strings.cancel, role: .cancel) {}
            Button(Strings.deleteGroup, role: .destructive) {
                Task { await deleteSelectedGroup() }
            }
        } message: {
            Text(Strings.deleteGroupMessage)
        }
        .onChange(of: model.groups) { _, groups in
            if case .group(let id) = groupFilter, !groups.contains(where: { $0.id == id }) {
                groupFilter = .all
            }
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

    private var toolbar: some View {
        HStack(spacing: RouteKitSpacing.sm) {
            TextField("搜索", text: $search)
                .textFieldStyle(.roundedBorder)
                .frame(width: RouteKitToolbar.searchWidth)
                .accessibilityLabel("搜索")

            Picker(Strings.group, selection: $groupFilter) {
                Text(Strings.allGroups).tag(GroupFilter.all)
                Text(Strings.ungrouped).tag(GroupFilter.ungrouped)
                ForEach(sortedGroups) { group in
                    Text(group.name).tag(GroupFilter.group(group.id))
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: RouteKitToolbar.groupFilterMaxWidth)
            .fixedSize(horizontal: false, vertical: true)

            if case .group = groupFilter {
                Button(Strings.deleteGroup, role: .destructive) { confirmDeleteGroup = true }
            }

            Spacer(minLength: RouteKitSpacing.md)

            Rectangle()
                .fill(RouteKitColor.toolbarSeparator)
                .frame(width: 1, height: RouteKitToolbar.dividerHeight)
                .padding(.horizontal, RouteKitSpacing.xs)
                .accessibilityHidden(true)

            Button(Strings.addRoute) {
                draft = RouteDraft(
                    serviceName: model.services.first?.serviceName ?? "",
                    groupId: selectedGroupId
                )
                if let gw = model.services.first?.interfaceSnapshot.routerGateway {
                    draft.gateway = gw.dotted
                }
                showEditor = true
            }
            Button("批量改网关") { showBatch = true }
            Button(Strings.exportJSON) { exportBundle() }
            Button(Strings.importJSON) { showImport = true }
            Button(Strings.newGroup) {
                newGroupName = nextDefaultGroupName()
                showNewGroup = true
            }
            if model.routes.contains(where: { $0.status == .orphanedService }) {
                Button("批量重绑孤儿路由") { model.showOrphanRebind = true }
            }
        }
    }

    private var sortedGroups: [RouteGroup] {
        model.groups.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private var selectedGroupId: String? {
        if case .group(let id) = groupFilter { return id }
        return nil
    }

    private var filtered: [ReconciledRoute] {
        let searched: [ReconciledRoute]
        if search.isEmpty {
            searched = model.routes
        } else {
            searched = model.routes.filter {
                $0.displayName.localizedCaseInsensitiveContains(search)
                    || $0.serviceName.localizedCaseInsensitiveContains(search)
                    || destination($0).contains(search)
            }
        }
        switch groupFilter {
        case .all:
            return searched
        case .ungrouped:
            return searched.filter { $0.managed?.groupId == nil }
        case .group(let id):
            return searched.filter { $0.managed?.groupId == id }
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
            Picker(Strings.group, selection: $draft.groupId) {
                Text(Strings.ungrouped).tag(String?.none)
                ForEach(sortedGroups) { group in
                    Text(group.name).tag(Optional(group.id))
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

    @ViewBuilder
    private func routeActions(_ row: ReconciledRoute) -> some View {
        HStack(spacing: RouteKitSpacing.sm) {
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
                    metadataGroupId = managed.groupId
                }
                Button("删除") { Task { await delete(row) } }
            } else if row.status == .unmanagedDiscovered {
                Button("编辑") { beginAdopt(row) }
                Button("删除") { Task { await delete(row) } }
            }
        }
        .buttonStyle(.borderless)
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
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
            groupId: draft.groupId,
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
            desiredEnabled: true,
            groupId: selectedGroupId
        )
        showEditor = true
    }

    private func delete(_ row: ReconciledRoute) async {
        try? await model.facade?.stageDelete(routeId: row.id)
        await model.reload()
    }

    private var newGroupSheet: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            Text(Strings.newGroup).font(.title2)
            TextField(Strings.groupName, text: $newGroupName)
            HStack {
                Button(Strings.cancel) { showNewGroup = false }
                Spacer()
                Button(Strings.create) { Task { await createGroup() } }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 360)
        .onAppear {
            if newGroupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                newGroupName = nextDefaultGroupName()
            }
        }
    }

    private func nextDefaultGroupName() -> String {
        var index = model.groups.count + 1
        let names = Set(model.groups.map(\.name))
        while names.contains("分组 \(index)") {
            index += 1
        }
        return "分组 \(index)"
    }

    private func groupName(_ row: ReconciledRoute) -> String {
        guard let id = row.managed?.groupId else { return "—" }
        return model.groups.first(where: { $0.id == id })?.name ?? "—"
    }

    private func createGroup() async {
        guard let facade = model.facade else { return }
        do {
            let group = try await facade.addGroup(name: newGroupName)
            showNewGroup = false
            await model.reload()
            groupFilter = .group(group.id)
        } catch {
            model.lastError = (error as? RouteKitError).map(Strings.errorMessage) ?? String(describing: error)
        }
    }

    private func deleteSelectedGroup() async {
        guard case .group(let id) = groupFilter else { return }
        do {
            try await model.facade?.deleteGroup(id: id)
            groupFilter = .all
            await model.reload()
        } catch {
            model.lastError = (error as? RouteKitError).map(Strings.errorMessage) ?? String(describing: error)
        }
    }

    private var emptyRoutesText: String {
        switch groupFilter {
        case .all:
            return Strings.emptyRoutes
        case .ungrouped, .group:
            return Strings.emptyGroupRoutes
        }
    }

    private func exportBundle() {
        // Export is handled through Core; UI writes via save panel in ImportExport. Here we just switch.
        showImport = true
    }
}

private enum GroupFilter: Hashable {
    case all
    case ungrouped
    case group(String)
}
