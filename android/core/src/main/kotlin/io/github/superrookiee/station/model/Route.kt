package io.github.superrookiee.station.model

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
    enum class Kind(val raw: String, val title: String) {
        FASTEST("fastest", "가장 빠른 경로"),
        FEWEST_TRANSFERS("fewestTransfers", "환승 적은 경로");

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

    // 두 구간 사이를 갈아타는 데 드는 시간(초)
    fun transferSeconds(from: Leg, to: Leg): Double =
        (TRANSFER_SECONDS + from.line.extraTransferSeconds + to.line.extraTransferSeconds).toDouble()

    // 경로 전체의 예상 소요 시간(초). 첫 열차를 기다리는 시간은 들어 있지 않다.
    fun seconds(legs: List<Leg>): Double =
        legs.sumOf { it.line.secondsAlong(it.path) } + legs.zipWithNext().sumOf { (a, b) -> transferSeconds(a, b) }

    // 고를 수 있는 경로들. 맨 앞은 항상 가장 빠른 경로이고, 환승이 더 적으면서 많이 느리지 않은 경로가 있으면 뒤에 붙는다.
    // `via`를 주면 그 역을 거쳐 가는 경로만 찾는다.
    fun options(from: String, to: String, via: String? = null): List<RouteOption> {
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

        val dist = IntArray(nodes.size) { Int.MAX_VALUE }
        val prev = IntArray(nodes.size) { -1 }
        val done = BooleanArray(nodes.size)
        for (s in starts) dist[s] = 0
        var reached = -1

        // 노드가 천 개 안팎이라 단순한 O(N²) 다익스트라로 충분하다.
        while (true) {
            var current = -1
            for (i in nodes.indices) {
                if (!done[i] && dist[i] != Int.MAX_VALUE && (current < 0 || dist[i] < dist[current])) current = i
            }
            if (current < 0) break
            if (current in goals) {
                reached = current
                break
            }
            done[current] = true

            val node = nodes[current]
            val line = lines[node.line]
            val n = line.stations.size
            fun relax(next: Int, cost: Int) {
                if (dist[current] + cost < dist[next]) {
                    dist[next] = dist[current] + cost
                    prev[next] = current
                }
            }
            for (step in if (line.oneWay) intArrayOf(1) else intArrayOf(1, -1)) {
                var s = node.station + step
                if (line.isLoop) s = (s + n) % n
                if (s in 0 until n) relax(offsets[node.line] + s, line.secondsBetween(node.station, s).toInt())
            }
            for (other in nodesByKey[SubwayLine.transferKey(line.stations[node.station])] ?: emptyList()) {
                // 한 방향 계통에서는 같은 역의 반대편(들어가는 쪽 ↔ 나오는 쪽)으로 갈아탈 수 있다.
                if (nodes[other].line != node.line || (line.oneWay && other != current)) {
                    relax(other, transferPenalty + TRANSFER_SECONDS + line.extraTransferSeconds + lines[nodes[other].line].extraTransferSeconds)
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
