package io.github.superrookiee.station

import io.github.superrookiee.station.model.RideLog
import org.junit.Assert.assertEquals
import org.junit.Test

// 설정의 승차권에 적는 탑승 기록
class RideLogTest {
    private val now = 1_800_000_000_000L

    @Test
    fun addsUpARide() {
        // 5역을 가서 갈아탄 뒤 3역을 더 간 탑승
        val log = RideLog().adding(listOf(5, 3), 900.0, now)
        assertEquals(RideLog(trips = 1, stations = 8, transfers = 1, seconds = 900.0, since = now), log)
        assertEquals("15분", log.durationText)
    }

    @Test
    fun keepsTheFirstDay() {
        val log = RideLog().adding(listOf(4), 480.0, now).adding(listOf(4), 480.0, now + 86_400_000)
        assertEquals(2, log.trips)
        assertEquals(0, log.transfers)
        assertEquals(now, log.since)
    }

    @Test
    fun ignoresARideWithNoLegs() {
        assertEquals(RideLog(), RideLog().adding(emptyList<Int>(), 0.0, now))
    }

    @Test
    fun durationText() {
        assertEquals("0분", RideLog().durationText)
        assertEquals("1시간", RideLog(seconds = 3600.0).durationText)
        assertEquals("3시간 20분", RideLog(seconds = 12_000.0).durationText)
    }

    @Test
    fun remarkComparesWithLineTwo() {
        assertEquals("첫 도착을 기다리는 중", RideLog().remark)
        assertEquals("2호선 한 바퀴까지 35역", RideLog(trips = 1, stations = 8).remark)
        assertEquals("2호선을 1바퀴 돈 셈", RideLog(trips = 9, stations = 43).remark)
        assertEquals("2호선을 3바퀴 돈 셈", RideLog(trips = 30, stations = 130).remark)
    }
}
