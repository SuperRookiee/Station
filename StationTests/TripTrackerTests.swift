import XCTest
@testable import Station

@MainActor
final class TripTrackerTests: XCTestCase {
    // MARK: - 위치 확인 간격

    func testRetriesBoardedTrainWithoutIgnoringQuota() {
        func retry(_ idle: Double, errors: Int = 0, blocked: Bool = false) -> Double {
            TripTracker.pollSeconds(phase: .riding(8), idle: idle, errors: errors, blocked: blocked,
                                    alightStopsBefore: 1, recovering: true)
        }
        XCTAssertEqual(retry(299), 15)
        XCTAssertEqual(retry(300), 30)
        XCTAssertEqual(retry(60, errors: 4), 30)
        XCTAssertEqual(retry(1800), 120)
        XCTAssertEqual(retry(600, blocked: true), 300)
    }

    private func poll(_ phase: TripTracker.Phase, idle: TimeInterval = 0, errors: Int = 0, blocked: Bool = false) -> Double {
        TripTracker.pollSeconds(phase: phase, idle: idle, errors: errors, blocked: blocked, alightStopsBefore: 1)
    }

    func testPollsOftenWhenItMatters() {
        XCTAssertEqual(poll(.choosing), 15)
        XCTAssertEqual(poll(.waiting(2)), 10)
        XCTAssertEqual(poll(.riding(3)), 10, "알림을 줄 역이 가까울 때")
        XCTAssertEqual(poll(.riding(0)), 10)
        XCTAssertEqual(poll(.riding(3), errors: 2), 10, "잠깐 끊긴 것은 바로 다시 해 본다")
    }

    func testPollsLessWhenFarOrIdleOrBlocked() {
        XCTAssertEqual(poll(.waiting(3)), 15)
        XCTAssertEqual(poll(.waiting(8)), 20)
        XCTAssertEqual(poll(.waiting(12)), 30)
        XCTAssertEqual(poll(.riding(4)), 15)
        XCTAssertEqual(poll(.riding(7)), 15)
        XCTAssertEqual(poll(.riding(8)), 20, "알림을 줄 역이 아주 멀 때")
        XCTAssertEqual(poll(.riding(30)), 20)
        XCTAssertEqual(poll(.choosing, idle: 15 * 60), 60)
        XCTAssertEqual(poll(.lost, idle: 45 * 60), 120)
        XCTAssertEqual(poll(.riding(1), errors: 5), 60)
        XCTAssertEqual(poll(.riding(1), blocked: true), 300, "호출 한도를 다 썼으면 불러도 소용없다")
    }

    func testFarThresholdFollowsAlertSetting() {
        XCTAssertEqual(TripTracker.pollSeconds(phase: .riding(5), idle: 0, errors: 0, blocked: false, alightStopsBefore: 3), 10)
        XCTAssertEqual(TripTracker.pollSeconds(phase: .riding(5), idle: 0, errors: 0, blocked: false, alightStopsBefore: 1), 15)
    }

    // MARK: - 예상 시각에 울리는 예약 알림

    /// 같은 위치에서 갱신이 거듭돼도 예약 시각이 뒤로 밀리지 않고, 위치를 확인하는 동안에는 울리지 않는다.
    func testFallbackDelayCountsFromWhenTheTrainWasSeen() {
        XCTAssertEqual(TripTracker.fallbackDelay(estimate: 180, elapsed: 0), 180)
        XCTAssertEqual(TripTracker.fallbackDelay(estimate: 180, elapsed: 60), 120, "지난 시간만큼 당긴다")
        XCTAssertEqual(TripTracker.fallbackDelay(estimate: 180, elapsed: 170), TripTracker.minimumFallbackDelay)
        XCTAssertEqual(TripTracker.fallbackDelay(estimate: 60, elapsed: 600), TripTracker.minimumFallbackDelay, "예상보다 늦는 열차")
        XCTAssertEqual(TripTracker.fallbackDelay(estimate: 180, elapsed: -5), 180)
        // 열차를 따라가는 동안의 확인 간격(가장 길 때 20초)보다 길어야, 앱이 보고 있는 동안에는 예상 알림이 울리지 않는다.
        for stops in 0...40 {
            XCTAssertGreaterThan(TripTracker.minimumFallbackDelay, TripTracker.pollSeconds(phase: .riding(stops), idle: 0, errors: 0, blocked: false, alightStopsBefore: 1))
        }
    }

