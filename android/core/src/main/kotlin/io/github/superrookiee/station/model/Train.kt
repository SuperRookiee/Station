package io.github.superrookiee.station.model

import java.time.Duration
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

    // 열차가 지금 상태(어느 역에 진입·도착·출발)가 된 때. 서버가 그 소식을 받은 시각이며, 없거나 믿기 어려우면 `now`다.
    fun since(now: Instant): Instant {
        val received = receivedAt ?: return now
        val age = Duration.between(received, now).toMillis() / 1000.0
        return if (age in 0.0..600.0) received else now
    }

    // "도착"이라고만 알려졌지만 시간이 지나 이미 역을 떠났을 열차인지.
    fun hasLeftPlatform(now: Instant): Boolean =
        status == Status.ARRIVED && Duration.between(since(now), now).toMillis() / 1000.0 > PLATFORM_SECONDS

    companion object {
        // 역에 도착했다고 알려진 열차가 이 시간이 지나도록 그대로면 이미 떠난 것으로 본다.
        // 수인분당선 같은 코레일 노선은 "출발"을 알려 주지 않아, 다음 역에 들어설 때까지 몇 분이고 "도착"으로 남는다.
        // 소식이 서버에 들어와 앱에 닿기까지 30초쯤 걸리고 열차는 30초쯤 서 있으므로, 그 둘을 더한 값이다.
        const val PLATFORM_SECONDS = 60.0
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
    // `leg`의 승차역으로 오고 있어 지금 가도 탈 수 있고, 내릴 역까지 가는 열차들. 가까운 열차가 앞에 온다.
    fun candidates(trains: List<Train>, leg: Leg, now: Instant = Instant.now()): List<Candidate> {
        // 시발역에서는 열차가 떠날 때까지 오래 서 있으므로, 선 지 오래됐다고 떠난 것으로 보지 않는다.
        val waitsAtBoard = !leg.line.isLoop && (leg.board == 0 || leg.board == leg.line.stations.size - 1)
        return trains.mapNotNull { train ->
            if (train.increasing != leg.increasing) return@mapNotNull null
            val d = leg.line.distance(train.stationIndex, leg.board, leg.increasing) ?: return@mapNotNull null
            if (leg.line.isLoop && d > leg.line.stations.size / 2) return@mapNotNull null
            if (d == 0 && (train.status == Train.Status.DEPARTED || (!waitsAtBoard && train.hasLeftPlatform(now)))) return@mapNotNull null   // 이미 승차역을 떠난 열차
            if (!leg.line.trainReaches(train, leg.dest)) return@mapNotNull null            // 다른 지선행이거나 중간 종착
            val express = Express.stop(train, leg)
            if (express == Express.Stop.PASSES) return@mapNotNull null                    // 타는 역이나 내릴 역에 서지 않는 급행
            Candidate(train, d, express)
        }.sortedBy { it.stops }
    }
}
