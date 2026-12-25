import XCTest
@testable import Station

/// 노선도에 그릴 자료: 역이 빠짐없이 놓이는지, 겹치는 구간을 한 번만 그리는지.
final class NetworkMapTests: XCTestCase {
    private let map = NetworkMap.shared

    func testEveryStationIsOnTheMap() {
        for line in SubwayLine.all {
            for station in line.stations {
                XCTAssertNotNil(map.stop(named: station), "\(line.name) \(station)")
            }
        }
        XCTAssertEqual(map.stops.count, Set(SubwayLine.all.flatMap(\.stations)).count)
        XCTAssertEqual(map.tracks.count, Set(SubwayLine.all.map(\.name)).count, "지선은 같은 노선으로 묶는다")
    }

    func testSharedTrunkIsDrawnOnce() throws {
        // 1호선의 여러 계통은 연천부터 구로까지 같은 선로를 달린다. 그 구간이 계통 수만큼 겹쳐 들어가면 안 된다.
        var pairs: Set<String> = []
        for line in SubwayLine.all where line.name == "1호선" {
            for (a, b) in zip(line.stations, line.stations.dropFirst()) where a != b {
                pairs.insert(a < b ? "\(a)|\(b)" : "\(b)|\(a)")
            }
        }
        let track = try XCTUnwrap(map.tracks.first { $0.line.name == "1호선" })
        XCTAssertEqual(track.segments.count, pairs.count)
    }

    func testLoopLineIsClosed() throws {
        let loop = try XCTUnwrap(SubwayLine.all.first { $0.isLoop })
        let track = try XCTUnwrap(map.tracks.first { $0.line.name == loop.name })
        let first = try XCTUnwrap(map.stop(named: loop.stations[0])).point
        let last = try XCTUnwrap(map.stop(named: loop.stations[loop.stations.count - 1])).point
        XCTAssertTrue(track.segments.contains { ($0.a == first && $0.b == last) || ($0.a == last && $0.b == first) },
                      "순환선은 끝 역과 첫 역도 잇는다")
    }

    func testLinesSharingAStretchGetTheirOwnSlots() {
        // 같은 두 역 사이를 지나는 노선들은 서로 다른 자리(slot)를 받아 나란히 그려진다.
        var slots: [String: Set<Int>] = [:]
        var sizes: [String: Int] = [:]
        for track in map.tracks {
            for segment in track.segments where segment.of > 1 {
                let key = "\(segment.a)|\(segment.b)"
                XCTAssertTrue(slots[key, default: []].insert(segment.slot).inserted, "\(track.line.name)이(가) 남의 자리에 겹친다")
                sizes[key] = segment.of
            }
        }
        XCTAssertFalse(slots.isEmpty, "함께 달리는 구간이 하나도 없을 수는 없다 (회기–청량리 등)")
        for (key, used) in slots { XCTAssertEqual(used.count, sizes[key]) }
    }

    func testPositionsFollowTheCompass() throws {
        let cityHall = try XCTUnwrap(map.stop(named: "시청")).point
        XCTAssertLessThan(hypot(cityHall.x, cityHall.y), 1, "원점은 서울시청이다")
        let gangnam = try XCTUnwrap(map.stop(named: "강남")).point
        XCTAssertGreaterThan(gangnam.x, 0, "강남은 시청의 동쪽")
        XCTAssertGreaterThan(gangnam.y, 0, "강남은 시청의 남쪽 (아래가 +y)")
        XCTAssertEqual(hypot(gangnam.x - cityHall.x, gangnam.y - cityHall.y), 8.9, accuracy: 0.6, "시청에서 강남까지 9km쯤")
        let north = NetworkMap.project(lat: NetworkMap.origin.lat + 1, lon: NetworkMap.origin.lon)
        XCTAssertEqual(north.y, -110.57, accuracy: 0.01)
    }

    func testFindsTheNearestStation() throws {
        let gangnam = try XCTUnwrap(map.stop(named: "강남")).point
        let near = CGPoint(x: gangnam.x + 0.1, y: gangnam.y - 0.1)
        XCTAssertEqual(map.stop(nearest: near, within: 0.5)?.name, "강남")
        XCTAssertNil(map.stop(nearest: near, within: 0.5) { $0.name != "강남" }, "걸러 낸 역은 고르지 않는다")
        XCTAssertNil(map.stop(nearest: CGPoint(x: 500, y: 500), within: 1))
    }
}
