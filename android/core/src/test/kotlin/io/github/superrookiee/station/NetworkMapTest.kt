package io.github.superrookiee.station

import io.github.superrookiee.station.model.NetworkMap
import io.github.superrookiee.station.model.StationLayout
import io.github.superrookiee.station.model.SubwayLine
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.hypot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// 노선도에 그릴 자료: 역이 빠짐없이 놓이는지, 겹치는 구간을 한 번만 그리는지, 도식 좌표가 제 모양인지.
class NetworkMapTest {
    private val map = NetworkMap.shared

    @Test
    fun everyStationIsOnTheMap() {
        for (line in SubwayLine.all) {
            for (station in line.stations) assertNotNull("${line.name} $station", map.stop(station))
        }
        assertEquals(SubwayLine.all.flatMap { it.stations }.toSet().size, map.stops.size)
        assertEquals("지선은 같은 노선으로 묶는다", SubwayLine.all.map { it.name }.toSet().size, map.tracks.size)
    }

    @Test
    fun sharedTrunkIsDrawnOnce() {
        // 1호선의 여러 계통은 연천부터 구로까지 같은 선로를 달린다. 그 구간이 계통 수만큼 겹쳐 들어가면 안 된다.
        val pairs = HashSet<String>()
        for (line in SubwayLine.all) {
            if (line.name != "1호선") continue
            for ((a, b) in line.stations.zipWithNext()) {
                if (a != b) pairs.add(if (a < b) "$a|$b" else "$b|$a")
            }
        }
        val track = map.tracks.first { it.line.name == "1호선" }
        assertEquals(pairs.size, track.segments.size)
    }

    @Test
    fun loopLineIsClosed() {
        val loop = SubwayLine.all.first { it.isLoop }
        val track = map.tracks.first { it.line.name == loop.name }
        val first = map.stop(loop.stations.first())!!.point
        val last = map.stop(loop.stations.last())!!.point
        assertTrue("순환선은 끝 역과 첫 역도 잇는다", track.segments.any { (it.a == first && it.b == last) || (it.a == last && it.b == first) })
    }

    @Test
    fun linesSharingAStretchGetTheirOwnSlots() {
        // 같은 두 역 사이를 지나는 노선들은 서로 다른 자리(slot)를 받아 나란히 그려진다.
        val slots = HashMap<String, MutableSet<Int>>()
        val sizes = HashMap<String, Int>()
        for (track in map.tracks) {
            for (segment in track.segments) {
                if (segment.of <= 1) continue
                val key = "${segment.a}|${segment.b}"
                assertTrue("${track.line.name}이(가) 남의 자리에 겹친다", slots.getOrPut(key) { mutableSetOf() }.add(segment.slot))
                sizes[key] = segment.of
            }
        }
        assertFalse("함께 달리는 구간이 하나도 없을 수는 없다 (회기–청량리 등)", slots.isEmpty())
        for ((key, used) in slots) assertEquals(sizes[key], used.size)
    }

    @Test
    fun loopLineIsDrawnAsACircle() {
        // 2호선 순환 계통의 역은 원점에서 같은 거리에, 역 순서대로 시계 방향으로 놓인다.
        val loop = SubwayLine.all.first { it.isLoop }
        val points = loop.stations.map { map.stop(it)!!.point }
        val radius = hypot(points[0].x, points[0].y)
        assertTrue(radius > 5)
        for ((name, point) in loop.stations.zip(points)) assertEquals(name, radius, hypot(point.x, point.y), 0.01)
        val angles = points.map { atan2(it.x, -it.y) }   // 맨 위가 0, 시계 방향으로 커진다.
        for ((a, b) in angles.zipWithNext()) {
            assertEquals(2 * PI / points.size, (b - a + 2 * PI) % (2 * PI), 0.01)
        }
    }

    @Test
    fun layoutKeepsRoughDirections() {
        // 도식이어도 큰 방향은 실제와 같다: 강남은 시청의 남동쪽, 인천은 서쪽 끝, 의정부는 북쪽.
        val cityHall = map.stop("시청")!!.point
        val gangnam = map.stop("강남")!!.point
        assertTrue(gangnam.x > cityHall.x)
        assertTrue("아래가 +y", gangnam.y > cityHall.y)
        assertEquals(map.bounds.x, map.stop("인천")!!.point.x, 0.01)
        assertTrue(map.stop("의정부")!!.point.y < cityHall.y)
    }

    @Test
    fun stationsDoNotSitOnTopOfEachOther() {
        // 점과 이름표가 겹쳐 누를 수 없게 되지 않도록, 어느 두 역도 간격의 절반보다 가깝지 않다.
        val stops = map.stops
        for (i in stops.indices) {
            for (j in i + 1 until stops.size) {
                val a = stops[i]
                val b = stops[j]
                assertTrue("${a.name} · ${b.name}", hypot(a.point.x - b.point.x, a.point.y - b.point.y) > 0.6)
            }
        }
    }

    @Test
    fun bendsAreKeptInTravelOrder() {
        // 꺾이는 점은 "가|나"로 적은 방향과 상관없이 선분의 a에서 b로 가는 순서로 들어간다.
        val lines = SubwayLine.all.filter { it.name == "1호선" }
        val first = lines.first().stations[0]
        val second = lines.first().stations[1]
        val a = NetworkMap.Point(0.0, 0.0)
        val b = NetworkMap.Point(4.0, 2.0)
        val corners = listOf(NetworkMap.Point(1.0, 0.0), NetworkMap.Point(3.0, 2.0))
        for (key in listOf("$first|$second", "$second|$first")) {
            val forward = key.startsWith(first)
            val small = NetworkMap(lines, mapOf(first to a, second to b), mapOf(key to if (forward) corners else corners.reversed()))
            val segment = small.tracks.first().segments.first()
            assertEquals(key, if (segment.a == a) listOf(a) + corners + b else listOf(b) + corners.reversed() + a, segment.points)
        }
    }

    @Test
    fun everyBendBelongsToAnAdjacentPair() {
        // 생성 자료의 꺾이는 점이 실제로 이웃한 두 역 사이에 걸려 있는지. 이름이 틀리면 선이 곧게 그려져 버린다.
        val pairs = HashSet<String>()
        for (line in SubwayLine.all) {
            for ((a, b) in line.stations.zipWithNext()) { pairs.add("$a|$b"); pairs.add("$b|$a") }
        }
        for (key in StationLayout.bends.keys) assertTrue(key, key in pairs)
        assertTrue(map.tracks.any { track -> track.segments.any { it.via.isNotEmpty() } })
    }

    @Test
    fun findsTheNearestStation() {
        val gangnam = map.stop("강남")!!.point
        val near = NetworkMap.Point(gangnam.x + 0.1, gangnam.y - 0.1)
        assertEquals("강남", map.nearestStop(near, 0.5)?.name)
        assertNull("걸러 낸 역은 고르지 않는다", map.nearestStop(near, 0.5) { it.name != "강남" })
        assertNull(map.nearestStop(NetworkMap.Point(500.0, 500.0), 1.0))
    }
}
