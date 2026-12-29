import ActivityKit
import AVFoundation
import UserNotifications
import XCTest
@testable import Station

/// 안내 중 알림을 언제 보내고, 예상 시각 알림을 언제 걸고 지우는지.
@MainActor
final class TripAlertTests: XCTestCase {
    func testBundledAnnouncementsCanBeDecoded() throws {
        for clip in TripAnnouncement.Clip.allCases {
            let url = try XCTUnwrap(Bundle.main.url(forResource: clip.rawValue, withExtension: "mp3"), clip.rawValue)
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertGreaterThan(player.duration, 0, clip.rawValue)
        }
    }

    /// 안드로이드의 `clipNameMatchesTheGeneratedFiles`와 같은 값이어야 두 앱이 같은 파일을 찾는다.
    func testClipNameMatchesTheGeneratedFiles() {
        XCTAssertEqual(TripAnnouncement.clipName(for: "강남역이에요."), "v02e9f1ac1dd751fd")
        // 자모를 풀어 쓴 글도 같은 파일을 가리킨다.
        XCTAssertEqual(TripAnnouncement.clipName(for: "강남역이에요.".decomposedStringWithCanonicalMapping), "v02e9f1ac1dd751fd")
    }

    /// 노선 자료가 바뀌어 새 역이나 방면이 생기면 `Config/gen_voice.py`로 음성을 더 만들어야 한다.
    /// 빠진 문장은 기기 음성이 읽어서, 안내 중에 목소리가 바뀐다.
    func testEverySpokenSentenceHasAClip() throws {
        var sentences = Set((1...3).compactMap(TripAnnouncement.remaining))
        for line in SubwayLine.all {
            for (index, station) in line.stations.enumerated() {
                sentences.insert(TripAnnouncement.station(station))
                for increasing in [true, false] {
                    sentences.insert(TripAnnouncement.board(line: line.name, direction: line.label(increasing: increasing, from: index)))
                }
            }
        }
        for row in FastTransferData.rows { sentences.insert(TripAnnouncement.fastTransfer(door: row.5)) }

        let missing = sentences.filter { Bundle.main.url(forResource: TripAnnouncement.clipName(for: $0), withExtension: "mp3") == nil }
        XCTAssertEqual(missing.sorted(), [])
        // 숫자를 읽을 음성은 세 정거장까지만 있다.
        XCTAssertNil(TripAnnouncement.remaining(4))
    }

    /// 보낸 알림을 기록만 한다.
    final class RecordingNotifier: TripNotifying {
        /// 바로 보낸 알림의 제목
        var sent: [String] = []
        var bodies: [String] = []
        /// 예약해 둔 알림: 식별자 → 몇 초 뒤
        var pending: [String: TimeInterval] = [:]

        func send(id: String, title: String, body: String, after: TimeInterval?) {
            if let after {
                pending[id] = after
            } else {
                sent.append(title)
                bodies.append(body)
            }
        }

        func cancel(id: String) { pending[id] = nil }
    }

    /// 테스트가 정해 준 열차만 돌려준다.
    final class ScriptedService: TrainService {
        var trains: [Train] = []
        /// 정해 두면 열차 대신 이 오류를 낸다.
        var failure: Error?
        var due: [String: Date] = [:]
        var calls = 0
        func arrivals(at station: String, on line: SubwayLine) async throws -> Arrivals {
            calls += 1
            return Arrivals(due: due, unsupported: due.isEmpty)
        }

        func trains(on line: SubwayLine) async throws -> [Train] {
            calls += 1
            if let failure { throw failure }
            return trains
        }
    }

    private let notifier = RecordingNotifier()
    private let service = ScriptedService()
    private let settings = AppSettings()
    private var savedStops = 1, savedStationAlerts = true

    override func setUp() async throws {
        savedStops = settings.alightStopsBefore
        savedStationAlerts = settings.stationAlerts
        settings.alightStopsBefore = 1
        settings.stationAlerts = false
    }

    override func tearDown() async throws {
        settings.alightStopsBefore = savedStops
        settings.stationAlerts = savedStationAlerts
    }

    /// 열차를 이미 타고 있는 상태의 안내
    private func riding(from: String, to: String, via: String? = nil) throws -> TripTracker {
        let option = try XCTUnwrap(RoutePlanner.options(from: from, to: to, via: via).first)
        let tracker = TripTracker(legs: option.legs, via: via, service: service, settings: settings, notifier: notifier)
        tracker.restore(TripTracker.Saved(legIndex: 0, trainNo: "T1", boarded: true, soonSent: false, endSent: false,
                                          lastAnnouncedStation: nil, stops: nil))
        return tracker
    }

