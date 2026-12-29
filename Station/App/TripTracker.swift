import CryptoKit
import Foundation
import Observation
import OSLog

/// 소리 내어 읽을 안내. 기기 음성과 섞이지 않도록 읽을 문장을 모두 같은 목소리로 미리 만들어 싣는다(`Config/gen_voice.py`).
struct TripAnnouncement {
    enum Clip: String, CaseIterable {
        case soon_exit, soon_transfer, next_exit, next_transfer, now_exit, now_transfer
    }
    /// 알림 제목과 같은 뜻의 고정 문장
    let clip: Clip
    let title: String
    /// 제목 뒤에 이어 읽는 문장들. 문장 하나가 음성 파일 하나다.
    /// 문장보다 잘게 나누면 "강남역이에요"처럼 조사가 앞말에 붙어 소리 나는 자리에서 끊겨 들린다.
    let sentences: [String]

    var detail: String { sentences.joined(separator: " ") }

    /// 문장을 읽은 음성 파일의 이름(확장자 제외).
    /// 한글 파일 이름은 파일 시스템마다 자모를 풀어 쓰는 방식이 달라 두 플랫폼에서 같게 찾기 어려우므로 해시를 쓴다.
    static func clipName(for sentence: String) -> String {
        let digest = SHA256.hash(data: Data(sentence.precomposedStringWithCanonicalMapping.utf8))
        return "v" + digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// 역 이름에는 "역"을 붙여 읽는다. "서울역"처럼 이미 붙어 있으면 그대로 둔다.
    static func station(_ name: String) -> String { "\(name.hasSuffix("역") ? name : "\(name)역")이에요." }
    static func remaining(_ stops: Int) -> String? { [1: "한", 2: "두", 3: "세"][stops].map { "\($0) 정거장 남았어요." } }
    static func board(line: String, direction: String) -> String { "\(line) \(direction) 열차를 타 주세요." }
    static func fastTransfer(door: String) -> String { "빠른 환승은 \(FastTransfer.describe(door))이에요." }
}

/// 경로의 구간을 차례로 따라가며, 고른 열차의 위치로 진행 상황을 계산하고 알림을 보낸다.
@MainActor @Observable
final class TripTracker: Identifiable {
    private static let log = Logger(subsystem: "io.github.superrookiee.Station", category: "Tracking")
    enum Phase: Equatable {
        /// 탈 열차를 아직 고르지 않음
        case choosing
        /// 열차가 승차역까지 n정거장 남음
        case waiting(Int)
        /// 탑승 중, 현재 구간의 끝(환승역 또는 도착역)까지 n정거장 남음
        case riding(Int)
        case arrived
        case lost
    }

    /// 예상 시각에 울리도록 걸어 두는 알림: 내릴 역 몇 정거장 전
    static let fallbackID = "leg-end-fallback"
    /// 예상 시각에 울리도록 걸어 두는 알림: 내릴 역 도착
    static let arrivalID = "leg-end-arrival"

    let legs: [Leg]
    /// 거쳐 가도록 정한 역. 화면에 표시만 한다.
    let via: String?
    private(set) var legIndex = 0
    private(set) var trainNo: String?
    private(set) var train: Train?
    private(set) var candidates: [Candidate] = []
    private(set) var phase: Phase = .choosing
    private(set) var boarded = false
    private(set) var lastUpdated: Date?
    private(set) var lastFailure: Date?
    private(set) var errorMessage: String?
    /// 오늘 쓸 수 있는 실시간 조회 횟수를 모두 써서 열차 위치를 받지 못하고 있는지
    private(set) var quotaExceeded = false
    private(set) var isRefreshing = false
    /// 지금 구간의 노선에서 같은 방향으로 달리는 열차 전부. 노선 그림에 모두 그린다.
    private(set) var lineTrains: [Train] = []
    /// 사용자가 노선 그림에서 따로 보고 있는 다른 구간. 지금 구간을 보고 있으면 nil.
    private(set) var previewIndex: Int?
    /// 따로 보고 있는 구간의 노선에서 그 방향으로 달리는 열차들
    private(set) var previewTrains: [Train] = []
    /// 서버가 알려 준, 열차가 승차역에 들어올 시각. 남은 시간을 주는 노선에서만 채워진다.
    private(set) var arrivals: [String: Date] = [:]

    @ObservationIgnored private let service: TrainService
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let notifier: TripNotifying
    @ObservationIgnored private let sleepAlerts: SleepAlerts
    @ObservationIgnored private var task: Task<Void, Never>?
    /// 상태가 바뀔 수 있는 시점마다 불린다. 잠금 화면 현황을 맞추는 데 쓴다.
    @ObservationIgnored var onUpdate: (() -> Void)?
    /// 하차·환승처럼 놓치면 안 되는 알림의 문장. 음성 안내에 쓴다.
    @ObservationIgnored var onImportant: ((TripAnnouncement) -> Void)?
    @ObservationIgnored private var missCount = 0
    @ObservationIgnored private var lastAnnouncedStation: Int?
    @ObservationIgnored private var soonSent = false
    @ObservationIgnored private var endSent = false
    private(set) var simple: Bool
    private(set) var sleeping = false
    private(set) var recovering = false
    private(set) var transferReadyAt: Date?
    /// 승차역으로 먼저 들어올 열차를 스스로 고를지. 즐겨찾기 승차권으로 바로 떠날 때 켜고, 열차가 정해지면 꺼진다.
    /// 늘 타는 경로에서는 역에 서서 누르므로, 목록에서 한 번 더 고르게 하지 않는다.
    private(set) var autoPick: Bool
    private(set) var pickedAutomatically = false

