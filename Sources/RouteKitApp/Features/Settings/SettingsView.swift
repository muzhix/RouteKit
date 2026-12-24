import AppKit
import RouteKitDomain
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var copiedPath = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: RouteKitSpacing.md) {
                    BrandMarkView(size: 36)
                    Picker(Strings.appearanceStyle, selection: $model.appearanceStyle) {
                        Text(Strings.appearanceSystem).tag(AppearanceStyle.system)
                        Text(Strings.appearanceLight).tag(AppearanceStyle.light)
                        Text(Strings.appearanceDark).tag(AppearanceStyle.dark)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: model.appearanceStyle) { _, style in
                        AppearanceController.apply(style)
                        Task { await savePrefs() }
                    }
                }
                Toggle(Strings.menuBarToggle, isOn: $model.showMenuBar)
                    .onChange(of: model.showMenuBar) { _, _ in
                        Task { await savePrefs() }
                    }
            } header: {
                Text(Strings.settingsSectionInterface)
            } footer: {
                Text("\(Strings.appearanceStyleHint)\n\(Strings.menuBarToggleHint)")
            }

            Section {
                Toggle(Strings.hideNoise, isOn: $model.hideNoise)
                    .onChange(of: model.hideNoise) { _, _ in
                        Task { await savePrefs() }
                    }
            } header: {
                Text(Strings.settingsSectionKernel)
            } footer: {
                Text(Strings.hideNoiseHint)
            }

            Section {
                HStack {
                    Text(Strings.snapshotRetention)
                    Spacer()
                    Text("\(model.snapshotRetentionCount)")
                        .font(RouteKitTypography.mono)
                        .foregroundStyle(.secondary)
                    Stepper(
                        Strings.snapshotRetention,
                        value: $model.snapshotRetentionCount,
                        in: 1...200
                    )
                    .labelsHidden()
                }
                .onChange(of: model.snapshotRetentionCount) { _, _ in
                    Task { await savePrefs() }
                }
            } header: {
                Text(Strings.settingsSectionSnapshots)
            } footer: {
                Text(Strings.snapshotRetentionHint)
            }

            Section {
                Text(model.dataDir.isEmpty ? "—" : model.dataDir)
                    .font(RouteKitTypography.mono)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: RouteKitSpacing.sm) {
                    Button(copiedPath ? Strings.copiedPath : Strings.copyPath) {
                        copyDataDirectoryPath()
                    }
                    .disabled(model.dataDir.isEmpty)
                    Button(Strings.revealInFinder) {
                        revealDataDirectory()
                    }
                    .disabled(model.dataDir.isEmpty)
                }
            } header: {
                Text(Strings.openDataDir)
            } footer: {
                if model.stubMode {
                    Text(Strings.stubDataDirHint)
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 720, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, RouteKitSpacing.lg)
        .padding(.vertical, RouteKitSpacing.md)
    }

    private func savePrefs() async {
        guard let facade = model.facade else { return }
        var prefs = await facade.config.preferences
        prefs.showMenuBarItem = model.showMenuBar
        prefs.hideNoiseKernelRoutes = model.hideNoise
        prefs.snapshotRetentionCount = model.snapshotRetentionCount
        prefs.appearanceStyle = model.appearanceStyle
        try? await facade.updatePreferences(prefs)
        await model.reload()
    }

    private func copyDataDirectoryPath() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.dataDir, forType: .string)
        copiedPath = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copiedPath = false
        }
    }

    private func revealDataDirectory() {
        let url = URL(fileURLWithPath: model.dataDir, isDirectory: true)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
