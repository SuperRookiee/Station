import SwiftUI
import Observation

@MainActor @Observable
final class AppSettings {
    private let defaults = UserDefaults.standard

    /// 설정에서 직접 넣은 개인 인증키. 설정 파일이 아니라 키체인에 둔다. 비어 있으면 빌드에 넣은 키를 쓴다.
    var apiKey: String { didSet { Keychain.write(trimmedKey, account: "apiKey") } }
    /// 지나는 역마다 알릴지. 끄면 내릴 역이 가까워졌을 때부터만 알린다.
    var stationAlerts: Bool { didSet { defaults.set(stationAlerts, forKey: "stationAlerts") } }
    /// 하차·환승역 몇 정거장 전부터 알릴지. 그 뒤로는 역마다 남은 정거장을 센다.
    var alightStopsBefore: Int { didSet { defaults.set(alightStopsBefore, forKey: "alightStopsBefore") } }


    /// 안내 화면이 떠 있는 동안 화면이 꺼지지 않게 한다.
    var keepAwake: Bool { didSet { defaults.set(keepAwake, forKey: "keepAwake") } }

    /// 안내 상황을 잠금 화면과 다이내믹 아일랜드에 띄운다.
    var liveActivity: Bool { didSet { defaults.set(liveActivity, forKey: "liveActivity") } }

    /// 하차·환승 알림을 소리 내어 읽는다. 무음 모드에서도 들린다.
    var voiceGuide: Bool { didSet { defaults.set(voiceGuide, forKey: "voiceGuide") } }
    /// 무음 모드에서도 소리 내어 읽을지. 끄면 무음 모드일 때는 읽지 않는다.
    var voiceInSilent: Bool { didSet { defaults.set(voiceInSilent, forKey: "voiceInSilent") } }
    /// 위치 권한이 있으면 앱을 열 때 가까운 역을 출발역으로 잡는다.
    var autoDeparture: Bool { didSet { defaults.set(autoDeparture, forKey: "autoDeparture") } }

    /// 경로가 여럿일 때 안내 화면에서 마지막으로 고른 기준. 고른 적이 없으면 nil이고, 그때는 앱이 알아서 정한다.
    var routePreference: RouteOption.Kind? { didSet { defaults.set(routePreference?.rawValue, forKey: "routePreference") } }

    /// 화면 모드: "system"(기기 설정), "light", "dark"
    var appearance: String {
        didSet {
            defaults.set(appearance, forKey: "appearance")
            ThemeStore.shared.appearance = appearance
        }
    }

    /// 고른 테마. 바꾸면 화면이 곧바로 그 테마로 바뀐다.
    var theme: ThemeStyle {
        didSet {
            defaults.set(theme.rawValue, forKey: "theme")
            Theme.style = theme
            ThemeBars.apply(theme, font: font)
        }
    }

    /// 고른 글꼴. 테마와 따로 고르고, 바꾸면 화면이 곧바로 그 글꼴로 바뀐다.
    var font: ThemeFont {
        didSet {
            defaults.set(font.rawValue, forKey: "font")
            Theme.typeface = font
            ThemeBars.apply(theme, font: font)
        }
    }