    /// 예상 시각만 아는 경우에는 실제로 역에 접근한다고 단정하지 않는다.
    func approachMessage(before limit: Int) -> String? {
        guard !recovering, !simple, !quotaExceeded, errorMessage == nil,
              case .riding(let n) = phase, n > 0, n <= limit else { return nil }
        let timing = n == 1 ? "다음 역에서" : "\(n)정거장 뒤에"
        return timing + (isLastLeg ? " 내리세요" : " 환승하세요")
    }
    private var estimatedEnd: Date?
    /// 고른 열차가 보이는 동안 함께 보였던 열차 번호
    @ObservationIgnored private var knownTrainIDs: Set<String> = []
    @ObservationIgnored private var arrivalsAsked: Date?
    @ObservationIgnored private var arrivalsReceived: Date?
    /// 지금 구간의 노선이 남은 시간을 주지 않는다는 것을 알게 됐는지
    @ObservationIgnored private var arrivalsUnsupported = false
    /// 탈 열차를 고르지 않았거나 열차를 놓친 채로 있기 시작한 때. 오래 그대로면 확인 간격을 늘린다.
    @ObservationIgnored private var idleSince: Date?
    /// 잇달아 실패한 횟수
    @ObservationIgnored private var errorStreak = 0
    /// 다시 불러도 소용없는 오류(호출 한도 초과, 잘못된 인증키)가 났는지
    @ObservationIgnored private var blocked = false
    @ObservationIgnored private var quotaNotified = false
    /// 열차마다 지금 상태(어느 역에 진입·도착·출발)가 된 때. 다음 갱신이 올 때까지 화면의 열차를 조금씩 움직이는 데 쓴다.
    @ObservationIgnored private var sightings: [String: Sighting] = [:]
    /// 지금 구간 노선에서 마지막으로 받은 열차 전부 (양방향)
    @ObservationIgnored private var lastTrains: [Train] = []
    @ObservationIgnored private var previewFetched: Date?

    private struct Sighting {
        let station: Int
        let status: Train.Status
        let since: Date
    }

    /// 따로 보고 있는 구간의 열차를 다시 받는 간격(초). 호출 한도를 아끼려고 지금 구간보다 느슨하게 본다.
    static let previewSeconds = 30.0

    init(legs: [Leg], via: String? = nil, service: TrainService, settings: AppSettings, notifier: TripNotifying, simple: Bool = false,
         autoPick: Bool = false) {
        self.simple = simple
        self.autoPick = autoPick && !simple
        self.legs = legs
        self.via = via
        self.service = service
        self.settings = settings
        self.notifier = notifier
        sleepAlerts = SleepAlerts(notifier: notifier)
    }

    // MARK: - 저장과 복원

    /// 앱이 꺼졌다 켜져도 이어서 안내할 수 있게 저장해 두는 상태
    struct Saved: Codable, Equatable {
        var legIndex: Int
        var trainNo: String?
        var boarded: Bool
        var soonSent: Bool
        var endSent: Bool
        var lastAnnouncedStation: Int?
        /// 타기 전에는 열차가 승차역까지 남은 정거장, 탄 뒤에는 구간 끝까지 남은 정거장
        var stops: Int?
        var transferReadyAt: Date?
        var estimatedEnd: Date?
        var simple: Bool?
        var sleeping: Bool?
    }

    var saved: Saved {
        var stops: Int?
        switch phase {
        case .waiting(let n), .riding(let n): stops = n
        default: stops = nil
        }
        return Saved(legIndex: legIndex, trainNo: trainNo, boarded: boarded, soonSent: soonSent, endSent: endSent,
                     lastAnnouncedStation: lastAnnouncedStation, stops: stops, transferReadyAt: transferReadyAt,
                     estimatedEnd: estimatedEnd, simple: simple ? true : nil, sleeping: sleeping ? true : nil)
    }

    /// 저장해 둔 상태로 되돌린다. `start()` 전에 부른다. 열차 위치는 다음 갱신에서 다시 맞춰진다.
    func restore(_ saved: Saved) {
        guard legs.indices.contains(saved.legIndex) else { return }
        legIndex = saved.legIndex
        trainNo = saved.trainNo
        simple = saved.simple ?? false
        autoPick = false
        boarded = (saved.trainNo != nil || simple && saved.estimatedEnd != nil) && saved.boarded
        sleeping = boarded && saved.sleeping == true
        soonSent = saved.soonSent
        endSent = saved.endSent
        lastAnnouncedStation = saved.lastAnnouncedStation
        if saved.trainNo == nil && !boarded {
            phase = .choosing
            transferReadyAt = saved.transferReadyAt
        } else if boarded {
            estimatedEnd = saved.estimatedEnd
            recovering = !simple
            phase = .riding(min(saved.stops ?? leg.stops, leg.stops))
        } else {
            phase = .waiting(saved.stops ?? 0)
        }
    }

    var leg: Leg { legs[legIndex] }
    var isLastLeg: Bool { legIndex == legs.count - 1 }
    var originName: String { legs[0].boardName }
    var destName: String { legs[legs.count - 1].destName }

    /// 화면에 "이번 정거장"으로 적을 역. 열차를 고르기 전에는 승차역.
    /// 서버는 다음 역에 다가갈 때까지 "앞 역 출발"로만 알려 주므로, 타고 있는 열차가 역을 떠났으면 다음에 설 역을 가리킨다.
    /// (그대로 두면 역 사이를 달리는 내내 이미 지나온 역이 이번 정거장으로 남는다. 차내 안내도 떠나자마자 다음 역을 말한다.)
    var currentStation: Int {
        guard let train else { return leg.board }
        if boarded, train.status == .departed, let i = leg.path.firstIndex(of: train.stationIndex), i < leg.stops {
            return leg.path[i + 1]
        }
        return train.stationIndex
    }

    var currentStationName: String { leg.line.stations[currentStation] }

    /// `currentStation` 앞에 붙이는 말. 역에 들어서거나 서 있으면 "이번 정거장", 역을 떠나 달리는 중이면 "다음 정거장"이다.
    /// 아직 닿지 않은 역을 "이번"이라고 하면 벌써 그 역에 온 것으로 읽힌다.
    var betweenStops: Bool { train.map { $0.stationIndex != currentStation } == true }
    var currentStationLabel: String { betweenStops ? "다음 정거장" : "이번 정거장" }

    /// 현재 구간의 끝까지 남은 정거장 수
    var stopsToLegEnd: Int {
        if case .riding(let n) = phase { return n }
        return phase == .arrived ? 0 : leg.stops
    }

    var stopsToFinal: Int {
        phase == .arrived ? 0 : stopsToLegEnd + legs[(legIndex + 1)...].reduce(0) { $0 + $1.stops }
    }

    var secondsToLegEnd: TimeInterval {
        let line = leg.line
        switch phase {
        case .arrived:
            return 0
        case .riding(let n):
            if simple || recovering, let estimatedEnd { return max(0, estimatedEnd.timeIntervalSinceNow) }
            // 구간의 마지막 n칸
            return line.seconds(along: Array(leg.path.suffix(n + 1)), by: train)
        default:
            // 열차가 승차역까지 오는 시간 + 구간 전체. 탈 열차가 급행이면 급행 시각으로 잰다.
            let coming = phase == .choosing ? candidates.first?.train : train
            let wait = coming.map { arrival(of: $0) ?? line.seconds(from: $0.stationIndex, to: leg.board, increasing: leg.increasing, by: $0) } ?? 0
            if let ready = transferReadyAt {
                return max(0, ready.timeIntervalSinceNow) + line.seconds(along: leg.path)
            }
            return wait + line.seconds(along: leg.path, by: coming)
        }
    }

