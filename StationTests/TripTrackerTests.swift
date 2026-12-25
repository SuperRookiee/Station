import XCTest
@testable import Station

@MainActor
final class TripTrackerTests: XCTestCase {
    // MARK: - 위치 확인 간격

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
        XCTAssertEqual(poll(.waiting(8)), 20)
        XCTAssertEqual(poll(.riding(10)), 15)
        XCTAssertEqual(poll(.choosing, idle: 15 * 60), 60)
        XCTAssertEqual(poll(.lost, idle: 45 * 60), 120)
        XCTAssertEqual(poll(.riding(1), errors: 5), 60)
        XCTAssertEqual(poll(.riding(1), blocked: true), 300, "호출 한도를 다 썼으면 불러도 소용없다")
    }

    func testFarThresholdFollowsAlertSetting() {
        XCTAssertEqual(TripTracker.pollSeconds(phase: .riding(5), idle: 0, errors: 0, blocked: false, alightStopsBefore: 3), 10)
        XCTAssertEqual(TripTracker.pollSeconds(phase: .riding(5), idle: 0, errors: 0, blocked: false, alightStopsBefore: 1), 15)
    }

    // MARK: - 화면의 열차 위치

    func testTrainMovesBetweenUpdatesButNeverPastTheNextStation() {
        XCTAssertEqual(TripTracker.offset(status: .arrived, elapsed: 40, segment: 120), 0)
        XCTAssertEqual(TripTracker.offset(status: .departed, elapsed: 0, segment: 120), 0.1, accuracy: 0.001)
        XCTAssertEqual(TripTracker.offset(status: .departed, elapsed: 30, segment: 120), 0.35, accuracy: 0.001)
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