    /// 타고 있는 열차를 구간 끝에서 `remaining`정거장 앞에 놓고 위치를 한 번 확인한다.
    private func move(_ tracker: TripTracker, remaining: Int, status: Train.Status = .departed) async {
        let leg = tracker.leg
        service.trains = [Train(id: "T1", stationIndex: leg.path[leg.stops - remaining], status: status, increasing: leg.increasing,
                                terminus: leg.line.stations[leg.increasing ? leg.line.stations.count - 1 : 0],
                                isExpress: false, isLast: false, receivedAt: Date())]
        await tracker.refresh()
    }

    func testHomeKeepsTrainAndPendingAlertsUntilReplacementIsConfirmed() async throws {
        let center = UNUserNotificationCenter.current()
        let delegate = center.delegate
        defer { center.delegate = delegate }
        let model = AppModel()
        let tracker = try riding(from: "서현", to: "선릉", via: "수서")
        defer { tracker.stop() }
        model.trip = tracker
        model.showTrip()
        await move(tracker, remaining: 4)
        model.showHome()
        XCTAssertFalse(model.showingTrip)
        XCTAssertNil(model.via)
        model.startTrip(to: "강남")
        XCTAssertEqual(model.replacement?.destination, "강남")
        XCTAssertTrue(model.trip === tracker)
        XCTAssertNotNil(notifier.pending[TripTracker.arrivalID])
        await move(tracker, remaining: 3)
        model.showTrip()
        XCTAssertTrue(model.showingTrip)
        XCTAssertEqual(model.via, "수서")
        XCTAssertEqual(model.trip?.trainNo, "T1")
        XCTAssertEqual(model.trip?.phase, .riding(3))
        XCTAssertEqual(service.calls, 2)
    }

    #if targetEnvironment(simulator)
    func testSimulatorActivityDelivery() async throws {
        try XCTSkipUnless(ActivityAuthorizationInfo().areActivitiesEnabled, "시뮬레이터에서 실시간 현황이 비활성화되어 있습니다.")
        let tracker = try riding(from: "선릉", to: "수서")
        let controller = LiveActivityController()
        defer {
            controller.end()
            tracker.stop()
        }
        await move(tracker, remaining: 3, status: .arrived)
        XCTAssertTrue(tracker.activityState.title.contains("구룡"))
        let old = Set(Activity<TripActivityAttributes>.activities.map(\.id))
        controller.sync(tracker, enabled: true)
        let activity = try XCTUnwrap(Activity<TripActivityAttributes>.activities.first { !old.contains($0.id) })
        XCTAssertTrue(activity.content.state.title.contains("구룡"))
        await move(tracker, remaining: 0, status: .approaching)
        controller.sync(tracker, enabled: true)
        for _ in 0..<30 {
            if activity.content.state.stopsLeft == 0 { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(activity.content.state.stopsLeft, 0)
        XCTAssertEqual(activity.content.state.title, tracker.activityState.title)
        XCTAssertTrue(controller.restart(tracker))
    }
    #endif

    func testLockScreenSeparatesMissingTrainFromFailureAndRecovers() async throws {
        let tracker = try riding(from: "선릉", to: "수서")
        defer { tracker.stop() }
        await move(tracker, remaining: 3)
        service.trains = []
        await tracker.refresh()
        XCTAssertEqual(tracker.activityState.title, "열차를 찾는 중")
        XCTAssertNil(tracker.activityState.checkedAt)
        XCTAssertEqual(tracker.activityExpiration, tracker.lastUpdated?.addingTimeInterval(LiveActivityController.validFor))
        service.failure = TrainServiceError.timeout
        await tracker.refresh()
        XCTAssertEqual(tracker.activityState.title, "위치 조회 실패")
        XCTAssertEqual(tracker.activityExpiration, tracker.lastFailure?.addingTimeInterval(LiveActivityController.validFor))
        // 앱이 멈춰도 내릴 역은 큰 글씨로 남고, 실시간이 아니라는 것은 작은 글씨로 알린다.
        let stale = tracker.activityState.displayed(isStale: true)
        XCTAssertEqual(stale.title, "\(tracker.activityState.target)에서 하차")
        XCTAssertEqual(stale.detail, TripActivityAttributes.ContentState.staleNote)
        XCTAssertEqual(stale.stage, .lost)
        service.failure = nil
        await move(tracker, remaining: 2)
        XCTAssertEqual(tracker.activityState.stage, .riding)
        XCTAssertEqual(tracker.activityState.stopsLeft, 2)
        XCTAssertNotNil(tracker.activityState.checkedAt)
    }

    func testQuietStretchBetweenStationsIsNotDelay() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 6)
        let train = try XCTUnwrap(tracker.train), received = try XCTUnwrap(train.receivedAt)
        let next = train.stationIndex + (train.increasing ? 1 : -1)
        // 다음 역까지 가는 동안은 소식이 없어도 정상이므로 그 시간만큼 더 기다린다.
        XCTAssertEqual(tracker.delayLimit, SubwayLine.silenceMargin + tracker.leg.line.seconds(between: train.stationIndex, and: next))
        XCTAssertGreaterThan(tracker.delayLimit, SubwayLine.silenceMargin)
        XCTAssertFalse(tracker.positionDelayed)
        // 앱이 멈춘 것과 서버 소식이 늦은 것은 잠금 화면에서 다른 문구로 보인다.
        XCTAssertEqual(tracker.activityState.displayed(isStale: false, serverLate: true).title, "열차 소식 지연")
        XCTAssertEqual(tracker.activityState.displayed(isStale: true, serverLate: true).detail, TripActivityAttributes.ContentState.staleNote)
        // 잠금 화면도 그 시한 전에는 지연으로 바뀌지 않는다.
        let expiry = try XCTUnwrap(tracker.activityExpiration)
        XCTAssertEqual(expiry, min(try XCTUnwrap(tracker.lastUpdated).addingTimeInterval(LiveActivityController.validFor), received.addingTimeInterval(tracker.delayLimit)))
        // 선로 끝에 선 열차처럼 다음 역이 없으면 기본 여유만 둔다.
        let line = tracker.leg.line
        let end = Train(id: "E", stationIndex: line.stations.count - 1, status: .arrived, increasing: true, terminus: "",
                        isExpress: false, isLast: false, receivedAt: nil)
        if !line.isLoop { XCTAssertEqual(line.silenceLimit(after: end), SubwayLine.silenceMargin) }
    }

