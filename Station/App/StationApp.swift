import SwiftUI

@main
struct StationApp: App {
    @Environment(\.scenePhase) private var scenePhase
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
            .onChange(of: scenePhase) { _, phase in
                guard let trip = model.trip else { return }
                if phase == .background {
                    model.syncAwake()
                    model.syncLive(force: true)
                }
                if phase == .active {
                    if trip.phase != .arrived { trip.start() }
                    model.syncAwake()
                    Task { await model.refreshNotificationStatus() }
                }
            }
            .onChange(of: model.settings.liveActivity) { model.syncLive() }
            .onOpenURL { url in
                if url.absoluteString == "station-trip://current" { model.showTrip() }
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
