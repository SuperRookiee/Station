import XCTest
@testable import Station

final class RouteTests: XCTestCase {
    func testOffersFastestAndFewestTransfers() throws {
        let options = RoutePlanner.options(from: "강남", to: "혜화")
        XCTAssertEqual(options.map(\.kind), [.fastest, .fewestTransfers])
        let fastest = try XCTUnwrap(options.first), fewest = try XCTUnwrap(options.last)
        XCTAssertLessThan(fewest.transfers, fastest.transfers)
        XCTAssertGreaterThanOrEqual(fewest.seconds, fastest.seconds)
        XCTAssertLessThanOrEqual(fewest.seconds - fastest.seconds, RoutePlanner.maxExtraSeconds)
    }

    /// 고른 기준이 있으면 그 경로를, 없으면 권하는 경로를 쓴다. 그 기준의 경로가 없으면 가장 빠른 경로다.
    func testPreferredFollowsThePreferenceThenTheSuggestion() {
        let options = RoutePlanner.options(from: "강남", to: "혜화")
        XCTAssertEqual(RoutePlanner.preferred(among: options, preference: .fewestTransfers)?.kind, .fewestTransfers)
        XCTAssertEqual(RoutePlanner.preferred(among: options, preference: .fastest)?.kind, .fastest)
        XCTAssertEqual(RoutePlanner.preferred(among: options, preference: nil)?.kind, RoutePlanner.suggestedKind(among: options))
        XCTAssertEqual(RoutePlanner.preferred(among: Array(options.prefix(1)), preference: .fewestTransfers)?.kind, .fastest)
        XCTAssertNil(RoutePlanner.preferred(among: [], preference: nil))
    }

    /// 한 번 찾은 경로는 적어 두고 다시 쓴다. 다시 물어도 같은 답이고, 경유역만 다른 물음과 섞이지 않는다.
    func testAskingAgainGivesTheSameRoutes() {
        let signature = { (options: [RouteOption]) in options.map { $0.legs.map { "\($0.line.id)|\($0.path)" } } }
        let first = RoutePlanner.options(from: "서현", to: "강남", via: "수서")
        XCTAssertFalse(first.isEmpty)
        XCTAssertEqual(signature(RoutePlanner.options(from: "서현", to: "강남", via: "수서")), signature(first))
        XCTAssertNotEqual(signature(RoutePlanner.options(from: "서현", to: "강남")), signature(first))
    }

    // MARK: - 경유역

    /// 경유역이 같은 노선 위에 있으면 내리지 않고 그대로 타고 간다.
    func testViaOnTheSameLineStaysOnTheTrain() throws {
        let option = try XCTUnwrap(RoutePlanner.options(from: "서현", to: "선릉", via: "수서").first)
        XCTAssertEqual(option.legs.count, 1)
        XCTAssertTrue(option.legs[0].path.map { option.legs[0].line.stations[$0] }.contains("수서"))
        XCTAssertEqual(option.legs[0].destName, "선릉")
    }

    /// 경유역을 거치도록 길이 바뀌고, 구간은 끊기지 않고 이어진다.
    func testViaChangesTheRoute() throws {
        let direct = try XCTUnwrap(RoutePlanner.options(from: "서현", to: "강남").first)
        let via = try XCTUnwrap(RoutePlanner.options(from: "서현", to: "강남", via: "수서").first)
        let names = { (legs: [Leg]) in legs.flatMap { leg in leg.path.map { leg.line.stations[$0] } } }
        XCTAssertFalse(names(direct.legs).contains("수서"))
        XCTAssertTrue(names(via.legs).contains("수서"))
        XCTAssertEqual(via.legs.first?.boardName, "서현")
        XCTAssertEqual(via.legs.last?.destName, "강남")
        for (a, b) in zip(via.legs, via.legs.dropFirst()) {
            XCTAssertEqual(SubwayLine.transferKey(a.destName), SubwayLine.transferKey(b.boardName))
        }
        XCTAssertGreaterThanOrEqual(via.seconds, direct.seconds)
    }

