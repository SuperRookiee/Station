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
    val preferredKind: String? = null,
    // 승차권에 붙인 이름. 비워서 저장하면 "경로 1"처럼 차례로 붙인다(`named`).
    val name: String? = null,
) {
    // 화면에 적는 이름. 아직 이름이 없는 경로는 출발역과 도착역으로 대신한다.
    val label: String get() = name ?: title

    fun preference(fallback: RouteOption.Kind?): RouteOption.Kind? = RouteOption.Kind.of(preferredKind) ?: fallback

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

    // 오늘(`weekday`, 달력 기준 1…7) `minuteOfDay`에서 이 경로의 알림 시각까지 몇 분 떨어져 있는지. 오늘 울리는 알림이 없으면 null.
    fun alarmDistance(weekday: Int, minuteOfDay: Int): Int? =
        if (alarm && weekday in weekdays) kotlin.math.abs(minuteOfDay - (hour * 60 + minute)) else null

    companion object {
        val weekdayOrder = listOf(2, 3, 4, 5, 6, 7, 1)
        val weekdayNames = mapOf(1 to "일", 2 to "월", 3 to "화", 4 to "수", 5 to "목", 6 to "금", 7 to "토")

        // 이름이 없는 경로에 "경로 1", "경로 2"…를 붙인 목록. 이미 쓰인 이름은 건너뛴다.
        // 지운 경로의 번호를 다시 쓰더라도 남아 있는 이름과는 겹치지 않는다.
        fun named(routes: List<FavoriteRoute>): List<FavoriteRoute> {
            val result = routes.toMutableList()
            for (index in result.indices) {
                if (result[index].name == null) result[index] = result[index].copy(name = nextName(result))
            }
            return result
        }

        // 이름 없이 저장하면 붙을 이름: 아직 쓰이지 않은 가장 작은 번호의 "경로 N".
        // 경로의 수로 세지 않는다. "경로 1"의 이름을 바꿨으면 다음 경로가 다시 "경로 1"이 된다.
        // 편집 화면의 안내도 이 값을 써서, 안내한 이름과 실제로 붙는 이름이 어긋나지 않게 한다.
        fun nextName(routes: List<FavoriteRoute>): String {
            val used = routes.mapNotNull { it.name }.toSet()
            var number = 1
            while ("경로 $number" in used) number++
            return "경로 $number"
        }

        // `id`인 경로를 `index`번째 자리로 옮긴 목록. 그런 경로가 없으면 그대로 돌려준다.
        // `index`는 옮긴 뒤의 자리이고, 범위를 벗어나면 맨 앞이나 맨 뒤로 맞춘다.
        fun moved(routes: List<FavoriteRoute>, id: String, index: Int): List<FavoriteRoute> {
            val from = routes.indexOfFirst { it.id == id }
            if (from < 0) return routes
            val result = routes.toMutableList()
            val route = result.removeAt(from)
            result.add(index.coerceIn(0, result.size), route)
            return result
        }

        // 홈 맨 위의 승차권으로 올릴 경로.
        // 지금 있는 역에서 떠나는 경로를 먼저 보고, 그 안에서는 오늘 알림 시각이 지금과 가장 가까운 경로를 고른다.
        // 새로 기록하는 것 없이 이미 저장된 것만으로 "지금 탈 경로"을 짐작하려는 것이다. 비기면 목록의 순서를 따른다.
        fun featured(routes: List<FavoriteRoute>, departure: String?, weekday: Int, minuteOfDay: Int): FavoriteRoute? {
            val here = departure?.let(SubwayLine::transferKey)
            return routes.withIndex().minWithOrNull(
                compareBy<IndexedValue<FavoriteRoute>>(
                    { if (here != null && SubwayLine.transferKey(it.value.from) == here) 0 else 1 },
                    { it.value.alarmDistance(weekday, minuteOfDay) ?: Int.MAX_VALUE },
                    { it.index },
                ),
            )?.value
        }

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
