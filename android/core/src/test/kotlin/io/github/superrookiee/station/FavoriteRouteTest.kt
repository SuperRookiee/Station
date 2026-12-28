package io.github.superrookiee.station

import io.github.superrookiee.station.model.Barcode
import io.github.superrookiee.station.model.FavoriteRoute
import io.github.superrookiee.station.model.RouteOption.Kind
import kotlinx.serialization.json.Json
import kotlinx.serialization.encodeToString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// 즐겨찾기 경로: 같은 길을 알아보는지, 예전 자료를 옮기는지, 홈 맨 위에 어느 길을 올리는지.
class FavoriteRouteTest {
    @Test
    fun cardPreferenceSurvivesReloadWithoutChangingOtherCards() {
        val selected = FavoriteRoute(from = "강남", to = "혜화", preferredKind = Kind.FEWEST_TRANSFERS.raw)
        val other = FavoriteRoute(from = "삼성", to = "강남")
        val cards = Json.decodeFromString<List<FavoriteRoute>>(Json.encodeToString(listOf(selected, other)))
        assertEquals(Kind.FEWEST_TRANSFERS, cards[0].preference(Kind.FASTEST))
        assertEquals(Kind.FASTEST, cards[1].preference(Kind.FASTEST))
        assertNull(cards[1].preference(null))
    }

    @Test
    fun namesUnnamedRoutesInOrderWithoutReusingTakenNames() {
        val custom = FavoriteRoute(from = "강남", to = "혜화", name = "경로 1")
        val named = FavoriteRoute.named(listOf(FavoriteRoute(from = "삼성", to = "강남"), custom, FavoriteRoute(from = "잠실", to = "강남")))
        assertEquals(listOf("경로 2", "경로 1", "경로 3"), named.map { it.name })
        // 이미 붙은 이름은 다시 불러도 바뀌지 않는다.
        assertEquals(named, FavoriteRoute.named(named))
        assertEquals("강남 → 혜화", FavoriteRoute(from = "강남", to = "혜화").label)
        // "경로 1"의 이름을 바꾸면 그 번호가 비므로 다음 경로가 다시 "경로 1"이 된다.
        val renamed = FavoriteRoute(from = "강남", to = "혜화", name = "출근")
        assertEquals("경로 1", FavoriteRoute.nextName(listOf(renamed)))
        assertEquals(listOf("출근", "경로 1"), FavoriteRoute.named(listOf(renamed, FavoriteRoute(from = "잠실", to = "강남"))).map { it.name })
        assertEquals("경로 4", FavoriteRoute.nextName(named))
    }

    @Test
    fun barcodeDiffersByTicketAndStaysTheSame() {
        val a = Barcode.widths("강남-혜화")
        val b = Barcode.widths("강남-잠실")
        // iOS의 같은 테스트와 기대값이 같다. 두 쪽의 규칙이 어긋나면 여기서 드러난다.
        assertEquals(listOf(1, 1, 1, 1, 2, 4, 1, 1, 1, 2, 1, 2, 2, 1, 1, 1, 2, 2, 1, 1, 2, 1, 1, 1, 4, 1, 2, 3, 1, 1, 1), a)
        assertEquals(a, Barcode.widths("강남-혜화"))
        assertTrue(a != b)
        assertEquals(a.size, b.size)
        assertEquals(Barcode.guardBars, a.take(3))
        assertEquals(Barcode.guardBars, a.takeLast(3))
    }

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

    private val work = FavoriteRoute(from = "삼성", to = "강남", alarm = true, hour = 8, minute = 10)
    private val home = FavoriteRoute(from = "강남", to = "삼성", alarm = true, hour = 18, minute = 30)
    private val trip = FavoriteRoute(from = "삼성", to = "홍대입구")

    @Test
    fun featuresRoutesLeavingFromHereFirst() {
        // 알림 시각은 출근길이 더 가깝지만, 지금 강남에 있으면 강남에서 떠나는 길을 올린다. (2 = 월요일)
        assertEquals(home.id, FavoriteRoute.featured(listOf(work, home, trip), "강남", 2, 8 * 60)?.id)
    }

    @Test
    fun featuresTheAlarmClosestToNow() {
        val lunch = FavoriteRoute(from = "삼성", to = "잠실", alarm = true, hour = 12, minute = 0)
        assertEquals(work.id, FavoriteRoute.featured(listOf(trip, lunch, work), "삼성", 2, 8 * 60)?.id)
        assertEquals(lunch.id, FavoriteRoute.featured(listOf(trip, lunch, work), "삼성", 2, 11 * 60 + 30)?.id)
        // 토요일(7)에는 평일 알림이 울리지 않으므로 목록의 순서를 따른다.
        assertEquals(trip.id, FavoriteRoute.featured(listOf(trip, work), "삼성", 7, 8 * 60)?.id)
    }

    @Test
    fun featuresSomethingEvenWhenNothingLeavesFromHere() {
        assertEquals(home.id, FavoriteRoute.featured(listOf(trip, home), null, 2, 18 * 60)?.id)
        assertEquals(work.id, FavoriteRoute.featured(listOf(trip, work), "판교", 2, 13 * 60)?.id)
        assertNull(FavoriteRoute.featured(emptyList(), "삼성", 2, 8 * 60))
    }

    @Test
    fun movesARouteToItsNewPlace() {
        val routes = listOf(work, home, trip)
        assertEquals(listOf(home, trip, work), FavoriteRoute.moved(routes, work.id, 2))
        assertEquals(listOf(trip, work, home), FavoriteRoute.moved(routes, trip.id, 0))
        assertEquals(listOf(work, trip, home), FavoriteRoute.moved(routes, home.id, 2))
        // 범위를 벗어난 자리는 끝으로 맞추고, 모르는 경로는 건드리지 않는다.
        assertEquals(listOf(home, trip, work), FavoriteRoute.moved(routes, work.id, 9))
        assertEquals(listOf(home, work, trip), FavoriteRoute.moved(routes, home.id, -3))
        assertEquals(routes, FavoriteRoute.moved(routes, "없는 경로", 0))
    }
}
