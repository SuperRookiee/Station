package io.github.superrookiee.station.model

// 환승역에서 갈아타는 통로와 가장 가까운 칸·문을 찾는다.
object FastTransfer {
    private fun key(vararg parts: String): String = parts.joinToString("|") { SubwayLine.normalize(it) }

    // 갈아탈 방향까지 맞춘 표
    private val exact: Map<String, String> =
        FastTransferData.rows.associate { key(it.line, it.station, it.toward, it.to, it.toToward) to it.door }

    // 갈아탈 방향을 모를 때 쓰는 표. 방향에 따라 문이 달라지는 곳은 넣지 않는다.
    private val loose: Map<String, String> = run {
        val doors = HashMap<String, MutableSet<String>>()
        for (row in FastTransferData.rows) doors.getOrPut(key(row.line, row.station, row.toward, row.to)) { mutableSetOf() }.add(row.door)
        doors.filterValues { it.size == 1 }.mapValues { it.value.first() }
    }

    // `leg`를 타고 가다 `next`로 갈아탈 때 내리기 좋은 위치 ("3-2" = 3번째 칸 2번 문). 자료가 없으면 null.
    fun door(leg: Leg, next: Leg): String? {
        val line = leg.line
        val n = line.stations.size
        // 자료는 방향을 "환승역 다음 역"으로 적는다.
        var beyond = leg.dest + if (leg.increasing) 1 else -1
        if (line.isLoop) beyond = (beyond + n) % n
        if (beyond !in 0 until n || next.path.size <= 1) return null
        val toward = line.stations[beyond]
        val nextToward = next.line.stations[next.path[1]]
        return exact[key(line.name, leg.destName, toward, next.line.name, nextToward)]
            ?: loose[key(line.name, leg.destName, toward, next.line.name)]
    }

    // "3-2" → "3번째 칸 2번 문"
    fun describe(door: String): String {
        val parts = door.split("-")
        if (parts.size != 2) return door
        return "${parts[0]}번째 칸 ${parts[1]}번 문"
    }
}