    var secondsToFinal: TimeInterval {
        guard phase != .arrived else { return 0 }
        let later = legs[(legIndex + 1)...]
        return secondsToLegEnd
            + RoutePlanner.seconds(for: Array(later))
            + (later.first.map { RoutePlanner.transferSeconds(from: leg, to: $0) } ?? 0)
    }

    /// 지금 구간에서 갈아타기 좋은 칸·문 ("3-2"). 마지막 구간이거나 자료가 없으면 nil.
    var fastTransferDoor: String? {
        isLastLeg ? nil : FastTransfer.door(from: leg, to: legs[legIndex + 1])
    }

    /// 고른 열차가 급행인데 내릴 역에 서는지 확신할 수 없는 경우
    var expressNeedsCheck: Bool {
        guard let train, train.isExpress else { return false }
        return !Express.stop(of: train, for: leg).isReliable
    }

    /// 전체 경로에서 지나온 비율 (0...1)
    var progress: Double {
        let total = legs.reduce(0) { $0 + $1.stops }
        return total == 0 ? 1 : Double(total - stopsToFinal) / Double(total)
    }

    /// 고른 열차의 위치 정보가 서버에 들어온 지 얼마나 됐는지(초). `delayLimit`을 넘으면 화면에 알린다.
    var dataAge: TimeInterval? {
        guard let received = train?.receivedAt, let updated = lastUpdated else { return nil }
        return max(0, updated.timeIntervalSince(received))
    }

    /// 위치 정보가 이보다 묵으면 지연으로 본다(초). 다음 역까지 먼 구간에서는 소식이 뜸한 것이 정상이라 구간마다 다르다.
    var delayLimit: TimeInterval { train.map { leg.line.silenceLimit(after: $0) } ?? SubwayLine.silenceMargin }

    /// 조회에 성공해도 서버가 이전 위치를 계속 돌려줄 수 있다.
    var positionDelayed: Bool { (dataAge ?? 0) >= delayLimit }

    /// 수동 새로고침을 받아도 되는지. 하루 호출 한도를 아끼려고 직전 갱신 뒤 잠시 막는다.
    var canRefreshManually: Bool {
        guard phase != .arrived, !isRefreshing else { return false }
        guard let lastUpdated else { return true }
        return Date().timeIntervalSince(lastUpdated) >= 5
    }

    /// 노선 그림에 그릴 역들. 아직 타지 않은 구간은 열차가 들어오는 쪽의 역을 앞에 덧붙인다.
    func strip(forLeg index: Int) -> [Int] {
        let leg = legs[index], line = leg.line
        if index < legIndex || (index == legIndex && boarded) { return leg.path }
        var want = 3
        if index == legIndex {
            if let train, let d = line.distance(from: train.stationIndex, to: leg.board, increasing: leg.increasing),
               !line.isLoop || d <= line.stations.count / 2 {
                want = d   // 고른 열차가 보이는 데까지
            } else if let second = candidates.prefix(2).last {
                want = second.stops   // 먼저 올 열차 두 대가 보이는 데까지
            }
        }
        return line.approach(to: leg.board, increasing: leg.increasing, count: min(max(want, 3), 10)).filter { !leg.path.contains($0) } + leg.path
    }

    var strip: [Int] { strip(forLeg: legIndex) }

    /// 노선 그림에서 가운데로 가져올 자리. 지금 구간은 고른 열차가 있는 역(없으면 타는 역), 다른 구간은 타는 역.
    func focusIndex(forLeg index: Int) -> Int {
        let strip = strip(forLeg: index)
        if index == legIndex, let train, let i = strip.firstIndex(of: train.stationIndex) { return i }
        return strip.firstIndex(of: legs[index].board) ?? 0
    }

    var focusIndex: Int { focusIndex(forLeg: legIndex) }

    /// 그 구간의 노선 그림에 올릴 열차들.
    func trains(onLeg index: Int) -> [Train] {
        let strip = strip(forLeg: index)
        let all = index == legIndex ? lineTrains : index == previewIndex ? previewTrains : []
        return all.filter { strip.contains($0.stationIndex) }
    }

    /// 노선 그림에서 열차가 있는 곳. 정수는 역(그림에서의 순서), 소수는 역과 역 사이다. 그림에 없으면 nil.
    /// 서버가 주는 것은 "어느 역에 진입·도착·출발"뿐이라, 그 사이는 지난 시간과 역 사이 운행 시간으로 어림한다.
    /// 열차 여러 대를 한꺼번에 놓을 때는 `strip`(그 구간의 `strip(forLeg:)`)을 넘겨, 열차마다 띠를 다시 만들지 않게 한다.
    func position(of train: Train, onLeg index: Int, in strip: [Int]? = nil, at now: Date = Date()) -> Double? {
        let strip = strip ?? self.strip(forLeg: index), line = legs[index].line
        guard let i = strip.firstIndex(of: train.stationIndex) else { return nil }
        var elapsed = sightings[Self.key(train, on: line)].map { now.timeIntervalSince($0.since) } ?? 0
        var status = train.status
        // "출발"을 알려 주지 않는 노선의 열차는 역에 선 지 오래면 떠난 것으로 그린다.
        if status == .arrived, elapsed > Train.platformSeconds {
            status = .departed
            elapsed -= Train.platformSeconds
        }
        let segment: Double
        switch status {
        case .arrived: segment = 0
        case .approaching: segment = i > 0 ? line.seconds(between: strip[i - 1], and: strip[i]) : 120
        case .departed: segment = i < strip.count - 1 ? line.seconds(between: strip[i], and: strip[i + 1]) : 120
        }
        return Double(i) + Self.offset(status: status, elapsed: elapsed, segment: segment)
    }

    /// 고른 열차의 위치.
    func trainPosition(at now: Date = Date()) -> Double? {
        train.flatMap { position(of: $0, onLeg: legIndex, at: now) }
    }

    /// 지금 구간에서 이 열차로 바꿔 탈 수 있는지. 내릴 역에 서지 않거나 이미 지나간 열차는 고를 수 없다.
    func canSelect(_ train: Train) -> Bool {
        let leg = leg
        guard train.increasing == leg.increasing, leg.line.trainReaches(train, dest: leg.dest),
              Express.stop(of: train, for: leg) != .passes else { return false }
        // 이미 구간 안을 달리는 열차: 내가 탄 열차를 잘못 골랐을 때 바로잡을 수 있게 한다.
        if let position = leg.path.firstIndex(of: train.stationIndex) { return position < leg.stops || train.status == .approaching }
        return candidates.contains { $0.id == train.id }
    }

