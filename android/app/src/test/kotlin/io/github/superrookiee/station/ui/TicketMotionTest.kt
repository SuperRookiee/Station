package io.github.superrookiee.station.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TicketMotionTest {
    @Test fun releaseVelocityInBothDirections() {
        for (distance in listOf(-200f, 200f)) {
            val y = pageControlY(distance, distance * 4, 400)
            assertEquals(4f, y / 0.24f / 0.4f, 0.001f)
            assertEquals(0f, pageControlY(distance, -distance, 400), 0f)
        }
    }

    @Test fun pagerFollowsDragAndStopsAtEdges() {
        fun weights(selected: Int, offset: Float) = (0..2).map { pageWeight(it, selected, 3, offset) }
        assertEquals(listOf(0f, 0.75f, 0.25f), weights(1, 0.25f))
        assertEquals(listOf(0.5f, 0.5f, 0f), weights(1, -0.5f))
        assertEquals(weights(2, 0f), weights(1, 1f))
        assertEquals(listOf(1f, 0f, 0f), weights(0, -0.2f))
        assertEquals(listOf(0f, 0f, 1f), weights(2, 0.2f))
    }

    @Test fun releaseAtDestination() {
        assertEquals(0f, pageControlY(0f, 2000f, 400), 0f)
        assertTrue(pageControlY(1f, 2000f, 400) < 1f)
    }
}
