package io.github.superrookiee.station.model

import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

// 즐겨찾기에 둔 경로 하나와, 정해진 시각에 울릴 알림 설정.
@Serializable
data class FavoriteRoute(
    val id: String = UUID.randomUUID().toString(),
    val from: String,
    val to: String,
    // 거쳐 갈 역. 없으면 가장 빠른 길로 간다.
    val via: String? = null,
    val alarm: Boolean = false,
    val hour: Int = 8,
    val minute: Int = 0,
    // 알림을 울릴 요일. 달력 기준 1(일요일)…7(토요일)
    val weekdays: Set<Int> = setOf(2, 3, 4, 5, 6),
) {
    // "강남 → 잠실"
    val title: String get() = "$from → $to"

    // 같은 길인지. 환승역은 노선마다 이름이 달라도 같은 역으로 본다.
    fun matches(from: String, to: String, via: String?): Boolean {
        val key = SubwayLine::transferKey
        return key(this.from) == key(from) && key(this.to) == key(to) && this.via?.let(key) == via?.let(key)
    }

    // 한 줄 요약: 거치는 역과 알림 시각. 둘 다 없으면 null.
    val detail: String?
        get() = listOfNotNull(via?.let { "$it 경유" }, alarmSummary?.let { "$it 알림" }).takeIf { it.isNotEmpty() }?.joinToString(" · ")

    // "평일 오전 8:30"처럼 알림이 울리는 때를 줄여 적은 것. 알림을 꺼 두었으면 null.
    val alarmSummary: String?
        get() {
            if (!alarm || weekdays.isEmpty()) return null
            val days = when {
                weekdays == setOf(2, 3, 4, 5, 6) -> "평일"
                weekdays.size == 7 -> "매일"
                else -> weekdayOrder.filter { it in weekdays }.mapNotNull { weekdayNames[it] }.joinToString("·")
            }
            val period = if (hour < 12) "오전" else "오후"
            val shown = if (hour % 12 == 0) 12 else hour % 12
            return "$days $period $shown:${minute.toString().padStart(2, '0')}"
        }

    companion object {
        val weekdayOrder = listOf(2, 3, 4, 5, 6, 7, 1)
        val weekdayNames = mapOf(1 to "일", 2 to "월", 3 to "화", 4 to "수", 5 to "목", 6 to "금", 7 to "토")

        @Serializable
        private data class Old(
            val from: String,
            val to: String,
            val via: String? = null,
            val alarm: Boolean = false,
            val hour: Int,
            val minute: Int,
            val weekdays: Set<Int> = setOf(2, 3, 4, 5, 6),
        )

        private val lenient = Json { ignoreUnknownKeys = true }

        // 예전 버전이 저장해 둔 출근·퇴근 경로와 자주 가는 역을 경로로 옮긴다.
        // 역만 저장돼 있던 것은 출발역을 알 때만 옮길 수 있다.
        fun migrated(commutes: String?, stations: List<String>, departure: String?, known: (String) -> Boolean): List<FavoriteRoute> {
            val old = try {
                commutes?.let { lenient.decodeFromString(ListSerializer(Old.serializer()), it) } ?: emptyList()
            } catch (_: Exception) {
                emptyList()
            }
            val routes = old.map { FavoriteRoute(from = it.from, to = it.to, via = it.via, alarm = it.alarm, hour = it.hour, minute = it.minute, weekdays = it.weekdays) }
                .toMutableList()
            if (departure != null) {
                for (station in stations) {
                    if (SubwayLine.transferKey(station) == SubwayLine.transferKey(departure)) continue
                    if (routes.none { it.matches(departure, station, null) }) routes.add(FavoriteRoute(from = departure, to = station))
                }
            }
            return routes.filter { known(it.from) && known(it.to) && it.via?.let(known) != false }
        }
    }
}
