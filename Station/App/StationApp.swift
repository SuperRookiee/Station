import SwiftUI

@main
struct StationApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        AppModel.current = model
        Theme.applyBarAppearance()
        StationShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .preferredColorScheme(model.settings.colorScheme)
                .tint(Theme.ink)
        }
    }
}
