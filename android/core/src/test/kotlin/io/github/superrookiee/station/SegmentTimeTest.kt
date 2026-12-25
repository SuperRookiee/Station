package io.github.superrookiee.station

import io.github.superrookiee.station.model.SegmentTimeData
import io.github.superrookiee.station.model.SubwayLine
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SegmentTimeTest {
    @Test
    fun valuesArePlausible() {
        for ((key, seconds) in SegmentTimeData.seconds) assertTrue("$key: $seconds", seconds in 30..1200)
        for ((key, seconds) in SegmentTimeData.express) assertTrue("$key: $seconds", seconds in 30..1200)
    }

    // 2호선 한 바퀴는 실제로 87분쯤 걸린다.
    @Test
    fun line2LoopTakesAboutNinetyMinutes() {
        val line = SubwayLine.all.first { it.name == "2호선" && it.isLoop }
        val total = line.stations.indices.sumOf { line.secondsBetween(it, (it + 1) % line.stations.size) }
        assertTrue("${total / 60}분", total in 80.0 * 60..95.0 * 60)
    }

    // 코레일 시각표가 있는 노선은 모든 구간에 실제 운행 시간이 있어야 한다.
    @Test
    fun korailLinesAreFullyCovered() {
        val korail = setOf("1호선", "4호선", "경의중앙선", "경춘선", "수인분당선", "서해선")
        for (line in SubwayLine.all) {
            if (line.name !in korail || line.oneWay) continue
            for ((a, b) in line.stations.zipWithNext()) {
                val found = SegmentTimeData.seconds["${line.name}|$a|$b"] ?: SegmentTimeData.seconds["${line.name}|$b|$a"]
                assertNotNull("${line.name} $a–$b", found)
            }
        }
    }

    // 급행은 같은 구간을 일반 열차보다 빨리 간다. 시각표의 K1005는 용산→동인천을 48분에 간다.
    @Test
    fun expressIsFasterAndNearItsTimetable() {
        val line = Fixture.line("1호선", "용산", "동인천")
        val from = line.indexOf("용산")!!
        val to = line.indexOf("동인천")!!
        val express = Fixture.train("1005", "동인천", at = from, increasing = to > from)
        val normal = line.seconds(from, to, increasing = to > from)
        val fast = line.seconds(from, to, increasing = to > from, train = express)
        assertTrue(fast < normal)
        assertTrue("${fast / 60}분", fast in 43.0 * 60..53.0 * 60)
    }
}