    private static func key(_ train: Train, on line: SubwayLine) -> String { "\(line.id)|\(train.id)" }

    /// 열차의 상태가 바뀌었으면 그때를 적어 둔다. 앱이 처음 본 때가 아니라 서버가 그 소식을 받은 때를 적는다.
    /// (소식은 30초에서 몇 분까지 늦게 오므로, 본 때부터 세면 열차가 실제보다 뒤에 있는 것으로 어림하게 된다.)
    private func note(_ trains: [Train], on line: SubwayLine) {
        let now = Date()
        for train in trains {
            let key = Self.key(train, on: line)
            if let seen = sightings[key], seen.station == train.stationIndex, seen.status == train.status { continue }
            sightings[key] = Sighting(station: train.stationIndex, status: train.status, since: train.since(now))
        }
    }

    /// 노선 그림에서 다른 구간을 볼 때 부른다. 지금 구간으로 돌아오면 nil을 넘긴다.
    func preview(_ index: Int?) {
        let index = index.flatMap { legs.indices.contains($0) && $0 != legIndex ? $0 : nil }
        guard index != previewIndex else { return }
        previewIndex = index
        previewTrains = []
        previewFetched = nil
        guard index != nil else { return }
        Task { await refreshPreview() }
    }

    /// 그 열차가 승차역에 들어오기까지 남은 시간. 서버가 알려 준 값이 없거나 이미 탔으면 nil.
    func arrival(of train: Train, at date: Date = Date()) -> TimeInterval? {
        guard !boarded, let received = arrivalsReceived, date.timeIntervalSince(received) < Self.arrivalsLifetime,
              let due = arrivals[Arrivals.key(train.id)] else { return nil }
        return max(due.timeIntervalSince(date), 0)
    }

    /// 승차역 도착 정보를 다시 묻는 간격. 위치 조회와 하루 한도를 함께 쓰는 것으로 보고 드물게 묻는다.
    /// 받은 시각은 화면에서 스스로 줄어드므로, 곧 들어올 열차가 없으면 더 드물게 묻는다.
    static let arrivalsSeconds: TimeInterval = 30
    static let arrivalsRelaxedSeconds: TimeInterval = 60
    /// 이 시간 안에 들어올 열차가 있으면 자주 묻는다.
    static let arrivalsSoon: TimeInterval = 180
    /// 받은 도착 정보를 믿는 시간. 드물게 물을 때 한 번 실패해도 이어지도록 그 간격의 두 배보다 길게 둔다.
    static let arrivalsLifetime: TimeInterval = 150

    /// 도착 정보를 다시 묻기까지 기다릴 시간. `nearest`는 받아 둔 것 가운데 가장 먼저 들어올 열차까지 남은 시간이다.
    static func arrivalsInterval(nearest: TimeInterval?) -> TimeInterval {
        guard let nearest, nearest > arrivalsSoon else { return arrivalsSeconds }
        return arrivalsRelaxedSeconds
    }

    /// 타기 전에만, 승차역으로 오는 열차의 도착 예정 시각을 받는다. 남은 시간을 주지 않는 노선이면 한 번 묻고 그만둔다.
    func refreshArrivals() async {
        guard !simple else { return }
        let index = legIndex, leg = leg
        guard !boarded, !blocked, !arrivalsUnsupported, !candidates.isEmpty else { return }
        // 열차를 고르지 않고 오래 둔 화면에서는 묻지 않는다.
        if let idleSince, Date().timeIntervalSince(idleSince) > 5 * 60 { return }
        let now = Date()
        // 고른 열차가 있으면 그 열차, 없으면 먼저 올 열차를 기준으로 얼마나 급한지 본다.
        let watched = train.map { [$0] } ?? candidates.map(\.train)
        let nearest = watched.compactMap { arrival(of: $0, at: now) }.min()
        if let arrivalsAsked, now.timeIntervalSince(arrivalsAsked) < Self.arrivalsInterval(nearest: nearest) - 1 { return }
        arrivalsAsked = now
        let result: Arrivals
        do {
            result = try await service.arrivals(at: leg.boardName, on: leg.line)
        } catch TrainServiceError.quotaExceeded {
            // 이 구간에서는 더 묻지 않는다. 위치 조회도 막혔다면 다음 확인 때 경고가 뜬다.
            if !Task.isCancelled, index == legIndex { arrivalsUnsupported = true }
            return
        } catch {
            return
        }
        guard !Task.isCancelled, index == legIndex else { return }
        arrivalsUnsupported = result.unsupported
        arrivalsReceived = Date()
        arrivals = result.due
    }

    private func clearArrivals() {
        arrivals = [:]
        arrivalsAsked = nil
        arrivalsReceived = nil
        arrivalsUnsupported = false
    }

    /// 따로 보고 있는 구간의 열차를 받는다. 지금 구간과 같은 노선이면 이미 받은 것을 쓴다.
    func refreshPreview() async {
        guard !simple else { return }
        guard let index = previewIndex, legs.indices.contains(index), index != legIndex, !blocked else { return }
        let target = legs[index]
        if target.line.id == leg.line.id {
            previewTrains = lastTrains.filter { $0.increasing == target.increasing }
            return
        }
        if let previewFetched, Date().timeIntervalSince(previewFetched) < Self.previewSeconds { return }
        previewFetched = Date()
        guard let trains = try? await service.trains(on: target.line), previewIndex == index else { return }
        note(trains, on: target.line)
        previewTrains = trains.filter { $0.increasing == target.increasing }
    }

    /// 역을 기준으로 열차가 얼마나 앞(-)이나 뒤(+)에 있는지, 역 사이를 1로 본 값.
    /// 출발한 열차는 다음 역 쪽으로 절반까지만, 다가오는 열차는 역 바로 앞까지만 움직인다. 그 너머는 다음 갱신이 알려 준다.
    static func offset(status: Train.Status, elapsed: TimeInterval, segment: Double) -> Double {
        let moved = segment > 0 ? max(0, elapsed) / segment : 0
        switch status {
        case .arrived: return 0
        // 갱신 사이에만 진입은 감속하고 출발은 가속한다. 정차 여부는 실시간 정보에 맡긴다.
        case .approaching:
            let remaining = max(0, 1 - moved / 0.33)
            return -0.12 - 0.33 * remaining * remaining
        case .departed:
            let progress = min(1, moved / 0.4)
            return 0.1 + 0.4 * progress * progress
        }
    }

