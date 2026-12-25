package io.github.superrookiee.station

import io.github.superrookiee.station.model.Express
import io.github.superrookiee.station.model.Express.Stop
import io.github.superrookiee.station.model.ExpressData
import io.github.superrookiee.station.model.SubwayLine
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// 급행이 어느 역에 서는지. 기대값은 코레일 시각표(2026년 8·9월 개정)와 운영사 안내에서 확인한 것이다.
class ExpressTest {
    private val weekday = Fixture.date("2027-03-03 08:00")     // 수요일, 공휴일 아님
    private val sunday = Fixture.date("2027-03-07 08:00")
    private val holiday = Fixture.date("2027-03-01 08:00")     // 월요일, 3.1절
    private val lateNight = Fixture.date("2027-03-02 00:40")   // 3.1절 운행일의 막차 시간
    private val beyond = Fixture.date("2028-03-01 08:00")      // 공휴일 목록이 없는 해의 수요일

    private fun stop(line: String, number: String, terminus: String, station: String, now: Instant): Stop =
        Express.stop(Fixture.train(number, terminus), Fixture.line(line), station, now)

    private class Case(val line: String, val number: String, val terminus: String, val station: String, val want: Stop)

    @Test
    fun numberedTrainsFollowTheirTimetable() {
        val cases = listOf(
            Case("1호선", "1182", "용산", "부평", Stop.STOPS),            // 경인선 급행
            Case("1호선", "1179", "동인천", "도화", Stop.PASSES),
            Case("1호선", "1603", "인천", "덕계", Stop.STOPS),            // 경원선 급행
            Case("1호선", "1603", "인천", "녹양", Stop.PASSES),
            Case("1호선", "1909", "천안", "안양", Stop.STOPS),            // 경부선 급행
            Case("1호선", "1909", "천안", "평택지제", Stop.PASSES),
            Case("1호선", "1902", "서울역", "영등포", Stop.STOPS),        // 서울역 급행: 서울역행만 영등포에 선다
            Case("1호선", "1945", "천안", "영등포", Stop.PASSES),
            Case("1호선", "1902", "서울역", "용산", Stop.PASSES),
            Case("4호선", "4402", "불암산", "수리산", Stop.PASSES),
            Case("4호선", "4402", "불암산", "사당", Stop.STOPS),
            Case("4호선", "4402", "불암산", "진접", Stop.PASSES),         // 급행은 불암산까지만 다닌다
            Case("수인분당선", "6300", "왕십리", "영통", Stop.PASSES),
            Case("수인분당선", "6300", "왕십리", "기흥", Stop.STOPS),
            Case("수인분당선", "6350", "오이도", "송도", Stop.PASSES),
            Case("경의중앙선", "5702", "문산", "지평", Stop.STOPS),
            Case("경의중앙선", "5702", "문산", "금릉", Stop.STOPS),
            Case("경의중앙선", "5702", "문산", "수색", Stop.PASSES),
            Case("경의중앙선", "5851", "팔당", "팔당", Stop.STOPS),       // 중앙선 급행 가운데 팔당에 서는 한 대
            Case("경의중앙선", "5853", "용문", "팔당", Stop.PASSES),
            Case("경의중앙선", "2501", "서울역", "금릉", Stop.PASSES),
            Case("경의중앙선", "2501", "서울역", "디지털미디어시티", Stop.STOPS),
            Case("경춘선", "8401", "춘천", "신내", Stop.STOPS),
            Case("경춘선", "8401", "춘천", "굴봉산", Stop.PASSES),
        )
        for (c in cases) {
            assertEquals("${c.line} ${c.number} ${c.terminus}행 → ${c.station}", c.want, stop(c.line, c.number, c.terminus, c.station, weekday))
        }
    }

