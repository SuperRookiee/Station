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

    /// 내릴 역에서 정차하는 시간은 도착 시각에 포함하지 않는다.
    func arrivalSeconds(remaining: Int, train: Train? = nil) -> TimeInterval {
        line.seconds(along: Array(path.suffix(remaining + 1)), by: train) - SubwayLine.dwellSeconds
    }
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

/// 같은 출발·도착역에 대해 고를 수 있는 경로 하나.
struct RouteOption: Identifiable {
    enum Kind: String {
        case fastest, fewestTransfers

        var title: String {
            switch self {
            case .fastest: "가장 빠른 경로"
            case .fewestTransfers: "환승 적은 경로"
            }
        }
    }

    let kind: Kind
    let legs: [Leg]
    /// 열차를 기다리는 시간을 뺀 예상 소요 시간(초)
    let seconds: Double
    var id: Kind { kind }
    var transfers: Int { legs.count - 1 }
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

    /// 환승 적은 경로가 가장 빠른 경로보다 이만큼(초) 넘게 느리면 선택지로 내놓지 않는다.
    static let maxExtraSeconds = 20.0 * 60

    /// 두 구간 사이를 갈아타는 데 드는 시간(초)
    static func transferSeconds(from a: Leg, to b: Leg) -> Double {
        Double(transferSeconds + a.line.extraTransferSeconds + b.line.extraTransferSeconds)
    }

    /// 경로 전체의 예상 소요 시간(초). 첫 열차를 기다리는 시간은 들어 있지 않다.
    static func seconds(for legs: [Leg]) -> Double {
        legs.reduce(0) { $0 + $1.line.seconds(along: $1.path) }
            + zip(legs, legs.dropFirst()).reduce(0) { $0 + transferSeconds(from: $1.0, to: $1.1) }
    }

    /// 고를 수 있는 경로들. 맨 앞은 항상 가장 빠른 경로이고, 환승이 더 적으면서 많이 느리지 않은 경로가 있으면 뒤에 붙는다.
    /// `via`를 주면 그 역을 거쳐 가는 경로만 찾는다.
    static func options(from: String, to: String, via: String? = nil) -> [RouteOption] {
        guard let fast = plan(from: from, to: to, via: via) else { return [] }
        let fastest = RouteOption(kind: .fastest, legs: fast, seconds: seconds(for: fast))
        // 환승에 아주 큰 값을 매기면 환승 횟수가 가장 적은 경로 가운데 가장 빠른 것이 나온다.
        guard fast.count > 1, let few = plan(from: from, to: to, via: via, transferPenalty: 1_000_000), few.count < fast.count else { return [fastest] }
        let fewest = RouteOption(kind: .fewestTransfers, legs: few, seconds: seconds(for: few))
        return fewest.seconds - fastest.seconds <= maxExtraSeconds ? [fastest, fewest] : [fastest]
    }

    /// 사용자가 기준을 고른 적이 없을 때 권하는 경로. 환승 한 번을 줄이는 데 3분 이하만 더 걸리면 환승 적은 쪽을 권한다.
    static func suggestedKind(among options: [RouteOption]) -> RouteOption.Kind {
        guard options.count > 1 else { return .fastest }
        let extra = options[1].seconds - options[0].seconds
        let saved = Double(options[0].transfers - options[1].transfers)
        return extra <= saved * 180 ? .fewestTransfers : .fastest
    }

    /// 경유역을 거치는 경로. 출발역→경유역, 경유역→도착역을 따로 찾아 잇는다.
    /// 경유역에서 같은 열차를 그대로 타고 가면 되는 경우에는 두 구간을 하나로 합친다.
    static func plan(from: String, to: String, via: String?, transferPenalty: Int = 0) -> [Leg]? {
        guard let via else { return plan(from: from, to: to, transferPenalty: transferPenalty) }
        guard let first = plan(from: from, to: via, transferPenalty: transferPenalty),
              let second = plan(from: via, to: to, transferPenalty: transferPenalty) else { return nil }
        return join(first, second)
    }

    static func join(_ first: [Leg], _ second: [Leg]) -> [Leg] {
        guard let a = first.last, let b = second.first,
              a.line.id == b.line.id, a.increasing == b.increasing, a.dest == b.board,
              // 순환선에서 한 바퀴를 넘게 도는 경로는 합치지 않는다.
              Set(a.path).intersection(b.path.dropFirst()).isEmpty else { return first + second }
        let merged = Leg(line: a.line, increasing: a.increasing, path: a.path + b.path.dropFirst())
        return first.dropLast() + [merged] + second.dropFirst()
    }

    static func plan(from: String, to: String, transferPenalty: Int = 0) -> [Leg]? {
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
            for step in line.oneWay ? [1] : [1, -1] {
                var s = node.station + step
                if line.isLoop { s = (s + n) % n }
                if s >= 0 && s < n { relax(offsets[node.line] + s, Int(line.seconds(between: node.station, and: s))) }
            }
            for other in nodesByKey[SubwayLine.transferKey(line.stations[node.station])] ?? []
            // 한 방향 계통에서는 같은 역의 반대편(들어가는 쪽 ↔ 나오는 쪽)으로 갈아탈 수 있다.
            where nodes[other].line != node.line || (line.oneWay && other != current) {
                relax(other, transferPenalty + transferSeconds + line.extraTransferSeconds + lines[nodes[other].line].extraTransferSeconds)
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
            if let last = run.last,
               last.line != node.line || (lines[node.line].oneWay && node.station != last.station + 1) { flush(); run = [] }
            run.append(node)
        }
        flush()
        return legs.isEmpty ? nil : legs
    }
}