    var colorScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    init() {
        defaults.register(defaults: ["stationAlerts": false, "alightStopsBefore": 3, "keepAwake": true, "liveActivity": true, "autoDeparture": true,
                                     "voiceInSilent": true])   // 이 설정이 없던 때에도 무음 모드에서 읽었으므로 켠 채로 시작한다
        voiceGuide = defaults.bool(forKey: "voiceGuide")
        voiceInSilent = defaults.bool(forKey: "voiceInSilent")
        routePreference = defaults.string(forKey: "routePreference").flatMap(RouteOption.Kind.init(rawValue:))
        autoDeparture = defaults.bool(forKey: "autoDeparture")
        liveActivity = defaults.bool(forKey: "liveActivity")
        keepAwake = defaults.bool(forKey: "keepAwake")
        appearance = defaults.string(forKey: "appearance") ?? "dark"   // 따로 고르지 않았다면 다크 모드
        let theme = defaults.string(forKey: "theme").flatMap(ThemeStyle.stored) ?? .standard
        self.theme = theme
        // 글꼴이 테마에 묶여 있던 때에 고른 테마라면 그 글꼴에서 시작한다. 뒤에 테마를 바꿔도 글꼴이 따라 바뀌지 않게 곧바로 적어 둔다.
        let font = defaults.string(forKey: "font").flatMap(ThemeFont.init(rawValue:)) ?? .formerly(of: theme)
        self.font = font
        defaults.set(font.rawValue, forKey: "font")
        defaults.removeObject(forKey: "demoMode")   // 예전 버전의 시연 모드 설정
        defaults.removeObject(forKey: "apiKey")   // 아주 예전 버전이 설정 파일에 평문으로 둔 키
        apiKey = Keychain.read("apiKey") ?? ""
        // 알림 설정의 뜻이 바뀌었다(몇 정거장 전에 한 번 → 그때부터 역마다). 예전에 골라 둔 값은 한 번만 지워서 새 기본값에서 시작한다.
        if !defaults.bool(forKey: "alertDefaultsReset") {
            defaults.removeObject(forKey: "stationAlerts")
            defaults.removeObject(forKey: "alightStopsBefore")
            defaults.set(true, forKey: "alertDefaultsReset")
        }
        stationAlerts = defaults.bool(forKey: "stationAlerts")
        alightStopsBefore = min(max(defaults.integer(forKey: "alightStopsBefore"), 1), 3)
        ThemeStore.shared.appearance = appearance
        Theme.style = theme
        Theme.typeface = font
    }

    /// 빌드할 때 `Config/Secrets.xcconfig`로 넣은 키. 넣지 않았거나 형식이 맞지 않으면 nil.
    static let builtInKey: String? = {
        let key = (Bundle.main.object(forInfoDictionaryKey: "SeoulAPIKey") as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !key.isEmpty && SeoulTrainService.isWellFormed(key: key) ? key : nil
    }()
    private var trimmedKey: String { apiKey.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// 개인 키를 넣어 두었는지
    var hasOwnKey: Bool { !trimmedKey.isEmpty }
    /// 넣은 키에 영문·숫자가 아닌 글자가 섞여 있는지
    var keyLooksWrong: Bool { hasOwnKey && !SeoulTrainService.isWellFormed(key: trimmedKey) }
    var usesBuiltInKey: Bool { !hasOwnKey && Self.builtInKey != nil }
    /// 쓸 키가 없어 공개 샘플 키로 받는 중인지 (노선당 5대 제한)
    var usesSampleKey: Bool { !hasOwnKey && Self.builtInKey == nil }
    /// 개인 키, 빌드에 넣은 키, 공개 샘플 키 순으로 쓴다.
    var effectiveKey: String { hasOwnKey ? trimmedKey : Self.builtInKey ?? SeoulTrainService.sampleKey }
}

/// 앱 안에서 그리는 알림 배너 한 장.
struct InAppBanner: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let body: String
}

@MainActor @Observable
final class AppModel {
    /// 화면에 붙어 있는 모델. Siri·단축어 동작이 안내를 시작할 때 찾는다.
    static weak var current: AppModel?

