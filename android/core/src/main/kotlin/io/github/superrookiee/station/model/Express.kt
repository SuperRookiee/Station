package io.github.superrookiee.station.model

import java.time.Instant

// 급행 열차가 어떤 역에 서는지 판별한다.
// 코레일 노선은 시각표의 열차 번호로 어느 급행 계통인지 알 수 있다. 번호를 모르는 열차는 행선지로 계통을 좁힌 뒤
// 남은 계통이 모두 서는 역만 "선다"고 본다. 확신할 수 없으면 사용자가 확인하도록 표시한다.
object Express {
    enum class Stop {
        // 선다
        STOPS,

        // 열차에 따라 서기도 하고 지나치기도 하는데, 이 열차가 어느 쪽인지 알 수 없다
        UNCERTAIN,

        // 서지 않는다
        PASSES,

        // 이 노선의 급행 정차역 자료가 없다
        UNKNOWN;

        // 믿고 안내해도 되는지
        val isReliable: Boolean get() = this == STOPS
    }

    private class Pattern(
        val name: String,
        val kind: String,
        // 항상 서는 역
        val stations: Set<String>,
        // 일부 열차만 서는 역
        val partial: Set<String>,
        // 패턴의 양 끝 역
        val ends: Set<String>,
        val trains: Set<String>,
        val partialTrains: Map<String, ExpressData.Partial>,
    )

    private val byLine: Map<String, List<Pattern>> = run {
        val map = LinkedHashMap<String, MutableList<Pattern>>()
        for (p in ExpressData.patterns) {
            map.getOrPut(p.line) { mutableListOf() }.add(
                Pattern(
                    name = p.name,
                    kind = p.kind,
                    stations = p.stations.map(SubwayLine::normalize).toSet(),
                    partial = p.partial.map(SubwayLine::normalize).toSet(),
                    ends = listOfNotNull(p.stations.firstOrNull(), p.stations.lastOrNull()).map(SubwayLine::normalize).toSet(),
                    trains = p.trains,
                    partialTrains = p.partialTrains.mapKeys { SubwayLine.normalize(it.key) },
                ),
            )
        }
        map
    }

    fun hasPatterns(line: String): Boolean = byLine[line] != null

    // 시각표에서 급행으로 확인된 열차 번호인지.
    // 실시간 자료는 급행인데도 급행 표시(directAt)가 빠져 오는 열차가 있어, 번호로도 급행을 가려낸다.
    fun isTimetabled(number: String, line: String): Boolean = byLine[line]?.any { number in it.trains } ?: false

    // 이 급행 열차가 속할 수 있는 계통. 시각표에 있는 번호면 그 계통 하나이고(`known`),
    // 번호를 모르면 종류(특급·급행)와 행선지로 좁힌 것들이다.
    private fun patterns(train: Train, line: SubwayLine): Pair<Boolean, List<Pattern>> {
        var patterns = byLine[line.name]
        if (patterns.isNullOrEmpty()) return false to emptyList()
        patterns.firstOrNull { train.id in it.trains }?.let { return true to listOf(it) }

        // 특급과 급행은 정차역이 다르다. 같은 종류의 패턴이 있으면 그것만 본다.
        val kind = if (train.isLimited) "특급" else "급행"
        val sameKind = patterns.filter { it.kind == kind }
        if (sameKind.isNotEmpty()) patterns = sameKind

        // 행선지가 끝 역인 패턴이 있으면 그것만 본다. 없으면 행선지에 서는 패턴으로 좁힌다(중간 종착).
        val terminus = SubwayLine.normalize(train.terminus)
        val endsAtTerminus = patterns.filter { terminus in it.ends }
        if (endsAtTerminus.isNotEmpty()) patterns = endsAtTerminus
        val toTerminus = patterns.filter { terminus in it.stations || terminus in it.partial }
        if (toTerminus.isNotEmpty()) patterns = toTerminus
        return false to patterns
    }

    // 급행 열차의 계통 이름. 하나로 정해지지 않으면 null. 계통별 운행 시간을 고를 때 쓴다.
    fun patternName(train: Train, line: SubwayLine): String? {
        if (!train.isExpress) return null
        val found = patterns(train, line).second
        return if (found.size == 1) found[0].name else null
    }

    fun stop(train: Train, line: SubwayLine, station: String, now: Instant = Instant.now()): Stop {
        if (!train.isExpress) return Stop.STOPS
        val (known, patterns) = patterns(train, line)
        val first = patterns.firstOrNull() ?: return Stop.UNKNOWN
        val name = SubwayLine.normalize(station)

        // 시각표에 있는 번호면 그 계통의 정차역을 그대로 따른다.
        if (known) {
            if (name in first.stations) return Stop.STOPS
            if (name !in first.partial) return Stop.PASSES
            return first.partialTrains[name]?.let { resolve(train.id, it, now) } ?: Stop.UNCERTAIN
        }

        val always = patterns.count { name in it.stations }
        val sometimes = patterns.count { name in it.partial }
        if (always == patterns.size) return Stop.STOPS
        return if (always + sometimes == 0) Stop.PASSES else Stop.UNCERTAIN
    }

    // 일부 열차만 서는 역에 이 번호의 열차가 서는지.
    // 평일인지 휴일인지 아는 날은 그날의 시각표를 그대로 따른다.
    // 공휴일 목록이 없는 날의 월~금은 공휴일일 수 있으므로, 휴일 시각표와 어긋나는 번호는 확정하지 않는다.
    private fun resolve(number: String, partial: ExpressData.Partial, now: Instant): Stop = when (Holidays.dayType(now)) {
        Holidays.DayType.HOLIDAY -> when (number) {
            in partial.holidayStop -> Stop.STOPS
            in partial.holidayPass -> Stop.PASSES
            else -> Stop.UNCERTAIN
        }
        Holidays.DayType.WEEKDAY -> when (number) {
            in partial.weekdayStop -> Stop.STOPS
            in partial.weekdayPass -> Stop.PASSES
            else -> Stop.UNCERTAIN
        }
        Holidays.DayType.UNKNOWN -> when {
            number in partial.weekdayStop && number !in partial.holidayPass -> Stop.STOPS
            number in partial.weekdayPass && number !in partial.holidayStop -> Stop.PASSES
            else -> Stop.UNCERTAIN
        }
    }

    // 타는 역과 내리는 역을 함께 본 결과. 둘 중 나쁜 쪽을 따른다.
    fun stop(train: Train, leg: Leg, now: Instant = Instant.now()): Stop {
        val results = listOf(stop(train, leg.line, leg.boardName, now), stop(train, leg.line, leg.destName, now))
        return when {
            Stop.PASSES in results -> Stop.PASSES
            Stop.UNKNOWN in results -> Stop.UNKNOWN
            Stop.UNCERTAIN in results -> Stop.UNCERTAIN
            else -> Stop.STOPS
        }
    }
}