    func testLockScreenFollowsStationAndRenewsOnlyWithFreshData() async throws {
        let legs = try XCTUnwrap(RoutePlanner.plan(from: "선릉", to: "수원시청", transferPenalty: 1_000_000))
        let tracker = TripTracker(legs: legs, via: nil, service: service, settings: settings, notifier: notifier)
        tracker.restore(TripTracker.Saved(legIndex: 0, trainNo: "T1", boarded: true, soonSent: false, endSent: false,
                                          lastAnnouncedStation: nil, stops: nil))
        guard tracker.leg.stops == 28 else { return XCTFail("수인분당선 직통 경로가 필요합니다.") }
        defer { tracker.stop() }
        let expiry = Fixture.date("2026-12-28 17:47")
        await move(tracker, remaining: 27, status: .arrived)
        let previous = ActivityContent(state: tracker.activityState, staleDate: expiry)
        XCTAssertTrue(previous.state.title.contains("한티"))
        await move(tracker, remaining: 26, status: .arrived)
        let current = ActivityContent(state: tracker.activityState, staleDate: expiry)
        XCTAssertTrue(current.state.title.contains("도곡"))
        XCTAssertEqual(current.state.checkedAt, tracker.lastUpdated)
        var refreshed = current.state
        refreshed.checkedAt = try XCTUnwrap(refreshed.checkedAt).addingTimeInterval(10)
        // 확인 시각만 바뀐 것으로는 보내지 않는다. 뒤에서 자주 보내면 시스템이 갱신을 버린다.
        XCTAssertFalse(LiveActivityController.needsUpdate(from: current, to: ActivityContent(state: refreshed, staleDate: expiry)))
        let soon = ActivityContent(state: refreshed, staleDate: expiry.addingTimeInterval(LiveActivityController.renewAfter - 1))
        XCTAssertFalse(LiveActivityController.needsUpdate(from: current, to: soon))
        XCTAssertEqual(current.state.stopsLeft, 26)
        XCTAssertTrue(LiveActivityController.needsUpdate(from: previous, to: current))
        XCTAssertFalse(LiveActivityController.needsUpdate(from: current, to: current))
        let expired = current.state.displayed(isStale: true)
        XCTAssertEqual(expired.stage, .lost)
        XCTAssertFalse(expired.title.contains("도곡"))
        await move(tracker, remaining: 25, status: .arrived)
        let guryong = tracker.activityState
        XCTAssertTrue(guryong.title.contains("구룡"))
        await move(tracker, remaining: 22, status: .arrived)
        XCTAssertTrue(tracker.activityState.title.contains("수서"))
        XCTAssertEqual(tracker.activityState.stopsLeft, 22)
        XCTAssertFalse(guryong.displayed(isStale: true).title.contains("구룡"))
        let renewed = ActivityContent(state: current.state, staleDate: expiry.addingTimeInterval(LiveActivityController.renewAfter))
        XCTAssertTrue(LiveActivityController.needsUpdate(from: current, to: renewed))
    }

