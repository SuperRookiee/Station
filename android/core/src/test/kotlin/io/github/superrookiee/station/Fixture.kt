package io.github.superrookiee.station

import io.github.superrookiee.station.model.SeoulTime
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.model.Train
import java.time.Instant
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

// 테스트에서 자주 쓰는 것들
object Fixture {
    // 이름이 같은 계통이 여럿이면(지선) 주어진 역들을 모두 지나는 계통을 고른다.
    fun line(name: String, vararg through: String): SubwayLine =
        SubwayLine.all.first { line -> line.name == name && through.all { line.indexOf(it) != null } }

    fun train(id: String, terminus: String, at: Int = 0, increasing: Boolean = true, express: Boolean = true): Train =
        Train(id = id, stationIndex = at, status = Train.Status.ARRIVED, increasing = increasing, terminus = terminus,
              isExpress = express, isLast = false, receivedAt = null)

    private val format = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")

    // "2027-03-03 08:00" 꼴의 서울 시각
    fun date(text: String): Instant = LocalDateTime.parse(text, format).atZone(SeoulTime.zone).toInstant()
}
