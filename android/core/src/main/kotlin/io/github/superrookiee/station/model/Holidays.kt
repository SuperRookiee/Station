package io.github.superrookiee.station.model

import java.time.DayOfWeek
import java.time.Instant
import java.time.ZoneId

// 서울 시각으로 날짜를 다룬다.
object SeoulTime {
    val zone: ZoneId = ZoneId.of("Asia/Seoul")

    fun isSameDay(a: Instant, b: Instant): Boolean = a.atZone(zone).toLocalDate() == b.atZone(zone).toLocalDate()
}

// 열차가 평일 시각표로 다니는 날인지 휴일(토·일·공휴일) 시각표로 다니는 날인지 가린다.
//
// 공휴일은 해마다 정해지므로 아는 기간이 끝나면 목록을 더해야 한다. iOS 쪽 `Holidays.swift`와 같은 목록이다.
// 출처: 한국천문연구원 달력자료(월력요항) 2027년, astro.kasi.re.kr → 천문우주정보 → 달력자료.
// 나중에 정해지는 임시공휴일과 선거일은 들어 있지 않다.
object Holidays {
    enum class DayType { WEEKDAY, HOLIDAY, UNKNOWN }

    // 목록이 맞다고 볼 수 있는 기간 (양 끝 포함)
    const val coveredFrom = "2026-12-25"
    const val coveredThrough = "2027-12-31"

    // 공휴일과 대체공휴일. 토·일요일과 겹치는 날도 그대로 적었다.
    val dates: Set<String> = setOf(
        "2026-12-25",                                   // 기독탄신일
        "2027-01-01",                                   // 1월 1일
        "2027-02-06", "2027-02-07", "2027-02-08",       // 설날
        "2027-02-09",                                   // 대체공휴일(설날)
        "2027-03-01",                                   // 3.1절
        "2027-05-01", "2027-05-03",                     // 노동절, 대체공휴일
        "2027-05-05",                                   // 어린이날
        "2027-05-13",                                   // 부처님오신날
        "2027-06-06",                                   // 현충일
        "2027-07-17", "2027-07-19",                     // 제헌절, 대체공휴일
        "2027-08-15", "2027-08-16",                     // 광복절, 대체공휴일
        "2027-09-14", "2027-09-15", "2027-09-16",       // 추석
        "2027-10-03", "2027-10-04",                     // 개천절, 대체공휴일
        "2027-10-09", "2027-10-11",                     // 한글날, 대체공휴일
        "2027-12-25", "2027-12-27",                     // 기독탄신일, 대체공휴일
    )

    // 그 시각에 다니는 열차의 운행일 종류.
    // 자정을 넘겨 다니는 막차는 전날 시각표의 열차라서, 새벽 3시 전은 전날로 친다.
    fun dayType(at: Instant): DayType {
        val serviceDay = at.minusSeconds(3 * 3600).atZone(SeoulTime.zone).toLocalDate()
        if (serviceDay.dayOfWeek == DayOfWeek.SATURDAY || serviceDay.dayOfWeek == DayOfWeek.SUNDAY) return DayType.HOLIDAY
        val key = serviceDay.toString()   // yyyy-MM-dd
        if (key < coveredFrom || key > coveredThrough) return DayType.UNKNOWN
        return if (key in dates) DayType.HOLIDAY else DayType.WEEKDAY
    }
}