    func testSchedulesBothEstimatedAlertsWhileFarAway() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 6)

        XCTAssertEqual(tracker.phase, .riding(6))
        XCTAssertTrue(notifier.sent.isEmpty, "아직 알릴 것이 없다")
        let soon = try XCTUnwrap(notifier.pending[TripTracker.fallbackID])
        let arrival = try XCTUnwrap(notifier.pending[TripTracker.arrivalID])
        XCTAssertGreaterThan(arrival, soon, "도착 알림은 한 정거장 전 알림보다 나중이다")
        XCTAssertGreaterThan(soon, 5 * 60, "여섯 정거장 앞이면 몇 분은 남았다")
    }

    func testThisStopIsTheNextStationOnceTheTrainLeaves() async throws {
        let tracker = try riding(from: "삼성", to: "강남")
        defer { tracker.stop() }
        await move(tracker, remaining: 3, status: .arrived)
        XCTAssertEqual(tracker.currentStationName, "삼성")
        // 삼성을 떠나면 선릉에 다가가기 전이라도 선릉을 가리키되, 아직 닿지 않았으므로 "다음 정거장"이라고 한다.
        await move(tracker, remaining: 3, status: .departed)
        XCTAssertEqual(tracker.currentStationName, "선릉")
        XCTAssertEqual(tracker.headline, "다음 정거장은 선릉")
        XCTAssertNil(tracker.approachMessage(before: 2))
        XCTAssertEqual(tracker.phase, .riding(3), "남은 정거장 수는 그대로다")
        await move(tracker, remaining: 2, status: .approaching)
        XCTAssertEqual(tracker.headline, "이번 정거장은 선릉")
        XCTAssertEqual(tracker.approachMessage(before: 2), "2정거장 뒤에 내리세요")
        await move(tracker, remaining: 1, status: .departed)
        XCTAssertEqual(tracker.currentStationName, "강남")
        XCTAssertEqual(tracker.approachMessage(before: 2), "다음 역에서 내리세요")
    }

    func testEstimatesMoveUpAsTheTrainGetsCloser() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 6)
        let before = try XCTUnwrap(notifier.pending[TripTracker.arrivalID])
        await move(tracker, remaining: 3)
        let after = try XCTUnwrap(notifier.pending[TripTracker.arrivalID])
        XCTAssertLessThan(after, before)
    }

    /// 한 정거장 전 알림이 실제로 울린 뒤에도 도착 예약은 남아 있어야 한다. 그 뒤에 화면을 잠가도 내릴 때를 알린다.
    func testArrivalEstimateSurvivesTheSoonAlert() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 3)
        await move(tracker, remaining: 1, status: .arrived)

        XCTAssertEqual(notifier.sent, ["곧 내리실 역입니다"])
        XCTAssertNil(notifier.pending[TripTracker.fallbackID], "실제 알림이 나갔으니 예상 알림은 지운다")
        XCTAssertNotNil(notifier.pending[TripTracker.arrivalID])

        // 같은 자리에서 위치를 다시 확인해도 알림을 또 보내지 않는다.
        await move(tracker, remaining: 1, status: .departed)
        XCTAssertEqual(notifier.sent, ["곧 내리실 역입니다"])
        XCTAssertNil(notifier.pending[TripTracker.fallbackID])
        XCTAssertNotNil(notifier.pending[TripTracker.arrivalID])
    }

    func testRealArrivalReplacesTheEstimates() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 1, status: .arrived)
        await move(tracker, remaining: 0, status: .arrived)

        XCTAssertEqual(tracker.phase, .arrived)
        XCTAssertEqual(notifier.sent, ["곧 내리실 역입니다", "이번 역에서 내리세요"])
        XCTAssertTrue(notifier.pending.isEmpty)
    }

    /// 화면을 잠갔다가 내릴 역을 지나서야 앱을 다시 열었을 때
    func testOvershootingStillTellsYouToGetOff() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 4)
        let leg = tracker.leg
        service.trains = [Train(id: "T1", stationIndex: leg.dest + (leg.increasing ? 1 : -1), status: .arrived, increasing: leg.increasing,
                                terminus: "왕십리", isExpress: false, isLast: false, receivedAt: Date())]
        await tracker.refresh()

        XCTAssertEqual(tracker.phase, .arrived)
        XCTAssertEqual(notifier.sent, ["이번 역에서 내리세요"])
        XCTAssertTrue(notifier.pending.isEmpty)
    }

    func testEndingOrRechoosingClearsTheEstimates() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        await move(tracker, remaining: 5)
        XCTAssertEqual(notifier.pending.count, 2)
        tracker.clearTrain()
        XCTAssertTrue(notifier.pending.isEmpty, "다른 열차를 고르면 앞 열차의 예약은 지운다")
        tracker.stop()

        let other = try riding(from: "서현", to: "선릉")
        await move(other, remaining: 5)
        XCTAssertEqual(notifier.pending.count, 2)
        other.stop()
        XCTAssertTrue(notifier.pending.isEmpty, "안내를 끝내면 예약도 지운다")
    }

    func testTransferAlertsAndMovesToTheNextLeg() async throws {
        var spoken: [TripAnnouncement] = []
        let tracker = try riding(from: "서현", to: "강남", via: "수서")
        tracker.onImportant = { spoken.append($0) }
        defer { tracker.stop() }
        XCTAssertEqual(tracker.legs.count, 2)
        await move(tracker, remaining: 1, status: .arrived)
        XCTAssertEqual(notifier.sent, ["곧 환승역입니다"])
        XCTAssertEqual(tracker.approachMessage(before: 1), "다음 역에서 환승하세요")
        await move(tracker, remaining: 0, status: .arrived)

        XCTAssertEqual(notifier.sent, ["곧 환승역입니다", "이번 역에서 환승하세요"])
        XCTAssertEqual(spoken.map(\.clip), [.soon_transfer, .now_transfer])
        let station = TripAnnouncement.station(tracker.legs[0].destName)
        XCTAssertEqual(Array(try XCTUnwrap(spoken.first).sentences.prefix(2)), [station, "한 정거장 남았어요."])
        XCTAssertEqual(try XCTUnwrap(spoken.last).sentences.first, station)
        XCTAssertTrue(try XCTUnwrap(spoken.last?.sentences.last).hasSuffix("열차를 타 주세요."))
        XCTAssertTrue(notifier.bodies.allSatisfy { $0.contains(tracker.legs[0].destName) })
        XCTAssertTrue(try XCTUnwrap(notifier.bodies.last).contains(tracker.legs[1].line.name))
        XCTAssertEqual(tracker.legIndex, 1)
        XCTAssertEqual(tracker.phase, .choosing)
        XCTAssertTrue(notifier.pending.isEmpty, "앞 구간의 예약이 다음 구간에서 울리면 안 된다")
    }

    func testMissingTrainKeepsEstimatesUntilRealArrival() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 1)
        let pending = notifier.pending
        service.trains = []
        for _ in 0..<4 { await tracker.refresh() }
        XCTAssertTrue(tracker.recovering)
        XCTAssertEqual(tracker.phase, .riding(1))
        XCTAssertEqual(notifier.pending, pending)
        XCTAssertEqual(notifier.sent, ["곧 내리실 역입니다"])
        await move(tracker, remaining: 0, status: .arrived)
        XCTAssertFalse(tracker.recovering)
        XCTAssertEqual(tracker.phase, .arrived)
        XCTAssertTrue(notifier.pending.isEmpty)
    }

    func testConfirmMissingTransferOnlyOnce() async throws {
        let tracker = try riding(from: "서현", to: "강남", via: "수서")
        defer { tracker.stop() }
        await move(tracker, remaining: 1)
        tracker.confirmArrival()
        XCTAssertEqual(tracker.legIndex, 0)
        service.trains = []
        for _ in 0..<3 { await tracker.refresh() }
        XCTAssertEqual(tracker.legIndex, 0)
        XCTAssertEqual(tracker.activityState.stage, .lost)
        tracker.confirmArrival()
        tracker.confirmArrival()
        XCTAssertEqual(tracker.legIndex, 1)
        XCTAssertEqual(tracker.phase, .choosing)
        XCTAssertNotNil(tracker.saved.transferReadyAt)
        XCTAssertTrue(notifier.pending.isEmpty)
        XCTAssertEqual(notifier.sent, ["곧 환승역입니다"])
    }

    func testTransferWaitsForWalkAndAllowsSwitch() async throws {
        let tracker = try riding(from: "서현", to: "강남", via: "수서")
        defer { tracker.stop() }
        let ready = Date().addingTimeInterval(180)
        tracker.restore(.init(legIndex: 1, boarded: false, soonSent: false, endSent: false, transferReadyAt: ready))
        let leg = tracker.leg
        let approach = leg.line.approach(to: leg.board, increasing: leg.increasing, count: 5)
        service.trains = approach.enumerated().map { i, station in
            Train(id: "N" + String(i), stationIndex: station, status: .departed,
                  increasing: leg.increasing, terminus: "성수", isExpress: false, isLast: false, receivedAt: Date())
        }
        await tracker.refresh()
        let now = ready.addingTimeInterval(-180)
        tracker.pickTransfer(now: now.addingTimeInterval(-900))
        XCTAssertNil(tracker.trainNo)
        service.due = ["N4": ready.addingTimeInterval(-90), "N3": ready.addingTimeInterval(-30), "N2": ready]
        await tracker.refreshArrivals()
        tracker.pickTransfer(now: now)
        XCTAssertEqual(tracker.trainNo, "N2")
        let next = try XCTUnwrap(tracker.nextTrain(now: Date()))
        tracker.selectTrain(next.id)
        XCTAssertEqual(tracker.trainNo, next.id)
        XCTAssertNil(tracker.transferReadyAt)
    }

    func testAutoPickChoosesTheFirstTrainToArrive() async throws {
        let option = try XCTUnwrap(RoutePlanner.options(from: "서현", to: "선릉").first)
        let tracker = TripTracker(legs: option.legs, service: service, settings: settings, notifier: notifier, autoPick: true)
        defer { tracker.stop() }
        let leg = tracker.leg
        let approach = leg.line.approach(to: leg.board, increasing: leg.increasing, count: 4)
        func train(_ id: String, at station: Int, increasing: Bool) -> Train {
            Train(id: id, stationIndex: station, status: .departed, increasing: increasing,
                  terminus: "왕십리", isExpress: false, isLast: false, receivedAt: Date())
        }
        // 아직 받은 열차가 없으면 고르지 않고 기다린다.
        tracker.pickTransfer(now: Date())
        XCTAssertNil(tracker.trainNo)
        XCTAssertTrue(tracker.autoPick)

        service.trains = [train("먼", at: approach[0], increasing: leg.increasing),
                          train("가까운", at: approach[approach.count - 1], increasing: leg.increasing),
                          train("반대", at: approach[approach.count - 1], increasing: !leg.increasing)]
        await tracker.refresh()
        tracker.pickTransfer(now: Date())
        XCTAssertEqual(tracker.trainNo, "가까운")
        XCTAssertEqual(tracker.phase, .waiting(1))
        XCTAssertFalse(tracker.autoPick)
        XCTAssertTrue(tracker.pickedAutomatically)

        // 사용자가 선택을 풀면 직접 고르겠다는 뜻이므로 다시 스스로 고르지 않는다.
        tracker.clearTrain()
        XCTAssertFalse(tracker.pickedAutomatically)
        tracker.pickTransfer(now: Date())
        XCTAssertNil(tracker.trainNo)
    }

    func testWithoutAutoPickTheUserChooses() async throws {
        let option = try XCTUnwrap(RoutePlanner.options(from: "서현", to: "선릉").first)
        let tracker = TripTracker(legs: option.legs, service: service, settings: settings, notifier: notifier)
        defer { tracker.stop() }
        let leg = tracker.leg
        let near = try XCTUnwrap(leg.line.approach(to: leg.board, increasing: leg.increasing, count: 2).last)
        service.trains = [Train(id: "N", stationIndex: near, status: .departed, increasing: leg.increasing,
                                terminus: "왕십리", isExpress: false, isLast: false, receivedAt: Date())]
        await tracker.refresh()
        tracker.pickTransfer(now: Date())
        XCTAssertNil(tracker.trainNo)
        XCTAssertEqual(tracker.phase, .choosing)
    }

    func testSimpleTripRestoresAndTransfersWithoutRequests() async throws {
        let legs = try XCTUnwrap(RoutePlanner.options(from: "서현", to: "강남", via: "수서").first?.legs)
        let tracker = TripTracker(legs: legs, service: service, settings: settings, notifier: notifier, simple: true)
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        tracker.start()
        await tracker.refresh()
        await tracker.refreshArrivals()
        tracker.depart(at: 0, now: now)
        let original = try XCTUnwrap(notifier.pending[TripTracker.arrivalID])
        tracker.setSleeping(true, now: now)
        tracker.depart(at: 1, now: now)
        let adjusted = try XCTUnwrap(notifier.pending[TripTracker.arrivalID])
        XCTAssertLessThan(adjusted, original)
        let saved = try JSONDecoder().decode(TripTracker.Saved.self, from: JSONEncoder().encode(tracker.saved))
        let restored = TripTracker(legs: legs, service: service, settings: settings, notifier: notifier)
        restored.restore(saved)
        restored.start()
        XCTAssertTrue(restored.simple && restored.sleeping && restored.boarded)
        XCTAssertFalse(restored.recovering)
        XCTAssertEqual(restored.activityState.stage, .estimated)
        XCTAssertEqual(restored.displayStops(now: now), legs[0].stops - 1)
        XCTAssertEqual(restored.displayStops(now: now.addingTimeInterval(adjusted)), 0)
        XCTAssertEqual(restored.timeLeft(now: now.addingTimeInterval(10)), Int(ceil(adjusted)) - 10)
        restored.confirmArrival()
        XCTAssertEqual(restored.legIndex, 1)
        XCTAssertFalse(restored.sleeping)
        XCTAssertTrue(notifier.pending.isEmpty)
        restored.depart(at: restored.leg.stops - 1, now: now)
        XCTAssertEqual(notifier.pending.count, 1)
        restored.confirmArrival()
        XCTAssertEqual(restored.phase, .arrived)
        XCTAssertTrue(notifier.pending.isEmpty)
        XCTAssertEqual(service.calls, 0)
    }

    func testSleepCanBeDismissedWithoutLosingNormalAlerts() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 6)
        let normal = notifier.pending
        tracker.setSleeping(true, now: Date())
        XCTAssertEqual(notifier.pending.count, normal.count + 3)
        XCTAssertNil(notifier.pending["wake-one"])
        tracker.setSleeping(false, now: Date())
        XCTAssertEqual(notifier.pending, normal)
        tracker.setSleeping(true, now: Date())
        await move(tracker, remaining: 0, status: .approaching)
        XCTAssertFalse(tracker.sleeping)
        XCTAssertTrue(notifier.pending.isEmpty)
    }

    func testOnBoardMatchesStationDirectionStatusAndFreshness() async throws {
        let legs = try XCTUnwrap(RoutePlanner.options(from: "서현", to: "선릉").first?.legs)
        let tracker = TripTracker(legs: legs, service: service, settings: settings, notifier: notifier)
        defer { tracker.stop() }
        let leg = tracker.leg, now = Date()
        let at = leg.path[1]
        func train(_ id: String, _ direction: Bool, _ age: Double) -> Train {
            Train(id: id, stationIndex: at, status: .departed, increasing: direction, terminus: "왕십리",
                  isExpress: false, isLast: false, receivedAt: now.addingTimeInterval(-age))
        }
        service.trains = [train("A", leg.increasing, 2), train("B", !leg.increasing, 2), train("C", leg.increasing, 150)]
        await tracker.refresh()
        XCTAssertEqual(tracker.matches(station: at, status: .departed, now: now).map(\.id), ["A"])
        XCTAssertTrue(tracker.matches(station: at, status: .arrived, now: now).isEmpty)
        XCTAssertTrue(tracker.matches(station: at, status: .departed, now: now.addingTimeInterval(60)).isEmpty)
        tracker.selectTrain("A", alreadyOnBoard: true)
        XCTAssertEqual(tracker.phase, .riding(leg.stops - 1))
    }

    func testDelayDoesNotRepeatElapsedSleepWarning() throws {
        let tracker = try riding(from: "서현", to: "선릉")
        let alerts = SleepAlerts(notifier: notifier)
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        func update(_ elapsed: Double) {
            alerts.update(leg: tracker.leg, train: nil, remaining: 1, normalWarning: 1, isLastLeg: true,
                          end: now.addingTimeInterval(elapsed + 60), now: now.addingTimeInterval(elapsed))
        }
        update(0)
        XCTAssertEqual(notifier.pending.removeValue(forKey: "wake-45"), 15)
        update(16)
        XCTAssertNil(notifier.pending["wake-45"])
        XCTAssertEqual(notifier.pending["wake-20"], 40)
        alerts.cancel()
        XCTAssertTrue(notifier.pending.isEmpty)
    }

    func testSleepPausesStationAlertsOnlyUntilDismissed() async throws {
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        settings.stationAlerts = true
        await move(tracker, remaining: 6)
        tracker.setSleeping(true, now: Date())
        await move(tracker, remaining: 5, status: .arrived)
        XCTAssertTrue(notifier.sent.isEmpty)
        tracker.setSleeping(false, now: Date())
        await move(tracker, remaining: 4, status: .arrived)
        XCTAssertEqual(notifier.sent.count, 1)
    }

    func testCountsDownEveryStationOnceAlertsBegin() async throws {
        settings.alightStopsBefore = 3
        var spoken: [TripAnnouncement] = []
        let tracker = try riding(from: "서현", to: "선릉")
        tracker.onImportant = { spoken.append($0) }
        defer { tracker.stop() }
        await move(tracker, remaining: 5, status: .arrived)
        await move(tracker, remaining: 4, status: .arrived)
        XCTAssertTrue(notifier.sent.isEmpty, "알리기로 한 역보다 앞에서는 조용하다")
        await move(tracker, remaining: 3, status: .arrived)
        await move(tracker, remaining: 3, status: .departed)
        await move(tracker, remaining: 2, status: .approaching)
        await move(tracker, remaining: 2, status: .arrived)
        await move(tracker, remaining: 1, status: .departed)
        XCTAssertEqual(notifier.sent, ["곧 내리실 역입니다", "곧 내리실 역입니다", "다음 역에서 내리세요"], "역마다 한 번씩만 센다")
        XCTAssertEqual(notifier.bodies.map { $0.contains("3정거장") || $0.contains("2정거장") || $0.contains("1정거장") }, [true, true, true])
        XCTAssertEqual(spoken.map(\.clip), [.soon_exit, .next_exit])
        await move(tracker, remaining: 0, status: .arrived)
        XCTAssertEqual(spoken.map(\.detail), ["선릉역이에요. 세 정거장 남았어요.", "선릉역이에요.", "선릉역이에요."])
        XCTAssertEqual(notifier.sent.last, "이번 역에서 내리세요")
    }

    func testCountdownContinuesWhileSleeping() async throws {
        settings.alightStopsBefore = 3
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 6)
        tracker.setSleeping(true, now: Date())
        await move(tracker, remaining: 3, status: .arrived)
        await move(tracker, remaining: 2, status: .arrived)
        XCTAssertEqual(notifier.sent.count, 2)
    }

    func testStationAlertsFollowTheSetting() async throws {
        settings.stationAlerts = true
        let tracker = try riding(from: "서현", to: "선릉")
        defer { tracker.stop() }
        await move(tracker, remaining: 5, status: .arrived)
        await move(tracker, remaining: 5, status: .departed)
        await move(tracker, remaining: 4, status: .arrived)
        XCTAssertEqual(notifier.sent.count, 2, "역마다 한 번씩만 알린다")
        XCTAssertTrue(notifier.sent.allSatisfy { $0.hasPrefix("이번 정거장: ") })
    }
}

