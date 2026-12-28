package io.github.superrookiee.station.model

import java.util.PriorityQueue

// 한 노선 안에서 갈아타지 않고 가는 구간.
data class Leg(
    val line: SubwayLine,
    val increasing: Boolean,
    // 승차역부터 하차(환승)역까지의 역 인덱스
    val path: List<Int>,
) {
    val board: Int get() = path[0]
    val dest: Int get() = path[path.size - 1]
    val boardName: String get() = line.stations[board]
    val destName: String get() = line.stations[dest]
    val stops: Int get() = path.size - 1

    // 내릴 역에서 정차하는 시간은 도착 시각에 포함하지 않는다.
    fun arrivalSeconds(remaining: Int, train: Train? = null): Double =
        line.secondsAlong(path.takeLast(remaining + 1), train) - SubwayLine.DWELL_SECONDS
}

class StationEntry(val name: String, val lines: List<SubwayLine>) {
    // 초성만 뽑은 이름 ("강남" → "ㄱㄴ"). 초성 검색에 쓴다.
    val initials: String = Hangul.initials(name)
}

object Hangul {
    private const val LEADS = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"

    // 한글 음절은 첫소리로 바꾸고 나머지 글자는 그대로 둔다.
    fun initials(text: String): String = buildString {
        for (c in text) append(if (c in '\uAC00'..'\uD7A3') LEADS[(c.code - 0xAC00) / 588] else c)
    }

    // 완성된 글자 없이 첫소리 자음만 있는지
    fun isInitialsOnly(text: String): Boolean = text.isNotEmpty() && text.all { it in LEADS }
}

object StationDirectory {
    // 모든 노선의 역을 이름 기준으로 합친 목록. 환승역은 한 줄에 노선이 여러 개 붙는다.
    val all: List<StationEntry> by lazy {
        val lines = HashMap<String, MutableList<SubwayLine>>()
        for (line in SubwayLine.all) {
            for (station in line.stations) {
                val known = lines.getOrPut(station) { mutableListOf() }
                if (known.none { it.name == line.name }) known.add(line)
            }
        }
        lines.keys.sorted().map { StationEntry(it, lines.getValue(it)) }
    }

    private val linesByName: Map<String, List<SubwayLine>> by lazy { all.associate { it.name to it.lines } }

    fun lines(station: String): List<SubwayLine> = linesByName[station] ?: emptyList()

    fun contains(station: String): Boolean = linesByName.containsKey(station)

    fun search(query: String): List<StationEntry> {
        val q = query.replace(" ", "").removeSuffix("역")
        if (q.isEmpty()) return all
        val byInitials = Hangul.isInitialsOnly(q)
        val matches = all.filter { if (byInitials) it.initials.contains(q) else it.name.contains(q, ignoreCase = true) }
        // 앞 글자부터 맞는 역을 먼저 보여 준다.
        val (starts, rest) = matches.partition { (if (byInitials) it.initials else it.name).startsWith(q) }
        return starts + rest
    }
}

// 같은 출발·도착역에 대해 고를 수 있는 경로 하나.
data class RouteOption(
    val kind: Kind,
    val legs: List<Leg>,
    // 열차를 기다리는 시간을 뺀 예상 소요 시간(초)
    val seconds: Double,
) {
    // `raw`는 설정에 저장하는 이름이다. iOS 앱과 같은 값을 쓴다.
    // `shortTitle`은 경로를 고르는 탭에 작게 적는 이름이다.
    enum class Kind(val raw: String, val title: String, val shortTitle: String) {
        FASTEST("fastest", "가장 빠른 경로", "최단 시간"),
        FEWEST_TRANSFERS("fewestTransfers", "환승 적은 경로", "최소 환승");

        companion object {
            fun of(raw: String?): Kind? = entries.firstOrNull { it.raw == raw }
        }
    }

    val transfers: Int get() = legs.size - 1
}

// 역 이름 두 개로 환승을 포함한 최단 경로를 찾는다.
object RoutePlanner {
    // 환승 한 번의 비용(초). 걷는 시간과 다음 열차를 기다리는 시간을 합친 어림값이다.
    const val TRANSFER_SECONDS = 420

    // 환승 적은 경로가 가장 빠른 경로보다 이만큼(초) 넘게 느리면 선택지로 내놓지 않는다.
    const val MAX_EXTRA_SECONDS = 20.0 * 60

    private class Node(val line: Int, val station: Int)

    private val lines: List<SubwayLine> = SubwayLine.all

    private val nodes: List<Node> = lines.flatMapIndexed { i, line -> line.stations.indices.map { Node(i, it) } }

    // 각 계통의 첫 역이 `nodes`에서 차지하는 위치
    private val offsets: List<Int> = lines.runningFold(0) { sum, line -> sum + line.stations.size }

