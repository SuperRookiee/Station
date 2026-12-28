package io.github.superrookiee.station.model

import kotlin.math.roundToInt
import kotlinx.serialization.Serializable

// 안내를 끝까지 마친 탑승을 더해 둔 기록. 내 승차권 화면 맨 위의 승차권에 적는다.
// 어느 역을 다녔는지는 남기지 않고 합계만 둔다. 재미로 보는 숫자에 이동 경로까지 쌓아 둘 까닭이 없다.
@Serializable
data class RideLog(
    // 도착까지 안내를 마친 횟수
    val trips: Int = 0,
    // 지나온 역 수. 탄 역은 세지 않고 내린 역은 센다.
    val stations: Int = 0,
    val transfers: Int = 0,
    // 열차를 탄 시간. 실제로 걸린 시간이 아니라 경로의 운행 시간을 더한 어림값이다.
    val seconds: Double = 0.0,
    // 처음 기록한 때 (1970년부터의 밀리초)
    val since: Long? = null,
) {
    // 구간마다 지난 역 수(`stops`)와 운행 시간으로 탑승 하나를 더한다.
    fun adding(stops: List<Int>, seconds: Double, now: Long): RideLog {
        if (stops.isEmpty()) return this
        return copy(
            trips = trips + 1,
            stations = stations + stops.sum(),
            transfers = transfers + stops.size - 1,
            seconds = this.seconds + seconds,
            since = since ?: now,
        )
    }

    fun adding(legs: List<Leg>, now: Long): RideLog = adding(legs.map { it.stops }, RoutePlanner.seconds(legs), now)

    // 탄 시간을 "3시간 20분"처럼 적는다.
    val durationText: String
        get() {
            val minutes = (seconds / 60).roundToInt()
            if (minutes < 60) return "${minutes}분"
            return if (minutes % 60 == 0) "${minutes / 60}시간" else "${minutes / 60}시간 ${minutes % 60}분"
        }

    // 지나온 역을 2호선 순환선에 견준 한마디
    val remark: String
        get() = when {
            trips == 0 -> "첫 도착을 기다리는 중"
            stations < LOOP_STATIONS -> "2호선 한 바퀴까지 ${LOOP_STATIONS - stations}역"
            else -> "2호선을 ${stations / LOOP_STATIONS}바퀴 돈 셈"
        }

    companion object {
        // 2호선 순환선 한 바퀴의 역 수. 지나온 역을 실감 나는 크기로 바꿔 말하는 데 쓴다.
        const val LOOP_STATIONS = 43
    }
}
