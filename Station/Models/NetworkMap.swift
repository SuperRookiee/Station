import CoreGraphics
import Foundation

/// 노선도에 그릴 자료. 역은 실제 위치가 아니라 읽기 좋게 놓은 도식 좌표(`StationLayout`)에 둔다.
/// 2호선이 원이고 나머지 노선은 가로·세로·대각선으로 잇는다. 원의 가운데가 원점, 동쪽이 +x, 남쪽이 +y다 (화면과 같은 방향).
/// 좌표 1은 이웃한 역 사이의 간격쯤이다.
struct NetworkMap {
    struct Stop {
        let name: String
        let point: CGPoint
        /// 이 역에 서는 노선. 같은 노선의 지선은 하나로 친다.
        let lines: [SubwayLine]
        /// 어느 계통의 첫 역이나 끝 역인지
        let isTerminal: Bool
        var isTransfer: Bool { lines.count > 1 }
    }

    /// 이웃한 두 역 사이의 선 하나. 여러 노선이 같은 구간을 지나면 `of`가 그 수이고,
    /// `slot`은 그 가운데 몇 번째인지다. 그릴 때 이 값만큼 옆으로 비켜 겹치지 않게 한다.
    struct Segment {
        let a: CGPoint
        let b: CGPoint
        /// a에서 b로 가다가 꺾이는 점들. 곧은 구간이면 비어 있다.
        let via: [CGPoint]
        let slot: Int
        let of: Int
        /// 선을 그릴 때 차례로 이을 점. 노선도는 손가락을 따라 계속 다시 그리므로 그때마다 만들지 않게 적어 둔다.
        let points: [CGPoint]
        /// 이 선을 담는 네모 (노선도 좌표). 화면 밖의 선을 그리지 않고 건너뛰는 데 쓴다.
        let box: CGRect

        init(a: CGPoint, b: CGPoint, via: [CGPoint], slot: Int, of: Int) {
            self.a = a
            self.b = b
            self.via = via
            self.slot = slot
            self.of = of
            points = [a] + via + [b]
            let xs = points.map(\.x), ys = points.map(\.y)
            let minX = xs.min() ?? a.x, minY = ys.min() ?? a.y
            box = CGRect(x: minX, y: minY, width: (xs.max() ?? a.x) - minX, height: (ys.max() ?? a.y) - minY)
        }
    }

    /// 노선 하나의 모든 선분. 지선끼리 겹치는 구간은 한 번만 들어 있다.
    struct Track {
        let line: SubwayLine
        let segments: [Segment]
    }

    /// 이름표를 먼저 붙일 순서로 놓은 역: 노선이 많이 만나는 역, 종점, 나머지.
    let stops: [Stop]
    let tracks: [Track]
    /// 모든 역을 담는 네모
    let bounds: CGRect
    private let indexByName: [String: Int]

    static let shared = NetworkMap(lines: SubwayLine.all,
                                   points: StationLayout.points.mapValues { CGPoint(x: $0.x, y: $0.y) },
                                   bends: StationLayout.bends.mapValues { $0.map { CGPoint(x: $0.x, y: $0.y) } })

    /// `bends`의 열쇠는 "가|나"이고 값은 가에서 나로 가는 선이 꺾이는 점들이다.
    init(lines: [SubwayLine], points: [String: CGPoint], bends: [String: [CGPoint]] = [:]) {
        var lineOrder: [String] = []
        var firstLine: [String: SubwayLine] = [:]
        var stationLines: [String: [SubwayLine]] = [:]
        var terminals: Set<String> = []
        // 구간(두 역 이름을 가나다순으로 이은 것) → 그 구간을 지나는 노선 이름
        var pairOrder: [String] = []
        var pairEnds: [String: (String, String)] = [:]
        var pairUsers: [String: [String]] = [:]

        for line in lines {
            if firstLine[line.name] == nil {
                firstLine[line.name] = line
                lineOrder.append(line.name)
            }
            for station in line.stations where !(stationLines[station] ?? []).contains(where: { $0.name == line.name }) {
                stationLines[station, default: []].append(line)
            }
            if !line.isLoop {
                if let first = line.stations.first { terminals.insert(first) }
                if let last = line.stations.last { terminals.insert(last) }
            }
            var pairs = Array(zip(line.stations, line.stations.dropFirst()))
            if line.isLoop, let first = line.stations.first, let last = line.stations.last { pairs.append((last, first)) }
            for (x, y) in pairs where x != y {
                let ends = x < y ? (x, y) : (y, x)
                let key = ends.0 + "|" + ends.1
                if pairUsers[key] == nil {
                    pairOrder.append(key)
                    pairEnds[key] = ends
                }
                if !(pairUsers[key] ?? []).contains(line.name) { pairUsers[key, default: []].append(line.name) }
            }
        }

        var segments: [String: [Segment]] = [:]
        for key in pairOrder {
            guard let ends = pairEnds[key], let a = points[ends.0], let b = points[ends.1], let users = pairUsers[key] else { continue }
            // 꺾이는 점은 어느 쪽에서 적었든 a에서 b로 가는 순서로 맞춘다.
            let via = bends[ends.0 + "|" + ends.1] ?? bends[ends.1 + "|" + ends.0].map { Array($0.reversed()) } ?? []
            for (slot, name) in users.enumerated() {
                segments[name, default: []].append(Segment(a: a, b: b, via: via, slot: slot, of: users.count))
            }
        }
        tracks = lineOrder.compactMap { name in firstLine[name].map { Track(line: $0, segments: segments[name] ?? []) } }

        let all = stationLines.compactMap { name, lines in
            points[name].map { Stop(name: name, point: $0, lines: lines, isTerminal: terminals.contains(name)) }
        }
        stops = all.sorted {
            if $0.lines.count != $1.lines.count { return $0.lines.count > $1.lines.count }
            if $0.isTerminal != $1.isTerminal { return $0.isTerminal }
            return $0.name < $1.name
        }
        indexByName = Dictionary(uniqueKeysWithValues: stops.enumerated().map { ($1.name, $0) })

        let xs = stops.map(\.point.x), ys = stops.map(\.point.y)
        if let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() {
            bounds = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        } else {
            bounds = .zero
        }
    }

    func stop(named name: String) -> Stop? { indexByName[name].map { stops[$0] } }

    /// `point`에서 `radius` 안에 있는 가장 가까운 역. `allowed`가 거짓인 역은 건너뛴다.
    func stop(nearest point: CGPoint, within radius: CGFloat, where allowed: (Stop) -> Bool = { _ in true }) -> Stop? {
        var best: (stop: Stop, distance: CGFloat)?
        for stop in stops {
            let distance = hypot(stop.point.x - point.x, stop.point.y - point.y)
            guard distance <= radius, distance < (best?.distance ?? .infinity), allowed(stop) else { continue }
            best = (stop, distance)
        }
        return best?.stop
    }
}