    // 환승 이름 → 그 역에 해당하는 모든 노드
    private val nodesByKey: Map<String, List<Int>> = run {
        val map = HashMap<String, MutableList<Int>>()
        nodes.forEachIndexed { id, node ->
            map.getOrPut(SubwayLine.transferKey(lines[node.line].stations[node.station])) { mutableListOf() }.add(id)
        }
        map
    }

    // 한 노드에서 곧바로 갈 수 있는 곳 하나. 옆 역으로 가는 것과 같은 역의 다른 계통으로 갈아타는 것이 있다.
    // `cost`는 드는 시간(초)이고, 갈아타는 간선에는 경로를 찾을 때 `transferPenalty`를 더한다.
    private class Edge(val to: Int, val cost: Int, val isTransfer: Boolean)

    // 노드마다 나가는 간선. 역 이름을 다듬고 구간 시간을 찾는 일을 경로를 찾을 때마다 되풀이하지 않게 미리 만들어 둔다.
    // 놓인 순서(뒤 역, 앞 역, 환승)는 비용이 같은 경로 가운데 어느 것이 뽑히는지를 정하므로 바꾸지 않는다.
    private val edges: List<List<Edge>> = nodes.mapIndexed { id, node ->
        val line = lines[node.line]
        val n = line.stations.size
        val out = ArrayList<Edge>()
        for (step in if (line.oneWay) intArrayOf(1) else intArrayOf(1, -1)) {
            var s = node.station + step
            if (line.isLoop) s = (s + n) % n
            if (s in 0 until n) out.add(Edge(offsets[node.line] + s, line.secondsBetween(node.station, s).toInt(), isTransfer = false))
        }
        for (other in nodesByKey[SubwayLine.transferKey(line.stations[node.station])] ?: emptyList()) {
            // 한 방향 계통에서는 같은 역의 반대편(들어가는 쪽 ↔ 나오는 쪽)으로 갈아탈 수 있다.
            if (nodes[other].line != node.line || (line.oneWay && other != id)) {
                out.add(Edge(other, TRANSFER_SECONDS + line.extraTransferSeconds + lines[nodes[other].line].extraTransferSeconds, isTransfer = true))
            }
        }
        out
    }

    // 한 번 찾은 경로들. 경로는 내장 자료로만 정해지므로 같은 물음의 답은 바뀌지 않는다.
    // 화면은 다시 그릴 때마다 경로를 묻기 때문에, 그때마다 새로 찾지 않게 적어 둔다.
    // 화면과 포그라운드 서비스가 다른 스레드에서 물을 수 있어 잠그고 쓴다.
    private val found = HashMap<String, List<RouteOption>>()

    // 적어 두는 물음의 수. 넘으면 모두 비운다. 한 사람이 묻는 경로는 몇 가지뿐이라 넉넉한 값이다.
    private const val FOUND_LIMIT = 200

    // 두 구간 사이를 갈아타는 데 드는 시간(초)
    fun transferSeconds(from: Leg, to: Leg): Double =
        (TRANSFER_SECONDS + from.line.extraTransferSeconds + to.line.extraTransferSeconds).toDouble()

    // 경로 전체의 예상 소요 시간(초). 첫 열차를 기다리는 시간은 들어 있지 않다.
    fun seconds(legs: List<Leg>): Double =
        legs.sumOf { it.line.secondsAlong(it.path) } + legs.zipWithNext().sumOf { (a, b) -> transferSeconds(a, b) }

    // 고를 수 있는 경로들. 맨 앞은 항상 가장 빠른 경로이고, 환승이 더 적으면서 많이 느리지 않은 경로가 있으면 뒤에 붙는다.
    // `via`를 주면 그 역을 거쳐 가는 경로만 찾는다.
    fun options(from: String, to: String, via: String? = null): List<RouteOption> {
        val key = "$from|$to" + (via?.let { "|$it" } ?: "")
        synchronized(found) { found[key] }?.let { return it }
        val options = search(from, to, via)
        synchronized(found) {
            if (found.size >= FOUND_LIMIT) found.clear()
            found[key] = options
        }
        return options
    }

    private fun search(from: String, to: String, via: String?): List<RouteOption> {
        val fast = plan(from, to, via) ?: return emptyList()
        val fastest = RouteOption(RouteOption.Kind.FASTEST, fast, seconds(fast))
        if (fast.size <= 1) return listOf(fastest)
        // 환승에 아주 큰 값을 매기면 환승 횟수가 가장 적은 경로 가운데 가장 빠른 것이 나온다.
        val few = plan(from, to, via, transferPenalty = 1_000_000)
        if (few == null || few.size >= fast.size) return listOf(fastest)
        val fewest = RouteOption(RouteOption.Kind.FEWEST_TRANSFERS, few, seconds(few))
        return if (fewest.seconds - fastest.seconds <= MAX_EXTRA_SECONDS) listOf(fastest, fewest) else listOf(fastest)
    }

