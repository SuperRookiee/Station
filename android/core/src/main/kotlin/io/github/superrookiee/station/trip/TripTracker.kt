package io.github.superrookiee.station.trip

import io.github.superrookiee.station.model.Boarding
import io.github.superrookiee.station.model.Candidate
import io.github.superrookiee.station.model.Express
import io.github.superrookiee.station.model.FastTransfer
import io.github.superrookiee.station.model.Leg
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.model.Train
import io.github.superrookiee.station.service.Arrivals
import io.github.superrookiee.station.service.TrainService
import io.github.superrookiee.station.service.TrainServiceError
import java.security.MessageDigest
import java.text.Normalizer
import java.time.Instant
import java.util.UUID
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

// 소리 내어 읽을 안내. 기기 음성과 섞이지 않도록 읽을 문장을 모두 같은 목소리로 미리 만들어 싣는다(`Config/gen_voice.py`).
// `clip`은 알림 제목과 같은 뜻의 고정 문장이고, `sentences`는 그 뒤에 이어 읽는 문장들이다. 문장 하나가 음성 파일 하나다.
// 문장보다 잘게 나누면 "강남역이에요"처럼 조사가 앞말에 붙어 소리 나는 자리에서 끊겨 들린다.
data class TripAnnouncement(val clip: Clip, val title: String, val sentences: List<String>) {
    enum class Clip { SOON_EXIT, SOON_TRANSFER, NEXT_EXIT, NEXT_TRANSFER, NOW_EXIT, NOW_TRANSFER }

    val detail: String get() = sentences.joinToString(" ")

    companion object {
        // 문장을 읽은 음성 파일의 이름(확장자 제외).
        // 한글 파일 이름은 파일 시스템마다 자모를 풀어 쓰는 방식이 달라 두 플랫폼에서 같게 찾기 어려우므로 해시를 쓴다.
        fun clipName(sentence: String): String {
            val text = Normalizer.normalize(sentence, Normalizer.Form.NFC)
            val digest = MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8))
            return "v" + digest.take(8).joinToString("") { "%02x".format(it) }
        }

        // 역 이름에는 "역"을 붙여 읽는다. "서울역"처럼 이미 붙어 있으면 그대로 둔다.
        fun station(name: String): String = "${name.removeSuffix("역")}역이에요."

        fun remaining(stops: Int): String? = when (stops) {
            1 -> "한"
            2 -> "두"
            3 -> "세"
            else -> null
        }?.let { "$it 정거장 남았어요." }

        fun board(line: String, direction: String): String = "$line $direction 열차를 타 주세요."

        fun fastTransfer(door: String): String = "빠른 환승은 ${FastTransfer.describe(door)}이에요."
    }
}

// 안내 중 알림을 보내고 취소하는 창구. 테스트에서는 기록만 하는 것으로 바꿔 끼운다.
interface TripNotifying {
    // `after`(초)가 null이면 즉시 보낸다. 같은 `id`로 다시 보내면 이전 예약을 대체한다.
    fun send(id: String, title: String, body: String, after: Double?)

    fun cancel(id: String)
}

// 지금 바로 보내는 알림
fun TripNotifying.send(title: String, body: String) = send(UUID.randomUUID().toString(), title, body, null)

// 안내가 읽는 설정. 안내 중에 바꾼 값도 바로 따르도록 필요할 때마다 읽는다.
interface TripSettings {
    // 내릴 역의 몇 정거장 전부터 알릴지 (1…3). 그 뒤로는 역마다 남은 정거장을 센다.
    val alightStopsBefore: Int

    // 그보다 앞의 역에서도 지나는 역마다 알릴지
    val stationAlerts: Boolean
}