/// 화면을 잠가도 열차를 따라갈지: 따라갈 열차가 있을 때만.
@MainActor
final class StaysAwakeTests: XCTestCase {
    private func awake(simple: Bool = false, phase: TripTracker.Phase = .riding(3), idle: TimeInterval = 0) -> Bool {
        Speaker.staysAwake(simple: simple, phase: phase, idle: idle)
    }

    func testAwakeWhileFollowingATrain() {
        XCTAssertTrue(awake())
        XCTAssertTrue(awake(phase: .waiting(2)))
        XCTAssertTrue(awake(phase: .choosing), "갈아탈 열차를 찾는 동안에도 깨어 있어야 한다")
    }

    func testAsleepWhenThereIsNothingToFollow() {
        XCTAssertFalse(awake(simple: true), "간편 알림은 위치를 확인하지 않는다")
        XCTAssertFalse(awake(phase: .arrived))
    }

    func testLetsGoWhenLeftIdle() {
        XCTAssertTrue(awake(phase: .riding(4), idle: 15 * 60))
        XCTAssertFalse(awake(phase: .riding(4), idle: AppModel.restoreLimit))
        XCTAssertTrue(awake(phase: .choosing, idle: Speaker.idleLimit - 1))
        XCTAssertFalse(awake(phase: .lost, idle: Speaker.idleLimit), "열차 없이 오래 두면 호출만 쌓인다")
    }
}
