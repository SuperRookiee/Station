import SwiftUI

@main
struct StationApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .preferredColorScheme(model.settings.colorScheme)
        }
    }
}
