package io.github.superrookiee.station.model

import java.time.Instant

// 열차 한 대의 위치. 좌표가 아니라 "어느 역에 대해 어떤 상태인지"로 표현된다.
data class Train(
    val id: String,
    val stationIndex: Int,
    val status: Status,
    val increasing: Boolean,
    val terminus: String,
    val isExpress: Boolean,
    // 급행 가운데 특급인지 (정차역이 더 적다)
    val isLimited: Boolean = false,
    val isLast: Boolean,
    val receivedAt: Instant?,
) {
    enum class Status(val text: String) {
        APPROACHING("접근 중"),
        ARRIVED("도착"),
        DEPARTED("출발"),
    }
}

// 승차역으로 오고 있는 열차와, 승차역까지 남은 정거장 수.
data class Candidate(
    val train: Train,
    val stops: Int,
    // 급행이 타는 역·내리는 역에 서는지. 일반 열차는 항상 `STOPS`
    val express: Express.Stop = Express.Stop.STOPS,
) {
    val id: String get() = train.id
}

object Boarding {
    // `leg`의 승차역으로 오고 있고 내릴 역까지 가는 열차들. 가까운 열차가 앞에 온다.
    fun candidates(trains: List<Train>, leg: Leg): List<Candidate> =
        trains.mapNotNull { train ->
            if (train.increasing != leg.increasing) return@mapNotNull null
            val d = leg.line.distance(train.stationIndex, leg.board, leg.increasing) ?: return@mapNotNull null
            if (leg.line.isLoop && d > leg.line.stations.size / 2) return@mapNotNull null
            if (d == 0 && train.status == Train.Status.DEPARTED) return@mapNotNull null   // 이미 승차역을 떠난 열차
            if (!leg.line.trainReaches(train, leg.dest)) return@mapNotNull null            // 다른 지선행이거나 중간 종착
            val express = Express.stop(train, leg)
            if (express == Express.Stop.PASSES) return@mapNotNull null                    // 타는 역이나 내릴 역에 서지 않는 급행
            Candidate(train, d, express)
        }.sortedBy { it.stops }
}
