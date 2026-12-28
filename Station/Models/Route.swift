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

    /// 내장된 역 목록에 있는 이름인지
    static func contains(_ station: String) -> Bool { linesByName[station] != nil }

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

        /// 경로를 고르는 탭에 작게 적는 이름
        var shortTitle: String {
            switch self {
            case .fastest: "최단 시간"
            case .fewestTransfers: "최소 환승"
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

    /// 한 노드에서 곧바로 갈 수 있는 곳 하나. 옆 역으로 가는 것과 같은 역의 다른 계통으로 갈아타는 것이 있다.
    private struct Edge {
        let to: Int
        /// 드는 시간(초). 갈아타는 간선에는 경로를 찾을 때 `transferPenalty`를 더한다.
        let cost: Int
        let isTransfer: Bool
    }

    /// 노드마다 나가는 간선. 역 이름을 다듬고 구간 시간을 찾는 일을 경로를 찾을 때마다 되풀이하지 않게 미리 만들어 둔다.
    /// 놓인 순서(뒤 역, 앞 역, 환승)는 비용이 같은 경로 가운데 어느 것이 뽑히는지를 정하므로 바꾸지 않는다.
    private static let edges: [[Edge]] = {
        let lines = SubwayLine.all
        return nodes.enumerated().map { id, node in
            let line = lines[node.line], n = line.stations.count
            var out: [Edge] = []
            for step in line.oneWay ? [1] : [1, -1] {
                var s = node.station + step
                if line.isLoop { s = (s + n) % n }
                if s >= 0 && s < n {
                    out.append(Edge(to: offsets[node.line] + s, cost: Int(line.seconds(between: node.station, and: s)), isTransfer: false))
                }
            }
            for other in nodesByKey[SubwayLine.transferKey(line.stations[node.station])] ?? []
            // 한 방향 계통에서는 같은 역의 반대편(들어가는 쪽 ↔ 나오는 쪽)으로 갈아탈 수 있다.
            where nodes[other].line != node.line || (line.oneWay && other != id) {
                out.append(Edge(to: other, cost: transferSeconds + line.extraTransferSeconds + lines[nodes[other].line].extraTransferSeconds,
                                isTransfer: true))
            }
            return out
        }
    }()

    /// 가장 작은 값부터 꺼내는 더미. 경로를 찾을 때 다음에 볼 노드를 고르는 데 쓴다.
    private struct MinHeap {
        private var items: [Int] = []

        mutating func push(_ value: Int) {
            items.append(value)
            var child = items.count - 1
            while child > 0 {
                let parent = (child - 1) / 2
                guard items[child] < items[parent] else { break }
                items.swapAt(child, parent)
                child = parent
            }
        }

        mutating func pop() -> Int? {
            guard let top = items.first else { return nil }
            let last = items.removeLast()
            guard !items.isEmpty else { return top }
            items[0] = last
            var parent = 0
            while true {
                let left = parent * 2 + 1, right = left + 1
                var least = parent
                if left < items.count && items[left] < items[least] { least = left }
                if right < items.count && items[right] < items[least] { least = right }
                guard least != parent else { break }
                items.swapAt(parent, least)
                parent = least
            }
            return top
        }
    }

    /// 한 번 찾은 경로들. 경로는 내장 자료로만 정해지므로 같은 물음의 답은 바뀌지 않는다.
    /// 화면은 다시 그릴 때마다 경로를 묻기 때문에, 그때마다 새로 찾지 않게 적어 둔다.
    private static var found: [String: [RouteOption]] = [:]
    /// 단축어나 테스트가 다른 스레드에서 물을 수 있어 잠근다.
    private static let foundLock = NSLock()
    /// 적어 두는 물음의 수. 넘으면 모두 비운다. 한 사람이 묻는 경로는 몇 가지뿐이라 넉넉한 값이다.
    private static let foundLimit = 200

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
        let key = "\(from)|\(to)" + (via.map { "|\($0)" } ?? "")
        foundLock.lock()
        let known = found[key]
        foundLock.unlock()
        if let known { return known }

        let options = search(from: from, to: to, via: via)
        foundLock.lock()
        if found.count >= foundLimit { found.removeAll(keepingCapacity: true) }
        found[key] = options
        foundLock.unlock()
        return options
    }

    private static func search(from: String, to: String, via: String?) -> [RouteOption] {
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

    /// 고를 수 있는 경로 가운데 안내에 쓸 것. 사용자가 고른 기준(`preference`)이 있으면 그것을, 없으면 `suggestedKind`를 따른다.
    /// 그 기준의 경로가 없으면 가장 빠른 경로다.
    static func preferred(among options: [RouteOption], preference: RouteOption.Kind?) -> RouteOption? {
        let kind = preference ?? suggestedKind(among: options)
        return options.first { $0.kind == kind } ?? options.first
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

        let count = nodes.count
        var dist = [Int](repeating: .max, count: count)
        var prev = [Int](repeating: -1, count: count)
        var reached = -1
        // 더미에는 거리와 노드 번호를 한 수로 묶어 넣는다. 거리가 같으면 번호가 작은 노드가 먼저 나오므로
        // 어느 경로가 뽑히는지가 늘 같다. (저장해 둔 안내를 되살릴 때 같은 경로가 다시 나와야 한다.)
        var heap = MinHeap()
        for s in starts {
            dist[s] = 0
            heap.push(s)
        }

        while let top = heap.pop() {
            let current = top % count
            // 더 짧은 길이 뒤에 들어와 낡은 항목은 버린다.
            guard top / count == dist[current] else { continue }
            if goals.contains(current) { reached = current; break }
            for edge in edges[current] {
                let cost = dist[current] + edge.cost + (edge.isTransfer ? transferPenalty : 0)
                if cost < dist[edge.to] {
                    dist[edge.to] = cost
                    prev[edge.to] = current
                    heap.push(cost * count + edge.to)
                }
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
