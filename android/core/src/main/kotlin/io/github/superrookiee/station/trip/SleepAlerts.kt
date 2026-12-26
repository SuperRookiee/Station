package io.github.superrookiee.station.trip

import io.github.superrookiee.station.model.Leg
import io.github.superrookiee.station.model.Train
import java.time.Instant
import kotlin.math.abs

// 열차 위치가 갱신돼도 이미 지난 수면 알림을 다시 예약하지 않도록 시각을 기억한다.
internal class SleepAlerts(private val notifier: TripNotifying) {
    companion object {
        const val LAST_WARNING = 20
    }

    private enum class Warning(val id: String) {
        THREE_STOPS("wake-three"), ONE_STOP("wake-one"), EARLY("wake-45"), LAST("wake-20");

        fun lead(leg: Leg, train: Train?, remaining: Int, normalWarning: Int): Double? = when (this) {
            EARLY -> 45.0
            LAST -> LAST_WARNING.toDouble()
            THREE_STOPS, ONE_STOP -> {
                val stops = if (this == THREE_STOPS) 3 else 1
                if (stops == normalWarning || stops >= remaining) null else leg.arrivalSeconds(stops, train)
            }
        }
    }

    private val scheduled = mutableMapOf<Warning, Instant>()

    fun cancel() {
        scheduled.clear()
        // 앱이 재시작되면 메모리에 없는 예약도 시스템에 남아 있을 수 있다.
        Warning.entries.forEach { notifier.cancel(it.id) }
    }

    fun update(state: TripState, normalWarning: Int, now: Instant) {
        val end = state.estimatedEnd ?: return
        for (warning in Warning.entries) {
            val old = scheduled[warning]
            if (old != null && old <= now) continue
            val lead = warning.lead(state.leg, state.train, state.stopsToLegEnd, normalWarning)
            if (lead == null || TripTracker.seconds(now, end) <= lead) {
                scheduled[warning] = now
                notifier.cancel(warning.id)
                continue
            }
            val due = end.minusMillis((lead * 1000).toLong())
            if (old != null && abs(TripTracker.seconds(old, due)) < 1) continue
            scheduled[warning] = due
            notifier.send(warning.id, "수면 모드 · ${state.leg.destName}역 ${if (state.isLastLeg) "하차" else "환승"} 준비",
                "예상 시각 기준입니다. 깨어 있다면 앱에서 추가 알림을 끄세요.", TripTracker.seconds(now, due))
        }
    }
}
