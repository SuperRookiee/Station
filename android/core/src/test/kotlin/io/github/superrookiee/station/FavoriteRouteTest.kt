package io.github.superrookiee.station

import io.github.superrookiee.station.model.FavoriteRoute
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

// 즐겨찾기 경로: 같은 길을 알아보는지, 예전 자료를 옮기는지.
class FavoriteRouteTest {
    @Test
    fun matchesTheSameRouteOnly() {
        val route = FavoriteRoute(from = "강남", to = "잠실")
        assertTrue(route.matches("강남", "잠실", null))
        assertFalse(route.matches("잠실", "강남", null))
        assertFalse(route.matches("강남", "잠실", "건대입구"))
    }

    @Test
    fun movesOldCommutesAndStations() {
        val old = """[{"kind":"work","from":"강남","to":"잠실","alarm":true,"hour":8,"minute":10,"weekdays":[2,3]},{"kind":"home","from":"잠실","to":"없는역","hour":18,"minute":0}]"""
        val known = setOf("강남", "잠실", "홍대입구")
        val routes = FavoriteRoute.migrated(old, listOf("잠실", "홍대입구", "강남"), "강남", known::contains)
        assertEquals("없어진 역, 이미 있는 길, 출발역과 같은 역은 옮기지 않는다", listOf("강남 → 잠실", "강남 → 홍대입구"), routes.map { it.title })
        assertNotNull(routes[0].alarmSummary)
        assertEquals(listOf(8, 10), listOf(routes[0].hour, routes[0].minute))
        assertEquals(setOf(2, 3), routes[0].weekdays)
        assertTrue("출발역을 모르면 역만으로는 길을 만들 수 없다", FavoriteRoute.migrated(null, listOf("잠실"), null, known::contains).isEmpty())
    }
}
