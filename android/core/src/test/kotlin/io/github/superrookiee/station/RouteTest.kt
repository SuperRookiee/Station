package io.github.superrookiee.station

import io.github.superrookiee.station.model.Leg
import io.github.superrookiee.station.model.RouteOption.Kind
import io.github.superrookiee.station.model.RoutePlanner
import io.github.superrookiee.station.model.StationDirectory
import io.github.superrookiee.station.model.SubwayLine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class RouteTest {
    private fun names(legs: List<Leg>): List<String> = legs.flatMap { leg -> leg.path.map { leg.line.stations[it] } }

    @Test
    fun offersFastestAndFewestTransfers() {
        val options = RoutePlanner.options("강남", "혜화")
        assertEquals(listOf(Kind.FASTEST, Kind.FEWEST_TRANSFERS), options.map { it.kind })
        val fastest = options.first()
        val fewest = options.last()
        assertTrue(fewest.transfers < fastest.transfers)
        assertTrue(fewest.seconds >= fastest.seconds)
        assertTrue(fewest.seconds - fastest.seconds <= RoutePlanner.MAX_EXTRA_SECONDS)
    }

    // 고른 기준이 있으면 그 경로를, 없으면 권하는 경로를 쓴다. 그 기준의 경로가 없으면 가장 빠른 경로다.
    @Test
    fun preferredFollowsThePreferenceThenTheSuggestion() {
        val options = RoutePlanner.options("강남", "혜화")
        assertEquals(Kind.FEWEST_TRANSFERS, RoutePlanner.preferred(options, Kind.FEWEST_TRANSFERS)?.kind)
        assertEquals(Kind.FASTEST, RoutePlanner.preferred(options, Kind.FASTEST)?.kind)
        assertEquals(RoutePlanner.suggestedKind(options), RoutePlanner.preferred(options, null)?.kind)
        assertEquals(Kind.FASTEST, RoutePlanner.preferred(options.take(1), Kind.FEWEST_TRANSFERS)?.kind)
        assertEquals(null, RoutePlanner.preferred(emptyList(), null))
    }

    // 한 번 찾은 경로는 적어 두고 다시 쓴다. 다시 물어도 같은 답이고, 경유역만 다른 물음과 섞이지 않는다.
    @Test
    fun askingAgainGivesTheSameRoutes() {
        val first = RoutePlanner.options("서현", "강남", via = "수서")
        assertFalse(first.isEmpty())
        assertEquals(first, RoutePlanner.options("서현", "강남", via = "수서"))
        assertFalse(first.map { it.legs } == RoutePlanner.options("서현", "강남").map { it.legs })
    }

    // 경유역

    // 경유역이 같은 노선 위에 있으면 내리지 않고 그대로 타고 간다.
    @Test
    fun viaOnTheSameLineStaysOnTheTrain() {
        val option = RoutePlanner.options("서현", "선릉", via = "수서").first()
        assertEquals(1, option.legs.size)
        assertTrue("수서" in names(option.legs))
        assertEquals("선릉", option.legs[0].destName)
    }

    // 경유역을 거치도록 길이 바뀌고, 구간은 끊기지 않고 이어진다.
    @Test
    fun viaChangesTheRoute() {
        val direct = RoutePlanner.options("서현", "강남").first()
        val via = RoutePlanner.options("서현", "강남", via = "수서").first()
        assertFalse("수서" in names(direct.legs))
        assertTrue("수서" in names(via.legs))
        assertEquals("서현", via.legs.first().boardName)
        assertEquals("강남", via.legs.last().destName)
        for ((a, b) in via.legs.zipWithNext()) {
            assertEquals(SubwayLine.transferKey(a.destName), SubwayLine.transferKey(b.boardName))
        }
        assertTrue(via.seconds >= direct.seconds)
    }

    @Test
    fun noRouteThroughUnknownVia() {
        assertTrue(RoutePlanner.options("서현", "강남", via = "없는역").isEmpty())
    }

    // 노선 그림에 덧붙이는 역

    @Test
    fun approachStopsAtTheEndOfTheLine() {
        val line = Fixture.line("4호선", "혜화")
        assertEquals(listOf(0, 1), line.approach(2, increasing = true, count = 5))
        assertEquals(listOf(2, 3, 4), line.approach(5, increasing = true, count = 3))
        val last = line.stations.size - 1
        assertEquals(listOf(last), line.approach(last - 1, increasing = false, count = 3))
    }

    @Test
    fun approachWrapsAroundTheLoop() {
        val line = Fixture.line("2호선", "강남")
        assertTrue(line.isLoop)
        val n = line.stations.size
        assertEquals(listOf(n - 2, n - 1, 0), line.approach(1, increasing = true, count = 3))
        assertEquals(listOf(1, 0), line.approach(n - 1, increasing = false, count = 2))
    }

    @Test
    fun noRouteForSameOrUnknownStation() {
        assertTrue(RoutePlanner.options("강남", "강남").isEmpty())
        assertTrue(RoutePlanner.options("강남", "없는역").isEmpty())
    }

    // 6호선 응암순환: 합정에서 역촌은 순환 방향으로만 갈 수 있고, 돌아올 때는 구산·응암을 거친다.
    @Test
    fun eungamLoop() {
        val out = RoutePlanner.options("합정", "역촌").first()
        assertEquals(1, out.legs.size)
        assertEquals(8, out.legs[0].stops)
        assertEquals("응암순환 방면", out.legs[0].line.label(out.legs[0].increasing, out.legs[0].board))

        val back = RoutePlanner.options("역촌", "합정").first()
        assertEquals(12, back.legs.sumOf { it.stops })
    }

    @Test
    fun branchTrainsDoNotReachOtherBranch() {
        val line = Fixture.line("1호선", "오산", "신창")
        val suwon = line.indexOf("수원")!!
        val osan = line.indexOf("오산")!!
        val increasing = osan > suwon
        assertFalse(line.trainReaches(Fixture.train("0507", "서동탄", at = suwon, increasing = increasing, express = false), osan))
        assertTrue(line.trainReaches(Fixture.train("0611", "신창", at = suwon, increasing = increasing, express = false), osan))
    }

    // 역을 고르게 뽑아 서로 가는 길이 모두 나오고, 구간이 환승역에서 이어지는지 본다.
    @Test
    fun sampledPairsAllHaveConnectedRoutes() {
        val names = StationDirectory.all.map { it.name }.filterIndexed { i, _ -> i % 37 == 0 }
        assertTrue(names.size > 10)
        for (from in names) {
            for (to in names) {
                if (from == to) continue
                val route = RoutePlanner.options(from, to).firstOrNull()
                if (route == null) {
                    fail("$from → $to: 경로 없음")
                    continue
                }
                assertTrue(route.seconds > 0)
                assertEquals(SubwayLine.transferKey(from), SubwayLine.transferKey(route.legs.first().boardName))
                assertEquals(SubwayLine.transferKey(to), SubwayLine.transferKey(route.legs.last().destName))
                for ((a, b) in route.legs.zipWithNext()) {
                    assertEquals("$from → $to", SubwayLine.transferKey(a.destName), SubwayLine.transferKey(b.boardName))
                }
            }
        }
    }

    // 역 검색: 초성으로도 찾고, 앞 글자부터 맞는 역이 먼저 나온다.
    @Test
    fun searchByNameAndInitials() {
        assertEquals("혜화", StationDirectory.search("ㅎㅎ").first().name)
        assertEquals("강남", StationDirectory.search("강남역").first().name)
        assertTrue(StationDirectory.search("강남").map { it.name }.containsAll(listOf("강남", "강남구청")))
        assertEquals(StationDirectory.all.size, StationDirectory.search(" ").size)
    }
}
