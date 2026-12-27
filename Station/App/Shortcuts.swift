import AppIntents
import Foundation

/// Siri와 단축어 앱에서 쓰는 동작들. 모두 앱을 열고 안내를 시작한다.
/// 안내는 앱이 만든 화면과 Live Activity로 이어지므로, 앱을 열지 않고 뒤에서 도는 동작은 두지 않는다.

enum ShortcutError: Error, CustomLocalizedStringResourceConvertible {
    case notReady
    case noFavorite
    case noDeparture

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notReady: "스테이션을 열지 못했습니다. 앱을 직접 열어 주세요."
        case .noFavorite: "그 경로가 즐겨찾기에 없습니다. 스테이션 앱에서 먼저 넣어 주세요."
        case .noDeparture: "출발역이 정해져 있지 않습니다. 스테이션 앱에서 출발역을 먼저 골라 주세요."
        }
    }
}

/// 즐겨찾기에 둔 경로
struct FavoriteEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "즐겨찾기 경로"
    static let defaultQuery = FavoriteQuery()

    let id: String
    let title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct FavoriteQuery: EntityQuery {
    /// 앱이 떠 있지 않아도 고를 수 있게 저장된 것을 바로 읽는다.
    private func saved() -> [FavoriteEntity] {
        let routes = UserDefaults.standard.data(forKey: "favoriteRoutes").flatMap { try? JSONDecoder().decode([FavoriteRoute].self, from: $0) } ?? []
        return routes.map { FavoriteEntity(id: $0.id, title: $0.title) }
    }

    func entities(for identifiers: [String]) async throws -> [FavoriteEntity] {
        saved().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [FavoriteEntity] { saved() }
}

struct StartFavoriteIntent: AppIntent {
    static let title: LocalizedStringResource = "즐겨찾기 경로로 안내 시작"
    static let description = IntentDescription("즐겨찾기에 둔 경로로 안내를 시작합니다.")
    static let openAppWhenRun = true

    @Parameter(title: "경로")
    var route: FavoriteEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$route) 안내 시작")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let model = AppModel.current else { throw ShortcutError.notReady }
        guard let saved = model.favorites.first(where: { $0.id == route.id }) else { throw ShortcutError.noFavorite }
        // 경로를 찾지 못하면 앱이 열리면서 그 까닭을 알린다.
        model.startFavorite(saved)
        return .result()
    }
}

struct StationEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "역"
    static let defaultQuery = StationQuery()

    /// 역 이름
    let id: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)", subtitle: "\(StationDirectory.lines(of: id).map(\.name).joined(separator: " · "))")
    }
}

struct StationQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [StationEntity] {
        let known = Set(StationDirectory.all.map(\.name))
        return identifiers.filter(known.contains).map(StationEntity.init)
    }

    func entities(matching string: String) async throws -> [StationEntity] {
        StationDirectory.search(string).prefix(20).map { StationEntity(id: $0.name) }
    }

    /// Siri가 이름으로 알아듣는 역: 즐겨찾기 경로의 도착역과 최근에 간 역.
    func suggestedEntities() async throws -> [StationEntity] {
        let defaults = UserDefaults.standard
        let known = Set(StationDirectory.all.map(\.name))
        var seen = Set<String>()
        let favorites = defaults.data(forKey: "favoriteRoutes").flatMap { try? JSONDecoder().decode([FavoriteRoute].self, from: $0) } ?? []
        return (favorites.map(\.to) + (defaults.stringArray(forKey: "recentStations") ?? []))
            .filter { known.contains($0) && seen.insert($0).inserted }
            .map(StationEntity.init)
    }
}

struct StartTripIntent: AppIntent {
    static let title: LocalizedStringResource = "역으로 안내 시작"
    static let description = IntentDescription("앱에 정해 둔 출발역에서 고른 역까지 안내를 시작합니다.")
    static let openAppWhenRun = true

    @Parameter(title: "도착역")
    var destination: StationEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$destination)까지 안내 시작")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let model = AppModel.current else { throw ShortcutError.notReady }
        guard model.departure != nil else { throw ShortcutError.noDeparture }
        model.via = nil
        model.startTrip(to: destination.id)
        return .result()
    }
}

struct StationShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartFavoriteIntent(),
            phrases: [
                "\(.applicationName) 즐겨찾기 안내 시작",
                "\(.applicationName)에서 즐겨찾기 안내 시작",
            ],
            shortTitle: "즐겨찾기 경로 안내",
            systemImageName: "star.fill")
        AppShortcut(
            intent: StartTripIntent(),
            phrases: [
                "\(.applicationName)에서 \(\.$destination) 가기",
                "\(.applicationName) \(\.$destination) 안내 시작",
            ],
            shortTitle: "역으로 안내",
            systemImageName: "mappin.and.ellipse")
    }
}
