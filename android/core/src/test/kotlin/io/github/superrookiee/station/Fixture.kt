package io.github.superrookiee.station

import io.github.superrookiee.station.model.Express
import io.github.superrookiee.station.model.SeoulTime
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.model.Train
import io.github.superrookiee.station.service.TrainService
import io.github.superrookiee.station.trip.TripNotifying
import io.github.superrookiee.station.trip.TripSettings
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

// 테스트에서 쓰는 가짜 운행 데이터. 시각의 함수라서 상태를 들고 있지 않아도 열차가 꾸준히 움직인다.
class MockTrainService(
    // 한 정거장을 지나는 데 걸리는 시간(초). 실제보다 훨씬 빠르다.
    private val secondsPerStop: Double = 12.0,
) : TrainService {
    override suspend fun trains(line: SubwayLine): List<Train> {
        val n = line.stations.size
        val span = (if (line.isLoop) n else n - 1).toDouble()
        val perDirection = maxOf(n / 5, 2)
        val clock = System.currentTimeMillis() / 1000.0 / secondsPerStop
        val result = ArrayList<Train>()

        for (increasing in if (line.oneWay) listOf(true) else listOf(true, false)) {
            for (k in 0 until perDirection) {
                val progress = (clock + k * span / perDirection) % span
                var step = progress.toInt()
                val fraction = progress - step
                var status = Train.Status.ARRIVED
                if (fraction >= 0.6) {
                    step += 1
                    status = Train.Status.APPROACHING
                } else if (fraction >= 0.35) {
                    status = Train.Status.DEPARTED
                }
                val index = if (increasing) step % n else ((n - (if (line.isLoop) 0 else 1) - step) % n + n) % n
                var terminus = if (line.isLoop) line.label(increasing) else line.stations[if (increasing) n - 1 else 0]
                line.turnIndex?.let { turn -> if (index <= turn) terminus = "${line.stations[turn]}순환" }
                result.add(
                    Train(
                        // 실제 열차 번호(숫자 4자리)와 겹치지 않게 앞에 글자를 붙인다. 겹치면 시각표의 급행으로 잘못 가려진다.
                        id = "가짜${line.name.take(1)}${if (increasing) 0 else 5}${(k + 1).toString().padStart(2, '0')}",
                        stationIndex = index,
                        status = status,
                        increasing = increasing,
                        terminus = terminus,
                        // 급행 정차역 자료가 있는 노선에서는 셋 중 한 대를 급행으로 만들어, 걸러내는 동작을 볼 수 있게 한다.
                        isExpress = k % 3 == 2 && Express.hasPatterns(line.name),
                        isLast = false,
                        receivedAt = Instant.now(),
                    ),
                )
            }
        }
        return result
    }
}

// 테스트가 정해 준 설정
class FixedSettings(override var alightStopsBefore: Int = 1, override var stationAlerts: Boolean = true) : TripSettings

// 보낸 알림을 기록만 한다.
class RecordingNotifier : TripNotifying {
    // 바로 보낸 알림의 제목
    val sent = ArrayList<String>()
    val bodies = ArrayList<String>()

    // 예약해 둔 알림: 식별자 → 몇 초 뒤
    val pending = HashMap<String, Double>()

    override fun send(id: String, title: String, body: String, after: Double?) {
        if (after != null) {
            pending[id] = after
        } else {
            sent.add(title)
            bodies.add(body)
        }
    }

    override fun cancel(id: String) {
        pending.remove(id)
    }
}

// 테스트가 정해 준 열차만 돌려준다.
class ScriptedService : TrainService {
    var trains: List<Train> = emptyList()

    // 정해 두면 열차 대신 이 오류를 낸다.
    var failure: Exception? = null

    // 노선(계통)마다 다른 열차를 돌려주려면 여기에 넣는다. 없는 노선은 `trains`를 돌려준다.
    val byLine = HashMap<String, List<Train>>()

    // 위치를 물은 횟수
    var calls = 0

    override suspend fun trains(line: SubwayLine): List<Train> {
        calls += 1
        failure?.let { throw it }
        return byLine[line.id] ?: trains
    }
}