    let settings = AppSettings()
    let notifier = Notifier()
    private let liveActivity = LiveActivityController()
    private let location = LocationService()
    private var lastNearby: Date?
    private let speaker = Speaker()
    /// 출발역을 현재 위치로 잡았는지 (직접 고르면 거짓)
    var departureIsAuto = false
    private(set) var isLocating = false
    private var lastAutoDetect: Date?
    /// 즐겨찾기에 둔 경로들. 누르면 그 경로로 바로 안내를 시작한다.
    private(set) var favorites: [FavoriteRoute] = []
    private(set) var recents: [String]
    /// 지금까지 도착한 탑승의 합계. 내 경로 화면에 적는다.
    private(set) var rideLog = RideLog()
    private static let rideLogKey = "rideLog"
    /// 기록에 이미 더한 안내. 도착한 뒤에도 안내가 화면에 남아 여러 번 갱신되므로 한 번만 세려고 둔다.
    @ObservationIgnored private var loggedTrip: ObjectIdentifier?
    /// 지금 있는 곳에서 가까운 역들. 위치 접근을 허용한 경우에만 채워진다.
    private(set) var nearby: [String] = []
    var departure: String? { didSet { UserDefaults.standard.set(departure, forKey: "departure") } }
    /// 거쳐 갈 역. 이번 안내에만 쓰고, 안내가 끝나면 지운다.
    var via: String?
    var simpleNextTrip = false
    var trip: TripTracker?
    private(set) var tripHidden = false
    var showingTrip: Bool { trip != nil && !tripHidden }
    struct Replacement {
        let destination: String
        let autoPick: Bool
        let card: FavoriteRoute?
    }
    var replacement: Replacement?

    func showHome() {
        tripHidden = true
        via = nil
        notifier.onForeground = nil
    }

    func showTrip() {
        guard let trip else { return }
        replacement = nil
        simpleNextTrip = false
        via = trip.via
        tripHidden = false
        notifier.onForeground = { [weak self] title, body in self?.showBanner(title: title, body: body) }
    }

    func restartLive() -> Bool {
        guard let trip, settings.liveActivity, !trip.simple, trip.phase != .arrived else { return false }
        return liveActivity.restart(trip)
    }

    func syncLive(force: Bool = false) {
        if let trip { liveActivity.sync(trip, enabled: settings.liveActivity, force: force) }
    }

    /// 지금 안내의 출발·도착역으로 고를 수 있는 경로들. 하나뿐이면 고를 것이 없다.
    private(set) var routeOptions: [RouteOption] = []
    /// 지금 안내 중인 경로
    private(set) var routeKind: RouteOption.Kind = .fastest
    var alertMessage: String?
    /// 지금 화면 위에 떠 있는 알림 배너
    private(set) var banner: InAppBanner?
    /// 사용자가 알림을 꺼 두어 하차 알림이 울리지 않는 상태
    private(set) var notificationsDenied = false
    private(set) var notificationLabel = "확인 중"
    /// 처음 실행 안내에서 지금 보여 줄 단계. 안내를 마쳤으면 nil.
    private(set) var welcomeStep: WelcomeStep?
    var needsWelcome: Bool { welcomeStep != nil }
    private static let welcomedKey = "welcomed"
    /// 안내 도중에 앱이 꺼져도 이어서 보여 주려고 단계를 적어 둔다.
    private static let welcomeStepKey = "welcomeStep"
    /// 실시간 조회 한도를 넘었다는 답을 마지막으로 받은 때. 그 뒤로 조회에 성공하면 지운다.
    private(set) var quotaHitAt: Date? = UserDefaults.standard.object(forKey: AppModel.quotaKey) as? Date
    private static let quotaKey = "quotaHitAt"

    /// 오늘 한도를 넘어서 실시간 안내가 되지 않는 상태인지. 한도는 날마다 새로 주어지므로 날이 바뀌면 풀린 것으로 본다.
    var quotaExceededToday: Bool { quotaHitAt.map { Self.isSameSeoulDay($0, Date()) } ?? false }

    static func isSameSeoulDay(_ a: Date, _ b: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar.isDate(a, inSameDayAs: b)
    }

    /// 한도는 키마다 따로 세므로, 쓰는 키가 바뀌면 경고를 거둔다.
    func keyChanged() {
        quotaHitAt = nil
        UserDefaults.standard.removeObject(forKey: Self.quotaKey)
    }

