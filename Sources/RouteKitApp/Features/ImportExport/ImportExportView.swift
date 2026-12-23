import AppKit
import RouteKitCore
import RouteKitDomain
import SwiftUI

struct ImportExportView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var mapping: [String: String] = [:]
    @State private var skipped: Set<String> = []
    @State private var bundle: ExportBundle?
    @State private var preview: ImportDiffPreview?

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.md) {
            Text("JSON 导入导出").font(.title2)
            HStack {
                Button(Strings.exportJSON) { exportNow() }
                Button("选择导入文件") { pickImport() }
            }
            if let preview {
                if !preview.missingServices.isEmpty {
                    Text("缺失服务必须映射到本机已有服务：")
                    ForEach(preview.missingServices, id: \.self) { name in
                        HStack {
                            Picker(
                                name,
                                selection: Binding(
                                    get: { mapping[name] ?? "" },
                                    set: {
                                        mapping[name] = $0
                                        skipped.remove(name)
                                        refreshPreview()
                                    }
                                )
                            ) {
                                Text("请选择").tag("")
                                ForEach(model.services) { Text($0.serviceName).tag($0.serviceName) }
                            }
                            Toggle(
                                "跳过",
                                isOn: Binding(
                                    get: { skipped.contains(name) },
                                    set: { on in
                                        if on {
                                            skipped.insert(name)
                                            mapping[name] = nil
                                        } else {
                                            skipped.remove(name)
                                        }
                                        refreshPreview()
                                    }
                                ))
                        }
                    }
                }
                previewSection("新增", preview.added)
                previewSection("变更", preview.changed)
                previewSection("未变化", preview.unchanged)
            }
            HStack {
                Button(Strings.cancel) { dismiss() }
                Spacer()
                Button("确认导入为禁用") {
                    Task { await confirmImport() }
                }
                .disabled(!canImport)
            }
        }
        .padding()
        .frame(width: 560, height: 480)
    }

    private var canImport: Bool {
        guard let preview else { return false }
        return preview.unresolvedMissingServices.isEmpty
    }

    private func previewSection(_ title: String, _ rows: [ImportRoutePreview]) -> some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.xs) {
            Text("\(title)（\(rows.count)）").font(.headline)
            if rows.isEmpty {
                Text("无").foregroundStyle(.secondary)
            } else {
                ForEach(rows) { row in
                    Text(
                        "\(row.incoming.name) \(row.incoming.spec.network.dotted)/\(row.incoming.spec.prefixLength) 网关 \(row.incoming.spec.gateway.dotted) → \(row.mappedServiceName)\(row.missingService ? "（待映射）" : "")"
                    )
                    .font(RouteKitTypography.mono)
                }
            }
        }
    }

    private func exportNow() {
        guard let facade = model.facade else { return }
        Task {
            let export = await facade.exportBundle()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let data = try? encoder.encode(export) else { return }
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "routekit-export.json"
            if panel.runModal() == .OK, let url = panel.url {
                try? data.write(to: url)
            }
        }
    }

    private func pickImport() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode(ExportBundle.self, from: data)
        {
            bundle = decoded
            mapping = [:]
            skipped = []
            refreshPreview()
        }
    }

    private func refreshPreview() {
        guard let bundle else { return }
        Task {
            preview = await model.facade?.previewImport(bundle, serviceMap: mapping, skippedServices: skipped)
        }
    }

    private func confirmImport() async {
        guard let bundle, canImport else { return }
        try? await model.facade?.importDisabled(bundle, serviceMap: mapping, skippedServices: skipped)
        await model.reload()
        dismiss()
    }
}
