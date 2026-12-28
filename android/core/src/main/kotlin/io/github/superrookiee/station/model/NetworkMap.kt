package io.github.superrookiee.station.model

import kotlin.math.hypot

// 노선도에 그릴 자료. 역은 실제 위치가 아니라 읽기 좋게 놓은 도식 좌표(`StationLayout`)에 둔다.
// 2호선이 원이고 나머지 노선은 가로·세로·대각선으로 잇는다. 원의 가운데가 원점, 동쪽이 +x, 남쪽이 +y다 (화면과 같은 방향).
// 좌표 1은 이웃한 역 사이의 간격쯤이다.
// `bends`의 열쇠는 "가|나"이고 값은 가에서 나로 가는 선이 꺾이는 점들이다.
class NetworkMap(lines: List<SubwayLine>, points: Map<String, Point>, bends: Map<String, List<Point>> = emptyMap()) {
    data class Point(val x: Double, val y: Double)

    data class Bounds(val x: Double, val y: Double, val width: Double, val height: Double)

    class Stop(
        val name: String,
        val point: Point,
        // 이 역에 서는 노선. 같은 노선의 지선은 하나로 친다.
        val lines: List<SubwayLine>,
        // 어느 계통의 첫 역이나 끝 역인지
        val isTerminal: Boolean,
    ) {
        val isTransfer: Boolean get() = lines.size > 1
    }

    // 이웃한 두 역 사이의 선 하나. 여러 노선이 같은 구간을 지나면 `of`가 그 수이고,
    // `slot`은 그 가운데 몇 번째인지다. 그릴 때 이 값만큼 옆으로 비켜 겹치지 않게 한다.
    // `via`는 a에서 b로 가다가 꺾이는 점들이고, 곧은 구간이면 비어 있다.
    data class Segment(val a: Point, val b: Point, val via: List<Point>, val slot: Int, val of: Int) {
        // 선을 그릴 때 차례로 이을 점
        val points: List<Point> get() = listOf(a) + via + b
    }

    // 노선 하나의 모든 선분. 지선끼리 겹치는 구간은 한 번만 들어 있다.
    class Track(val line: SubwayLine, val segments: List<Segment>)

    // 이름표를 먼저 붙일 순서로 놓은 역: 노선이 많이 만나는 역, 종점, 나머지.
    val stops: List<Stop>
    val tracks: List<Track>

    // 모든 역을 담는 네모
    val bounds: Bounds
    private val indexByName: Map<String, Int>

    init {
        val firstLine = LinkedHashMap<String, SubwayLine>()
        val stationLines = LinkedHashMap<String, MutableList<SubwayLine>>()
        val terminals = HashSet<String>()
        // 구간(두 역 이름을 가나다순으로 이은 것) → 양 끝 역, 그 구간을 지나는 노선 이름
        val pairEnds = LinkedHashMap<String, Pair<String, String>>()
        val pairUsers = HashMap<String, MutableList<String>>()

        for (line in lines) {
            firstLine.putIfAbsent(line.name, line)
            for (station in line.stations) {
                val known = stationLines.getOrPut(station) { mutableListOf() }
                if (known.none { it.name == line.name }) known.add(line)
            }
            if (!line.isLoop) {
                line.stations.firstOrNull()?.let(terminals::add)
                line.stations.lastOrNull()?.let(terminals::add)
            }
            val pairs = line.stations.zipWithNext().toMutableList()
            if (line.isLoop && line.stations.isNotEmpty()) pairs.add(line.stations.last() to line.stations.first())
            for ((x, y) in pairs) {
                if (x == y) continue
                val ends = if (x < y) x to y else y to x
                val key = ends.first + "|" + ends.second
                pairEnds.putIfAbsent(key, ends)
                val users = pairUsers.getOrPut(key) { mutableListOf() }
                if (line.name !in users) users.add(line.name)
            }
        }

        val segments = HashMap<String, MutableList<Segment>>()
        for ((key, ends) in pairEnds) {
            val a = points[ends.first] ?: continue
            val b = points[ends.second] ?: continue
            val users = pairUsers[key] ?: continue
            // 꺾이는 점은 어느 쪽에서 적었든 a에서 b로 가는 순서로 맞춘다.
            val via = bends["${ends.first}|${ends.second}"] ?: bends["${ends.second}|${ends.first}"]?.reversed() ?: emptyList()
            users.forEachIndexed { slot, name -> segments.getOrPut(name) { mutableListOf() }.add(Segment(a, b, via, slot, users.size)) }
        }
        tracks = firstLine.map { (name, line) -> Track(line, segments[name] ?: emptyList()) }

        stops = stationLines
            .mapNotNull { (name, stationLines) -> points[name]?.let { Stop(name, it, stationLines, name in terminals) } }
            .sortedWith(compareByDescending<Stop> { it.lines.size }.thenByDescending { it.isTerminal }.thenBy { it.name })
        indexByName = stops.withIndex().associate { it.value.name to it.index }

        bounds = if (stops.isEmpty()) {
            Bounds(0.0, 0.0, 0.0, 0.0)
        } else {
            val minX = stops.minOf { it.point.x }
            val maxX = stops.maxOf { it.point.x }
            val minY = stops.minOf { it.point.y }
            val maxY = stops.maxOf { it.point.y }
            Bounds(minX, minY, maxX - minX, maxY - minY)
        }
    }

    fun stop(named: String): Stop? = indexByName[named]?.let { stops[it] }

    // `point`에서 `radius` 안에 있는 가장 가까운 역. `allowed`가 거짓인 역은 건너뛴다.
    fun nearestStop(point: Point, radius: Double, allowed: (Stop) -> Boolean = { true }): Stop? {
        var best: Stop? = null
        var bestDistance = Double.POSITIVE_INFINITY
        for (stop in stops) {
            val distance = hypot(stop.point.x - point.x, stop.point.y - point.y)
            if (distance > radius || distance >= bestDistance || !allowed(stop)) continue
            best = stop
            bestDistance = distance
        }
        return best
    }

    companion object {
        val shared: NetworkMap by lazy { NetworkMap(SubwayLine.all, StationLayout.points, StationLayout.bends) }
    }
}