    private func noteQuota(of tracker: TripTracker) {
        if tracker.quotaExceeded {
            if !quotaExceededToday {
                quotaHitAt = Date()
                UserDefaults.standard.set(quotaHitAt, forKey: Self.quotaKey)
            }
        } else if let hit = quotaHitAt, let updated = tracker.lastUpdated, updated > hit {
            quotaHitAt = nil
            UserDefaults.standard.removeObject(forKey: Self.quotaKey)
        }
    }

    init() {
        let defaults = UserDefaults.standard
        // 저장된 이름 가운데 지금 역 목록에 없는 것은 버린다.
        let known = Set(StationDirectory.all.map(\.name))
        recents = (defaults.stringArray(forKey: "recentStations") ?? []).filter(known.contains)
        departure = defaults.string(forKey: "departure").flatMap { known.contains($0) ? $0 : nil }
        if let data = defaults.data(forKey: Self.rideLogKey), let log = try? JSONDecoder().decode(RideLog.self, from: data) {
            rideLog = log
        }
        if let data = defaults.data(forKey: Self.favoritesKey) {
            // 이름이 생기기 전에 저장한 경로에도 이름을 붙여 둔다.
            favorites = FavoriteRoute.named(((try? JSONDecoder().decode([FavoriteRoute].self, from: data)) ?? [])
                .filter { known.contains($0.from) && known.contains($0.to) })
        } else if defaults.object(forKey: "commutes") != nil || defaults.object(forKey: "favoriteStations") != nil {
            // 예전에는 출근·퇴근 경로와 자주 가는 역을 따로 두었다. 한 번만 경로로 옮기고, 걸려 있던 알림도 새 이름으로 다시 건다.
            favorites = FavoriteRoute.migrated(commutes: defaults.data(forKey: "commutes"), stations: defaults.stringArray(forKey: "favoriteStations") ?? [],
                                               departure: departure, known: known)
            defaults.removeObject(forKey: "commutes")
            defaults.removeObject(forKey: "favoriteStations")
            favoritesChanged(askPermission: false)
        }
        notifier.onOpen = { [weak self] info in
            guard let self else { return }
            if self.trip != nil { return self.showTrip() }
            guard let id = info["favorite"], let route = self.favorites.first(where: { $0.id == id }) else { return }
            self.startFavorite(route)
        }
        welcomeStep = WelcomeStep.resume(finished: defaults.bool(forKey: Self.welcomedKey),
                                         saved: defaults.object(forKey: Self.welcomeStepKey) as? Int,
                                         canAskPermissions: location.isUndetermined)
        restoreTrip()
        liveActivity.endLeftovers(keeping: trip)
    }

    // MARK: - 처음 실행

    /// 처음 실행 안내의 권한 단계에서 '계속'을 눌렀을 때. 알림과 위치 권한을 차례로 묻고 다음 단계로 넘어간다.
    /// 거절해도 앱은 쓸 수 있으므로 답이 무엇이든 넘어간다.
    func askWelcomePermissions() async {
        await notifier.requestAuthorization()
        await refreshNotificationStatus()
        await location.requestAuthorization()
        advanceWelcome()
    }

    /// 다음 단계로 넘어간다. 마지막 단계였으면 안내를 마친다.
    func advanceWelcome() {
        guard let next = welcomeStep?.next else { return finishWelcome() }
        moveWelcome(to: next)
    }

    func backWelcome() {
        if let previous = welcomeStep?.previous { moveWelcome(to: previous) }
    }

    private func moveWelcome(to step: WelcomeStep) {
        UserDefaults.standard.set(step.rawValue, forKey: Self.welcomeStepKey)
        welcomeStep = step
    }

    private func finishWelcome() {
        UserDefaults.standard.set(true, forKey: Self.welcomedKey)
        UserDefaults.standard.removeObject(forKey: Self.welcomeStepKey)
        welcomeStep = nil
    }

