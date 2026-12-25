import SwiftUI

@main
struct StationApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        AppModel.current = model
        ThemeBars.apply(model.settings.theme)
        StationShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .preferredColorScheme(model.settings.colorScheme)
                .tint(Theme.tint)
                .font(Theme.font(.body))
                .fontDesign(Theme.fontDesign)
                .lineSpacing(Theme.spec.lineSpacing)
                .environment(\.themeStyle, Theme.style)
        }
    }
}
