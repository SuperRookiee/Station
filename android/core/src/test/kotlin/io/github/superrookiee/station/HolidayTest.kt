package io.github.superrookiee.station

import io.github.superrookiee.station.model.Holidays
import io.github.superrookiee.station.model.Holidays.DayType
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class HolidayTest {
    @Test
    fun dayTypes() {
        val cases = listOf(
            "2027-03-03 08:00" to DayType.WEEKDAY,
            "2027-03-06 10:00" to DayType.HOLIDAY,   // 토요일
            "2027-03-01 08:00" to DayType.HOLIDAY,   // 3.1절
            "2027-02-09 12:00" to DayType.HOLIDAY,   // 설날 대체공휴일
            "2027-09-15 12:00" to DayType.HOLIDAY,   // 추석
            "2027-03-02 00:40" to DayType.HOLIDAY,   // 3.1절 운행일의 막차
            "2027-03-02 05:30" to DayType.WEEKDAY,   // 그날 첫차부터는 평일
            "2027-03-08 01:00" to DayType.HOLIDAY,   // 월요일 새벽 1시는 일요일 운행일
            "2028-03-01 08:00" to DayType.UNKNOWN,   // 목록이 없는 해의 평일
            "2028-03-04 08:00" to DayType.HOLIDAY,   // 목록이 없어도 토요일은 휴일
        )
        for ((text, want) in cases) assertEquals(text, want, Holidays.dayType(Fixture.date(text)))
    }

    @Test
    fun listStaysInsideItsCoverage() {
        for (date in Holidays.dates) assertTrue(date, date >= Holidays.coveredFrom && date <= Holidays.coveredThrough)
    }
}
