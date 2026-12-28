import XCTest
@testable import Station

/// 설정의 승차권에 적는 탑승 기록
final class RideLogTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testAddsUpARide() {
        var log = RideLog()
        // 5역을 가서 갈아탄 뒤 3역을 더 간 탑승
        log.add(stops: [5, 3], seconds: 900, now: now)
        XCTAssertEqual(log.trips, 1)
        XCTAssertEqual(log.stations, 8)
        XCTAssertEqual(log.transfers, 1)
        XCTAssertEqual(log.durationText, "15분")
        XCTAssertEqual(log.since, now)
    }

    func testKeepsTheFirstDay() {
        var log = RideLog()
        log.add(stops: [4], seconds: 480, now: now)
        log.add(stops: [4], seconds: 480, now: now.addingTimeInterval(86_400))
        XCTAssertEqual(log.trips, 2)
        XCTAssertEqual(log.transfers, 0)
        XCTAssertEqual(log.since, now)
    }

    func testIgnoresARideWithNoLegs() {
        var log = RideLog()
        log.add(stops: [], seconds: 0, now: now)
        XCTAssertEqual(log, RideLog())
    }

    func testDurationText() {
        XCTAssertEqual(RideLog(seconds: 0).durationText, "0분")
        XCTAssertEqual(RideLog(seconds: 3600).durationText, "1시간")
        XCTAssertEqual(RideLog(seconds: 12_000).durationText, "3시간 20분")
    }

    func testRemarkComparesWithLineTwo() {
        XCTAssertEqual(RideLog().remark, "첫 도착을 기다리는 중")
        XCTAssertEqual(RideLog(trips: 1, stations: 8).remark, "2호선 한 바퀴까지 35역")
        XCTAssertEqual(RideLog(trips: 9, stations: 43).remark, "2호선을 1바퀴 돈 셈")
        XCTAssertEqual(RideLog(trips: 30, stations: 130).remark, "2호선을 3바퀴 돈 셈")
    }
}