    /// 실시간 API를 다시 부르기까지 기다릴 시간(초).
    /// 탈 때와 내릴 때가 가까우면 10초마다 불러 화면이 실제 위치를 바로 따라가게 한다.
    /// 하루 호출 한도(키 하나에 1,000회)가 있으므로, 열차가 아직 멀거나 아무것도 고르지 않은 채 오래 켜 두었거나
    /// 불러도 소용없을 때는 간격을 띄운다. 그 사이 화면의 열차는 역 사이 운행 시간으로 어림해 움직인다.
    /// 타고 있는 동안의 간격은 `minimumFallbackDelay`보다 짧아야 한다 (예상 알림이 앱이 보는 동안 울리지 않도록).
    static func pollSeconds(phase: Phase, idle: TimeInterval, errors: Int, blocked: Bool, alightStopsBefore: Int, recovering: Bool = false) -> Double {
        if blocked { return 300 }
        // 탑승한 열차를 다시 찾는 동안에는 선택 대기보다 자주 확인하되 장기 장애 때는 호출을 줄인다.
        if recovering, case .riding = phase {
            if idle >= 30 * 60 { return 120 }
            return errors > 3 || idle >= 5 * 60 ? 30 : 15
        }
        if errors > 3 { return 60 }   // 터널에서 잠깐 끊긴 것일 수 있어 처음 몇 번은 바로 다시 해 본다.
        switch phase {
        case .choosing, .lost:
            return idle < 5 * 60 ? 15 : idle < 30 * 60 ? 60 : 120
        case .waiting(let stops):
            // 열차가 멀수록 느슨하게 본다. 승차역에 들어오는 순간은 놓치지 않게 가까우면 촘촘히 본다.
            return stops >= 10 ? 30 : stops >= 6 ? 20 : stops >= 3 ? 15 : 10
        case .riding(let stops):
            // 알림을 줄 역이 멀수록 느슨하게 본다.
            let ahead = stops - alightStopsBefore
            return ahead > 6 ? 20 : ahead > 2 ? 15 : 10
        case .arrived:
            return 300
        }
    }

    /// 열차를 고르지 않았거나 놓친 채로 지난 시간(초). 열차를 따라가는 중이면 0이다.
    var idleSeconds: TimeInterval { idleSince.map { Date().timeIntervalSince($0) } ?? 0 }

    private var nextPollSeconds: Double {
        Self.pollSeconds(phase: phase, idle: idleSeconds, errors: errorStreak, blocked: blocked,
                         alightStopsBefore: settings.alightStopsBefore, recovering: recovering)
    }

