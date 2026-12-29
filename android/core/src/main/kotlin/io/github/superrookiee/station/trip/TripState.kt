package io.github.superrookiee.station.trip

import io.github.superrookiee.station.model.Candidate
import io.github.superrookiee.station.model.Express
import io.github.superrookiee.station.model.FastTransfer
import io.github.superrookiee.station.model.Leg
import io.github.superrookiee.station.model.RoutePlanner
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.model.Train
import io.github.superrookiee.station.service.Arrivals
import io.github.superrookiee.station.trip.TripTracker.Phase
import java.time.Instant

// 안내의 한순간. `TripTracker`가 상태를 바꿀 때마다 새것을 내보내고, 화면은 이것 하나만 보고 그린다.
// 값이 바뀌지 않는 묶음이라, 화면에 보이는 것들을 여기서 바로 셈해도 서로 어긋나지 않는다.
data class TripState(
    val legs: List<Leg>,
    // 거쳐 가도록 정한 역. 화면에 표시만 한다.
    val via: String? = null,
    val legIndex: Int = 0,
    val trainNo: String? = null,
    val train: Train? = null,
    val candidates: List<Candidate> = emptyList(),
    val phase: Phase = Phase.Choosing,
    val boarded: Boolean = false,
    val simple: Boolean = false,
    val sleeping: Boolean = false,
    val recovering: Boolean = false,
    val transferReadyAt: Instant? = null,
    // 승차역으로 먼저 들어올 열차를 스스로 고를지. 즐겨찾기 승차권으로 바로 떠날 때 켜고, 열차가 정해지면 꺼진다.
    val autoPick: Boolean = false,
    val pickedAutomatically: Boolean = false,
    val estimatedEnd: Instant? = null,
    val lastUpdated: Instant? = null,
    val errorMessage: String? = null,
    // 오늘 쓸 수 있는 실시간 조회 횟수를 모두 써서 열차 위치를 받지 못하고 있는지
    val quotaExceeded: Boolean = false,
    val isRefreshing: Boolean = false,
    // 지금 구간의 노선에서 같은 방향으로 달리는 열차 전부. 노선 그림에 모두 그린다.
    val lineTrains: List<Train> = emptyList(),
    // 사용자가 노선 그림에서 따로 보고 있는 다른 구간. 지금 구간을 보고 있으면 null.
    val previewIndex: Int? = null,
    // 따로 보고 있는 구간의 노선에서 그 방향으로 달리는 열차들
    val previewTrains: List<Train> = emptyList(),
    // 서버가 알려 준, 열차가 승차역에 들어올 시각. 남은 시간을 주는 노선에서만 채워진다.
    val arrivals: Map<String, Instant> = emptyMap(),
    // 도착 정보를 마지막으로 받은 때
    internal val arrivalsReceived: Instant? = null,
    // 열차마다 지금 상태(어느 역에 진입·도착·출발)가 된 때. 다음 갱신이 올 때까지 화면의 열차를 조금씩 움직이는 데 쓴다.
    internal val sightings: Map<String, Sighting> = emptyMap(),
) {
    data class Sighting(val station: Int, val status: Train.Status, val since: Instant)

    val leg: Leg get() = legs[legIndex]
    val isLastLeg: Boolean get() = legIndex == legs.size - 1
    val originName: String get() = legs[0].boardName
    val destName: String get() = legs[legs.size - 1].destName

    // 지금 열차가 있는 역 이름. 열차를 고르기 전에는 승차역.
    // 화면에 "이번 정거장"으로 적을 역. 열차를 고르기 전에는 승차역.
    // 서버는 다음 역에 다가갈 때까지 "앞 역 출발"로만 알려 주므로, 타고 있는 열차가 역을 떠났으면 다음에 설 역을 가리킨다.
    // (그대로 두면 역 사이를 달리는 내내 이미 지나온 역이 이번 정거장으로 남는다. 차내 안내도 떠나자마자 다음 역을 말한다.)
    val currentStation: Int
        get() {
            val train = train ?: return leg.board
            val i = leg.path.indexOf(train.stationIndex)
            if (boarded && train.status == Train.Status.DEPARTED && i in 0 until leg.stops) return leg.path[i + 1]
            return train.stationIndex
        }

    val currentStationName: String get() = leg.line.stations[currentStation]

    // `currentStation` 앞에 붙이는 말. 역에 들어서거나 서 있으면 "이번 정거장", 역을 떠나 달리는 중이면 "다음 정거장"이다.
    // 아직 닿지 않은 역을 "이번"이라고 하면 벌써 그 역에 온 것으로 읽힌다.
    val betweenStops: Boolean get() = train?.let { it.stationIndex != currentStation } == true
    val currentStationLabel: String get() = if (betweenStops) "다음 정거장" else "이번 정거장"

    // 현재 구간의 끝까지 남은 정거장 수
    val stopsToLegEnd: Int
        get() = when (val phase = phase) {
            is Phase.Riding -> phase.stops
            Phase.Arrived -> 0
            else -> leg.stops
        }

    val stopsToFinal: Int
        get() = if (phase == Phase.Arrived) 0 else stopsToLegEnd + legs.drop(legIndex + 1).sumOf { it.stops }

    val secondsToLegEnd: Double
        get() {
            val line = leg.line
            return when (val phase = phase) {
                Phase.Arrived -> 0.0
                // 구간의 마지막 n칸
                is Phase.Riding -> if ((simple || recovering) && estimatedEnd != null) {
                    maxOf(0.0, TripTracker.seconds(Instant.now(), estimatedEnd))
                } else {
                    line.secondsAlong(leg.path.takeLast(phase.stops + 1), train)
                }
                else -> {
                    // 열차가 승차역까지 오는 시간 + 구간 전체. 탈 열차가 급행이면 급행 시각으로 잰다.
                    if (transferReadyAt != null) {
                        return maxOf(0.0, TripTracker.seconds(Instant.now(), transferReadyAt)) + line.secondsAlong(leg.path)
                    }
                    val coming = if (phase == Phase.Choosing) candidates.firstOrNull()?.train else train
                    val wait = coming?.let { arrival(it) ?: line.seconds(it.stationIndex, leg.board, leg.increasing, it) } ?: 0.0
                    wait + line.secondsAlong(leg.path, coming)
                }
            }
        }

    val secondsToFinal: Double
        get() {
            if (phase == Phase.Arrived) return 0.0
            val later = legs.drop(legIndex + 1)
            return secondsToLegEnd +
                RoutePlanner.seconds(later) +
                (later.firstOrNull()?.let { RoutePlanner.transferSeconds(leg, it) } ?: 0.0)
        }

    // 지금 구간에서 갈아타기 좋은 칸·문 ("3-2"). 마지막 구간이거나 자료가 없으면 null.
    val fastTransferDoor: String? get() = if (isLastLeg) null else FastTransfer.door(leg, legs[legIndex + 1])

    // 고른 열차가 급행인데 내릴 역에 서는지 확신할 수 없는 경우
    val expressNeedsCheck: Boolean
        get() {
            val train = train ?: return false
            if (!train.isExpress) return false
            return !Express.stop(train, leg).isReliable
        }

    // 전체 경로에서 지나온 비율 (0…1)
    val progress: Double
        get() {
            val total = legs.sumOf { it.stops }
            return if (total == 0) 1.0 else (total - stopsToFinal).toDouble() / total
        }

    // 고른 열차의 위치 정보가 서버에 들어온 지 얼마나 됐는지(초). `delayLimit`을 넘으면 화면에 알린다.
    val dataAge: Double?
        get() {
            val received = train?.receivedAt ?: return null
            val updated = lastUpdated ?: return null
            return maxOf(0.0, TripTracker.seconds(received, updated))
        }

    // 조회에 성공해도 서버가 이전 위치를 계속 돌려줄 수 있다.
    val positionDelayed: Boolean get() = (dataAge ?: 0.0) >= delayLimit

    // 위치 정보가 이보다 묵으면 지연으로 본다(초). 다음 역까지 먼 구간에서는 소식이 뜸한 것이 정상이라 구간마다 다르다.
    val delayLimit: Double get() = train?.let { leg.line.silenceLimit(it) } ?: SubwayLine.SILENCE_MARGIN

    // 수동 새로고침을 받아도 되는지. 하루 호출 한도를 아끼려고 직전 갱신 뒤 잠시 막는다.
    fun canRefreshManually(at: Instant = Instant.now()): Boolean {
        if (phase == Phase.Arrived || isRefreshing) return false
        val updated = lastUpdated ?: return true
        return TripTracker.seconds(updated, at) >= 5
    }

    // 노선 그림에 그릴 역들. 아직 타지 않은 구간은 열차가 들어오는 쪽의 역을 앞에 덧붙인다.
    fun strip(index: Int = legIndex): List<Int> {
        val leg = legs[index]
        val line = leg.line
        if (index < legIndex || (index == legIndex && boarded)) return leg.path
        var want = 3
        if (index == legIndex) {
            val d = train?.let { line.distance(it.stationIndex, leg.board, leg.increasing) }
            if (d != null && (!line.isLoop || d <= line.stations.size / 2)) {
                want = d   // 고른 열차가 보이는 데까지
            } else {
                candidates.take(2).lastOrNull()?.let { want = it.stops }   // 먼저 올 열차 두 대가 보이는 데까지
            }
        }
        return line.approach(leg.board, leg.increasing, want.coerceIn(3, 10)).filter { it !in leg.path } + leg.path
    }

    // 노선 그림에서 가운데로 가져올 자리. 지금 구간은 고른 열차가 있는 역(없으면 타는 역), 다른 구간은 타는 역.
    fun focusIndex(index: Int = legIndex): Int {
        val strip = strip(index)
        if (index == legIndex) {
            val at = train?.let { strip.indexOf(it.stationIndex) } ?: -1
            if (at >= 0) return at
        }
        return strip.indexOf(legs[index].board).coerceAtLeast(0)
    }

    // 그 구간의 노선 그림에 올릴 열차들.
    fun trains(index: Int): List<Train> {
        val strip = strip(index)
        val all = if (index == legIndex) lineTrains else if (index == previewIndex) previewTrains else emptyList()
        return all.filter { it.stationIndex in strip }
    }

    // 노선 그림에서 열차가 있는 곳. 정수는 역(그림에서의 순서), 소수는 역과 역 사이다. 그림에 없으면 null.
    // 서버가 주는 것은 "어느 역에 진입·도착·출발"뿐이라, 그 사이는 지난 시간과 역 사이 운행 시간으로 어림한다.
    // 열차 여러 대를 한꺼번에 놓을 때는 `strip`(그 구간의 `strip(index)`)을 넘겨, 열차마다 띠를 다시 만들지 않게 한다.
    fun position(train: Train, index: Int, at: Instant = Instant.now(), strip: List<Int> = strip(index)): Double? {
        val line = legs[index].line
        val i = strip.indexOf(train.stationIndex)
        if (i < 0) return null
        var elapsed = sightings[sightingKey(train, line)]?.let { TripTracker.seconds(it.since, at) } ?: 0.0
        var status = train.status
        // "출발"을 알려 주지 않는 노선의 열차는 역에 선 지 오래면 떠난 것으로 그린다.
        if (status == Train.Status.ARRIVED && elapsed > Train.PLATFORM_SECONDS) {
            status = Train.Status.DEPARTED
            elapsed -= Train.PLATFORM_SECONDS
        }
        val segment = when (status) {
            Train.Status.ARRIVED -> 0.0
            Train.Status.APPROACHING -> if (i > 0) line.secondsBetween(strip[i - 1], strip[i]) else 120.0
            Train.Status.DEPARTED -> if (i < strip.size - 1) line.secondsBetween(strip[i], strip[i + 1]) else 120.0
        }
        return i + TripTracker.offset(status, elapsed, segment)
    }

    // 고른 열차의 위치.
    fun trainPosition(at: Instant = Instant.now()): Double? = train?.let { position(it, legIndex, at) }

    // 지금 구간에서 이 열차로 바꿔 탈 수 있는지. 내릴 역에 서지 않거나 이미 지나간 열차는 고를 수 없다.
    fun canSelect(train: Train): Boolean {
        val leg = leg
        if (train.increasing != leg.increasing || !leg.line.trainReaches(train, leg.dest) ||
            Express.stop(train, leg) == Express.Stop.PASSES
        ) {
            return false
        }
        // 이미 구간 안을 달리는 열차: 내가 탄 열차를 잘못 골랐을 때 바로잡을 수 있게 한다.
        val position = leg.path.indexOf(train.stationIndex)
        if (position >= 0) return position < leg.stops || train.status == Train.Status.APPROACHING
        return candidates.any { it.id == train.id }
    }

    // 그 열차가 승차역에 들어오기까지 남은 시간(초). 서버가 알려 준 값이 없거나 이미 탔으면 null.
    fun arrival(train: Train, at: Instant = Instant.now()): Double? {
        if (boarded) return null
        val received = arrivalsReceived ?: return null
        if (TripTracker.seconds(received, at) >= TripTracker.ARRIVALS_LIFETIME) return null
        val due = arrivals[Arrivals.key(train.id)] ?: return null
        return maxOf(TripTracker.seconds(at, due), 0.0)
    }

    // 도착 정보가 없는 노선에서는 역간 운행 시간으로 승강장에 도착한 뒤 탈 수 있는 열차를 찾는다.
    private fun wait(candidate: Candidate, now: Instant): Double {
        val t = candidate.train
        if (candidate.stops == 0) return 0.0
        arrival(t, now)?.let { return it }
        val elapsed = sightings[sightingKey(t, leg.line)]?.let { maxOf(0.0, TripTracker.seconds(it.since, now)) } ?: 0.0
        val dwell = if (t.status == Train.Status.DEPARTED) SubwayLine.DWELL_SECONDS else 0.0
        return maxOf(0.0, leg.line.seconds(t.stationIndex, leg.board, leg.increasing, t) - elapsed - dwell)
    }

    internal fun earliest(now: Instant, after: Double): Candidate? =
        candidates.filter { it.id != trainNo && it.express.isReliable && wait(it, now) >= after }.minByOrNull { wait(it, now) }

    fun nextTrain(now: Instant): Candidate? {
        if (trainNo == null || errorMessage != null || phase == Phase.Arrived || lastUpdated == null ||
            TripTracker.seconds(lastUpdated, now) >= 45 || (boarded && train?.stationIndex !in leg.path.take(2))
        ) return null
        val current = candidates.firstOrNull { it.id == trainNo }
        return earliest(now, current?.let { Math.nextUp(wait(it, now)) } ?: 0.0)
    }

    fun matches(station: Int, status: Train.Status, now: Instant): List<Train> {
        if (simple || lastUpdated == null || TripTracker.seconds(lastUpdated, now) >= 45 ||
            station !in leg.path || errorMessage != null
        ) return emptyList()
        return lineTrains.filter {
            it.stationIndex == station && it.status == status && canSelect(it) && Express.stop(it, leg).isReliable &&
                (it.receivedAt == null || TripTracker.seconds(it.receivedAt, now) <= 120)
        }
    }

    fun canStartSleep(now: Instant): Boolean =
        boarded && phase != Phase.Arrived && timeLeft(now) > SleepAlerts.LAST_WARNING

    fun timeLeft(now: Instant): Int = estimatedEnd?.let {
        kotlin.math.ceil(TripTracker.seconds(now, it)).toInt().coerceAtLeast(0)
    } ?: 0

    // 간편 알림은 마지막으로 출발을 확인한 역보다 앞쪽으로 돌아가지 않는다.
    fun displayStops(now: Instant): Int {
        if (!simple || !boarded) return stopsToLegEnd
        val left = timeLeft(now)
        if (left == 0) return 0
        var duration = -SubwayLine.DWELL_SECONDS
        for (n in 1..stopsToLegEnd) {
            val i = leg.stops - n
            duration += leg.line.secondsBetween(leg.path[i], leg.path[i + 1])
            if (duration >= left) return n
        }
        return stopsToLegEnd
    }

    // MARK: - 화면과 알림에 함께 쓰는 문구

    fun approachMessage(before: Int): String? {
        val n = (phase as? Phase.Riding)?.stops ?: return null
        if (recovering || simple || quotaExceeded || errorMessage != null || n !in 1..before) return null
        val timing = if (n == 1) "다음 역에서" else "${n}정거장 뒤에"
        return timing + if (isLastLeg) " 내리세요" else " 환승하세요"
    }

    val headline: String
        get() = if (simple && phase != Phase.Arrived) {
            if (boarded) "${leg.destName}역 도착 예상" else "${leg.boardName} → ${leg.destName} · ${leg.stops}정거장"
        } else if (recovering) "열차 위치를 다시 확인하고 있어요" else when (val phase = phase) {
            Phase.Choosing -> "${leg.boardName}역에서 탑승할 열차를 골라 주세요"
            is Phase.Waiting -> if (phase.stops == 0) "열차가 들어오고 있어요" else "열차가 ${phase.stops}정거장 전에 있어요"
            is Phase.Riding -> when {
                phase.stops > 0 -> "${currentStationLabel}은 $currentStationName"
                isLastLeg -> "이번 역에서 내리세요"
                else -> "이번 역에서 환승하세요"
            }
            Phase.Arrived -> "${destName}역 도착"
            Phase.Lost -> "열차를 찾을 수 없어요"
        }

    // 진행 알림의 제목. 앱을 열지 않고도 왜 열차를 따라가지 못하는지 알 수 있게, 위치를 받지 못하는 까닭을 가려 적는다.
    // 한도를 넘었으면 다시 확인해도 받을 수 없으므로 "다시 확인하고 있어요"라고 하지 않는다.
    val noticeTitle: String
        get() = when {
            recovering && quotaExceeded -> "오늘 조회 한도 초과"
            recovering && errorMessage != null -> "위치 조회 실패"
            recovering && lastUpdated != null -> "열차를 찾는 중"
            positionDelayed -> "위치 갱신 지연"
            else -> headline
        }

    val subheadline: String
        get() {
            val phase = phase
            if (simple && phase != Phase.Arrived) {
                return "간편 알림 · ${leg.line.name} ${leg.line.label(leg.increasing, leg.board)} · 일반열차 기준"
            }
            if (recovering) return "${leg.destName}역 도착 시각은 예상입니다. 열차 안에서 역 이름을 확인해 주세요."
            if (transferReadyAt != null) return "환승 시간을 고려해 열차를 찾고 있어요. 직접 고를 수도 있어요."
            if (autoPick) return "먼저 올 열차를 찾고 있어요. 직접 고를 수도 있어요."
            if (phase == Phase.Arrived) return "안내를 마쳤습니다. 좋은 하루 보내세요."
            if (phase == Phase.Lost) return "이미 지나갔거나 운행 정보가 끊겼습니다. 아래에서 다른 열차를 골라 주세요."
            if (phase is Phase.Riding && phase.stops == 0) {
                if (!isLastLeg) {
                    val next = legs[legIndex + 1]
                    return "${next.line.name} ${next.line.label(next.increasing, next.board)} 열차로 갈아타세요."
                }
                return "${destName}역입니다."
            }
            // 역 이름이 길어도 한 줄에 들어가게 짧게 적는다. 어디서 갈아타는지는 아래의 노선 그림이 보여 준다.
            val final = "${destName}까지 ${stopsToFinal}정거장"
            return if (isLastLeg) final else "$final · 환승 ${legs.size - 1 - legIndex}회"
        }

    companion object {
        internal fun sightingKey(train: Train, line: SubwayLine): String = "${line.id}|${train.id}"
    }
}