    @Test
    fun unnumberedTrainsAreNarrowedByTerminus() {
        assertEquals(Stop.STOPS, stop("9호선", "t", "중앙보훈병원", "신논현", weekday))
        assertEquals(Stop.PASSES, stop("9호선", "t", "중앙보훈병원", "증미", weekday))
        assertEquals(Stop.PASSES, stop("9호선", "t", "중앙보훈병원", "개화", weekday))
        assertEquals(Stop.PASSES, stop("1호선", "t", "동인천", "도화", weekday))
        assertEquals("번호를 모르면 일부 정차역은 확정하지 않는다", Stop.UNCERTAIN, stop("1호선", "t", "신창", "금천구청", weekday))
        assertEquals(Stop.PASSES, stop("공항철도", "t", "인천공항2터미널", "홍대입구", weekday))
        assertEquals("급행 자료가 없는 노선", Stop.UNKNOWN, stop("2호선", "t", "성수", "강남", weekday))
    }

    @Test
    fun ordinaryTrainAlwaysStops() {
        val train = Fixture.train("0764", "병점", express = false)
        assertEquals(Stop.STOPS, Express.stop(train, Fixture.line("1호선", "병점"), "직산"))
    }

    // 금천구청·의왕은 평일 일부 열차만 서고 휴일에는 모두 지난다.
    @Test
    fun partialStopsDependOnDayType() {
        assertEquals(Stop.STOPS, stop("1호선", "1903", "천안", "금천구청", weekday))
        assertEquals(Stop.PASSES, stop("1호선", "1909", "천안", "금천구청", weekday))
        assertEquals(Stop.STOPS, stop("1호선", "1906", "청량리", "의왕", weekday))
        assertEquals(Stop.PASSES, stop("1호선", "1906", "청량리", "의왕", sunday))
        assertEquals(Stop.PASSES, stop("1호선", "1906", "청량리", "의왕", holiday))
        assertEquals("공휴일 다음 날 새벽은 전날 운행일이다", Stop.PASSES, stop("1호선", "1906", "청량리", "의왕", lateNight))
        assertEquals("공휴일을 모르는 날의 평일은 확정하지 않는다", Stop.UNCERTAIN, stop("1호선", "1906", "청량리", "의왕", beyond))
    }

    // 실시간 자료에 급행 표시 없이 오는 급행(1265, 1184)을 번호로 가려낸다.
    @Test
    fun timetabledNumbers() {
        assertTrue(Express.isTimetabled("1265", "1호선"))
        assertTrue(Express.isTimetabled("1184", "1호선"))
        assertFalse("일반 열차", Express.isTimetabled("0764", "1호선"))
        assertFalse("급행 시각표에 있어도 지나는 역이 없는 구로–용산 열차", Express.isTimetabled("1402", "1호선"))
        assertFalse(Express.isTimetabled("1265", "2호선"))
        assertFalse("숫자가 아닌 열차 번호", Express.isTimetabled("가짜1003", "1호선"))
    }

    @Test
    fun patternNames() {
        val line = Fixture.line("경의중앙선", "용문")
        assertEquals("중앙선 급행", Express.patternName(Fixture.train("5853", "용문"), line))
        assertEquals("경의선 급행", Express.patternName(Fixture.train("5701", "팔당"), line))
        assertNull(Express.patternName(Fixture.train("5101", "용문", express = false), line))
    }

    // 자료 점검

    @Test
    fun noNumberBelongsToTwoPatterns() {
        val owner = HashMap<String, String>()
        for (pattern in ExpressData.patterns) {
            for (number in pattern.trains) {
                val key = pattern.line + "|" + number
                assertNull("$key: ${owner[key]} / ${pattern.name}", owner[key])
                owner[key] = pattern.name
            }
        }
    }

    @Test
    fun patternStationsExistOnTheirLine() {
        for (pattern in ExpressData.patterns) {
            val lines = SubwayLine.all.filter { it.name == pattern.line }
            assertFalse(pattern.line, lines.isEmpty())
            for (station in pattern.stations + pattern.partial) {
                assertTrue("${pattern.name}: $station", lines.any { it.indexOf(station) != null })
            }
            assertTrue(pattern.name, pattern.partial.toSet().containsAll(pattern.partialTrains.keys))
        }
    }
}
