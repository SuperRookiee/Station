package io.github.superrookiee.station

import io.github.superrookiee.station.model.NetworkMap
import io.github.superrookiee.station.model.SubwayLine
import kotlin.math.hypot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// 노선도에 그릴 자료: 역이 빠짐없이 놓이는지, 겹치는 구간을 한 번만 그리는지.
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
    fun positionsFollowTheCompass() {
        val cityHall = map.stop("시청")!!.point
        assertTrue("원점은 서울시청이다", hypot(cityHall.x, cityHall.y) < 1)
        val gangnam = map.stop("강남")!!.point
        assertTrue("강남은 시청의 동쪽", gangnam.x > 0)
        assertTrue("강남은 시청의 남쪽 (아래가 +y)", gangnam.y > 0)
        assertEquals("시청에서 강남까지 9km쯤", 8.9, hypot(gangnam.x - cityHall.x, gangnam.y - cityHall.y), 0.6)
        val north = NetworkMap.project(NetworkMap.ORIGIN_LAT + 1, NetworkMap.ORIGIN_LON)
        assertEquals(-110.57, north.y, 0.01)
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