    // MARK: - 안내 저장과 복원

    /// 안내 중에 앱이 꺼졌을 때 이어서 안내하려고 저장해 두는 것
    private struct SavedTrip: Codable {
        var from: String
        var to: String
        var via: String?
        var kind: String
        var cardID: String?
        /// 저장할 때의 경로. 역 목록이나 경로 계산이 바뀌어 달라졌으면 복원하지 않는다.
        var legs: [String]
        var savedAt: Date
        var state: TripTracker.Saved
    }

    private static let savedTripKey = "activeTrip"
    /// 이보다 오래된 안내는 이미 끝났다고 보고 버린다.
    static let restoreLimit: TimeInterval = 3 * 3600

    private static func signature(_ legs: [Leg]) -> [String] {
        legs.map { "\($0.line.id)|\($0.boardName)|\($0.destName)|\($0.increasing)" }
    }

    private func saveTrip(_ tracker: TripTracker) {
        guard tracker.phase != .arrived else {
            UserDefaults.standard.removeObject(forKey: Self.savedTripKey)
            logRide(tracker)
            return
        }
        let saved = SavedTrip(from: tracker.originName, to: tracker.destName, via: tracker.via, kind: routeKind.rawValue, cardID: tripCardID, legs: Self.signature(tracker.legs),
                              savedAt: Date(), state: tracker.saved)
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: Self.savedTripKey)
    }

    /// 도착한 안내를 탑승 기록에 한 번만 더한다. 중간에 그만둔 안내는 세지 않는다.
    private func logRide(_ tracker: TripTracker) {
        guard loggedTrip != ObjectIdentifier(tracker) else { return }
        loggedTrip = ObjectIdentifier(tracker)
        rideLog.add(legs: tracker.legs, now: Date())
        UserDefaults.standard.set(try? JSONEncoder().encode(rideLog), forKey: Self.rideLogKey)
    }

