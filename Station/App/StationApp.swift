import SwiftUI

@main
struct StationApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        AppModel.current = model
        ThemeBars.apply(model.settings.theme, font: model.settings.font)
        StationShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                // 처음 실행하면 권한과 테마·글꼴·즐겨찾기를 차례로 안내한다. 단축어로 안내가 시작됐으면 그 화면을 먼저 보여 준다.
                if model.needsWelcome && model.trip == nil {
                    WelcomeView()
                } else {
                    HomeView()
                }
            }
            .environment(model)
            .preferredColorScheme(model.settings.colorScheme)
            .tint(Theme.tint)
            .font(Theme.font(.body))
            .lineSpacing(Theme.lineSpacing)
            .environment(\.themeStyle, Theme.style)
            .environment(\.themeFont, Theme.typeface)
        }
    }
}
