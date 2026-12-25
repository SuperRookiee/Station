import XCTest
@testable import Station

/// 역 도착 정보 응답 해석. 응답 모양은 2026-12-25에 실제로 받은 것을 줄인 것이다.
final class ArrivalTests: XCTestCase {
    private func row(_ line: String, _ train: String, seconds: Int, code: String = "99", received: String = "2026-12-25 14:25:00") -> String {
        """
        {"subwayId":"\(line)","updnLine":"내선","btrainNo":"\(train)","barvlDt":"\(seconds)","arvlCd":"\(code)","recptnDt":"\(received)","arvlMsg2":"-","totalCount":7}
        """
    }

    private func arrivals(_ rows: [String], line: String, now: String = "2026-12-25 14:25") -> Arrivals {
        let json = #"{"errorMessage":{"status":200,"code":"INFO-000","total":7},"realtimeArrivalList":["# + rows.joined(separator: ",") + "]}"
        return SeoulTrainService.arrivals(from: Data(json.utf8), lineName: line, now: Fixture.date(now))
    }

    func testReadsSecondsForTheLineOnly() {
        let now = Fixture.date("2026-12-25 14:25")
        let result = arrivals([row("1002", "2224", seconds: 150), row("1002", "2226", seconds: 330), row("1077", "22", seconds: 0)], line: "2호선")
        XCTAssertFalse(result.unsupported)
        XCTAssertEqual(result.due.keys.sorted(), ["2224", "2226"])
        XCTAssertEqual(result.due["2224"]!.timeIntervalSince(now), 150, accuracy: 0.5)
    }

    func testTakesOffTheTimeSinceTheServerHeard() {
        // 30초 전에 받은 값이면 그만큼 줄인다. 서버 시계가 앞서 있으면 그대로 둔다.
        let now = Fixture.date("2026-12-25 14:25")
        let old = arrivals([row("1002", "2224", seconds: 150, received: "2026-12-25 14:24:30")], line: "2호선")
        XCTAssertEqual(old.due["2224"]!.timeIntervalSince(now), 120, accuracy: 0.5)
        let ahead = arrivals([row("1002", "2224", seconds: 150, received: "2026-12-25 14:29:46")], line: "2호선")
        XCTAssertEqual(ahead.due["2224"]!.timeIntervalSince(now), 150, accuracy: 0.5)
        let stale = arrivals([row("1002", "2224", seconds: 150, received: "2026-12-25 13:00:00")], line: "2호선")
        XCTAssertEqual(stale.due["2224"]!.timeIntervalSince(now), 60, accuracy: 0.5, "아주 오래된 값이라도 한꺼번에 다 빼지는 않는다")
    }

    func testLinesThatOnlyCountStopsAreUnsupported() {
        // 수인분당선·신분당선은 "[2]번째 전역"만 주고 남은 시간은 0으로 온다.
        let result = arrivals([row("1075", "6532", seconds: 0), row("1075", "6106", seconds: 0), row("1002", "2224", seconds: 150)], line: "수인분당선")
        XCTAssertTrue(result.unsupported)
        XCTAssertTrue(result.due.isEmpty)
    }

    func testNothingToLearnFromArrivedTrainsOrEmptyAnswers() {
        // 이미 들어온 열차만 있으면 0이 맞는 값이라, 시간을 안 주는 노선이라고 단정하지 않는다.
        XCTAssertFalse(arrivals([row("1002", "2197", seconds: 0, code: "1")], line: "2호선").unsupported)
        XCTAssertFalse(arrivals([], line: "2호선").unsupported)
        XCTAssertEqual(SeoulTrainService.arrivals(from: Data("{\"code\":\"INFO-200\"}".utf8), lineName: "2호선", now: Date()),
                       Arrivals(due: [:], unsupported: false))
        XCTAssertEqual(SeoulTrainService.arrivals(from: Data("엉뚱한 응답".utf8), lineName: "2호선", now: Date()), Arrivals(due: [:], unsupported: false))
    }

    func testTrainNumbersMatchWithOrWithoutLeadingZeros() {
        let result = arrivals([row("1001", "0096", seconds: 200)], line: "1호선")
        XCTAssertNotNil(result.due[Arrivals.key("96")])
        XCTAssertNotNil(result.due[Arrivals.key("0096")])
        XCTAssertEqual(Arrivals.key("000"), "000")
    }
}