// 경로의 구간을 차례로 따라가며, 고른 열차의 위치로 진행 상황을 계산하고 알림을 보낸다.
//
// 화면에 보이는 값은 모두 `state` 하나에 담겨 나간다. 이 클래스는 한 스레드(앱에서는 메인 스레드)에서만 부른다.
// `scope`도 그 스레드에서 도는 것을 넘긴다.
class TripTracker(
    val legs: List<Leg>,
    // 거쳐 가도록 정한 역. 화면에 표시만 한다.
    val via: String? = null,
    private val service: TrainService,
    private val settings: TripSettings,
    private val notifier: TripNotifying,
    // 위치 확인을 돌리는 곳
    private val scope: CoroutineScope,
    simple: Boolean = false,
    // 늘 타는 경로에서는 역에 서서 누르므로, 목록에서 한 번 더 고르게 하지 않고 먼저 올 열차를 고른다.
    autoPick: Boolean = false,
) {
    sealed interface Phase {
        // 탈 열차를 아직 고르지 않음
        data object Choosing : Phase

        // 열차가 승차역까지 n정거장 남음
        data class Waiting(val stops: Int) : Phase

        // 탑승 중, 현재 구간의 끝(환승역 또는 도착역)까지 n정거장 남음
        data class Riding(val stops: Int) : Phase

        data object Arrived : Phase

        data object Lost : Phase
    }

    private val mutableState = MutableStateFlow(TripState(legs = legs, via = via, simple = simple, autoPick = autoPick && !simple))

    // 화면에 그릴 지금 상태. 바뀔 때마다 새 값이 나간다.
    val state: StateFlow<TripState> = mutableState.asStateFlow()

    private var s: TripState
        get() = mutableState.value
        set(value) {
            mutableState.value = value
        }

    var legIndex: Int
        get() = s.legIndex
        private set(value) {
            s = s.copy(legIndex = value)
        }
    var trainNo: String?
        get() = s.trainNo
        private set(value) {
            s = s.copy(trainNo = value)
        }
    var train: Train?
        get() = s.train
        private set(value) {
            s = s.copy(train = value)
        }
    var candidates: List<Candidate>
        get() = s.candidates
        private set(value) {
            s = s.copy(candidates = value)
        }
    var phase: Phase
        get() = s.phase
        private set(value) {
            s = s.copy(phase = value)
        }
    var boarded: Boolean
        get() = s.boarded
        private set(value) {
            s = s.copy(boarded = value)
        }
    val lastUpdated: Instant? get() = s.lastUpdated
    var errorMessage: String?
        get() = s.errorMessage
        private set(value) {
            s = s.copy(errorMessage = value)
        }

    // 오늘 쓸 수 있는 실시간 조회 횟수를 모두 써서 열차 위치를 받지 못하고 있는지
    var quotaExceeded: Boolean
        get() = s.quotaExceeded
        private set(value) {
            s = s.copy(quotaExceeded = value)
        }
    val isRefreshing: Boolean get() = s.isRefreshing

    // 지금 구간의 노선에서 같은 방향으로 달리는 열차 전부. 노선 그림에 모두 그린다.
    val lineTrains: List<Train> get() = s.lineTrains

    // 사용자가 노선 그림에서 따로 보고 있는 다른 구간. 지금 구간을 보고 있으면 null.
    val previewIndex: Int? get() = s.previewIndex

    // 따로 보고 있는 구간의 노선에서 그 방향으로 달리는 열차들
    var previewTrains: List<Train>
        get() = s.previewTrains
        private set(value) {
            s = s.copy(previewTrains = value)
        }

    // 서버가 알려 준, 열차가 승차역에 들어올 시각. 남은 시간을 주는 노선에서만 채워진다.
    val arrivals: Map<String, Instant> get() = s.arrivals

    private val sleepAlerts = SleepAlerts(notifier)
    private var job: Job? = null

    // 상태가 바뀔 수 있는 시점마다 불린다. 안내를 저장해 두는 데 쓴다.
    var onUpdate: (() -> Unit)? = null

    // 하차·환승처럼 놓치면 안 되는 알림의 문장. 음성 안내에 쓴다.
    var onImportant: ((TripAnnouncement) -> Unit)? = null
    private var missCount = 0
    private var lastAnnouncedStation: Int? = null
    private var soonSent = false
    private var endSent = false

    // 고른 열차가 보이는 동안 함께 보였던 열차 번호
    private val knownTrainIDs = HashSet<String>()
    private var arrivalsAsked: Instant? = null

    // 지금 구간의 노선이 남은 시간을 주지 않는다는 것을 알게 됐는지
    private var arrivalsUnsupported = false

    // 탈 열차를 고르지 않았거나 열차를 놓친 채로 있기 시작한 때. 오래 그대로면 확인 간격을 늘린다.
    private var idleSince: Instant? = null

    // 잇달아 실패한 횟수
    private var errorStreak = 0

    // 다시 불러도 소용없는 오류(호출 한도 초과, 잘못된 인증키)가 났는지
    private var blocked = false
    private var quotaNotified = false

    // 지금 구간 노선에서 마지막으로 받은 열차 전부 (양방향)
    private var lastTrains: List<Train> = emptyList()
    private var previewFetched: Instant? = null

    // 지금 돌고 있는 위치 확인의 수. 앞선 확인이 취소되어 늦게 끝나도 새 확인의 표시를 끄지 않게 센다.
    private var refreshing = 0

    // MARK: - 저장과 복원

    // 앱이 꺼졌다 켜져도 이어서 안내할 수 있게 저장해 두는 상태
    @Serializable
    data class Saved(
        val legIndex: Int,
        val trainNo: String? = null,
        val boarded: Boolean,
        val soonSent: Boolean,
        val endSent: Boolean,
        val lastAnnouncedStation: Int? = null,
        // 타기 전에는 열차가 승차역까지 남은 정거장, 탄 뒤에는 구간 끝까지 남은 정거장
        val stops: Int? = null,
        val transferReadyMillis: Long? = null,
        val estimatedEndMillis: Long? = null,
        val simple: Boolean = false,
        val sleeping: Boolean = false,
    )

    val saved: Saved
        get() {
            val stops = when (val phase = phase) {
                is Phase.Waiting -> phase.stops
                is Phase.Riding -> phase.stops
                else -> null
            }
            return Saved(legIndex, trainNo, boarded, soonSent, endSent, lastAnnouncedStation, stops,
                s.transferReadyAt?.toEpochMilli(), s.estimatedEnd?.toEpochMilli(), s.simple, s.sleeping)
        }

    // 저장해 둔 상태로 되돌린다. `start()` 전에 부른다. 열차 위치는 다음 갱신에서 다시 맞춰진다.
    fun restore(saved: Saved) {
        if (saved.legIndex !in legs.indices) return
        val boarded = (saved.trainNo != null || saved.simple && saved.estimatedEndMillis != null) && saved.boarded
        soonSent = saved.soonSent
        endSent = saved.endSent
        lastAnnouncedStation = saved.lastAnnouncedStation
        val leg = legs[saved.legIndex]
        val phase = if (saved.trainNo == null && !boarded) {
            Phase.Choosing
        } else if (boarded) {
            Phase.Riding(minOf(saved.stops ?: leg.stops, leg.stops))
        } else {
            Phase.Waiting(saved.stops ?: 0)
        }
        s = s.copy(legIndex = saved.legIndex, trainNo = saved.trainNo, boarded = boarded, phase = phase,
            simple = saved.simple, autoPick = false, sleeping = boarded && saved.sleeping,
            recovering = boarded && !saved.simple, transferReadyAt = saved.transferReadyMillis?.let(Instant::ofEpochMilli),
            estimatedEnd = saved.estimatedEndMillis?.let(Instant::ofEpochMilli))
    }

    val leg: Leg get() = s.leg
    val isLastLeg: Boolean get() = s.isLastLeg
    val originName: String get() = s.originName
    val destName: String get() = s.destName

    // 지금 구간에서 갈아타기 좋은 칸·문 ("3-2"). 마지막 구간이거나 자료가 없으면 null.
    val fastTransferDoor: String? get() = s.fastTransferDoor

    // 열차의 상태가 바뀌었으면 그때를 적어 둔다.
    private fun note(trains: List<Train>, line: SubwayLine) {
        val now = Instant.now()
        var seen: HashMap<String, TripState.Sighting>? = null
        for (train in trains) {
            val key = TripState.sightingKey(train, line)
            val last = (seen ?: s.sightings)[key]
            if (last != null && last.station == train.stationIndex && last.status == train.status) continue
            val map = seen ?: HashMap(s.sightings).also { seen = it }
            // 앱이 처음 본 때가 아니라 서버가 그 소식을 받은 때를 적는다. 소식은 30초에서 몇 분까지 늦게 온다.
            map[key] = TripState.Sighting(train.stationIndex, train.status, train.since(now))
        }
        seen?.let { s = s.copy(sightings = it) }
    }

    // 노선 그림에서 다른 구간을 볼 때 부른다. 지금 구간으로 돌아오면 null을 넘긴다.
    fun preview(index: Int?) {
        val wanted = index?.takeIf { it in legs.indices && it != legIndex }
        if (wanted == previewIndex) return
        s = s.copy(previewIndex = wanted, previewTrains = emptyList())
        previewFetched = null
        if (wanted == null) return
        scope.launch { refreshPreview() }
    }

    // 타기 전에만, 승차역으로 오는 열차의 도착 예정 시각을 받는다. 남은 시간을 주지 않는 노선이면 한 번 묻고 그만둔다.
    suspend fun refreshArrivals() {
        if (s.simple) return
        val index = legIndex
        val leg = leg
        if (boarded || blocked || arrivalsUnsupported || candidates.isEmpty()) return
        // 열차를 고르지 않고 오래 둔 화면에서는 묻지 않는다.
        idleSince?.let { if (seconds(it, Instant.now()) > 5 * 60) return }
        val now = Instant.now()
        // 고른 열차가 있으면 그 열차, 없으면 먼저 올 열차를 기준으로 얼마나 급한지 본다.
        val watched = train?.let { listOf(it) } ?: candidates.map { it.train }
        val nearest = watched.mapNotNull { s.arrival(it, now) }.minOrNull()
        arrivalsAsked?.let { if (seconds(it, now) < arrivalsInterval(nearest) - 1) return }
        arrivalsAsked = now
        val result = try {
            service.arrivals(leg.boardName, leg.line)
        } catch (error: CancellationException) {
            throw error
        } catch (_: TrainServiceError.QuotaExceeded) {
            // 이 구간에서는 더 묻지 않는다. 위치 조회도 막혔다면 다음 확인 때 경고가 뜬다.
            if (currentCoroutineContext().isActive && index == legIndex) arrivalsUnsupported = true
            return
        } catch (_: Exception) {
            return
        }
        if (!currentCoroutineContext().isActive || index != legIndex) return
        arrivalsUnsupported = result.unsupported
        s = s.copy(arrivalsReceived = Instant.now(), arrivals = result.due)
    }

    private fun clearArrivals() {
        s = s.copy(arrivals = emptyMap(), arrivalsReceived = null)
        arrivalsAsked = null
        arrivalsUnsupported = false
    }

    // 따로 보고 있는 구간의 열차를 받는다. 지금 구간과 같은 노선이면 이미 받은 것을 쓴다.
    suspend fun refreshPreview() {
        if (s.simple) return
        val index = previewIndex ?: return
        if (index !in legs.indices || index == legIndex || blocked) return
        val target = legs[index]
        if (target.line.id == leg.line.id) {
            previewTrains = lastTrains.filter { it.increasing == target.increasing }
            return
        }
        previewFetched?.let { if (seconds(it, Instant.now()) < PREVIEW_SECONDS) return }
        previewFetched = Instant.now()
        val trains = try {
            service.trains(target.line)
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            return
        }
        if (previewIndex != index) return
        note(trains, target.line)
        previewTrains = trains.filter { it.increasing == target.increasing }
    }

    private val nextPollSeconds: Double
        get() = pollSeconds(
            phase = phase,
            recovering = s.recovering,
            idle = idleSince?.let { seconds(it, Instant.now()) } ?: 0.0,
            errors = errorStreak,
            blocked = blocked,
            alightStopsBefore = settings.alightStopsBefore,
        )

    // 위치 확인을 (다시) 시작한다. 사용자가 열차를 고르거나 앱으로 돌아왔을 때도 불리므로, 오래 방치된 것으로 치던 시간을 지운다.
    fun start() {
        job?.cancel()
        if (s.simple) {
            onUpdate?.invoke()
            return
        }
        idleSince = null
        job = scope.launch {
            while (isActive) {
                refresh()
                if (phase == Phase.Arrived) return@launch
                refreshPreview()
                refreshArrivals()
                if (isActive) pickTransfer(Instant.now())
                if (phase == Phase.Choosing || phase == Phase.Lost || s.recovering) {
                    if (idleSince == null) idleSince = Instant.now()
                } else {
                    idleSince = null
                }
                delay((nextPollSeconds * 1000).toLong())
            }
        }
    }

    fun stop() {
        cancelSleep()
        job?.cancel()
        job = null
        notifier.cancel(FALLBACK_ID)
        notifier.cancel(ARRIVAL_ID)
    }

    // 탈 열차를 고르거나 다른 열차로 바꾼다.
    fun selectTrain(id: String, alreadyOnBoard: Boolean = false) {
        if (s.simple || (id == trainNo && (!alreadyOnBoard || boarded))) return
        resetLegState()
        trainNo = id
        boarded = alreadyOnBoard
        // 다음 갱신을 기다리지 않고, 이미 받아 둔 위치로 바로 상태를 맞춘다.
        lineTrains.firstOrNull { it.id == id }?.let { apply(it) }
        onUpdate?.invoke()
        if (phase != Phase.Arrived) start()
    }

    // 열차가 너무 붐빌 때 등, 다른 열차를 고르도록 선택을 푼다.
    fun clearTrain() {
        resetLegState()
        phase = Phase.Choosing
        onUpdate?.invoke()
        start()
    }

    private fun resetLegState() {
        cancelSleep()
        s = s.copy(trainNo = null, train = null, boarded = false, pickedAutomatically = false)
        missCount = 0
        lastAnnouncedStation = null
        soonSent = false
        endSent = false
        s = s.copy(transferReadyAt = null, autoPick = false, estimatedEnd = null, recovering = false)
        knownTrainIDs.clear()
        notifier.cancel(FALLBACK_ID)
        notifier.cancel(ARRIVAL_ID)
    }

    suspend fun refresh() {
        if (s.simple) return
        val index = legIndex
        val leg = leg
        refreshing += 1
        s = s.copy(isRefreshing = true)
        try {
            val trains = service.trains(leg.line)
            if (!currentCoroutineContext().isActive || index != legIndex) return
            errorStreak = 0
            blocked = false
            lastTrains = trains
            s = s.copy(
                errorMessage = null,
                quotaExceeded = false,
                lastUpdated = Instant.now(),
                lineTrains = trains.filter { it.increasing == leg.increasing },
            )
            note(trains, leg.line)
            candidates = Boarding.candidates(trains, leg)
            val trainNo = trainNo
            if (trainNo == null) {
                phase = Phase.Choosing
                return
            }
            val current = lineTrains.firstOrNull { it.id == trainNo }
            if (current != null) {
                trains.mapTo(knownTrainIDs) { it.id }
                apply(current)
            } else {
                apply(successor(trains))
            }
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            if (currentCoroutineContext().isActive && index == legIndex) {
                if (boarded) s = s.copy(recovering = true)
                errorMessage = error.message ?: "열차 정보를 받아오지 못했습니다."
                errorStreak += 1
                if (error is TrainServiceError) {
                    when (error) {
                        is TrainServiceError.QuotaExceeded -> noteQuotaExceeded()
                        is TrainServiceError.InvalidKey -> blocked = true
                        else -> blocked = false
                    }
                }
            }
        } finally {
            refreshing -= 1
            s = s.copy(isRefreshing = refreshing > 0)
            onUpdate?.invoke()
        }
    }

    // 한도를 넘은 것을 처음 알았을 때 한 번만 알린다. 화면을 보고 있지 않아도 알 수 있게 알림도 보낸다.
    private fun noteQuotaExceeded() {
        blocked = true
        quotaExceeded = true
        // 열차를 고르기 전이면 화면을 보고 있을 때이므로 화면의 경고로 충분하다. 알림은 한 안내에 한 번만 보낸다.
        if (quotaNotified || trainNo == null || phase == Phase.Arrived) return
        quotaNotified = true
        notifier.send(
            title = QUOTA_TITLE,
            body = if (boarded) {
                "오늘은 열차 위치를 더 받을 수 없습니다. 알림은 예상 시각에 울리니 역 이름을 직접 확인해 주세요."
            } else {
                "오늘은 열차 위치를 더 받을 수 없어 승차·하차 알림이 울리지 않습니다."
            },
        )
    }

    // 순환 구간 입구(6호선 응암)에서는 열차 번호가 바뀐다. 입구 근처에서 사라진 열차를 이어받은 열차를 찾는다.
    // 번호가 바뀐 열차는 이전에 본 적 없는 번호로, 순환 구간의 첫 두 역 안에 나타난다.
    private fun successor(trains: List<Train>): Train? {
        if (!awaitingRenumber) return null
        val turn = leg.line.turnIndex ?: return null
        val next = trains.filter { it.increasing == leg.increasing && it.id !in knownTrainIDs && it.stationIndex > turn && it.stationIndex <= turn + 2 }
            .minByOrNull { it.stationIndex }
        if (next != null) trainNo = next.id
        return next
    }

    private val awaitingRenumber: Boolean
        get() {
            val turn = leg.line.turnIndex ?: return false
            val last = train ?: return false
            return last.stationIndex in (turn - 1)..turn && leg.dest > turn
        }

    private fun apply(current: Train?) {
        val leg = leg
        if (current == null) {
            missCount += 1
            // 위치 누락만으로 도착을 확정하면 예약 알림이 지워지고 환승 구간까지 넘어간다.
            if (boarded) {
                s = s.copy(recovering = true)
            } else if (missCount >= 3) {
                phase = Phase.Lost
            }
            return
        }
        s = s.copy(recovering = false)
        missCount = 0
        train = current

        val position = leg.path.indexOf(current.stationIndex)
        if (position < 0) {
            val d = leg.line.distance(current.stationIndex, leg.board, leg.increasing)
            if (boarded) {
                legFinished()   // 내릴 역을 지나쳤다.
            } else if (d != null && (!leg.line.isLoop || d <= leg.line.stations.size / 2)) {
                phase = Phase.Waiting(d)
            } else {
                phase = Phase.Lost   // 승차역을 이미 지나간 열차
            }
            return
        }

        if (position > 0 || current.status != Train.Status.APPROACHING) boarded = true
        if (!boarded) {
            phase = Phase.Waiting(0)
            return
        }

        val remaining = leg.stops - position
        phase = Phase.Riding(remaining)
        announce(current, remaining)
        if (remaining == 0 && current.status != Train.Status.APPROACHING) legFinished()
    }

    private val destination: String get() = leg.destName.removeSuffix("역") + "역"

    private fun announceEnd() {
        val title = if (isLastLeg) "이번 역에서 내리세요" else "이번 역에서 환승하세요"
        val board = if (isLastLeg) null else {
            val next = legs[legIndex + 1]
            TripAnnouncement.board(next.line.name, next.line.label(next.increasing, next.board))
        }
        notifier.send(title, "${destination}입니다.${board?.let { " $it" } ?: ""}")
        val clip = if (isLastLeg) TripAnnouncement.Clip.NOW_EXIT else TripAnnouncement.Clip.NOW_TRANSFER
        onImportant?.invoke(TripAnnouncement(clip, title, listOfNotNull(TripAnnouncement.station(leg.destName), board)))
    }

    private fun announce(current: Train, remaining: Int) {
        val leg = leg
        val stationName = leg.line.stations[current.stationIndex]
        val target = if (isLastLeg) destination else "환승역 ${leg.destName}"

        if (remaining == 0) {
            cancelSleep()
            s = s.copy(estimatedEnd = Instant.now())
            if (!endSent) {
                endSent = true
                soonSent = true
                notifier.cancel(FALLBACK_ID)
                notifier.cancel(ARRIVAL_ID)
                announceEnd()
            }
            return
        }

        if (!soonSent && remaining <= settings.alightStopsBefore) {
            soonSent = true
            lastAnnouncedStation = current.stationIndex
            notifier.cancel(FALLBACK_ID)
            val title = if (isLastLeg) "곧 내리실 역입니다" else "곧 환승역입니다"
            notifier.send(title, "${target}까지 ${remaining}정거장 남았습니다. (현재 $stationName)")
            // 역 이름과 남은 정거장을 한 문장에 넣으면 역마다 문장이 세 벌씩 필요해지므로 나눠 읽는다.
            val sentences = listOfNotNull(TripAnnouncement.station(leg.destName), TripAnnouncement.remaining(remaining),
                fastTransferDoor?.let(TripAnnouncement::fastTransfer))
            val clip = if (isLastLeg) TripAnnouncement.Clip.SOON_EXIT else TripAnnouncement.Clip.SOON_TRANSFER
            onImportant?.invoke(TripAnnouncement(clip, title, sentences))
        } else if (remaining <= settings.alightStopsBefore && lastAnnouncedStation != current.stationIndex) {
            // 알리기 시작한 뒤로는 역을 지날 때마다 남은 정거장을 센다. 수면 모드에서도 멈추지 않는다.
            lastAnnouncedStation = current.stationIndex
            val next = remaining == 1
            val title = if (next) (if (isLastLeg) "다음 역에서 내리세요" else "다음 역에서 환승하세요") else (if (isLastLeg) "곧 내리실 역입니다" else "곧 환승역입니다")
            notifier.send(title, "${target}까지 ${remaining}정거장 남았습니다. (현재 $stationName)")
            // 소리 내어 읽는 것은 처음과 바로 앞 역, 내릴 역뿐이다. 역마다 읽으면 듣던 것을 자꾸 끊는다.
            if (next) {
                val clip = if (isLastLeg) TripAnnouncement.Clip.NEXT_EXIT else TripAnnouncement.Clip.NEXT_TRANSFER
                onImportant?.invoke(TripAnnouncement(clip, title, listOf(TripAnnouncement.station(leg.destName))))
            }
        } else if (!s.sleeping && settings.stationAlerts && current.status != Train.Status.DEPARTED && lastAnnouncedStation != current.stationIndex) {
            lastAnnouncedStation = current.stationIndex
            notifier.send("이번 정거장: $stationName", "${target}까지 ${remaining}정거장 남았습니다.")
        }

        // 앱이 백그라운드로 가면 위치 확인이 멈출 수 있으므로, 예상 시각 기준 알림을 미리 걸어 두고 갱신할 때마다 다시 맞춘다.
        val line = leg.line
        val now = Instant.now()
        val elapsed = s.sightings[TripState.sightingKey(current, line)]?.let { seconds(it.since, now) } ?: 0.0
        val rest = leg.path.takeLast(remaining + 1)

        val arrival = leg.arrivalSeconds(remaining, current)
        val estimate = arrival - maxOf(0.0, elapsed)
        s = s.copy(estimatedEnd = now.plusMillis((estimate * 1000).toLong()))

        if (s.sleeping) sleepAlerts.update(s, settings.alightStopsBefore, now)

        // 내릴 역의 몇 정거장 전: 실제 알림이 아직 나가지 않았을 때만.
        if (!soonSent) {
            notifier.send(
                id = FALLBACK_ID,
                title = if (isLastLeg) "곧 내리실 역입니다 (예상)" else "곧 환승역입니다 (예상)",
                body = "예상 시각 기준으로 ${target}에 가까워졌습니다. 앱을 열어 실제 위치를 확인하세요.",
                after = fallbackDelay(line.secondsAlong(rest.dropLast(settings.alightStopsBefore), current), elapsed),
            )
        }

        // 내릴 역 도착: 몇 정거장 전 알림이 울린 뒤에도 계속 걸어 둔다. 그 뒤에 화면을 잠가도 내릴 때를 놓치지 않게 한다.
        // 늦는 것보다 이른 것이 나으므로 마지막 역의 정차 시간만큼 당긴다.
        if (!endSent) {
            notifier.send(
                id = ARRIVAL_ID,
                title = if (isLastLeg) "내릴 역에 도착할 시각입니다 (예상)" else "환승역에 도착할 시각입니다 (예상)",
                body = "예상 시각 기준으로 ${target}에 도착합니다. 역 이름을 확인하고 ${if (isLastLeg) "내리세요" else "갈아타세요"}.",
                after = fallbackDelay(arrival, elapsed),
            )
        }
    }

    // 탈 열차를 스스로 고른다. 갈아탈 때는 걸어가는 시간 뒤에 올 열차를, 바로 떠날 때(`autoPick`)는 가장 먼저 올 열차를 고른다.
    // 설 지 확신할 수 없는 급행은 건너뛴다. 마땅한 열차가 아직 없으면 다음 갱신에서 다시 본다.
    internal fun pickTransfer(now: Instant) {
        val ready = s.transferReadyAt
        if (ready == null && !s.autoPick) return
        if (trainNo != null || errorMessage != null) return
        val pick = s.earliest(now, ready?.let { maxOf(0.0, seconds(now, it)) } ?: 0.0) ?: return
        s = s.copy(transferReadyAt = null, autoPick = false, trainNo = pick.id, pickedAutomatically = true)
        apply(pick.train)
        onUpdate?.invoke()
    }

    // 간편 알림에서는 사용자가 확인한 역에서만 시계를 다시 맞춘다. 앱 복귀로 예약이 밀리지 않게 한다.
    fun depart(position: Int, now: Instant) {
        if (!s.simple || phase == Phase.Arrived || position !in 0 until leg.stops) return
        val keepSleep = s.sleeping
        resetLegState()
        val rest = leg.path.drop(position)
        val seconds = maxOf(1.0, leg.arrivalSeconds(leg.stops - position))
        s = s.copy(boarded = true, phase = Phase.Riding(leg.stops - position),
            estimatedEnd = now.plusMillis((seconds * 1000).toLong()), sleeping = keepSleep)
        val before = leg.line.secondsAlong(rest.dropLast(settings.alightStopsBefore))
        if (before > 0 && before < seconds) {
            notifier.send(FALLBACK_ID, "곧 ${leg.destName}역입니다 (예상)", "열차 안에서 역 이름을 확인해 주세요.", before)
        }
        notifier.send(ARRIVAL_ID, if (isLastLeg) "하차 시각입니다 (예상)" else "환승 시각입니다 (예상)",
            "${leg.destName}역인지 확인해 주세요.", seconds)
        if (s.sleeping) sleepAlerts.update(s, settings.alightStopsBefore, now)
        onUpdate?.invoke()
    }

    fun setSleeping(enabled: Boolean, now: Instant) {
        if (!boarded || phase == Phase.Arrived) return
        cancelSleep()
        if (enabled && s.canStartSleep(now)) {
            s = s.copy(sleeping = true)
            sleepAlerts.update(s, settings.alightStopsBefore, now)
        }
        onUpdate?.invoke()
    }

    private fun cancelSleep() {
        s = s.copy(sleeping = false)
        sleepAlerts.cancel()
    }

    fun confirmArrival() {
        if ((!s.recovering && !s.simple) || !boarded || phase == Phase.Arrived) return
        job?.cancel()
        s = s.copy(recovering = false)
        endSent = true
        legFinished()
        onUpdate?.invoke()
    }

    private fun legFinished() {
        cancelSleep()
        notifier.cancel(FALLBACK_ID)
        notifier.cancel(ARRIVAL_ID)
        if (!endSent) {
            announceEnd()
        }

        if (isLastLeg) {
            endSent = true
            phase = Phase.Arrived
            job?.cancel()
            return
        }

        // 다음 구간으로 넘어가 갈아탈 열차를 찾는다.
        legIndex += 1
        resetLegState()
        clearArrivals()
        lastTrains = emptyList()
        s = s.copy(
            candidates = emptyList(),
            lineTrains = emptyList(),
            previewIndex = null,
            previewTrains = emptyList(),
            phase = Phase.Choosing,
        )
        // 경로 비용 7분에는 대기도 포함되어 있어 걷는 시간은 기본 3분으로 잡는다.
        val walk = 180L + legs[legIndex - 1].line.extraTransferSeconds + leg.line.extraTransferSeconds
        if (!s.simple) s = s.copy(transferReadyAt = Instant.now().plusSeconds(walk))
        start()
    }

    companion object {
        // 예상 시각에 울리도록 걸어 두는 알림: 내릴 역 몇 정거장 전
        const val FALLBACK_ID = "leg-end-fallback"

        // 예상 시각에 울리도록 걸어 두는 알림: 내릴 역 도착
        const val ARRIVAL_ID = "leg-end-arrival"

        // 따로 보고 있는 구간의 열차를 다시 받는 간격(초). 호출 한도를 아끼려고 지금 구간보다 느슨하게 본다.
        const val PREVIEW_SECONDS = 30.0

        // 승차역 도착 정보를 다시 묻는 간격. 위치 조회와 하루 한도를 함께 쓰는 것으로 보고 드물게 묻는다.
        // 받은 시각은 화면에서 스스로 줄어드므로, 곧 들어올 열차가 없으면 더 드물게 묻는다.
        const val ARRIVALS_SECONDS = 30.0
        const val ARRIVALS_RELAXED_SECONDS = 60.0

        // 이 시간 안에 들어올 열차가 있으면 자주 묻는다.
        const val ARRIVALS_SOON = 180.0

        // 받은 도착 정보를 믿는 시간. 드물게 물을 때 한 번 실패해도 이어지도록 그 간격의 두 배보다 길게 둔다.
        const val ARRIVALS_LIFETIME = 150.0

        const val MINIMUM_FALLBACK_DELAY = 25.0

        const val QUOTA_TITLE = "실시간 조회 횟수를 모두 썼습니다"

        // 도착 정보를 다시 묻기까지 기다릴 시간. `nearest`는 받아 둔 것 가운데 가장 먼저 들어올 열차까지 남은 시간이다.
        fun arrivalsInterval(nearest: Double?): Double =
            if (nearest != null && nearest > ARRIVALS_SOON) ARRIVALS_RELAXED_SECONDS else ARRIVALS_SECONDS

        // 역을 기준으로 열차가 얼마나 앞(-)이나 뒤(+)에 있는지, 역 사이를 1로 본 값.
        // 출발한 열차는 다음 역 쪽으로 절반까지만, 다가오는 열차는 역 바로 앞까지만 움직인다. 그 너머는 다음 갱신이 알려 준다.
        fun offset(status: Train.Status, elapsed: Double, segment: Double): Double {
            val moved = if (segment > 0) maxOf(0.0, elapsed) / segment else 0.0
            return when (status) {
                Train.Status.ARRIVED -> 0.0
                // 갱신 사이에만 진입은 감속하고 출발은 가속한다. 정차 여부는 실시간 정보에 맡긴다.
                Train.Status.APPROACHING -> {
                    val remaining = maxOf(0.0, 1 - moved / 0.33)
                    -0.12 - 0.33 * remaining * remaining
                }
                Train.Status.DEPARTED -> {
                    val progress = minOf(1.0, moved / 0.4)
                    0.1 + 0.4 * progress * progress
                }
            }
        }

        // 실시간 API를 다시 부르기까지 기다릴 시간(초).
        // 탈 때와 내릴 때가 가까우면 10초마다 불러 화면이 실제 위치를 바로 따라가게 한다.
        // 하루 호출 한도(키 하나에 1,000회)가 있으므로, 열차가 아직 멀거나 아무것도 고르지 않은 채 오래 켜 두었거나
        // 불러도 소용없을 때는 간격을 띄운다. 그 사이 화면의 열차는 역 사이 운행 시간으로 어림해 움직인다.
        // 타고 있는 동안의 간격은 `MINIMUM_FALLBACK_DELAY`보다 짧아야 한다 (예상 알림이 앱이 보는 동안 울리지 않도록).
        fun pollSeconds(phase: Phase, idle: Double, errors: Int, blocked: Boolean, alightStopsBefore: Int, recovering: Boolean = false): Double {
            if (blocked) return 300.0
            // 탑승한 열차를 다시 찾는 동안에는 선택 대기보다 자주 확인하되 장기 장애 때는 호출을 줄인다.
            if (recovering && phase is Phase.Riding) {
                if (idle >= 30 * 60) return 120.0
                return if (errors > 3 || idle >= 5 * 60) 30.0 else 15.0
            }
            if (errors > 3) return 60.0   // 터널에서 잠깐 끊긴 것일 수 있어 처음 몇 번은 바로 다시 해 본다.
            return when (phase) {
                Phase.Choosing, Phase.Lost -> if (idle < 5 * 60) 15.0 else if (idle < 30 * 60) 60.0 else 120.0
                // 열차가 멀수록 느슨하게 본다. 승차역에 들어오는 순간은 놓치지 않게 가까우면 촘촘히 본다.
                is Phase.Waiting -> if (phase.stops >= 10) 30.0 else if (phase.stops >= 6) 20.0 else if (phase.stops >= 3) 15.0 else 10.0
                is Phase.Riding -> {
                    // 알림을 줄 역이 멀수록 느슨하게 본다.
                    val ahead = phase.stops - alightStopsBefore
                    if (ahead > 6) 20.0 else if (ahead > 2) 15.0 else 10.0
                }
                Phase.Arrived -> 300.0
            }
        }

        // 예약 알림을 지금부터 몇 초 뒤에 울릴지.
        // `estimate`는 열차가 지금 상태(어느 역에 진입·도착·출발)가 된 때부터 걸릴 시간이고, `elapsed`는 그때부터 지난 시간이다.
        // 갱신할 때마다 "지금부터"로 다시 걸면 예약이 계속 뒤로 밀리므로 지난 시간을 뺀다.
        // 앱이 위치를 확인하는 동안에는 울리지 않도록, 확인 간격보다 긴 최솟값을 둔다. 갱신이 끊기면 그만큼 뒤에 울린다.
        fun fallbackDelay(estimate: Double, elapsed: Double): Double =
            maxOf(estimate - maxOf(elapsed, 0.0), MINIMUM_FALLBACK_DELAY)

        // `from`에서 `to`까지 흐른 시간(초)
        internal fun seconds(from: Instant, to: Instant): Double = java.time.Duration.between(from, to).toMillis() / 1000.0
    }
}
