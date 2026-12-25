package io.github.superrookiee.station

import io.github.superrookiee.station.model.LineColor
import io.github.superrookiee.station.model.SubwayLine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

// 노선 색 바탕 위에 올리는 글씨 색
class LineColorTest {
    @Test
    fun whiteContrastMatchesKnownValues() {
        assertEquals(21.0, LineColor.whiteContrast(0x000000), 0.01)
        assertEquals(1.0, LineColor.whiteContrast(0xFFFFFF), 0.01)
        assertEquals("수인분당선 노랑", 2.3, LineColor.whiteContrast(0xE0A000), 0.1)
    }

    @Test
    fun brightLinesGetDarkText() {
        val dark = SubwayLine.all.filter { it.darkTextOnBadge }.map { it.name }.toSet()
        assertEquals(setOf("3호선", "4호선", "9호선", "경의중앙선", "수인분당선", "우이신설선", "서해선"), dark)
    }

    // 어느 쪽 글씨를 쓰든 노선 색과의 대비가 3:1은 넘어야 한다.
    @Test
    fun everyLineKeepsReadableContrast() {
        for (line in SubwayLine.all) {
            val white = LineColor.whiteContrast(line.hex)
            // 검은 글씨의 대비는 21 / (흰 글씨 대비)
            val chosen = if (line.darkTextOnBadge) 21 / white else white
            assertTrue(line.name, chosen >= 3)
        }
    }
}
