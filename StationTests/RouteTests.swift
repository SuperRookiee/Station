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