    // MARK: - 승차역 도착 정보를 묻는 간격

    func testAsksArrivalsLessOftenWhenNothingIsDueSoon() {
        XCTAssertEqual(TripTracker.arrivalsInterval(nearest: nil), 30, "받은 것이 없으면 자주 묻는다")
        XCTAssertEqual(TripTracker.arrivalsInterval(nearest: 90), 30)
        XCTAssertEqual(TripTracker.arrivalsInterval(nearest: 180), 30)
        XCTAssertEqual(TripTracker.arrivalsInterval(nearest: 400), 60, "한참 남았으면 받은 시각이 스스로 줄어들게 둔다")
        // 드물게 물을 때 한 번 실패해도 받아 둔 시각이 그 사이에 버려지지 않는다.
        XCTAssertGreaterThan(TripTracker.arrivalsLifetime, TripTracker.arrivalsRelaxedSeconds * 2)
    }

    // MARK: - 화면의 열차 위치

    func testTrainMovesBetweenUpdatesButNeverPastTheNextStation() {
        XCTAssertEqual(TripTracker.offset(status: .arrived, elapsed: 40, segment: 120), 0)
        XCTAssertEqual(TripTracker.offset(status: .departed, elapsed: 0, segment: 120), 0.1, accuracy: 0.001)
        XCTAssertEqual(TripTracker.offset(status: .departed, elapsed: 24, segment: 120), 0.2, accuracy: 0.001, "출발 직후에는 천천히 가속한다")
        XCTAssertEqual(TripTracker.offset(status: .approaching, elapsed: 19.8, segment: 120), -0.2025, accuracy: 0.001, "진입하면서 감속한다")
        XCTAssertEqual(TripTracker.offset(status: .departed, elapsed: 600, segment: 120), 0.5, "다음 갱신 없이는 절반을 넘지 않는다")
        XCTAssertEqual(TripTracker.offset(status: .approaching, elapsed: 0, segment: 120), -0.45, accuracy: 0.001)
        XCTAssertEqual(TripTracker.offset(status: .approaching, elapsed: 600, segment: 120), -0.12, "역에 닿은 것으로 그리지는 않는다")
        XCTAssertEqual(TripTracker.offset(status: .departed, elapsed: 30, segment: 0), 0.1, "운행 시간을 모르면 움직이지 않는다")
    }

    // MARK: - 저장과 복원

    private func makeTracker() throws -> TripTracker {
        let option = try XCTUnwrap(RoutePlanner.options(from: "합정", to: "혜화").first)
        XCTAssertGreaterThan(option.legs.count, 1)
        return TripTracker(legs: option.legs, service: MockTrainService(), settings: AppSettings(), notifier: Notifier())
    }

    func testRestoresRidingState() throws {
        let tracker = try makeTracker()
        let saved = TripTracker.Saved(legIndex: 0, trainNo: "2003", boarded: true, soonSent: true, endSent: false, lastAnnouncedStation: 4, stops: 3)
        let decoded = try JSONDecoder().decode(TripTracker.Saved.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(decoded, saved)

        tracker.restore(decoded)
        XCTAssertEqual(tracker.trainNo, "2003")
        XCTAssertTrue(tracker.boarded)
        XCTAssertEqual(tracker.phase, .riding(3))
        XCTAssertEqual(tracker.saved, saved)
    }

    func testRestoresWaitingForTransferTrain() throws {
        let tracker = try makeTracker()
        tracker.restore(TripTracker.Saved(legIndex: 1, trainNo: nil, boarded: false, soonSent: false, endSent: false, lastAnnouncedStation: nil, stops: nil))
        XCTAssertEqual(tracker.legIndex, 1)
        XCTAssertEqual(tracker.phase, .choosing)
        XCTAssertFalse(tracker.boarded)
    }

    func testIgnoresStateForAnotherRoute() throws {
        let tracker = try makeTracker()
        tracker.restore(TripTracker.Saved(legIndex: 9, trainNo: "2003", boarded: true, soonSent: false, endSent: false, lastAnnouncedStation: nil, stops: 2))
        XCTAssertEqual(tracker.legIndex, 0)
        XCTAssertNil(tracker.trainNo)
        XCTAssertEqual(tracker.phase, .choosing)
    }
}
