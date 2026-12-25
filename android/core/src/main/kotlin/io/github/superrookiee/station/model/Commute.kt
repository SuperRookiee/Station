package io.github.superrookiee.station.model

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// 출근·퇴근 경로와, 그 시각에 울릴 알림 설정.
@Serializable
data class Commute(
    val kind: Kind,
    val from: String,
    val to: String,
    // 거쳐 갈 역. 없으면 가장 빠른 길로 간다.
    val via: String? = null,
    val alarm: Boolean = false,
    val hour: Int,
    val minute: Int,
    // 알림을 울릴 요일. 달력 기준 1(일요일)…7(토요일)
    val weekdays: Set<Int> = setOf(2, 3, 4, 5, 6),
) {
    @Serializable
    enum class Kind(val title: String) {
        @SerialName("work")
        WORK("출근"),

        @SerialName("home")
        HOME("퇴근"),
    }

    val id: String get() = if (kind == Kind.WORK) "work" else "home"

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
    }
}
