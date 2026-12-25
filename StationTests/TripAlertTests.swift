import XCTest
@testable import Station

/// 안내 중 알림을 언제 보내고, 예상 시각 알림을 언제 걸고 지우는지.
@MainActor
final class TripAlertTests: XCTestCase {
    /// 보낸 알림을 기록만 한다.
    final class RecordingNotifier: TripNotifying {
        /// 바로 보낸 알림의 제목
        var sent: [String] = []
        /// 예약해 둔 알림: 식별자 → 몇 초 뒤
        var pending: [String: TimeInterval] = [:]

        func send(id: String, title: String, body: String, after: TimeInterval?) {
            if let after { pending[id] = after } else { sent.append(title) }
        }

        func cancel(id: String) { pending[id] = nil }
    }

    /// 테스트가 정해 준 열차만 돌려준다.
    final class ScriptedService: TrainService {
        var trains: [Train] = []
        /// 정해 두면 열차 대신 이 오류를 낸다.
        var failure: Error?
        func trains(on line: SubwayLine) async throws -> [Train] {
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
        let tracker = try riding(from: "서현", to: "강남", via: "수서")
        defer { tracker.stop() }
        XCTAssertEqual(tracker.legs.count, 2)
        await move(tracker, remaining: 1, status: .arrived)
        XCTAssertEqual(notifier.sent, ["곧 환승역입니다"])
        await move(tracker, remaining: 0, status: .arrived)

        XCTAssertEqual(notifier.sent, ["곧 환승역입니다", "이번 역에서 환승하세요"])
        XCTAssertEqual(tracker.legIndex, 1)
        XCTAssertEqual(tracker.phase, .choosing)
        XCTAssertTrue(notifier.pending.isEmpty, "앞 구간의 예약이 다음 구간에서 울리면 안 된다")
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