    /// 위치 확인을 (다시) 시작한다. 사용자가 열차를 고르거나 앱으로 돌아왔을 때도 불리므로, 오래 방치된 것으로 치던 시간을 지운다.
    func start() {
        task?.cancel()
        if simple {
            onUpdate?()
            return
        }
        idleSince = nil
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                if self.phase == .arrived { return }
                await self.refreshPreview()
                await self.refreshArrivals()
                if !Task.isCancelled { self.pickTransfer(now: Date()) }
                if self.phase == .choosing || self.phase == .lost || self.recovering {
                    if self.idleSince == nil { self.idleSince = Date() }
                } else {
                    self.idleSince = nil
                }
                try? await Task.sleep(for: .seconds(self.nextPollSeconds))
            }
        }
    }

    func stop() {
        cancelSleep()
        task?.cancel()
        task = nil
        notifier.cancel(id: Self.fallbackID)
        notifier.cancel(id: Self.arrivalID)
    }

    /// 탈 열차를 고르거나 다른 열차로 바꾼다.
    func selectTrain(_ id: String, alreadyOnBoard: Bool = false) {
        guard !simple, id != trainNo || alreadyOnBoard && !boarded else { return }
        resetLegState()
        trainNo = id
        boarded = alreadyOnBoard
        // 다음 갱신을 기다리지 않고, 이미 받아 둔 위치로 바로 상태를 맞춘다.
        if let picked = lineTrains.first(where: { $0.id == id }) { apply(picked) }
        onUpdate?()
        if phase != .arrived { start() }
    }

    /// 열차가 너무 붐빌 때 등, 다른 열차를 고르도록 선택을 푼다.
    func clearTrain() {
        resetLegState()
        phase = .choosing
        onUpdate?()
        start()
    }

    private func resetLegState() {
        cancelSleep()
        trainNo = nil
        pickedAutomatically = false
        train = nil
        boarded = false
        missCount = 0
        lastAnnouncedStation = nil
        soonSent = false
        endSent = false
        transferReadyAt = nil
        autoPick = false
        estimatedEnd = nil
        recovering = false
        knownTrainIDs = []
        notifier.cancel(id: Self.fallbackID)
        notifier.cancel(id: Self.arrivalID)
    }

    func refresh() async {
        guard !simple else { return }
        let index = legIndex, leg = leg
        isRefreshing = true
        defer {
            isRefreshing = false
            onUpdate?()
        }
        do {
            Self.log.info("열차 위치 조회 시작")
            let trains = try await service.trains(on: leg.line)
            guard !Task.isCancelled, index == legIndex else { return }
            errorMessage = nil
            errorStreak = 0
            blocked = false
            quotaExceeded = false
            lastUpdated = Date()
            lastFailure = nil
            Self.log.info("열차 위치 응답 수신")
            lastTrains = trains
            lineTrains = trains.filter { $0.increasing == leg.increasing }
            note(trains, on: leg.line)
            candidates = Self.candidates(in: trains, for: leg, now: Date())
            guard let trainNo else {
                phase = .choosing
                return
            }
            if let current = lineTrains.first(where: { $0.id == trainNo }) {
                knownTrainIDs.formUnion(trains.map(\.id))
                apply(current)
            } else {
                apply(successor(in: trains))
            }
            if recovering { Self.log.notice("응답에서 탑승 열차를 찾지 못함") }
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled, index == legIndex {
                Self.log.notice("열차 위치 조회 실패")
                lastFailure = Date()
                if boarded { recovering = true }
                errorMessage = error.localizedDescription
                errorStreak += 1
                if case let failure as TrainServiceError = error {
                    switch failure {
                    case .quotaExceeded: noteQuotaExceeded()
                    case .invalidKey: blocked = true
                    default: blocked = false
                    }
                }
            }
        }
    }

    /// 한도를 넘은 것을 처음 알았을 때 한 번만 알린다. 화면을 보고 있지 않아도 알 수 있게 알림도 보낸다.
    private func noteQuotaExceeded() {
        blocked = true
        quotaExceeded = true
        // 열차를 고르기 전이면 화면을 보고 있을 때이므로 화면의 경고로 충분하다. 알림은 한 안내에 한 번만 보낸다.
        guard !quotaNotified, trainNo != nil, phase != .arrived else { return }
        quotaNotified = true
        notifier.send(title: Self.quotaTitle,
                      body: boarded
                          ? "오늘은 열차 위치를 더 받을 수 없습니다. 알림은 예상 시각에 울리니 역 이름을 직접 확인해 주세요."
                          : "오늘은 열차 위치를 더 받을 수 없어 승차·하차 알림이 울리지 않습니다.")
    }

    static let quotaTitle = "실시간 조회 횟수를 모두 썼습니다"

    /// 승차역으로 오고 있어 지금 가도 탈 수 있는 열차들. 가까운 열차가 앞에 온다.
    static func candidates(in trains: [Train], for leg: Leg, now: Date) -> [Candidate] {
        // 시발역에서는 열차가 떠날 때까지 오래 서 있으므로, 선 지 오래됐다고 떠난 것으로 보지 않는다.
        let waitsAtBoard = !leg.line.isLoop && (leg.board == 0 || leg.board == leg.line.stations.count - 1)
        return candidates(in: trains, for: leg, left: { !waitsAtBoard && $0.hasLeftPlatform(at: now) })
    }

    private static func candidates(in trains: [Train], for leg: Leg, left: (Train) -> Bool) -> [Candidate] {
        trains.compactMap { train -> Candidate? in
            guard train.increasing == leg.increasing,
                  let d = leg.line.distance(from: train.stationIndex, to: leg.board, increasing: leg.increasing) else { return nil }
            if leg.line.isLoop && d > leg.line.stations.count / 2 { return nil }
            if d == 0 && (train.status == .departed || left(train)) { return nil }   // 이미 승차역을 떠난 열차
            if !leg.line.trainReaches(train, dest: leg.dest) { return nil }   // 다른 지선행이거나 중간 종착
            let express = Express.stop(of: train, for: leg)
            if express == .passes { return nil }   // 타는 역이나 내릴 역에 서지 않는 급행
            return Candidate(train: train, stops: d, express: express)
        }
        .sorted { $0.stops < $1.stops }
    }

    /// 순환 구간 입구(6호선 응암)에서는 열차 번호가 바뀐다. 입구 근처에서 사라진 열차를 이어받은 열차를 찾는다.
    /// 번호가 바뀐 열차는 이전에 본 적 없는 번호로, 순환 구간의 첫 두 역 안에 나타난다.
    private func successor(in trains: [Train]) -> Train? {
        guard awaitingRenumber, let turn = leg.line.turnIndex else { return nil }
        let next = trains.filter { $0.increasing == leg.increasing && !knownTrainIDs.contains($0.id) && $0.stationIndex > turn && $0.stationIndex <= turn + 2 }
            .min { $0.stationIndex < $1.stationIndex }
        if let next { trainNo = next.id }
        return next
    }

    private var awaitingRenumber: Bool {
        guard let turn = leg.line.turnIndex, let last = train else { return false }
        return (turn - 1...turn).contains(last.stationIndex) && leg.dest > turn
    }

    private func apply(_ current: Train?) {
        let leg = leg
        guard let current else {
            missCount += 1
            // 위치 누락만으로 도착을 확정하면 예약 알림이 지워지고 환승 구간까지 넘어간다.
            if boarded {
                recovering = true
            } else if missCount >= 3 {
                phase = .lost
            }
            return
        }
        recovering = false
        missCount = 0
        train = current

        guard let position = leg.path.firstIndex(of: current.stationIndex) else {
            if boarded {
                legFinished()   // 내릴 역을 지나쳤다.
            } else if let d = leg.line.distance(from: current.stationIndex, to: leg.board, increasing: leg.increasing),
                      !leg.line.isLoop || d <= leg.line.stations.count / 2 {
                phase = .waiting(d)
            } else {
                phase = .lost   // 승차역을 이미 지나간 열차
            }
            return
        }

        if position > 0 || current.status != .approaching { boarded = true }
        guard boarded else {
            phase = .waiting(0)
            return
        }

        let remaining = leg.stops - position
        phase = .riding(remaining)
        announce(current, remaining: remaining)
        if remaining == 0 && current.status != .approaching { legFinished() }
    }

    private var destination: String {
        leg.destName.hasSuffix("역") ? leg.destName : "\(leg.destName)역"
    }

    private func announceEnd() {
        let title = isLastLeg ? "이번 역에서 내리세요" : "이번 역에서 환승하세요"
        var sentences = [TripAnnouncement.station(leg.destName)]
        var transfer = ""
        if !isLastLeg {
            let next = legs[legIndex + 1]
            let board = TripAnnouncement.board(line: next.line.name, direction: next.line.label(increasing: next.increasing, from: next.board))
            sentences.append(board)
            transfer = " \(board)"
        }
        notifier.send(title: title, body: "\(destination)입니다.\(transfer)")
        onImportant?(.init(clip: isLastLeg ? .now_exit : .now_transfer, title: title, sentences: sentences))
    }

    /// 예약 알림을 지금부터 몇 초 뒤에 울릴지.
    /// `estimate`는 열차가 지금 상태(어느 역에 진입·도착·출발)가 된 때부터 걸릴 시간이고, `elapsed`는 그때부터 지난 시간이다.
    /// 갱신할 때마다 "지금부터"로 다시 걸면 예약이 계속 뒤로 밀리므로 지난 시간을 뺀다.
    /// 앱이 위치를 확인하는 동안에는 울리지 않도록, 확인 간격보다 긴 최솟값을 둔다. 갱신이 끊기면 그만큼 뒤에 울린다.
    static func fallbackDelay(estimate: TimeInterval, elapsed: TimeInterval) -> TimeInterval {
        max(estimate - max(elapsed, 0), minimumFallbackDelay)
    }

    static let minimumFallbackDelay: TimeInterval = 25

    private func announce(_ current: Train, remaining: Int) {
        let stationName = leg.line.stations[current.stationIndex]
        let target = isLastLeg ? destination : "환승역 \(leg.destName)"

        if remaining == 0 {
            cancelSleep()
            estimatedEnd = Date()
            if !endSent {
                endSent = true
                soonSent = true
                notifier.cancel(id: Self.fallbackID)
                notifier.cancel(id: Self.arrivalID)
                announceEnd()
            }
            return
        }

        if !soonSent && remaining <= settings.alightStopsBefore {
            soonSent = true
            lastAnnouncedStation = current.stationIndex
            notifier.cancel(id: Self.fallbackID)
            let title = isLastLeg ? "곧 내리실 역입니다" : "곧 환승역입니다"
            notifier.send(title: title, body: "\(target)까지 \(remaining)정거장 남았습니다. (현재 \(stationName))")
            // 역 이름과 남은 정거장을 한 문장에 넣으면 역마다 문장이 세 벌씩 필요해지므로 나눠 읽는다.
            let sentences = [TripAnnouncement.station(leg.destName), TripAnnouncement.remaining(remaining),
                             fastTransferDoor.map(TripAnnouncement.fastTransfer)].compactMap { $0 }
            onImportant?(.init(clip: isLastLeg ? .soon_exit : .soon_transfer, title: title, sentences: sentences))
        } else if remaining <= settings.alightStopsBefore, lastAnnouncedStation != current.stationIndex {
            // 알리기 시작한 뒤로는 역을 지날 때마다 남은 정거장을 센다. 수면 모드에서도 멈추지 않는다.
            lastAnnouncedStation = current.stationIndex
            let next = remaining == 1
            let title = next ? (isLastLeg ? "다음 역에서 내리세요" : "다음 역에서 환승하세요") : (isLastLeg ? "곧 내리실 역입니다" : "곧 환승역입니다")
            notifier.send(title: title, body: "\(target)까지 \(remaining)정거장 남았습니다. (현재 \(stationName))")
            // 소리 내어 읽는 것은 처음과 바로 앞 역, 내릴 역뿐이다. 역마다 읽으면 듣던 것을 자꾸 끊는다.
            if next {
                onImportant?(.init(clip: isLastLeg ? .next_exit : .next_transfer, title: title, sentences: [TripAnnouncement.station(leg.destName)]))
            }
        } else if !sleeping, settings.stationAlerts, current.status != .departed, lastAnnouncedStation != current.stationIndex {
            lastAnnouncedStation = current.stationIndex
            notifier.send(title: "이번 정거장: \(stationName)", body: "\(target)까지 \(remaining)정거장 남았습니다.")
        }

        // 앱이 잠들거나 꺼지면 위치 확인이 멈추므로, 예상 시각 기준 알림을 미리 걸어 두고 갱신할 때마다 다시 맞춘다.
        let line = leg.line
        let now = Date()
        let elapsed = sightings[Self.key(current, on: line)].map { now.timeIntervalSince($0.since) } ?? 0
        let rest = Array(leg.path.suffix(remaining + 1))

        let arrival = leg.arrivalSeconds(remaining: remaining, train: current)
        estimatedEnd = now.addingTimeInterval(arrival - max(0, elapsed))
        scheduleSleep(now: now)

        // 내릴 역의 몇 정거장 전: 실제 알림이 아직 나가지 않았을 때만.
        if !soonSent {
            notifier.send(id: Self.fallbackID,
                          title: isLastLeg ? "곧 내리실 역입니다 (예상)" : "곧 환승역입니다 (예상)",
                          body: "예상 시각 기준으로 \(target)에 가까워졌습니다. 앱을 열어 실제 위치를 확인하세요.",
                          after: Self.fallbackDelay(estimate: line.seconds(along: Array(rest.dropLast(settings.alightStopsBefore)), by: current),
                                                    elapsed: elapsed))
        }

        // 내릴 역 도착: 몇 정거장 전 알림이 울린 뒤에도 계속 걸어 둔다. 그 뒤에 화면을 잠가도 내릴 때를 놓치지 않게 한다.
        // 늦는 것보다 이른 것이 나으므로 마지막 역의 정차 시간만큼 당긴다.
        if !endSent {
            notifier.send(id: Self.arrivalID,
                          title: isLastLeg ? "내릴 역에 도착할 시각입니다 (예상)" : "환승역에 도착할 시각입니다 (예상)",
                          body: "예상 시각 기준으로 \(target)에 도착합니다. 역 이름을 확인하고 \(isLastLeg ? "내리세요" : "갈아타세요").",
                          after: Self.fallbackDelay(estimate: arrival, elapsed: elapsed))
        }
    }

    // 도착 정보가 없는 노선에서는 역간 운행 시간으로 승강장에 도착한 뒤 탈 수 있는 열차를 찾는다.
    private func wait(_ candidate: Candidate, now: Date) -> Double {
        let t = candidate.train
        if candidate.stops == 0 { return 0 }
        if let due = arrival(of: t, at: now) { return due }
        let elapsed = sightings[Self.key(t, on: leg.line)].map { max(0, now.timeIntervalSince($0.since)) } ?? 0
        let dwell = t.status == .departed ? SubwayLine.dwellSeconds : 0
        return max(0, leg.line.seconds(from: t.stationIndex, to: leg.board, increasing: leg.increasing, by: t) - elapsed - dwell)
    }

    private func earliest(now: Date, after: Double) -> Candidate? {
        candidates.filter { $0.id != trainNo && $0.express.isReliable && wait($0, now: now) >= after }
            .min { wait($0, now: now) < wait($1, now: now) }
    }

    /// 탈 열차를 스스로 고른다. 갈아탈 때는 걸어가는 시간 뒤에 올 열차를, 바로 떠날 때(`autoPick`)는 가장 먼저 올 열차를 고른다.
    /// 설 지 확신할 수 없는 급행은 건너뛴다. 마땅한 열차가 아직 없으면 다음 갱신에서 다시 본다.
    func pickTransfer(now: Date) {
        guard autoPick || transferReadyAt != nil, trainNo == nil, errorMessage == nil,
              let pick = earliest(now: now, after: max(0, transferReadyAt?.timeIntervalSince(now) ?? 0)) else { return }
        transferReadyAt = nil
        autoPick = false
        pickedAutomatically = true
        trainNo = pick.id
        apply(pick.train)
        onUpdate?()
    }

    func nextTrain(now: Date) -> Candidate? {
        guard let trainNo, errorMessage == nil, phase != .arrived,
              let updated = lastUpdated, now.timeIntervalSince(updated) < 45,
              !boarded || leg.path.prefix(2).contains(train?.stationIndex ?? -1) else { return nil }
        let current = candidates.first { $0.id == trainNo }
        return earliest(now: now, after: current.map { wait($0, now: now).nextUp } ?? 0)
    }

    func matches(station: Int, status: Train.Status, now: Date) -> [Train] {
        guard !simple, let updated = lastUpdated, now.timeIntervalSince(updated) < 45,
              leg.path.contains(station), errorMessage == nil else { return [] }
        return lineTrains.filter {
            $0.stationIndex == station && $0.status == status && canSelect($0)
                && Express.stop(of: $0, for: leg).isReliable
                && ($0.receivedAt.map { now.timeIntervalSince($0) <= 120 } ?? true)
        }
    }

    // 간편 알림에서는 사용자가 확인한 역에서만 시계를 다시 맞춘다. 앱 복귀로 예약이 밀리지 않게 한다.
    func depart(at position: Int, now: Date) {
        guard simple, phase != .arrived, (0..<leg.stops).contains(position) else { return }
        let keepSleep = sleeping
        resetLegState()
        boarded = true
        phase = .riding(leg.stops - position)
        let rest = Array(leg.path.dropFirst(position))
        let seconds = max(1, leg.arrivalSeconds(remaining: stopsToLegEnd))
        estimatedEnd = now.addingTimeInterval(seconds)
        let before = leg.line.seconds(along: Array(rest.dropLast(settings.alightStopsBefore)))
        if before > 0 && before < seconds {
            notifier.send(id: Self.fallbackID, title: "곧 \(leg.destName)역입니다 (예상)",
                          body: "열차 안에서 역 이름을 확인해 주세요.", after: before)
        }
        notifier.send(id: Self.arrivalID, title: isLastLeg ? "하차 시각입니다 (예상)" : "환승 시각입니다 (예상)",
                      body: "\(leg.destName)역인지 확인해 주세요.", after: seconds)
        sleeping = keepSleep
        scheduleSleep(now: now)
        onUpdate?()
    }

    func timeLeft(now: Date) -> Int {
        max(0, Int(ceil(estimatedEnd?.timeIntervalSince(now) ?? 0)))
    }

    // 간편 알림은 마지막으로 출발을 확인한 역보다 앞쪽으로 돌아가지 않는다.
    func displayStops(now: Date) -> Int {
        guard simple, boarded, stopsToLegEnd > 0 else { return stopsToLegEnd }
        let left = Double(timeLeft(now: now))
        guard left > 0 else { return 0 }
        var duration = -SubwayLine.dwellSeconds
        for n in 1...stopsToLegEnd {
            let i = leg.stops - n
            duration += leg.line.seconds(between: leg.path[i], and: leg.path[i + 1])
            if duration >= left { return n }
        }
        return stopsToLegEnd
    }

    func setSleeping(_ enabled: Bool, now: Date) {
        guard boarded, phase != .arrived else { return }
        cancelSleep()
        if enabled && canStartSleep(now: now) {
            sleeping = true
            scheduleSleep(now: now)
        }
        onUpdate?()
    }

    func canStartSleep(now: Date) -> Bool {
        boarded && phase != .arrived && timeLeft(now: now) > SleepAlerts.lastWarning
    }

    private func cancelSleep() {
        sleeping = false
        sleepAlerts.cancel()
    }

    private func scheduleSleep(now: Date) {
        guard sleeping, let estimatedEnd else { return }
        sleepAlerts.update(leg: leg, train: train, remaining: stopsToLegEnd, normalWarning: settings.alightStopsBefore,
                           isLastLeg: isLastLeg, end: estimatedEnd, now: now)
    }

    func confirmArrival() {
        guard (recovering || simple), boarded, phase != .arrived else { return }
        task?.cancel()
        recovering = false
        endSent = true
        legFinished()
        onUpdate?()
    }

    private func legFinished() {
        cancelSleep()
        notifier.cancel(id: Self.fallbackID)
        notifier.cancel(id: Self.arrivalID)
        if !endSent {
            announceEnd()
        }

        if isLastLeg {
            endSent = true
            phase = .arrived
            task?.cancel()
            return
        }

        // 다음 구간으로 넘어가 갈아탈 열차를 찾는다.
        legIndex += 1
        resetLegState()
        clearArrivals()
        candidates = []
        lineTrains = []
        lastTrains = []
        previewIndex = nil
        previewTrains = []
        // 경로 비용 7분에는 대기도 포함되어 있어 걷는 시간은 기본 3분으로 잡는다.
        transferReadyAt = simple ? nil : Date().addingTimeInterval(180 + Double(legs[legIndex - 1].line.extraTransferSeconds + leg.line.extraTransferSeconds))
        phase = .choosing
        start()
    }
}

