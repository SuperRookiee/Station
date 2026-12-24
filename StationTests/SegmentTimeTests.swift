import XCTest
@testable import Station

final class SegmentTimeTests: XCTestCase {
    func testValuesArePlausible() {
        for (key, seconds) in SegmentTimeData.seconds { XCTAssertTrue((30...1200).contains(seconds), "\(key): \(seconds)") }
        for (key, seconds) in SegmentTimeData.express { XCTAssertTrue((30...1200).contains(seconds), "\(key): \(seconds)") }
    }

    /// 2호선 한 바퀴는 실제로 87분쯤 걸린다.
    func testLine2LoopTakesAboutNinetyMinutes() {
        let line = SubwayLine.all.first { $0.name == "2호선" && $0.isLoop }!
        let total = line.stations.indices.reduce(0.0) { $0 + line.seconds(between: $1, and: ($1 + 1) % line.stations.count) }
        XCTAssertTrue((80.0 * 60...95.0 * 60).contains(total), "\(total / 60)분")
    }

    /// 코레일 시각표가 있는 노선은 모든 구간에 실제 운행 시간이 있어야 한다.
    func testKorailLinesAreFullyCovered() {
        for line in SubwayLine.all where ["1호선", "4호선", "경의중앙선", "경춘선", "수인분당선", "서해선"].contains(line.name) && !line.oneWay {
            for (a, b) in zip(line.stations, line.stations.dropFirst()) {
                let found = SegmentTimeData.seconds["\(line.name)|\(a)|\(b)"] ?? SegmentTimeData.seconds["\(line.name)|\(b)|\(a)"]
                XCTAssertNotNil(found, "\(line.name) \(a)–\(b)")
            }
        }
    }

    /// 급행은 같은 구간을 일반 열차보다 빨리 간다. 시각표의 K1005는 용산→동인천을 48분에 간다.
    func testExpressIsFasterAndNearItsTimetable() throws {
        let line = Fixture.line("1호선", through: "용산", "동인천")
        let from = try XCTUnwrap(line.index(ofStationNamed: "용산")), to = try XCTUnwrap(line.index(ofStationNamed: "동인천"))
        let express = Fixture.train("1005", terminus: "동인천", at: from, increasing: to > from)
        let normal = line.seconds(from: from, to: to, increasing: to > from)
        let fast = line.seconds(from: from, to: to, increasing: to > from, by: express)
        XCTAssertLessThan(fast, normal)
        XCTAssertTrue((43.0 * 60...53.0 * 60).contains(fast), "\(fast / 60)분")
    }
}
