package io.github.superrookiee.station.model

// 한 노선의 운행 계통 하나와 그 역 순서. 역 목록의 인덱스가 곧 노선 위의 위치다.
// 지선이 있는 노선(1호선 인천·신창 등)은 계통마다 하나씩, 같은 `name`으로 만든다.
class SubwayLine(
    val id: String,
    // 서울시 API가 쓰는 노선 이름 (예: "2호선")
    val name: String,
    // 원래 노선 색 값 (0xRRGGBB). 화면에 쓸 색은 앱 쪽에서 이 값으로 만든다.
    val hex: Int,
    // 노선 배지에 넣는 짧은 이름
    val badge: String,
    val isLoop: Boolean,
    // 첫 역에서 끝 역 쪽으로만 달리는 계통. 6호선 응암순환처럼 한 방향으로만 도는 구간을 지나는 운행을
    // 한 줄로 편 것이라, 같은 역이 두 번(들어갈 때와 나올 때) 나올 수 있다.
    val oneWay: Boolean = false,
    // 인덱스가 증가하는 방향으로 달리는 열차의 API `updnLine` 값. 행선지로 방향을 알 수 없을 때만 쓴다.
    val increasingCode: Int,
    // 정거장 사이 평균 소요 시간(초). 구간별 자료가 없는 곳에 쓰는 어림값이다.
    val secondsPerStop: Double,
    // 이 노선으로 갈아타거나 이 노선에서 갈아탈 때 더 드는 시간(초). 승강장이 깊고 배차가 긴 노선에 둔다.
    val extraTransferSeconds: Int = 0,
    val stations: List<String>,
) {
    private val indexByName: Map<String, Int>
    private val positionsByName: Map<String, List<Int>>

    // i번째 역에서 다음 역까지 걸리는 시간(초). 순환선은 마지막 칸이 끝 역에서 첫 역까지다.
    // 자료가 있는 구간은 운행 시간에 정차 시간을 더한 값이고, 없는 구간은 `secondsPerStop`이다.
    private val segmentSeconds: List<Double>

    // 한 방향 계통에서 순환 구간으로 들어가기 직전 역의 위치 (응암). 여기까지는 "○○순환"행으로 달린다.
    val turnIndex: Int?

    // 노선 색 바탕 위에 검은 글씨를 올려야 하는지. 밝은 노선 색에서만 참이다.
    val darkTextOnBadge: Boolean get() = LineColor.usesDarkText(hex)

    init {
        val map = HashMap<String, Int>()
        val positions = HashMap<String, MutableList<Int>>()
        stations.forEachIndexed { i, s ->
            map[normalize(s)] = i
            positions.getOrPut(normalize(s)) { mutableListOf() }.add(i)
        }
        indexByName = map
        positionsByName = positions
        segmentSeconds = stations.indices.map { i ->
            val a = stations[i]
            val b = stations[(i + 1) % stations.size]
            val run = SegmentTimeData.seconds["$name|$a|$b"] ?: SegmentTimeData.seconds["$name|$b|$a"]
            run?.let { it + DWELL_SECONDS } ?: secondsPerStop
        }
        // 두 번 나오는 역 바로 뒤에 한 번만 나오는 역이 오는 첫 자리가 순환 구간의 입구다.
        turnIndex = if (oneWay) {
            stations.indices.toList().dropLast(1).firstOrNull { i ->
                positions[normalize(stations[i])]?.size == 2 && positions[normalize(stations[i + 1])]?.size == 1
            }
        } else {
            null
        }
    }

    fun indexOf(station: String): Int? = indexByName[normalize(station)]

    // 그 이름의 역이 놓인 모든 위치. 한 방향 계통에서만 둘일 수 있다.
    fun positionsOf(station: String): List<Int> = positionsByName[normalize(station)] ?: emptyList()

    // 한 방향 계통에서 열차가 지금 어느 위치인지. 같은 역이 두 번 나오면 행선지가 더 가까운 쪽으로 본다.
    // 행선지로 가릴 수 없으면 상·하행 코드(`outbound`: 끝 역 쪽으로 가는 열차)를 따른다.
    fun position(station: String, terminus: String, outbound: Boolean): Int? {
        val here = positionsOf(station)
        if (here.size <= 1) return here.firstOrNull()
        val ends = positionsOf(terminus)
        val gaps = here.map { h -> ends.filter { it >= h }.minOfOrNull { it - h } }
        val a = gaps[0]
        val b = gaps[1]
        if (a != null && b != null && a != b) return if (a < b) here[0] else here[1]
        if (a != null && b == null) return here[0]
        if (a == null && b != null) return here[1]
        return if (outbound) here[1] else here[0]
    }

    // `board`는 타는 역의 위치. 한 방향 계통은 어디서 타느냐에 따라 열차의 행선지 표기가 다르다.
    fun label(increasing: Boolean, board: Int? = null): String {
        if (isLoop) return if (increasing) "내선순환" else "외선순환"
        val turn = turnIndex
        if (turn != null && board != null && board <= turn) return "${stations[turn]}순환 방면"
        return "${stations[if (increasing) stations.size - 1 else 0]} 방면"
    }

    // `from`에서 `to`까지 해당 방향으로 몇 정거장인지. 그 방향으로 갈 수 없으면 null.
    fun distance(from: Int, to: Int, increasing: Boolean): Int? {
        val n = stations.size
        if (oneWay && !increasing) return null
        if (isLoop) return if (increasing) (to - from + n) % n else (from - to + n) % n
        val d = if (increasing) to - from else from - to
        return if (d >= 0) d else null
    }

    // 열차의 위치 소식이 이보다 묵으면 갱신이 늦는 것으로 본다(초).
    // 열차는 역에 닿을 때만 소식을 보내고 코레일 노선은 출발도 알리지 않으므로, 다음 역까지 가는 동안은 소식이 없는 것이 정상이다.
    // 거기에 정차 시간, 소식이 서버를 거쳐 오는 시간, 조회 간격을 `SILENCE_MARGIN`으로 더한다.
    fun silenceLimit(train: Train): Double {
        val n = stations.size
        var next = train.stationIndex + if (train.increasing) 1 else -1
        if (isLoop) next = (next + n) % n
        if (train.stationIndex !in stations.indices || next !in stations.indices) return SILENCE_MARGIN
        return SILENCE_MARGIN + secondsBetween(train.stationIndex, next)
    }

    // 이웃한 두 역 사이를 가는 데 걸리는 시간(초).
    // `pattern`(급행 계통 이름)을 주면, 그 계통의 급행 시각 자료가 있는 구간은 그 값을 쓴다.
    fun secondsBetween(a: Int, b: Int, pattern: String? = null): Double {
        val low = minOf(a, b)
        val high = maxOf(a, b)
        // 순환선에서 끝 역과 첫 역은 이웃이다.
        val i = if (isLoop && low == 0 && high == stations.size - 1) high else low
        if (pattern != null) {
            val from = stations[i]
            val to = stations[(i + 1) % stations.size]
            val express = SegmentTimeData.express["$name|$pattern|$from|$to"] ?: SegmentTimeData.express["$name|$pattern|$to|$from"]
            if (express != null) return express.toDouble()
        }
        return segmentSeconds[i]
    }

    // 역 위치를 차례로 지나는 데 걸리는 시간(초). 열차가 급행이면 그 급행 계통의 시각으로 잰다.
    fun secondsAlong(path: List<Int>, train: Train? = null): Double {
        val pattern = train?.let { Express.patternName(it, this) }
        return path.zipWithNext().sumOf { (a, b) -> secondsBetween(a, b, pattern) }
    }

    fun seconds(from: Int, to: Int, increasing: Boolean, train: Train? = null): Double =
        secondsAlong(path(from, to, increasing), train)

    fun path(from: Int, to: Int, increasing: Boolean): List<Int> {
        val d = distance(from, to, increasing) ?: return emptyList()
        val n = stations.size
        val sign = if (increasing) 1 else -1
        return (0..d).map { k ->
            val raw = from + k * sign
            if (isLoop) ((raw % n) + n) % n else raw
        }
    }

    // `board`역으로 들어오는 쪽의 역들을 먼 곳부터 `count`개까지. 노선 끝이면 있는 만큼만 준다.
    fun approach(board: Int, increasing: Boolean, count: Int): List<Int> {
        val n = stations.size
        val sign = if (increasing) 1 else -1
        return (count downTo 1).mapNotNull { k ->
            val raw = board - k * sign
            if (isLoop) ((raw % n) + n) % n else raw.takeIf { it in 0 until n }
        }
    }

    // 이 열차가 `dest`역까지 가는지. 같은 노선의 다른 계통(지선)과 중간 종착 열차를 걸러낸다.
    // 행선지를 어느 계통에서도 찾을 수 없으면 간다고 본다.
    fun trainReaches(train: Train, dest: Int): Boolean {
        if (isLoop) return true
        if (oneWay) {
            if (dest < train.stationIndex) return false
            val end = positionsOf(train.terminus).firstOrNull { it >= train.stationIndex } ?: return true
            // "○○순환"행은 순환 구간을 돌고 번호를 바꿔 끝 역 쪽으로 다시 나간다.
            return end >= dest || end == turnIndex
        }
        val current = stations[train.stationIndex]
        val destName = stations[dest]
        var terminusKnown = false
        for (route in all) {
            if (route.name != name || route.isLoop || route.oneWay) continue
            val t = route.indexOf(train.terminus) ?: continue
            terminusKnown = true
            val c = route.indexOf(current)
            val d = route.indexOf(destName)
            if (c != null && d != null &&
                route.distance(c, d, train.increasing) != null &&
                route.distance(d, t, train.increasing) != null
            ) {
                return true
            }
        }
        return !terminusKnown
    }

    private class Style(
        val color: Int,
        val badge: String,
        // 역 목록의 첫 역에서 멀어지는 방향의 `updnLine` 값
        val increasingCode: Int = 1,
        // 정거장 사이 평균 소요 시간(분)
        val minutes: Double = 2.0,
        // 환승에 더 드는 시간(분)
        val transferExtra: Double = 0.0,
    )

    companion object {
        // 실제 응답을 재 보면 방금 역에 닿은 열차의 소식도 1분 넘게 묵어 있다.
        const val SILENCE_MARGIN = 150.0

        // 구간별 자료에 더하는 역 정차 시간(초). 자료에는 달리는 시간만 들어 있다.
        const val DWELL_SECONDS = 30.0

        // API와 내장 데이터의 역 이름 표기 차이
        private val aliases = mapOf(
            "서울역" to "서울",
            "당고개" to "불암산",
            // 행선지로만 오는 표기
            "성수지선" to "성수",
            "신정지선" to "까치산",
            "응암순환" to "응암",
        )

        // 노선마다 이름이 다른 환승역을 하나로 묶는다.
        private val transferAliases = mapOf("이수" to "총신대입구")

        // 같은 노선 안에서 역을 찾을 때 쓰는 이름. ("총신대입구(이수)" → "총신대입구")
        fun normalize(raw: String): String {
            var s = raw
            val p = s.indexOf('(')
            if (p >= 0) s = s.substring(0, p)
            // API는 "4·19민주묘지"처럼 가운뎃점을 쓰기도 한다.
            s = s.replace("·", ".").trim()
            return aliases[s] ?: s
        }

        // 노선 사이 환승을 찾을 때 쓰는 이름.
        fun transferKey(raw: String): String {
            // 괄호로 노선을 밝힌 이름은 다른 노선의 동명이역과 다른 역이다. ("신촌(경의중앙)" ≠ 2호선 "신촌")
            if (raw.contains("(")) return raw
            val s = normalize(raw)
            return transferAliases[s] ?: s
        }

        private val styles = mapOf(
            "1호선" to Style(0x0B4086, "1", minutes = 2.5),
            "2호선" to Style(0x00A144, "2", increasingCode = 0),
            "3호선" to Style(0xED6A00, "3"),
            "4호선" to Style(0x009BD1, "4"),
            "5호선" to Style(0x764798, "5"),
            "6호선" to Style(0x71381D, "6"),
            "7호선" to Style(0x696E2E, "7"),
            "8호선" to Style(0xD72271, "8"),
            "9호선" to Style(0xA49E88, "9"),
            "경의중앙선" to Style(0x63C1B1, "경의중앙", minutes = 3.0),
            "공항철도" to Style(0x006090, "공항", minutes = 4.5),
            "경춘선" to Style(0x036450, "경춘", minutes = 4.0),
            "수인분당선" to Style(0xE1A40D, "수인분당", minutes = 2.5),
            "신분당선" to Style(0xC32D2F, "신분당", minutes = 3.0),
            "우이신설선" to Style(0xB9CB05, "우이신설", increasingCode = 0),
            "서해선" to Style(0x23AD40, "서해", minutes = 3.0),
            "경강선" to Style(0x1D2A54, "경강", minutes = 5.0),
            "신림선" to Style(0x6776B9, "신림"),
            "GTX-A" to Style(0x9A6292, "GTX-A", minutes = 5.0, transferExtra = 5.0),
        )

        // 내장된 모든 운행 계통. 역 목록은 `LineCatalog`(생성된 자료)에 있다.
        val all: List<SubwayLine> by lazy {
            LineCatalog.routes.mapIndexed { i, route ->
                val style = styles[route.line] ?: Style(0x888888, route.line)
                SubwayLine(
                    id = "${route.line}#$i",
                    name = route.line,
                    hex = style.color,
                    badge = style.badge,
                    isLoop = route.isLoop,
                    oneWay = route.oneWay,
                    increasingCode = style.increasingCode,
                    secondsPerStop = style.minutes * 60,
                    extraTransferSeconds = (style.transferExtra * 60).toInt(),
                    stations = route.stations,
                )
            }
        }
    }
}
