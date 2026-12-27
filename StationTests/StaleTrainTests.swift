import XCTest
@testable import Station

/// 소식이 늦게 오는 노선에서, 이미 승차역을 떠났을 열차를 탈 열차로 내놓지 않는지.
@MainActor
final class StaleTrainTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_900_000_000)

    private func leg(from: String, to: String) throws -> Leg {
        try XCTUnwrap(RoutePlanner.options(from: from, to: to, via: nil).first?.legs.first)
    }

    private func train(_ id: String, at station: Int, _ status: Train.Status, age: TimeInterval?, on leg: Leg) -> Train {
        Train(id: id, stationIndex: station, status: status, increasing: leg.increasing,
              terminus: leg.line.stations[leg.increasing ? leg.line.stations.count - 1 : 0],
              isExpress: false, isLast: false, receivedAt: age.map { now.addingTimeInterval(-$0) })
    }

    func testTrainLongAtThePlatformIsNotOffered() throws {
        let leg = try leg(from: "수원시청", to: "선릉")
        let before = leg.line.approach(to: leg.board, increasing: leg.increasing, count: 1)[0]
        let trains = [train("갔음", at: leg.board, .arrived, age: 150, on: leg),
                      train("서있음", at: leg.board, .arrived, age: 40, on: leg),
                      train("들어옴", at: leg.board, .approaching, age: 150, on: leg),
                      train("모름", at: leg.board, .arrived, age: nil, on: leg),
                      train("다음", at: before, .arrived, age: 150, on: leg)]
        let ids = Set(TripTracker.candidates(in: trains, for: leg, now: now).map(\.id))
        XCTAssertEqual(ids, ["서있음", "들어옴", "모름", "다음"], "코레일 노선은 출발을 알려 주지 않아, 도착한 지 오래된 열차는 떠난 것으로 본다")
    }

    func testTrainWaitingAtItsFirstStationIsStillOffered() throws {
        let leg = try leg(from: "인천", to: "수원시청")
        XCTAssertTrue(leg.board == 0 || leg.board == leg.line.stations.count - 1)
        let waiting = train("대기", at: leg.board, .arrived, age: 300, on: leg)
        XCTAssertEqual(TripTracker.candidates(in: [waiting], for: leg, now: now).map(\.id), ["대기"])
    }

    func testStatusTimeComesFromTheServer() throws {
        let leg = try leg(from: "수원시청", to: "선릉")
        XCTAssertEqual(train("A", at: leg.board, .arrived, age: 90, on: leg).since(now), now.addingTimeInterval(-90))
        XCTAssertEqual(train("B", at: leg.board, .arrived, age: nil, on: leg).since(now), now)
        XCTAssertEqual(train("C", at: leg.board, .arrived, age: 3600, on: leg).since(now), now, "너무 오래된 시각은 믿지 않는다")
        XCTAssertEqual(train("D", at: leg.board, .arrived, age: -30, on: leg).since(now), now, "시계가 어긋나 앞선 시각도 믿지 않는다")
    }
}

/// 즐겨찾기 경로: 같은 길을 알아보는지, 예전 자료를 옮기는지.
final class FavoriteRouteTests: XCTestCase {
    func testMatchesTheSameRouteOnly() {
        let route = FavoriteRoute(from: "강남", to: "잠실", via: nil)
        XCTAssertTrue(route.matches(from: "강남", to: "잠실", via: nil))
        XCTAssertFalse(route.matches(from: "잠실", to: "강남", via: nil))
        XCTAssertFalse(route.matches(from: "강남", to: "잠실", via: "건대입구"))
    }

    func testMovesOldCommutesAndStations() throws {
        let old = #"[{"kind":"work","from":"강남","to":"잠실","alarm":true,"hour":8,"minute":10,"weekdays":[2,3]},{"kind":"home","from":"잠실","to":"없는역","hour":18,"minute":0}]"#
        let known: Set<String> = ["강남", "잠실", "홍대입구"]
        let routes = FavoriteRoute.migrated(commutes: Data(old.utf8), stations: ["잠실", "홍대입구", "강남"], departure: "강남", known: known)
        XCTAssertEqual(routes.map(\.title), ["강남 → 잠실", "강남 → 홍대입구"], "없어진 역, 이미 있는 길, 출발역과 같은 역은 옮기지 않는다")
        XCTAssertEqual(routes[0].alarmSummary != nil, true)
        XCTAssertEqual([routes[0].hour, routes[0].minute], [8, 10])
        XCTAssertEqual(routes[0].weekdays, [2, 3])
        XCTAssertTrue(FavoriteRoute.migrated(commutes: nil, stations: ["잠실"], departure: nil, known: known).isEmpty, "출발역을 모르면 역만으로는 길을 만들 수 없다")
    }
}
