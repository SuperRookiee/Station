import Foundation

/// 한 노선 안에서 갈아타지 않고 가는 구간.
struct Leg {
    let line: SubwayLine
    let increasing: Bool
    /// 승차역부터 하차(환승)역까지의 역 인덱스
    let path: [Int]

    var board: Int { path[0] }
    var dest: Int { path[path.count - 1] }
    var boardName: String { line.stations[board] }
    var destName: String { line.stations[dest] }
    var stops: Int { path.count - 1 }
}

struct StationEntry: Identifiable {
    let name: String
    let lines: [SubwayLine]
    /// 초성만 뽑은 이름 ("강남" → "ㄱㄴ"). 초성 검색에 쓴다.
    let initials: String
    var id: String { name }

    init(name: String, lines: [SubwayLine]) {
        self.name = name
        self.lines = lines
        initials = Hangul.initials(of: name)
    }
}

enum Hangul {
    private static let leads = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")

    /// 한글 음절은 첫소리로 바꾸고 나머지 글자는 그대로 둔다.
    static func initials(of text: String) -> String {
        String(text.unicodeScalars.map { scalar -> Character in
            guard (0xAC00...0xD7A3).contains(scalar.value) else { return Character(scalar) }
            return leads[Int(scalar.value - 0xAC00) / 588]
        })
    }

    /// 완성된 글자 없이 첫소리 자음만 있는지
    static func isInitialsOnly(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { leads.contains($0) }
    }
}

enum StationDirectory {
    /// 모든 노선의 역을 이름 기준으로 합친 목록. 환승역은 한 줄에 노선이 여러 개 붙는다.
    static let all: [StationEntry] = {
        var lines: [String: [SubwayLine]] = [:]
        for line in SubwayLine.all {
            for station in line.stations where !(lines[station] ?? []).contains(where: { $0.name == line.name }) {
                lines[station, default: []].append(line)
            }
        }
        return lines.keys.sorted().map { StationEntry(name: $0, lines: lines[$0] ?? []) }
    }()

    private static let linesByName: [String: [SubwayLine]] = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0.lines) })

    static func lines(of station: String) -> [SubwayLine] { linesByName[station] ?? [] }

    static func search(_ query: String) -> [StationEntry] {
        let q = query.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "역", with: "", options: [.anchored, .backwards])
        guard !q.isEmpty else { return all }
        let byInitials = Hangul.isInitialsOnly(q)
        let matches = all.filter { byInitials ? $0.initials.contains(q) : $0.name.localizedCaseInsensitiveContains(q) }
        // 앞 글자부터 맞는 역을 먼저 보여 준다.
        let starts = { (e: StationEntry) in (byInitials ? e.initials : e.name).hasPrefix(q) }
        return matches.filter(starts) + matches.filter { !starts($0) }
    }
}

/// 역 이름 두 개로 환승을 포함한 최단 경로를 찾는다.
enum RoutePlanner {
    /// 환승 한 번의 비용(초). 걷는 시간과 다음 열차를 기다리는 시간을 합친 어림값이다.
    static let transferSeconds = 420

    private struct Node {
        let line: Int
        let station: Int
    }

    private static let nodes: [Node] = SubwayLine.all.enumerated().flatMap { i, line in
        line.stations.indices.map { Node(line: i, station: $0) }
    }
    /// 각 계통의 첫 역이 `nodes`에서 차지하는 위치
    private static let offsets: [Int] = SubwayLine.all.reduce(into: [0]) { $0.append($0.last! + $1.stations.count) }
    /// 환승 이름 → 그 역에 해당하는 모든 노드
    private static let nodesByKey: [String: [Int]] = {
        var map: [String: [Int]] = [:]
        for (id, node) in nodes.enumerated() {
            map[SubwayLine.transferKey(SubwayLine.all[node.line].stations[node.station]), default: []].append(id)
        }
        return map
    }()

    static func plan(from: String, to: String) -> [Leg]? {
        let lines = SubwayLine.all
        let fromKey = SubwayLine.transferKey(from), toKey = SubwayLine.transferKey(to)
        guard fromKey != toKey, let starts = nodesByKey[fromKey], let goals = nodesByKey[toKey] else { return nil }

        var dist = [Int](repeating: .max, count: nodes.count)
        var prev = [Int](repeating: -1, count: nodes.count)
        var done = [Bool](repeating: false, count: nodes.count)
        for s in starts { dist[s] = 0 }
        var reached = -1

        // 노드가 천 개 안팎이라 단순한 O(N²) 다익스트라로 충분하다.
        while true {
            var current = -1
            for i in nodes.indices where !done[i] && dist[i] != .max && (current < 0 || dist[i] < dist[current]) { current = i }
            guard current >= 0 else { break }
            if goals.contains(current) { reached = current; break }
            done[current] = true

            let node = nodes[current], line = lines[node.line], n = line.stations.count
            func relax(_ next: Int, _ cost: Int) {
                if dist[current] + cost < dist[next] {
                    dist[next] = dist[current] + cost
                    prev[next] = current
                }
            }
            for step in [1, -1] {
                var s = node.station + step
                if line.isLoop { s = (s + n) % n }
                if s >= 0 && s < n { relax(offsets[node.line] + s, Int(line.secondsPerStop)) }
            }
            for other in nodesByKey[SubwayLine.transferKey(line.stations[node.station])] ?? [] where nodes[other].line != node.line {
                relax(other, transferSeconds)
            }
        }

        guard reached >= 0 else { return nil }
        var sequence: [Node] = []
        var cursor = reached
        while cursor >= 0 { sequence.append(nodes[cursor]); cursor = prev[cursor] }
        sequence.reverse()

        var legs: [Leg] = []
        var run: [Node] = []
        func flush() {
            guard run.count > 1 else { return }
            let line = lines[run[0].line], n = line.stations.count
            let delta = run[1].station - run[0].station
            let increasing = line.isLoop ? (delta == 1 || delta == -(n - 1)) : delta > 0
            legs.append(Leg(line: line, increasing: increasing, path: run.map(\.station)))
        }
        for node in sequence {
            if let last = run.last, last.line != node.line { flush(); run = [] }
            run.append(node)
        }
        flush()
        return legs.isEmpty ? nil : legs
    }
}
