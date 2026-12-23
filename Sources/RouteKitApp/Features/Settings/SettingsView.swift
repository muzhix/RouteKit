import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Toggle(Strings.menuBarToggle, isOn: $model.showMenuBar)
                .onChange(of: model.showMenuBar) { _, value in
                    Task { await savePrefs(showMenuBar: value) }
                }
            Toggle(Strings.hideNoise, isOn: $model.hideNoise)
                .onChange(of: model.hideNoise) { _, value in
                    Task { await savePrefs(hideNoise: value) }
                }
            LabeledContent(Strings.openDataDir) {
                Text(model.dataDir).font(RouteKitTypography.mono).textSelection(.enabled)
            }
        }
        .padding()
    }

    private func savePrefs(showMenuBar: Bool? = nil, hideNoise: Bool? = nil) async {
        guard let facade = model.facade else { return }
        var prefs = await facade.config.preferences
        if let showMenuBar { prefs.showMenuBarItem = showMenuBar }
        if let hideNoise { prefs.hideNoiseKernelRoutes = hideNoise }
        try? await facade.updatePreferences(prefs)
        await model.reload()
    }
}
