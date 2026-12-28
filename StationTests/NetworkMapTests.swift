import XCTest
@testable import Station

/// 노선도에 그릴 자료: 역이 빠짐없이 놓이는지, 겹치는 구간을 한 번만 그리는지, 도식 좌표가 제 모양인지.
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

    func testLoopLineIsDrawnAsACircle() throws {
        // 2호선 순환 계통의 역은 원점에서 같은 거리에, 역 순서대로 시계 방향으로 놓인다.
        let loop = try XCTUnwrap(SubwayLine.all.first { $0.isLoop })
        let points = try loop.stations.map { try XCTUnwrap(map.stop(named: $0)).point }
        let radius = hypot(points[0].x, points[0].y)
        XCTAssertGreaterThan(radius, 5)
        for (name, point) in zip(loop.stations, points) {
            XCTAssertEqual(hypot(point.x, point.y), radius, accuracy: 0.01, name)
        }
        let angles = points.map { atan2($0.x, -$0.y) }   // 맨 위가 0, 시계 방향으로 커진다.
        for (a, b) in zip(angles, angles.dropFirst()) {
            let step = (b - a + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
            XCTAssertEqual(step, 2 * .pi / Double(points.count), accuracy: 0.01)
        }
    }

    func testLayoutKeepsRoughDirections() throws {
        // 도식이어도 큰 방향은 실제와 같다: 강남은 시청의 남동쪽, 인천은 서쪽 끝, 의정부는 북쪽.
        let cityHall = try XCTUnwrap(map.stop(named: "시청")).point
        let gangnam = try XCTUnwrap(map.stop(named: "강남")).point
        XCTAssertGreaterThan(gangnam.x, cityHall.x)
        XCTAssertGreaterThan(gangnam.y, cityHall.y, "아래가 +y")
        XCTAssertEqual(try XCTUnwrap(map.stop(named: "인천")).point.x, map.bounds.minX, accuracy: 0.01)
        XCTAssertLessThan(try XCTUnwrap(map.stop(named: "의정부")).point.y, cityHall.y)
    }

    func testStationsDoNotSitOnTopOfEachOther() {
        // 점과 이름표가 겹쳐 누를 수 없게 되지 않도록, 어느 두 역도 간격의 절반보다 가깝지 않다.
        let stops = map.stops
        for (i, a) in stops.enumerated() {
            for b in stops[(i + 1)...] {
                XCTAssertGreaterThan(hypot(a.point.x - b.point.x, a.point.y - b.point.y), 0.6, "\(a.name) · \(b.name)")
            }
        }
    }

    func testBendsAreKeptInTravelOrder() throws {
        // 꺾이는 점은 "가|나"로 적은 방향과 상관없이 선분의 a에서 b로 가는 순서로 들어간다.
        let lines = SubwayLine.all.filter { $0.name == "1호선" }
        let a = CGPoint(x: 0, y: 0), b = CGPoint(x: 4, y: 2)
        let first = try XCTUnwrap(lines.first?.stations.first), second = try XCTUnwrap(lines.first?.stations.dropFirst().first)
        let corners = [CGPoint(x: 1, y: 0), CGPoint(x: 3, y: 2)]
        for key in ["\(first)|\(second)", "\(second)|\(first)"] {
            let forward = key.hasPrefix(first)
            let small = NetworkMap(lines: lines, points: [first: a, second: b], bends: [key: forward ? corners : corners.reversed()])
            let segment = try XCTUnwrap(small.tracks.first?.segments.first)
            XCTAssertEqual(segment.points, segment.a == a ? [a] + corners + [b] : [b] + corners.reversed() + [a], key)
        }
    }

    func testEveryBendBelongsToAnAdjacentPair() {
        // 생성 자료의 꺾이는 점이 실제로 이웃한 두 역 사이에 걸려 있는지. 이름이 틀리면 선이 곧게 그려져 버린다.
        var pairs: Set<String> = []
        for line in SubwayLine.all {
            for (a, b) in zip(line.stations, line.stations.dropFirst()) { pairs.insert("\(a)|\(b)"); pairs.insert("\(b)|\(a)") }
        }
        for key in StationLayout.bends.keys { XCTAssertTrue(pairs.contains(key), key) }
        XCTAssertTrue(map.tracks.contains { $0.segments.contains { !$0.via.isEmpty } })
    }

    func testFindsTheNearestStation() throws {
        let gangnam = try XCTUnwrap(map.stop(named: "강남")).point
        let near = CGPoint(x: gangnam.x + 0.1, y: gangnam.y - 0.1)
        XCTAssertEqual(map.stop(nearest: near, within: 0.5)?.name, "강남")
        XCTAssertNil(map.stop(nearest: near, within: 0.5) { $0.name != "강남" }, "걸러 낸 역은 고르지 않는다")
        XCTAssertNil(map.stop(nearest: CGPoint(x: 500, y: 500), within: 1))
    }
}