// MARK: - 화면과 잠금 화면에 함께 쓰는 문구

extension TripTracker {
    var headline: String {
        if simple && phase != .arrived {
            return boarded ? "\(leg.destName)역 도착 예상" : "\(leg.boardName) → \(leg.destName) · \(leg.stops)정거장"
        }
        if recovering { return "열차 위치를 다시 확인하고 있어요" }
        return switch phase {
        case .choosing: "\(leg.boardName)역에서 탑승할 열차를 골라 주세요"
        case .waiting(0): "열차가 들어오고 있어요"
        case .waiting(let n): "열차가 \(n)정거장 전에 있어요"
        case .riding(0): isLastLeg ? "이번 역에서 내리세요" : "이번 역에서 환승하세요"
        case .riding: "\(currentStationLabel)은 \(currentStationName)"
        case .arrived: "\(destName)역 도착"
        case .lost: "열차를 찾을 수 없어요"
        }
    }

    var subheadline: String {
        if simple && phase != .arrived {
            return "간편 알림 · \(leg.line.name) \(leg.line.label(increasing: leg.increasing, from: leg.board)) · 일반열차 기준"
        }
        if recovering { return "\(leg.destName)역 도착 시각은 예상입니다. 열차 안에서 역 이름을 확인해 주세요." }
        if transferReadyAt != nil { return "환승 시간을 고려해 열차를 찾고 있어요. 직접 고를 수도 있어요." }
        if autoPick { return "먼저 올 열차를 찾고 있어요. 직접 고를 수도 있어요." }
        switch phase {
        case .arrived:
            return "안내를 마쳤습니다. 좋은 하루 보내세요."
        case .lost:
            return "이미 지나갔거나 운행 정보가 끊겼습니다. 아래에서 다른 열차를 골라 주세요."
        case .riding(0):
            if !isLastLeg, legIndex + 1 < legs.count {
                let next = legs[legIndex + 1]
                return "\(next.line.name) \(next.line.label(increasing: next.increasing, from: next.board)) 열차로 갈아타세요."
            }
            return "\(destName)역입니다."
        default:
            // 역 이름이 길어도 한 줄에 들어가게 짧게 적는다. 어디서 갈아타는지는 아래의 노선 그림이 보여 준다.
            let final = "\(destName)까지 \(stopsToFinal)정거장"
            return isLastLeg ? final : "\(final) · 환승 \(legs.count - 1 - legIndex)회"
        }
    }
}
