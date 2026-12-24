import XCTest
@testable import Station

/// 급행이 어느 역에 서는지. 기대값은 코레일 시각표(2026년 8·9월 개정)와 운영사 안내에서 확인한 것이다.
final class ExpressTests: XCTestCase {
    private let weekday = Fixture.date("2027-03-03 08:00")     // 수요일, 공휴일 아님
    private let sunday = Fixture.date("2027-03-07 08:00")
    private let holiday = Fixture.date("2027-03-01 08:00")     // 월요일, 3.1절
    private let lateNight = Fixture.date("2027-03-02 00:40")   // 3.1절 운행일의 막차 시간
    private let beyond = Fixture.date("2028-03-01 08:00")      // 공휴일 목록이 없는 해의 수요일

    private func stop(_ line: String, _ number: String, _ terminus: String, _ station: String, _ now: Date) -> Express.Stop {
        Express.stop(of: Fixture.train(number, terminus: terminus), on: Fixture.line(line), at: station, now: now)
    }

    func testNumberedTrainsFollowTheirTimetable() {
        let cases: [(String, String, String, String, Express.Stop)] = [
            ("1호선", "1182", "용산", "부평", .stops),            // 경인선 급행
            ("1호선", "1179", "동인천", "도화", .passes),
            ("1호선", "1603", "인천", "덕계", .stops),            // 경원선 급행
            ("1호선", "1603", "인천", "녹양", .passes),
            ("1호선", "1909", "천안", "안양", .stops),            // 경부선 급행
            ("1호선", "1909", "천안", "평택지제", .passes),
            ("1호선", "1902", "서울역", "영등포", .stops),        // 서울역 급행: 서울역행만 영등포에 선다
            ("1호선", "1945", "천안", "영등포", .passes),
            ("1호선", "1902", "서울역", "용산", .passes),
            ("4호선", "4402", "불암산", "수리산", .passes),
            ("4호선", "4402", "불암산", "사당", .stops),
            ("4호선", "4402", "불암산", "진접", .passes),         // 급행은 불암산까지만 다닌다
            ("수인분당선", "6300", "왕십리", "영통", .passes),
            ("수인분당선", "6300", "왕십리", "기흥", .stops),
            ("수인분당선", "6350", "오이도", "송도", .passes),
            ("경의중앙선", "5702", "문산", "지평", .stops),
            ("경의중앙선", "5702", "문산", "금릉", .stops),
            ("경의중앙선", "5702", "문산", "수색", .passes),
            ("경의중앙선", "5851", "팔당", "팔당", .stops),       // 중앙선 급행 가운데 팔당에 서는 한 대
            ("경의중앙선", "5853", "용문", "팔당", .passes),
            ("경의중앙선", "2501", "서울역", "금릉", .passes),
            ("경의중앙선", "2501", "서울역", "디지털미디어시티", .stops),
            ("경춘선", "8401", "춘천", "신내", .stops),
            ("경춘선", "8401", "춘천", "굴봉산", .passes),
        ]
        for (line, number, terminus, station, want) in cases {
            XCTAssertEqual(stop(line, number, terminus, station, weekday), want, "\(line) \(number) \(terminus)행 → \(station)")
        }
    }

    func testUnnumberedTrainsAreNarrowedByTerminus() {
        XCTAssertEqual(stop("9호선", "t", "중앙보훈병원", "신논현", weekday), .stops)
        XCTAssertEqual(stop("9호선", "t", "중앙보훈병원", "증미", weekday), .passes)
        XCTAssertEqual(stop("9호선", "t", "중앙보훈병원", "개화", weekday), .passes)
        XCTAssertEqual(stop("1호선", "t", "동인천", "도화", weekday), .passes)
        XCTAssertEqual(stop("1호선", "t", "신창", "금천구청", weekday), .uncertain, "번호를 모르면 일부 정차역은 확정하지 않는다")
        XCTAssertEqual(stop("공항철도", "t", "인천공항2터미널", "홍대입구", weekday), .passes)
        XCTAssertEqual(stop("2호선", "t", "성수", "강남", weekday), .unknown, "급행 자료가 없는 노선")
    }

    func testOrdinaryTrainAlwaysStops() {
        let train = Fixture.train("0764", terminus: "병점", express: false)
        XCTAssertEqual(Express.stop(of: train, on: Fixture.line("1호선", through: "병점"), at: "직산"), .stops)
    }

    /// 금천구청·의왕은 평일 일부 열차만 서고 휴일에는 모두 지난다.
    func testPartialStopsDependOnDayType() {
        XCTAssertEqual(stop("1호선", "1903", "천안", "금천구청", weekday), .stops)
        XCTAssertEqual(stop("1호선", "1909", "천안", "금천구청", weekday), .passes)
        XCTAssertEqual(stop("1호선", "1906", "청량리", "의왕", weekday), .stops)
        XCTAssertEqual(stop("1호선", "1906", "청량리", "의왕", sunday), .passes)
        XCTAssertEqual(stop("1호선", "1906", "청량리", "의왕", holiday), .passes)
        XCTAssertEqual(stop("1호선", "1906", "청량리", "의왕", lateNight), .passes, "공휴일 다음 날 새벽은 전날 운행일이다")
        XCTAssertEqual(stop("1호선", "1906", "청량리", "의왕", beyond), .uncertain, "공휴일을 모르는 날의 평일은 확정하지 않는다")
    }

    /// 실시간 자료에 급행 표시 없이 오는 급행(1265, 1184)을 번호로 가려낸다.
    func testTimetabledNumbers() {
        XCTAssertTrue(Express.isTimetabled("1265", line: "1호선"))
        XCTAssertTrue(Express.isTimetabled("1184", line: "1호선"))
        XCTAssertFalse(Express.isTimetabled("0764", line: "1호선"), "일반 열차")
        XCTAssertFalse(Express.isTimetabled("1402", line: "1호선"), "급행 시각표에 있어도 지나는 역이 없는 구로–용산 열차")
        XCTAssertFalse(Express.isTimetabled("1265", line: "2호선"))
        XCTAssertFalse(Express.isTimetabled("시연1003", line: "1호선"), "시연 모드의 열차 번호")
    }

    func testPatternNames() {
        let line = Fixture.line("경의중앙선", through: "용문")
        XCTAssertEqual(Express.patternName(of: Fixture.train("5853", terminus: "용문"), on: line), "중앙선 급행")
        XCTAssertEqual(Express.patternName(of: Fixture.train("5701", terminus: "팔당"), on: line), "경의선 급행")
        XCTAssertNil(Express.patternName(of: Fixture.train("5101", terminus: "용문", express: false), on: line))
    }

    // MARK: - 자료 점검

    func testNoNumberBelongsToTwoPatterns() {
        var owner: [String: String] = [:]
        for pattern in ExpressData.patterns {
            for number in pattern.trains {
                let key = pattern.line + "|" + number
                XCTAssertNil(owner[key], "\(key): \(owner[key] ?? "") / \(pattern.name)")
                owner[key] = pattern.name
            }
        }
    }

    func testPatternStationsExistOnTheirLine() {
        for pattern in ExpressData.patterns {
            let lines = SubwayLine.all.filter { $0.name == pattern.line }
            XCTAssertFalse(lines.isEmpty, pattern.line)
            for station in pattern.stations + pattern.partial {
                XCTAssertTrue(lines.contains { $0.index(ofStationNamed: station) != nil }, "\(pattern.name): \(station)")
            }
            XCTAssertTrue(Set(pattern.partialTrains.keys).isSubset(of: Set(pattern.partial)), pattern.name)
        }
    }
}
