import AppKit
import RouteKitDomain
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var copiedPath = false

    var body: some View {
        let _ = model.language
        GeometryReader { geo in
            let contentWidth = min(
                RouteKitSettings.contentMaxWidth,
                max(0, geo.size.width - RouteKitSpacing.lg * 2)
            )
            ScrollView {
                settingsContent(contentWidth: contentWidth)
                    .frame(width: contentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, RouteKitSpacing.lg)
                    .padding(.vertical, RouteKitSpacing.md)
            }
        }
    }

    private func settingsContent(contentWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.xl) {
            interfaceSection
            kernelSection
            snapshotsSection
            dataDirectorySection(contentWidth: contentWidth)
        }
    }

    private var interfaceSection: some View {
        SettingsSection(
            title: Strings.settingsSectionInterface,
            footer: "\(Strings.languageHint)\n\(Strings.appearanceStyleHint)\n\(Strings.menuBarToggleHint)"
        ) {
            HStack(spacing: RouteKitSpacing.md) {
                BrandMarkView(size: 36)
                Text(Strings.languageTitle)
                Spacer(minLength: RouteKitSpacing.md)
                Picker(
                    Strings.languageTitle,
                    selection: Binding(
                        get: { model.language },
                        set: { language in
                            model.applyLanguage(language)
                            Task { await savePrefs() }
                        }
                    )
                ) {
                    Text(Strings.languageChinese).tag(AppLanguage.chinese)
                    Text(Strings.languageEnglish).tag(AppLanguage.english)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            .padding(.horizontal, RouteKitSpacing.md)
            .padding(.vertical, RouteKitSpacing.sm)

            SettingsDivider()

            HStack(spacing: RouteKitSpacing.md) {
                Text(Strings.appearanceStyle)
                Spacer(minLength: RouteKitSpacing.md)
                Picker(Strings.appearanceStyle, selection: $model.appearanceStyle) {
                    Text(Strings.appearanceSystem).tag(AppearanceStyle.system)
                    Text(Strings.appearanceLight).tag(AppearanceStyle.light)
                    Text(Strings.appearanceDark).tag(AppearanceStyle.dark)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .onChange(of: model.appearanceStyle) { _, style in
                    AppearanceController.apply(style)
                    Task { await savePrefs() }
                }
            }
            .padding(.horizontal, RouteKitSpacing.md)
            .padding(.vertical, RouteKitSpacing.sm)

            SettingsDivider()

            settingsToggle(Strings.menuBarToggle, isOn: $model.showMenuBar)
                .onChange(of: model.showMenuBar) { _, _ in
                    Task { await savePrefs() }
                }
        }
    }

    private var kernelSection: some View {
        SettingsSection(
            title: Strings.settingsSectionKernel,
            footer: Strings.hideNoiseHint
        ) {
            settingsToggle(Strings.hideNoise, isOn: $model.hideNoise)
                .onChange(of: model.hideNoise) { _, _ in
                    Task { await savePrefs() }
                }
        }
    }

    private var snapshotsSection: some View {
        SettingsSection(
            title: Strings.settingsSectionSnapshots,
            footer: Strings.snapshotRetentionHint
        ) {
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
            .padding(.horizontal, RouteKitSpacing.md)
            .padding(.vertical, RouteKitSpacing.sm)
            .onChange(of: model.snapshotRetentionCount) { _, _ in
                Task { await savePrefs() }
            }
        }
    }

    private func dataDirectorySection(contentWidth: CGFloat) -> some View {
        let pathWidth = max(0, contentWidth - RouteKitSpacing.md * 2)
        return SettingsSection(
            title: Strings.openDataDir,
            footer: model.stubMode ? Strings.stubDataDirHint : nil
        ) {
            Text(model.dataDir.isEmpty ? "—" : model.dataDir)
                .font(.body)
                .multilineTextAlignment(.leading)
                .frame(width: pathWidth, alignment: .leading)
                .padding(.horizontal, RouteKitSpacing.md)
                .padding(.vertical, RouteKitSpacing.sm)

            SettingsDivider()

            HStack(spacing: RouteKitSpacing.sm) {
                Button(copiedPath ? Strings.copiedPath : Strings.copyPath) {
                    copyDataDirectoryPath()
                }
                .disabled(model.dataDir.isEmpty)
                Button(Strings.revealInFinder) {
                    revealDataDirectory()
                }
                .disabled(model.dataDir.isEmpty)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, RouteKitSpacing.md)
            .padding(.vertical, RouteKitSpacing.sm)
        }
    }

    private func settingsToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: RouteKitSpacing.md)
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.horizontal, RouteKitSpacing.md)
        .padding(.vertical, RouteKitSpacing.sm)
    }

    private func savePrefs() async {
        guard let facade = model.facade else { return }
        var prefs = await facade.config.preferences
        prefs.showMenuBarItem = model.showMenuBar
        prefs.hideNoiseKernelRoutes = model.hideNoise
        prefs.snapshotRetentionCount = model.snapshotRetentionCount
        prefs.appearanceStyle = model.appearanceStyle
        prefs.language = model.language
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

private struct SettingsSection<Content: View>: View {
    let title: String
    let footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: RouteKitSpacing.sm) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Divider()
            .padding(.leading, RouteKitSpacing.md)
    }
}