    func testNoRouteThroughUnknownVia() {
        XCTAssertTrue(RoutePlanner.options(from: "서현", to: "강남", via: "없는역").isEmpty)
    }

    // MARK: - 노선 그림에 덧붙이는 역

    func testApproachStopsAtTheEndOfTheLine() {
        let line = Fixture.line("4호선", through: "혜화")
        XCTAssertEqual(line.approach(to: 2, increasing: true, count: 5), [0, 1])
        XCTAssertEqual(line.approach(to: 5, increasing: true, count: 3), [2, 3, 4])
        let last = line.stations.count - 1
        XCTAssertEqual(line.approach(to: last - 1, increasing: false, count: 3), [last])
    }

    func testApproachWrapsAroundTheLoop() {
        let line = Fixture.line("2호선", through: "강남")
        XCTAssertTrue(line.isLoop)
        let n = line.stations.count
        XCTAssertEqual(line.approach(to: 1, increasing: true, count: 3), [n - 2, n - 1, 0])
        XCTAssertEqual(line.approach(to: n - 1, increasing: false, count: 2), [1, 0])
    }

    func testNoRouteForSameOrUnknownStation() {
        XCTAssertTrue(RoutePlanner.options(from: "강남", to: "강남").isEmpty)
        XCTAssertTrue(RoutePlanner.options(from: "강남", to: "없는역").isEmpty)
    }

    /// 6호선 응암순환: 합정에서 역촌은 순환 방향으로만 갈 수 있고, 돌아올 때는 구산·응암을 거친다.
    func testEungamLoop() throws {
        let out = try XCTUnwrap(RoutePlanner.options(from: "합정", to: "역촌").first)
        XCTAssertEqual(out.legs.count, 1)
        XCTAssertEqual(out.legs[0].stops, 8)
        XCTAssertEqual(out.legs[0].line.label(increasing: out.legs[0].increasing, from: out.legs[0].board), "응암순환 방면")

        let back = try XCTUnwrap(RoutePlanner.options(from: "역촌", to: "합정").first)
        XCTAssertEqual(back.legs.reduce(0) { $0 + $1.stops }, 12)
    }

    func testBranchTrainsDoNotReachOtherBranch() throws {
        let line = Fixture.line("1호선", through: "오산", "신창")
        let suwon = try XCTUnwrap(line.index(ofStationNamed: "수원")), osan = try XCTUnwrap(line.index(ofStationNamed: "오산"))
        let increasing = osan > suwon
        XCTAssertFalse(line.trainReaches(Fixture.train("0507", terminus: "서동탄", at: suwon, increasing: increasing, express: false), dest: osan))
        XCTAssertTrue(line.trainReaches(Fixture.train("0611", terminus: "신창", at: suwon, increasing: increasing, express: false), dest: osan))
    }

    /// 역을 고르게 뽑아 서로 가는 길이 모두 나오고, 구간이 환승역에서 이어지는지 본다.
    func testSampledPairsAllHaveConnectedRoutes() {
        let names = StationDirectory.all.map(\.name).enumerated().filter { $0.offset % 37 == 0 }.map(\.element)
        XCTAssertGreaterThan(names.count, 10)
        for from in names {
            for to in names where from != to {
                let options = RoutePlanner.options(from: from, to: to)
                guard let route = options.first else {
                    XCTFail("\(from) → \(to): 경로 없음")
                    continue
                }
                XCTAssertGreaterThan(route.seconds, 0)
                XCTAssertEqual(SubwayLine.transferKey(route.legs[0].boardName), SubwayLine.transferKey(from))
                XCTAssertEqual(SubwayLine.transferKey(route.legs[route.legs.count - 1].destName), SubwayLine.transferKey(to))
                for (a, b) in zip(route.legs, route.legs.dropFirst()) {
                    XCTAssertEqual(SubwayLine.transferKey(a.destName), SubwayLine.transferKey(b.boardName), "\(from) → \(to)")
                }
            }
        }
    }
}
