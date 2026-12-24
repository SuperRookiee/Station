import Foundation

/// 환승역에서 갈아타는 통로와 가장 가까운 칸·문을 찾는다.
enum FastTransfer {
    private static func key(_ parts: String...) -> String {
        parts.map(SubwayLine.normalize).joined(separator: "|")
    }

    /// 갈아탈 방향까지 맞춘 표
    private static let exact: [String: String] = {
        var map: [String: String] = [:]
        for (line, station, toward, to, toToward, door) in FastTransferData.rows {
            map[key(line, station, toward, to, toToward)] = door
        }
        return map
    }()

    /// 갈아탈 방향을 모를 때 쓰는 표. 방향에 따라 문이 달라지는 곳은 넣지 않는다.
    private static let loose: [String: String] = {
        var doors: [String: Set<String>] = [:]
        for (line, station, toward, to, _, door) in FastTransferData.rows {
            doors[key(line, station, toward, to), default: []].insert(door)
        }
        return doors.compactMapValues { $0.count == 1 ? $0.first : nil }
    }()

    /// `leg`를 타고 가다 `next`로 갈아탈 때 내리기 좋은 위치 ("3-2" = 3번째 칸 2번 문). 자료가 없으면 nil.
    static func door(from leg: Leg, to next: Leg) -> String? {
        let line = leg.line, n = line.stations.count
        // 자료는 방향을 "환승역 다음 역"으로 적는다.
        var beyond = leg.dest + (leg.increasing ? 1 : -1)
        if line.isLoop { beyond = (beyond + n) % n }
        guard beyond >= 0, beyond < n, next.path.count > 1 else { return nil }
        let toward = line.stations[beyond], nextToward = next.line.stations[next.path[1]]
        return exact[key(line.name, leg.destName, toward, next.line.name, nextToward)]
            ?? loose[key(line.name, leg.destName, toward, next.line.name)]
    }

    /// "3-2" → "3번째 칸 2번 문"
    static func describe(_ door: String) -> String {
        let parts = door.split(separator: "-")
        guard parts.count == 2 else { return door }
        return "\(parts[0])번째 칸 \(parts[1])번 문"
    }
}