    private func restoreTrip() {
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: Self.savedTripKey) else { return }
        guard let saved = try? JSONDecoder().decode(SavedTrip.self, from: data),
              Date().timeIntervalSince(saved.savedAt) < Self.restoreLimit,
              let kind = RouteOption.Kind(rawValue: saved.kind) else {
            defaults.removeObject(forKey: Self.savedTripKey)
            return
        }
        let options = RoutePlanner.options(from: saved.from, to: saved.to, via: saved.via)
        guard let option = options.first(where: { $0.kind == kind }), Self.signature(option.legs) == saved.legs else {
            defaults.removeObject(forKey: Self.savedTripKey)
            return
        }
        via = saved.via
        tripCardID = saved.cardID
        routeOptions = options
        begin(option, restoring: saved.state)
    }

    private func showBanner(title: String, body: String) {
        let new = InAppBanner(title: title, body: body)
        banner = new
        Task {
            try? await Task.sleep(for: .seconds(4))
            if banner?.id == new.id { banner = nil }
        }
    }

    func dismissBanner() { banner = nil }

    // MARK: - 출발역 자동 인식

    /// 현재 위치에서 가장 가까운 역을 출발역으로 잡는다.
    /// 사용자가 누른 경우에만 권한을 묻고 실패를 알린다. 자동으로 돌 때는 조용히 넘어간다.
    func detectDeparture(userInitiated: Bool) async {
        guard trip == nil, !isLocating else { return }
        if !userInitiated {
            guard settings.autoDeparture, location.isAuthorized else { return }
            if let last = lastAutoDetect, Date().timeIntervalSince(last) < 120 { return }
            lastAutoDetect = Date()
        }
        isLocating = true
        defer { isLocating = false }
        switch await location.nearestStation(prompt: userInitiated) {
        case .success(let name):
            if departure != name { departure = name }
            departureIsAuto = true
        case .failure(let failure):
            if userInitiated { alertMessage = failure.message }
        }
    }

    // MARK: - 즐겨찾기 경로

    private static let favoritesKey = "favoriteRoutes"

    /// 즐겨찾기 경로에 나오는 역들. 역을 찾는 화면에서 먼저 보여 준다.
    var favoriteStations: [String] {
        var seen = Set<String>()
        return favorites.flatMap { [$0.to, $0.from] }.filter { seen.insert($0).inserted }
    }

    func favorite(from: String, to: String, via: String?) -> FavoriteRoute? {
        favorites.first { $0.matches(from: from, to: to, via: via) }
    }

    /// 새 경로를 넣거나, 같은 `id`의 경로를 고친다.
    func saveFavorite(_ route: FavoriteRoute) {
        if let i = favorites.firstIndex(where: { $0.id == route.id }) { favorites[i] = route } else { favorites.append(route) }
        favorites = FavoriteRoute.named(favorites)
        favoritesChanged(askPermission: route.alarm)
    }

    func chooseFavoriteRoute(_ route: FavoriteRoute, kind: RouteOption.Kind) {
        guard let index = favorites.firstIndex(where: { $0.id == route.id }) else { return }
        favorites[index].preferredKind = kind.rawValue
        // 경로 기준만 바뀌면 예약된 알림은 그대로 유지한다.
        persistFavorites()
    }

    func deleteFavorite(_ route: FavoriteRoute) {
        favorites.removeAll { $0.id == route.id }
        favoritesChanged(askPermission: false)
    }

    /// 즐겨찾기의 순서를 바꾼다. 홈의 승차권도 이 순서로 겹친다.
    func moveFavorite(_ route: FavoriteRoute, to index: Int) {
        let moved = FavoriteRoute.moved(favorites, id: route.id, to: index)
        guard moved != favorites else { return }
        favorites = moved
        favoritesChanged(askPermission: false)
    }

    /// 그 경로가 즐겨찾기에 있으면 빼고, 없으면 넣는다.
    func toggleFavorite(from: String, to: String, via: String?) {
        if let saved = favorite(from: from, to: to, via: via) {
            deleteFavorite(saved)
        } else if SubwayLine.transferKey(from) != SubwayLine.transferKey(to) {
            saveFavorite(FavoriteRoute(from: from, to: to, via: via))
        }
    }

    /// `autoPick`이면 출발역으로 먼저 들어올 열차를 스스로 고른다. 홈의 승차권에서 바로 떠날 때 쓴다.
    func startFavorite(_ route: FavoriteRoute, autoPick: Bool = false) {
        departure = route.from
        departureIsAuto = false
        via = route.via
        startTrip(to: route.to, autoPick: autoPick, card: route)
    }

    private func persistFavorites() {
        UserDefaults.standard.set(try? JSONEncoder().encode(favorites), forKey: Self.favoritesKey)
    }

    private func favoritesChanged(askPermission: Bool) {
        persistFavorites()
        // Siri가 이름으로 알아듣는 경로와 역 목록을 맞춘다.
        StationShortcuts.updateAppShortcutParameters()
        let current = favorites
        Task {
            if askPermission {
                await notifier.requestAuthorization()
                await refreshNotificationStatus()
            }
            await notifier.cancelAll(prefix: "commute-")   // 예전 이름으로 걸려 있던 알림
            await notifier.cancelAll(prefix: "favorite-")
            for route in current where route.alarm {
                for weekday in route.weekdays {
                    notifier.scheduleWeekly(
                        id: "favorite-\(route.id)-\(weekday)",
                        title: "출발할 시간입니다",
                        body: "\(route.title) · 눌러서 안내를 시작하세요.",
                        weekday: weekday, hour: route.hour, minute: route.minute,
                        info: ["favorite": route.id])
                }
            }
        }
    }

    func refreshNotificationStatus() async {
        let status = await notifier.authorizationStatus()
        notificationsDenied = status == .denied
        notificationLabel = switch status {
        case .notDetermined: "권한 설정 필요"
        case .denied: "꺼짐"
        case .authorized, .ephemeral: "켜짐"
        case .provisional: "조용히 전달"
        @unknown default: "확인 필요"
        }
    }

    func removeRecent(_ station: String) {
        recents.removeAll { $0 == station }
        UserDefaults.standard.set(recents, forKey: "recentStations")
    }

    var service: TrainService {
        SeoulTrainService(key: settings.effectiveKey)
    }

    /// 검색 화면에 먼저 보여 줄 가까운 역을 다시 찾는다. 권한을 묻지는 않는다.
    func refreshNearby() async {
        // 검색 칸을 여닫을 때마다 위치를 다시 잡지는 않는다.
        if let lastNearby, Date().timeIntervalSince(lastNearby) < 60 { return }
        lastNearby = Date()
        let found = await location.nearbyStations(count: 3).filter(StationDirectory.contains)
        if !found.isEmpty || nearby.isEmpty { nearby = found }
    }

    func clearRecents() {
        recents = []
        UserDefaults.standard.set(recents, forKey: "recentStations")
    }

    /// 안내를 시작하면 고르게 될 경로. 시작하기 전에 소요 시간과 환승 횟수를 보여 주는 데 쓴다.
    /// 역 사이 운행 시간으로만 셈하므로 조회 횟수를 쓰지 않는다. 경로가 없으면 nil.
    func previewRoute(to destination: String) -> RouteOption? {
        guard let departure else { return nil }
        // `startTrip`과 같이, 출발역이나 도착역과 같은 경유역은 없는 것으로 본다.
        let key = SubwayLine.transferKey
        let stop = via.flatMap { key($0) == key(departure) || key($0) == key(destination) ? nil : $0 }
        return RoutePlanner.preferred(among: RoutePlanner.options(from: departure, to: destination, via: stop),
                                      preference: settings.routePreference)
    }

    /// 즐겨찾기 경로로 떠나면 고르게 될 경로. 홈의 승차권과 목록에 소요 시간을 적는 데 쓴다.
    /// `previewRoute(to:)`처럼 조회 횟수를 쓰지 않는다. 찾은 경로는 `RoutePlanner`가 적어 두므로 홈을 다시 그릴 때마다 불러도 가볍다.
    func previewRoute(for route: FavoriteRoute) -> RouteOption? {
        RoutePlanner.preferred(among: RoutePlanner.options(from: route.from, to: route.to, via: route.via),
                               preference: route.preference(default: settings.routePreference))
    }

    /// 저장된 출발역에서 `destination`까지 경로를 찾아 안내를 시작한다.
    func startTrip(to destination: String, autoPick: Bool = false, card: FavoriteRoute? = nil, confirmed: Bool = false) {
        if tripHidden, let trip, trip.phase != .arrived, !confirmed {
            replacement = Replacement(destination: destination, autoPick: autoPick, card: card)
            return
        }
        replacement = nil
        guard let departure else {
            alertMessage = "출발역을 먼저 정해 주세요."
            return
        }
        // 경유역이 출발역이나 도착역과 같으면 거칠 것이 없다.
        let key = SubwayLine.transferKey
        if let stop = via, key(stop) == key(departure) || key(stop) == key(destination) { via = nil }
        let options = RoutePlanner.options(from: departure, to: destination, via: via)
        let preference = card.map { $0.preference(default: settings.routePreference) } ?? settings.routePreference
        guard let chosen = RoutePlanner.preferred(among: options, preference: preference) else {
            alertMessage = departure == destination
                ? "출발역과 도착역이 같습니다."
                : via.map { "\(departure)에서 \($0)을(를) 거쳐 \(destination)까지 가는 경로를 찾지 못했습니다." }
                    ?? "\(departure)에서 \(destination)까지 가는 경로를 찾지 못했습니다."
            return
        }
        autoPickTrip = autoPick
        tripCardID = card?.id
        routeOptions = options
        recents.removeAll { $0 == destination }
        recents.insert(destination, at: 0)
        recents = Array(recents.prefix(8))
        UserDefaults.standard.set(recents, forKey: "recentStations")
        // Siri가 이름으로 알아듣는 역 목록(최근에 간 역)을 맞춘다.
        StationShortcuts.updateAppShortcutParameters()

        Task {
            await notifier.requestAuthorization()
            await refreshNotificationStatus()
        }
        begin(chosen)
    }

    /// 안내 화면에서 다른 경로를 골랐을 때. 열차를 타기 전에만 부른다.
    func chooseRoute(_ kind: RouteOption.Kind) {
        guard kind != routeKind, let option = routeOptions.first(where: { $0.kind == kind }) else { return }
        if let tripCardID {
            if let saved = favorites.first(where: { $0.id == tripCardID }) {
                chooseFavoriteRoute(saved, kind: kind)
            }
        } else {
            settings.routePreference = kind
        }
        begin(option)
    }

    /// 지금 안내가 탈 열차를 스스로 고르며 시작했는지. 열차를 고르기 전에 다른 경로로 바꿔도 이어 가려고 적어 둔다.
    @ObservationIgnored private var autoPickTrip = false
    // 출발역과 도착역이 같은 카드가 여러 장일 수 있어 안내를 시작한 카드만 바꾼다.
    @ObservationIgnored private var tripCardID: String?

    private func begin(_ option: RouteOption, restoring state: TripTracker.Saved? = nil) {
        // 이미 열차를 골랐거나 직접 고르겠다고 선택을 푼 뒤에는 다시 스스로 고르지 않는다.
        let previous = tripHidden ? nil : trip
        if let previous, !previous.autoPick { autoPickTrip = false }
        let simple = state?.simple ?? previous?.simple ?? simpleNextTrip
        simpleNextTrip = false
        trip?.stop()
        liveActivity.end()
        routeKind = option.kind
        let tracker = TripTracker(legs: option.legs, via: via, service: service, settings: settings, notifier: notifier, simple: simple,
                                  autoPick: state == nil && autoPickTrip)
        trip = tracker
        showTrip()
        tracker.onUpdate = { [weak self, weak tracker] in
            guard let self, let tracker, self.trip === tracker else { return }
            self.liveActivity.sync(tracker, enabled: self.settings.liveActivity)
            self.saveTrip(tracker)
            self.noteQuota(of: tracker)
            self.syncAwake()
        }
        tracker.onImportant = { [weak self] text in
            guard let self, self.settings.voiceGuide else { return }
            self.speaker.speak(text, evenWhenSilent: self.settings.voiceInSilent)
        }
        if let state { tracker.restore(state) }
        tracker.start()
        syncAwake()
    }

    /// 화면을 잠가도 열차를 따라가며 알릴 수 있게, 안내 상태에 맞춰 앱을 깨워 두거나 놓아준다.
    /// 앱이 다시 화면에 떴을 때도 불러서, 전화 등으로 끊긴 재생을 잇는다.
    func syncAwake() {
        let awake = trip.map {
            Speaker.staysAwake(simple: $0.simple, phase: $0.phase, idle: $0.idleSeconds)
        } ?? false
        speaker.keepAwake(awake)
        speaker.resumeKeeping()
        location.keepActive(awake)
    }

    func endTrip() {
        trip?.stop()
        trip = nil
        replacement = nil
        tripHidden = false
        notifier.onForeground = nil
        via = nil
        UserDefaults.standard.removeObject(forKey: Self.savedTripKey)
        tripCardID = nil
        routeOptions = []
        banner = nil
        speaker.stop()
        speaker.keepAwake(false)
        location.keepActive(false)
        liveActivity.end()
    }
}