    // 사용자가 기준을 고른 적이 없을 때 권하는 경로. 환승 한 번을 줄이는 데 3분 이하만 더 걸리면 환승 적은 쪽을 권한다.
    fun suggestedKind(options: List<RouteOption>): RouteOption.Kind {
        if (options.size <= 1) return RouteOption.Kind.FASTEST
        val extra = options[1].seconds - options[0].seconds
        val saved = (options[0].transfers - options[1].transfers).toDouble()
        return if (extra <= saved * 180) RouteOption.Kind.FEWEST_TRANSFERS else RouteOption.Kind.FASTEST
    }

    // 고를 수 있는 경로 가운데 안내에 쓸 것. 사용자가 고른 기준(`preference`)이 있으면 그것을, 없으면 `suggestedKind`를 따른다.
    // 그 기준의 경로가 없으면 가장 빠른 경로다.
    fun preferred(options: List<RouteOption>, preference: RouteOption.Kind?): RouteOption? {
        val kind = preference ?: suggestedKind(options)
        return options.firstOrNull { it.kind == kind } ?: options.firstOrNull()
    }

    // 경유역을 거치는 경로. 출발역→경유역, 경유역→도착역을 따로 찾아 잇는다.
    // 경유역에서 같은 열차를 그대로 타고 가면 되는 경우에는 두 구간을 하나로 합친다.
    fun plan(from: String, to: String, via: String?, transferPenalty: Int = 0): List<Leg>? {
        if (via == null) return direct(from, to, transferPenalty)
        val first = direct(from, via, transferPenalty) ?: return null
        val second = direct(via, to, transferPenalty) ?: return null
        return join(first, second)
    }

    fun join(first: List<Leg>, second: List<Leg>): List<Leg> {
        val a = first.lastOrNull()
        val b = second.firstOrNull()
        if (a == null || b == null || a.line.id != b.line.id || a.increasing != b.increasing || a.dest != b.board ||
            // 순환선에서 한 바퀴를 넘게 도는 경로는 합치지 않는다.
            a.path.toSet().intersect(b.path.drop(1).toSet()).isNotEmpty()
        ) {
            return first + second
        }
        val merged = Leg(a.line, a.increasing, a.path + b.path.drop(1))
        return first.dropLast(1) + merged + second.drop(1)
    }

    // 경유역 없이 두 역 사이의 가장 빠른 길.
    fun direct(from: String, to: String, transferPenalty: Int = 0): List<Leg>? {
        val fromKey = SubwayLine.transferKey(from)
        val toKey = SubwayLine.transferKey(to)
        if (fromKey == toKey) return null
        val starts = nodesByKey[fromKey] ?: return null
        val goals = nodesByKey[toKey] ?: return null

        val count = nodes.size
        val dist = IntArray(count) { Int.MAX_VALUE }
        val prev = IntArray(count) { -1 }
        var reached = -1
        // 더미에는 거리와 노드 번호를 한 수로 묶어 넣는다. 거리가 같으면 번호가 작은 노드가 먼저 나오므로
        // 어느 경로가 뽑히는지가 늘 같다. (저장해 둔 안내를 되살릴 때 같은 경로가 다시 나와야 한다.)
        val heap = PriorityQueue<Long>()
        for (s in starts) {
            dist[s] = 0
            heap.add(s.toLong())
        }

        while (true) {
            val top = heap.poll() ?: break
            val current = (top % count).toInt()
            // 더 짧은 길이 뒤에 들어와 낡은 항목은 버린다.
            if (top / count != dist[current].toLong()) continue
            if (current in goals) {
                reached = current
                break
            }
            for (edge in edges[current]) {
                val cost = dist[current] + edge.cost + if (edge.isTransfer) transferPenalty else 0
                if (cost < dist[edge.to]) {
                    dist[edge.to] = cost
                    prev[edge.to] = current
                    heap.add(cost.toLong() * count + edge.to)
                }
            }
        }

        if (reached < 0) return null
        val sequence = ArrayList<Node>()
        var cursor = reached
        while (cursor >= 0) {
            sequence.add(nodes[cursor])
            cursor = prev[cursor]
        }
        sequence.reverse()

        val legs = ArrayList<Leg>()
        var run = ArrayList<Node>()
        fun flush() {
            if (run.size <= 1) return
            val line = lines[run[0].line]
            val n = line.stations.size
            val delta = run[1].station - run[0].station
            val increasing = if (line.isLoop) delta == 1 || delta == -(n - 1) else delta > 0
            legs.add(Leg(line, increasing, run.map { it.station }))
        }
        for (node in sequence) {
            val last = run.lastOrNull()
            if (last != null && (last.line != node.line || (lines[node.line].oneWay && node.station != last.station + 1))) {
                flush()
                run = ArrayList()
            }
            run.add(node)
        }
        flush()
        return legs.ifEmpty { null }
    }
}
