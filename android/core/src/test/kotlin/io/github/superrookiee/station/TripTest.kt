package io.github.superrookiee.station

import io.github.superrookiee.station.model.Boarding
import io.github.superrookiee.station.model.FastTransferData
import io.github.superrookiee.station.model.RoutePlanner
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.model.Train
import io.github.superrookiee.station.service.TrainServiceError
import io.github.superrookiee.station.trip.SleepAlerts
import io.github.superrookiee.station.trip.TripAnnouncement
import io.github.superrookiee.station.trip.TripTracker
import io.github.superrookiee.station.trip.TripTracker.Phase
import java.io.File
import java.text.Normalizer
import java.time.Instant
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TripTrackerTest {
    @Test
    fun retriesBoardedTrainWithoutIgnoringQuota() {
        fun retry(idle: Double, errors: Int = 0, blocked: Boolean = false) =
            TripTracker.pollSeconds(Phase.Riding(8), idle, errors, blocked, 1, recovering = true)
        assertEquals(15.0, retry(299.0), 0.0)
        assertEquals(30.0, retry(300.0), 0.0)
        assertEquals(30.0, retry(60.0, errors = 4), 0.0)
        assertEquals(120.0, retry(1800.0), 0.0)
        assertEquals(300.0, retry(600.0, blocked = true), 0.0)
    }

    // MARK: - 위치 확인 간격

    private fun poll(phase: Phase, idle: Double = 0.0, errors: Int = 0, blocked: Boolean = false): Double =
        TripTracker.pollSeconds(phase, idle, errors, blocked, alightStopsBefore = 1)

    @Test
    fun pollsOftenWhenItMatters() {
        assertEquals(15.0, poll(Phase.Choosing), 0.0)
        assertEquals(10.0, poll(Phase.Waiting(2)), 0.0)
        assertEquals("알림을 줄 역이 가까울 때", 10.0, poll(Phase.Riding(3)), 0.0)
        assertEquals(10.0, poll(Phase.Riding(0)), 0.0)
        assertEquals("잠깐 끊긴 것은 바로 다시 해 본다", 10.0, poll(Phase.Riding(3), errors = 2), 0.0)
    }

    @Test
    fun pollsLessWhenFarOrIdleOrBlocked() {
        assertEquals(15.0, poll(Phase.Waiting(3)), 0.0)
        assertEquals(20.0, poll(Phase.Waiting(8)), 0.0)
        assertEquals(30.0, poll(Phase.Waiting(12)), 0.0)
        assertEquals(15.0, poll(Phase.Riding(4)), 0.0)
        assertEquals(15.0, poll(Phase.Riding(7)), 0.0)
        assertEquals("알림을 줄 역이 아주 멀 때", 20.0, poll(Phase.Riding(8)), 0.0)
        assertEquals(20.0, poll(Phase.Riding(30)), 0.0)
        assertEquals(60.0, poll(Phase.Choosing, idle = 15.0 * 60), 0.0)
        assertEquals(120.0, poll(Phase.Lost, idle = 45.0 * 60), 0.0)
        assertEquals(60.0, poll(Phase.Riding(1), errors = 5), 0.0)
        assertEquals("호출 한도를 다 썼으면 불러도 소용없다", 300.0, poll(Phase.Riding(1), blocked = true), 0.0)
    }

    @Test
    fun farThresholdFollowsAlertSetting() {
        assertEquals(10.0, TripTracker.pollSeconds(Phase.Riding(5), idle = 0.0, errors = 0, blocked = false, alightStopsBefore = 3), 0.0)
        assertEquals(15.0, TripTracker.pollSeconds(Phase.Riding(5), idle = 0.0, errors = 0, blocked = false, alightStopsBefore = 1), 0.0)
    }

    // MARK: - 예상 시각에 울리는 예약 알림

    // 같은 위치에서 갱신이 거듭돼도 예약 시각이 뒤로 밀리지 않고, 위치를 확인하는 동안에는 울리지 않는다.
    @Test
    fun fallbackDelayCountsFromWhenTheTrainWasSeen() {
        assertEquals(180.0, TripTracker.fallbackDelay(estimate = 180.0, elapsed = 0.0), 0.0)
        assertEquals("지난 시간만큼 당긴다", 120.0, TripTracker.fallbackDelay(estimate = 180.0, elapsed = 60.0), 0.0)
        assertEquals(TripTracker.MINIMUM_FALLBACK_DELAY, TripTracker.fallbackDelay(estimate = 180.0, elapsed = 170.0), 0.0)
        assertEquals("예상보다 늦는 열차", TripTracker.MINIMUM_FALLBACK_DELAY, TripTracker.fallbackDelay(estimate = 60.0, elapsed = 600.0), 0.0)
        assertEquals(180.0, TripTracker.fallbackDelay(estimate = 180.0, elapsed = -5.0), 0.0)
        // 열차를 따라가는 동안의 확인 간격(가장 길 때 20초)보다 길어야, 앱이 보고 있는 동안에는 예상 알림이 울리지 않는다.
        for (stops in 0..40) {
            assertTrue(TripTracker.MINIMUM_FALLBACK_DELAY > TripTracker.pollSeconds(Phase.Riding(stops), idle = 0.0, errors = 0, blocked = false, alightStopsBefore = 1))
        }
    }

    // MARK: - 승차역 도착 정보를 묻는 간격

    @Test
    fun asksArrivalsLessOftenWhenNothingIsDueSoon() {
        assertEquals("받은 것이 없으면 자주 묻는다", 30.0, TripTracker.arrivalsInterval(nearest = null), 0.0)
        assertEquals(30.0, TripTracker.arrivalsInterval(nearest = 90.0), 0.0)
        assertEquals(30.0, TripTracker.arrivalsInterval(nearest = 180.0), 0.0)
        assertEquals("한참 남았으면 받은 시각이 스스로 줄어들게 둔다", 60.0, TripTracker.arrivalsInterval(nearest = 400.0), 0.0)
        // 드물게 물을 때 한 번 실패해도 받아 둔 시각이 그 사이에 버려지지 않는다.
        assertTrue(TripTracker.ARRIVALS_LIFETIME > TripTracker.ARRIVALS_RELAXED_SECONDS * 2)
    }

    // MARK: - 화면의 열차 위치

    @Test
    fun trainMovesBetweenUpdatesButNeverPastTheNextStation() {
        assertEquals(0.0, TripTracker.offset(Train.Status.ARRIVED, elapsed = 40.0, segment = 120.0), 0.0)
        assertEquals(0.1, TripTracker.offset(Train.Status.DEPARTED, elapsed = 0.0, segment = 120.0), 0.001)
        assertEquals("출발 직후에는 천천히 가속한다", 0.2, TripTracker.offset(Train.Status.DEPARTED, elapsed = 24.0, segment = 120.0), 0.001)
        assertEquals("진입하면서 감속한다", -0.2025, TripTracker.offset(Train.Status.APPROACHING, elapsed = 19.8, segment = 120.0), 0.001)
        assertEquals("다음 갱신 없이는 절반을 넘지 않는다", 0.5, TripTracker.offset(Train.Status.DEPARTED, elapsed = 600.0, segment = 120.0), 0.0)
        assertEquals(-0.45, TripTracker.offset(Train.Status.APPROACHING, elapsed = 0.0, segment = 120.0), 0.001)
        assertEquals("역에 닿은 것으로 그리지는 않는다", -0.12, TripTracker.offset(Train.Status.APPROACHING, elapsed = 600.0, segment = 120.0), 0.0)
        assertEquals("운행 시간을 모르면 움직이지 않는다", 0.1, TripTracker.offset(Train.Status.DEPARTED, elapsed = 30.0, segment = 0.0), 0.0)
    }

    // MARK: - 저장과 복원

    private fun makeTracker(): TripTracker {
        val option = RoutePlanner.options("합정", "혜화").first()
        assertTrue(option.legs.size > 1)
        return TripTracker(option.legs, service = MockTrainService(), settings = FixedSettings(), notifier = RecordingNotifier(), scope = CoroutineScope(Job()))
    }

    @Test
    fun restoresRidingState() {
        val tracker = makeTracker()
        val saved = TripTracker.Saved(legIndex = 0, trainNo = "2003", boarded = true, soonSent = true, endSent = false, lastAnnouncedStation = 4, stops = 3)
        val decoded = Json.decodeFromString<TripTracker.Saved>(Json.encodeToString(saved))
        assertEquals(saved, decoded)

        tracker.restore(decoded)
        assertEquals("2003", tracker.trainNo)
        assertTrue(tracker.boarded)
        assertEquals(Phase.Riding(3), tracker.phase)
        assertEquals(saved, tracker.saved)
    }

    @Test
    fun restoresWaitingForTransferTrain() {
        val tracker = makeTracker()
        tracker.restore(TripTracker.Saved(legIndex = 1, trainNo = null, boarded = false, soonSent = false, endSent = false, lastAnnouncedStation = null, stops = null))
        assertEquals(1, tracker.legIndex)
        assertEquals(Phase.Choosing, tracker.phase)
        assertFalse(tracker.boarded)
    }

    @Test
    fun ignoresStateForAnotherRoute() {
        val tracker = makeTracker()
        tracker.restore(TripTracker.Saved(legIndex = 9, trainNo = "2003", boarded = true, soonSent = false, endSent = false, lastAnnouncedStation = null, stops = 2))
        assertEquals(0, tracker.legIndex)
        assertNull(tracker.trainNo)
        assertEquals(Phase.Choosing, tracker.phase)
    }
}

// 안내 중 알림을 언제 보내고, 예상 시각 알림을 언제 걸고 지우는지.
class TripAlertTest {
    private val notifier = RecordingNotifier()
    private val service = ScriptedService()
    private val settings = FixedSettings(alightStopsBefore = 1, stationAlerts = false)

    // 열차를 이미 타고 있는 상태의 안내
    private fun TestScope.riding(from: String, to: String, via: String? = null): TripTracker {
        val option = RoutePlanner.options(from, to, via).first()
        val tracker = TripTracker(option.legs, via, service, settings, notifier, backgroundScope)
        tracker.restore(TripTracker.Saved(legIndex = 0, trainNo = "T1", boarded = true, soonSent = false, endSent = false, lastAnnouncedStation = null, stops = null))
        return tracker
    }

    @Test
    fun thisStopIsTheNextStationOnceTheTrainLeaves() = runTest {
        val tracker = riding("삼성", "강남")
        move(tracker, 3, Train.Status.ARRIVED)
        assertEquals("삼성", tracker.state.value.currentStationName)
        // 삼성을 떠나면 선릉에 다가가기 전이라도 선릉을 가리키되, 아직 닿지 않았으므로 "다음 정거장"이라고 한다.
        move(tracker, 3, Train.Status.DEPARTED)
        assertEquals("선릉", tracker.state.value.currentStationName)
        assertEquals("다음 정거장은 선릉", tracker.state.value.headline)
        assertNull(tracker.state.value.approachMessage(2))
        assertEquals("남은 정거장 수는 그대로다", Phase.Riding(3), tracker.phase)
        move(tracker, 2, Train.Status.APPROACHING)
        assertEquals("이번 정거장은 선릉", tracker.state.value.headline)
        assertEquals("2정거장 뒤에 내리세요", tracker.state.value.approachMessage(2))
        move(tracker, 1, Train.Status.DEPARTED)
        assertEquals("강남", tracker.state.value.currentStationName)
        assertEquals("다음 역에서 내리세요", tracker.state.value.approachMessage(2))
        tracker.stop()
    }

    // 타고 있는 열차를 구간 끝에서 `remaining`정거장 앞에 놓고 위치를 한 번 확인한다.
    private suspend fun move(tracker: TripTracker, remaining: Int, status: Train.Status = Train.Status.DEPARTED) {
        val leg = tracker.leg
        service.trains = listOf(
            Train(
                id = "T1", stationIndex = leg.path[leg.stops - remaining], status = status, increasing = leg.increasing,
                terminus = leg.line.stations[if (leg.increasing) leg.line.stations.size - 1 else 0],
                isExpress = false, isLast = false, receivedAt = Instant.now(),
            ),
        )
        tracker.refresh()
    }

    @Test
    fun repeatedOldPositionIsNotLive() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, 6)
        val state = tracker.state.value
        val received = requireNotNull(state.train?.receivedAt)
        // 다음 역까지 가는 동안은 소식이 없어도 정상이므로 그 시간만큼 더 기다린다.
        val limit = state.delayLimit.toLong()
        assertTrue(limit > SubwayLine.SILENCE_MARGIN.toLong())
        assertFalse(state.copy(lastUpdated = received.plusSeconds(limit - 1)).positionDelayed)
        assertTrue(state.copy(lastUpdated = received.plusSeconds(limit)).positionDelayed)
        tracker.stop()
    }

    @Test
    fun schedulesBothEstimatedAlertsWhileFarAway() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, remaining = 6)

        assertEquals(Phase.Riding(6), tracker.phase)
        assertTrue("아직 알릴 것이 없다", notifier.sent.isEmpty())
        val soon = notifier.pending.getValue(TripTracker.FALLBACK_ID)
        val arrival = notifier.pending.getValue(TripTracker.ARRIVAL_ID)
        assertTrue("도착 알림은 한 정거장 전 알림보다 나중이다", arrival > soon)
        assertTrue("여섯 정거장 앞이면 몇 분은 남았다", soon > 5 * 60)
        tracker.stop()
    }

    @Test
    fun estimatesMoveUpAsTheTrainGetsCloser() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, remaining = 6)
        val before = notifier.pending.getValue(TripTracker.ARRIVAL_ID)
        move(tracker, remaining = 3)
        val after = notifier.pending.getValue(TripTracker.ARRIVAL_ID)
        assertTrue(after < before)
        tracker.stop()
    }

    // 한 정거장 전 알림이 실제로 울린 뒤에도 도착 예약은 남아 있어야 한다. 그 뒤에 화면을 잠가도 내릴 때를 알린다.
    @Test
    fun arrivalEstimateSurvivesTheSoonAlert() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, remaining = 3)
        move(tracker, remaining = 1, status = Train.Status.ARRIVED)

        assertEquals(listOf("곧 내리실 역입니다"), notifier.sent)
        assertNull("실제 알림이 나갔으니 예상 알림은 지운다", notifier.pending[TripTracker.FALLBACK_ID])
        assertNotNull(notifier.pending[TripTracker.ARRIVAL_ID])

        // 같은 자리에서 위치를 다시 확인해도 알림을 또 보내지 않는다.
        move(tracker, remaining = 1, status = Train.Status.DEPARTED)
        assertEquals(listOf("곧 내리실 역입니다"), notifier.sent)
        assertNull(notifier.pending[TripTracker.FALLBACK_ID])
        assertNotNull(notifier.pending[TripTracker.ARRIVAL_ID])
        tracker.stop()
    }

    @Test
    fun realArrivalReplacesTheEstimates() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, remaining = 1, status = Train.Status.ARRIVED)
        move(tracker, remaining = 0, status = Train.Status.ARRIVED)

        assertEquals(Phase.Arrived, tracker.phase)
        assertEquals(listOf("곧 내리실 역입니다", "이번 역에서 내리세요"), notifier.sent)
        assertTrue(notifier.pending.isEmpty())
        tracker.stop()
    }

    // 화면을 잠갔다가 내릴 역을 지나서야 앱을 다시 열었을 때
    @Test
    fun overshootingStillTellsYouToGetOff() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, remaining = 4)
        val leg = tracker.leg
        service.trains = listOf(
            Train(
                id = "T1", stationIndex = leg.dest + (if (leg.increasing) 1 else -1), status = Train.Status.ARRIVED, increasing = leg.increasing,
                terminus = "왕십리", isExpress = false, isLast = false, receivedAt = Instant.now(),
            ),
        )
        tracker.refresh()

        assertEquals(Phase.Arrived, tracker.phase)
        assertEquals(listOf("이번 역에서 내리세요"), notifier.sent)
        assertTrue(notifier.pending.isEmpty())
        tracker.stop()
    }

    @Test
    fun endingOrRechoosingClearsTheEstimates() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, remaining = 5)
        assertEquals(2, notifier.pending.size)
        tracker.clearTrain()
        assertTrue("다른 열차를 고르면 앞 열차의 예약은 지운다", notifier.pending.isEmpty())
        tracker.stop()

        val other = riding("서현", "선릉")
        move(other, remaining = 5)
        assertEquals(2, notifier.pending.size)
        other.stop()
        assertTrue("안내를 끝내면 예약도 지운다", notifier.pending.isEmpty())
    }

    // iOS의 `testClipNameMatchesTheGeneratedFiles`와 같은 값이어야 두 앱이 같은 파일을 찾는다.
    @Test
    fun clipNameMatchesTheGeneratedFiles() {
        assertEquals("v02e9f1ac1dd751fd", TripAnnouncement.clipName("강남역이에요."))
        // 자모를 풀어 쓴 글도 같은 파일을 가리킨다.
        assertEquals("v02e9f1ac1dd751fd", TripAnnouncement.clipName(Normalizer.normalize("강남역이에요.", Normalizer.Form.NFD)))
    }

    // 노선 자료가 바뀌어 새 역이나 방면이 생기면 `Config/gen_voice.py`로 음성을 더 만들어야 한다.
    // 빠진 문장은 기기 음성이 읽어서, 안내 중에 목소리가 바뀐다.
    @Test
    fun everySpokenSentenceHasAClip() {
        val sentences = (1..3).mapNotNull(TripAnnouncement::remaining).toMutableSet()
        for (line in SubwayLine.all) {
            line.stations.forEachIndexed { index, station ->
                sentences.add(TripAnnouncement.station(station))
                for (increasing in listOf(true, false)) {
                    sentences.add(TripAnnouncement.board(line.name, line.label(increasing, index)))
                }
            }
        }
        FastTransferData.rows.forEach { sentences.add(TripAnnouncement.fastTransfer(it.door)) }

        // 앱은 이 폴더를 assets로 읽는다(`app/build.gradle.kts`). 테스트는 모듈 폴더에서 돈다.
        val voice = File("../../Station/Voice")
        assertEquals(emptyList<String>(), TripAnnouncement.Clip.entries.map { it.name.lowercase() }.filter { !File(voice, "$it.mp3").isFile })
        assertEquals(emptyList<String>(), sentences.filter { !File(voice, "${TripAnnouncement.clipName(it)}.mp3").isFile }.sorted())
        // 숫자를 읽을 음성은 세 정거장까지만 있다.
        assertNull(TripAnnouncement.remaining(4))
    }

    @Test
    fun transferAlertsAndMovesToTheNextLeg() = runTest {
        val tracker = riding("서현", "강남", via = "수서")
        val spoken = mutableListOf<TripAnnouncement>()
        tracker.onImportant = { spoken.add(it) }
        assertEquals(2, tracker.legs.size)
        move(tracker, remaining = 1, status = Train.Status.ARRIVED)
        assertEquals(listOf("곧 환승역입니다"), notifier.sent)
        assertEquals("다음 역에서 환승하세요", tracker.state.value.approachMessage(1))
        move(tracker, remaining = 0, status = Train.Status.ARRIVED)

        assertEquals(listOf("곧 환승역입니다", "이번 역에서 환승하세요"), notifier.sent)
        assertEquals(listOf(TripAnnouncement.Clip.SOON_TRANSFER, TripAnnouncement.Clip.NOW_TRANSFER), spoken.map { it.clip })
        val station = TripAnnouncement.station(tracker.legs[0].destName)
        assertEquals(listOf(station, "한 정거장 남았어요."), spoken.first().sentences.take(2))
        assertEquals(station, spoken.last().sentences.first())
        assertTrue(spoken.last().sentences.last().endsWith("열차를 타 주세요."))
        assertTrue(notifier.bodies.all { tracker.legs[0].destName in it })
        assertTrue(tracker.legs[1].line.name in notifier.bodies.last())
        assertEquals(1, tracker.legIndex)
        assertEquals(Phase.Choosing, tracker.phase)
        assertTrue("앞 구간의 예약이 다음 구간에서 울리면 안 된다", notifier.pending.isEmpty())
        tracker.stop()
    }

    @Test
    fun missingTrainKeepsEstimatesUntilRealArrival() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, 1)
        val pending = notifier.pending.toMap()
        service.trains = emptyList()
        repeat(4) { tracker.refresh() }
        assertTrue(tracker.state.value.recovering)
        assertEquals(Phase.Riding(1), tracker.phase)
        assertEquals(pending, notifier.pending)
        assertEquals(listOf("곧 내리실 역입니다"), notifier.sent)
        move(tracker, 0, Train.Status.ARRIVED)
        assertFalse(tracker.state.value.recovering)
        assertEquals(Phase.Arrived, tracker.phase)
        assertTrue(notifier.pending.isEmpty())
    }

    @Test
    fun confirmMissingTransferOnlyOnce() = runTest {
        val tracker = riding("서현", "강남", "수서")
        move(tracker, 1)
        tracker.confirmArrival()
        assertEquals(0, tracker.legIndex)
        service.trains = emptyList()
        repeat(3) { tracker.refresh() }
        assertEquals(0, tracker.legIndex)
        tracker.confirmArrival()
        tracker.confirmArrival()
        assertEquals(1, tracker.legIndex)
        assertEquals(Phase.Choosing, tracker.phase)
        assertNotNull(tracker.saved.transferReadyMillis)
        assertTrue(notifier.pending.isEmpty())
        assertEquals(listOf("곧 환승역입니다"), notifier.sent)
    }

    @Test
    fun simpleTripRestoresAndTransfersWithoutRequests() = runTest {
        val legs = RoutePlanner.options("서현", "강남", "수서").first().legs
        val tracker = TripTracker(legs, "수서", service, settings, notifier, backgroundScope, simple = true)
        val now = Instant.ofEpochSecond(1_900_000_000)
        tracker.start()
        tracker.refresh()
        tracker.refreshArrivals()
        tracker.depart(0, now)
        val original = notifier.pending.getValue(TripTracker.ARRIVAL_ID)
        tracker.setSleeping(true, now)
        tracker.depart(1, now)
        val adjusted = notifier.pending.getValue(TripTracker.ARRIVAL_ID)
        assertTrue(adjusted < original)
        val saved = Json.decodeFromString<TripTracker.Saved>(Json.encodeToString(tracker.saved))
        val restored = TripTracker(legs, "수서", service, settings, notifier, backgroundScope)
        restored.restore(saved)
        restored.start()
        val state = restored.state.value
        assertTrue(state.simple && state.sleeping && state.boarded)
        assertFalse(state.recovering)
        assertEquals(legs[0].stops - 1, state.displayStops(now))
        assertEquals(0, state.displayStops(now.plusMillis((adjusted * 1000).toLong())))
        assertEquals(kotlin.math.ceil(adjusted).toInt() - 10, state.timeLeft(now.plusSeconds(10)))
        restored.confirmArrival()
        assertEquals(1, restored.legIndex)
        assertFalse(restored.state.value.sleeping)
        assertTrue(notifier.pending.isEmpty())
        restored.depart(restored.leg.stops - 1, now)
        assertEquals(1, notifier.pending.size)
        restored.confirmArrival()
        assertEquals(Phase.Arrived, restored.phase)
        assertTrue(notifier.pending.isEmpty())
        assertEquals(0, service.calls)
    }

    @Test
    fun sleepCanBeDismissedWithoutLosingNormalAlerts() = runTest {
        val tracker = riding("서현", "선릉")
        move(tracker, 6)
        val normal = notifier.pending.toMap()
        tracker.setSleeping(true, Instant.now())
        assertEquals(normal.size + 3, notifier.pending.size)
        assertNull(notifier.pending["wake-one"])
        tracker.setSleeping(false, Instant.now())
        assertEquals(normal, notifier.pending)
        tracker.setSleeping(true, Instant.now())
        move(tracker, 0, Train.Status.APPROACHING)
        assertFalse(tracker.state.value.sleeping)
        assertTrue(notifier.pending.isEmpty())
    }

    @Test
    fun onBoardMatchesStationDirectionStatusAndFreshness() = runTest {
        val legs = RoutePlanner.options("서현", "선릉").first().legs
        val tracker = TripTracker(legs, null, service, settings, notifier, backgroundScope)
        val leg = tracker.leg
        val now = Instant.now()
        val at = leg.path[1]
        val a = Train("A", at, Train.Status.DEPARTED, leg.increasing, "왕십리", false, isLast = false, receivedAt = now)
        service.trains = listOf(a, a.copy(id = "B", increasing = !leg.increasing), a.copy(id = "C", receivedAt = now.minusSeconds(150)))
        tracker.refresh()
        val state = tracker.state.value
        assertEquals(listOf(a), state.matches(at, Train.Status.DEPARTED, now))
        assertTrue(state.matches(at, Train.Status.ARRIVED, now).isEmpty())
        assertTrue(state.matches(at, Train.Status.DEPARTED, now.plusSeconds(60)).isEmpty())
        tracker.selectTrain("A", alreadyOnBoard = true)
        assertEquals(Phase.Riding(leg.stops - 1), tracker.phase)
    }

    @Test
    fun delayDoesNotRepeatElapsedSleepWarning() = runTest {
        val state = riding("서현", "선릉").state.value.copy(phase = Phase.Riding(1))
        val alerts = SleepAlerts(notifier)
        val now = Instant.ofEpochSecond(1_900_000_000)
        fun update(elapsed: Long) {
            alerts.update(state.copy(estimatedEnd = now.plusSeconds(elapsed + 60)), 1, now.plusSeconds(elapsed))
        }
        update(0)
        assertEquals(15.0, notifier.pending.remove("wake-45"))
        update(16)
        assertNull(notifier.pending["wake-45"])
        assertEquals(40.0, notifier.pending["wake-20"])
        alerts.cancel()
        assertTrue(notifier.pending.isEmpty())
    }

    @Test
    fun sleepPausesStationAlertsOnlyUntilDismissed() = runTest {
        val tracker = riding("서현", "선릉")
        settings.stationAlerts = true
        move(tracker, 6)
        tracker.setSleeping(true, Instant.now())
        move(tracker, 5, Train.Status.ARRIVED)
        assertTrue(notifier.sent.isEmpty())
        tracker.setSleeping(false, Instant.now())
        move(tracker, 4, Train.Status.ARRIVED)
        assertEquals(1, notifier.sent.size)
    }

    @Test
    fun trainLongAtThePlatformIsNotOffered() {
        val leg = RoutePlanner.options("수원시청", "선릉", null).first().legs.first()
        val now = Instant.now()
        fun train(id: String, status: Train.Status, age: Long?) = Train(
            id = id, stationIndex = leg.board, status = status, increasing = leg.increasing,
            terminus = leg.line.stations[if (leg.increasing) leg.line.stations.size - 1 else 0],
            isExpress = false, isLast = false, receivedAt = age?.let { now.minusSeconds(it) },
        )
        val trains = listOf(train("갔음", Train.Status.ARRIVED, 150), train("서있음", Train.Status.ARRIVED, 40),
            train("들어옴", Train.Status.APPROACHING, 150), train("모름", Train.Status.ARRIVED, null))
        assertEquals("도착한 지 오래된 열차는 떠난 것으로 본다", setOf("서있음", "들어옴", "모름"), Boarding.candidates(trains, leg, now).map { it.id }.toSet())
        assertEquals(now, train("C", Train.Status.ARRIVED, 3600).since(now))
    }

    @Test
    fun countsDownEveryStationOnceAlertsBegin() = runTest {
        settings.alightStopsBefore = 3
        val spoken = mutableListOf<TripAnnouncement>()
        val tracker = riding("서현", "선릉")
        tracker.onImportant = { spoken.add(it) }
        move(tracker, remaining = 5, status = Train.Status.ARRIVED)
        move(tracker, remaining = 4, status = Train.Status.ARRIVED)
        assertTrue("알리기로 한 역보다 앞에서는 조용하다", notifier.sent.isEmpty())
        move(tracker, remaining = 3, status = Train.Status.ARRIVED)
        move(tracker, remaining = 3, status = Train.Status.DEPARTED)
        move(tracker, remaining = 2, status = Train.Status.APPROACHING)
        move(tracker, remaining = 2, status = Train.Status.ARRIVED)
        move(tracker, remaining = 1, status = Train.Status.DEPARTED)
        assertEquals("역마다 한 번씩만 센다", listOf("곧 내리실 역입니다", "곧 내리실 역입니다", "다음 역에서 내리세요"), notifier.sent)
        assertEquals(listOf(TripAnnouncement.Clip.SOON_EXIT, TripAnnouncement.Clip.NEXT_EXIT), spoken.map { it.clip })
        move(tracker, remaining = 0, status = Train.Status.ARRIVED)
        assertEquals(listOf("선릉역이에요. 세 정거장 남았어요.", "선릉역이에요.", "선릉역이에요."), spoken.map { it.detail })
        assertEquals("이번 역에서 내리세요", notifier.sent.last())
        tracker.stop()
    }

    @Test
    fun stationAlertsFollowTheSetting() = runTest {
        settings.stationAlerts = true
        val tracker = riding("서현", "선릉")
        move(tracker, remaining = 5, status = Train.Status.ARRIVED)
        move(tracker, remaining = 5, status = Train.Status.DEPARTED)
        move(tracker, remaining = 4, status = Train.Status.ARRIVED)
        assertEquals("역마다 한 번씩만 알린다", 2, notifier.sent.size)
        assertTrue(notifier.sent.all { it.startsWith("이번 정거장: ") })
        tracker.stop()
    }
}

// 위치 확인을 스스로 되풀이하는 동작. iOS 판에는 없는 테스트로, 코루틴으로 옮긴 부분이 같은 규칙을 따르는지 본다.
// 기다리는 시간은 테스트의 가상 시계로 흐른다.
@OptIn(ExperimentalCoroutinesApi::class)
class TripLoopTest {
    private val notifier = RecordingNotifier()
    private val service = ScriptedService()
    private val settings = FixedSettings(alightStopsBefore = 1, stationAlerts = false)

    @Test
    fun autoPickChoosesTheFirstTrainToArrive() = runTest {
        val legs = RoutePlanner.options("서현", "선릉").first().legs
        val leg = legs[0]
        val approach = leg.line.approach(leg.board, leg.increasing, 4)
        val tracker = TripTracker(legs, service = service, settings = settings, notifier = notifier, scope = backgroundScope, autoPick = true)
        // 아직 받은 열차가 없으면 고르지 않고 기다린다.
        tracker.pickTransfer(Instant.now())
        assertNull(tracker.trainNo)
        assertTrue(tracker.state.value.autoPick)

        service.trains = listOf(
            train("먼", approach.first(), Train.Status.DEPARTED, leg.increasing, "왕십리"),
            train("가까운", approach.last(), Train.Status.DEPARTED, leg.increasing, "왕십리"),
            train("반대", approach.last(), Train.Status.DEPARTED, !leg.increasing, "왕십리"),
        )
        tracker.refresh()
        tracker.pickTransfer(Instant.now())
        assertEquals("가까운", tracker.trainNo)
        assertEquals(Phase.Waiting(1), tracker.phase)
        assertFalse(tracker.state.value.autoPick)
        assertTrue(tracker.state.value.pickedAutomatically)

        // 사용자가 선택을 풀면 직접 고르겠다는 뜻이므로 다시 스스로 고르지 않는다.
        tracker.clearTrain()
        assertFalse(tracker.state.value.pickedAutomatically)
        tracker.pickTransfer(Instant.now())
        assertNull(tracker.trainNo)
        tracker.stop()
    }

    @Test
    fun withoutAutoPickTheUserChooses() = runTest {
        val legs = RoutePlanner.options("서현", "선릉").first().legs
        val leg = legs[0]
        val near = leg.line.approach(leg.board, leg.increasing, 2).last()
        service.trains = listOf(train("N", near, Train.Status.DEPARTED, leg.increasing, "왕십리"))
        val tracker = TripTracker(legs, service = service, settings = settings, notifier = notifier, scope = backgroundScope)
        tracker.refresh()
        tracker.pickTransfer(Instant.now())
        assertNull(tracker.trainNo)
        assertEquals(Phase.Choosing, tracker.phase)
    }

    private fun train(id: String, at: Int, status: Train.Status, increasing: Boolean, terminus: String) =
        Train(id = id, stationIndex = at, status = status, increasing = increasing, terminus = terminus, isExpress = false, isLast = false, receivedAt = Instant.now())

    @Test
    fun pollsUntilATrainIsChosenThenFollowsIt() = runTest {
        val legs = RoutePlanner.options("서현", "선릉").first().legs
        val leg = legs[0]
        val line = leg.line
        val end = line.stations[if (leg.increasing) line.stations.size - 1 else 0]
        val before = line.approach(leg.board, leg.increasing, 2)
        service.trains = listOf(train("T1", before[0], Train.Status.DEPARTED, leg.increasing, end))
        val tracker = TripTracker(legs, service = service, settings = settings, notifier = notifier, scope = backgroundScope)

        tracker.start()
        runCurrent()
        assertEquals(1, service.calls)
        assertEquals(Phase.Choosing, tracker.phase)
        assertEquals(listOf("T1"), tracker.candidates.map { it.id })
        assertEquals(2, tracker.candidates[0].stops)

        // 고르지 않은 채로는 15초마다 다시 본다.
        advanceTimeBy(14_000)
        runCurrent()
        assertEquals(1, service.calls)
        advanceTimeBy(2_000)
        runCurrent()
        assertEquals(2, service.calls)

        // 고르면 받아 둔 위치로 바로 상태를 맞추고, 곧바로 다시 확인한다.
        tracker.selectTrain("T1")
        assertEquals(Phase.Waiting(2), tracker.phase)
        runCurrent()
        assertEquals(3, service.calls)

        // 승차역을 떠나면 탄 것으로 본다.
        service.trains = listOf(train("T1", leg.board, Train.Status.DEPARTED, leg.increasing, end))
        advanceTimeBy(10_000)
        runCurrent()
        assertTrue(tracker.boarded)
        assertEquals(Phase.Riding(leg.stops), tracker.phase)

        // 다시 고르겠다고 하면 타기 전으로 돌아간다.
        tracker.clearTrain()
        assertEquals(Phase.Choosing, tracker.phase)
        assertFalse(tracker.boarded)
        assertNull(tracker.trainNo)

        // 안내를 끝내면 더 묻지 않는다.
        tracker.stop()
        val calls = service.calls
        advanceTimeBy(600_000)
        runCurrent()
        assertEquals(calls, service.calls)
    }

    @Test
    fun allowsWalkingTimeAfterATransferAndStopsPollingOnArrival() = runTest {
        val legs = RoutePlanner.options("서현", "강남", "수서").first().legs
        assertEquals(2, legs.size)
        val (first, second) = legs
        val firstEnd = first.line.stations[if (first.increasing) first.line.stations.size - 1 else 0]
        val tracker = TripTracker(legs, "수서", service, settings, notifier, backgroundScope)
        tracker.restore(TripTracker.Saved(legIndex = 0, trainNo = "T1", boarded = true, soonSent = true, endSent = false, lastAnnouncedStation = null, stops = 1))

        // 환승역에 닿으면 다음 구간으로 넘어가고, 걷는 동안 떠나는 열차는 건너뛴다.
        val coming = second.line.approach(second.board, second.increasing, 5)
        service.byLine[first.line.id] = listOf(train("T1", first.dest, Train.Status.ARRIVED, first.increasing, firstEnd))
        service.byLine[second.line.id] = listOf(
            train("N3", coming[0], Train.Status.ARRIVED, second.increasing, "성수"),
            train("N2", coming[1], Train.Status.ARRIVED, second.increasing, "성수"),
            train("N1", coming[4], Train.Status.DEPARTED, second.increasing, "성수"),
            train("X1", coming[4], Train.Status.DEPARTED, !second.increasing, "성수"),
        )
        tracker.start()
        runCurrent()
        assertEquals(listOf("이번 역에서 환승하세요"), notifier.sent)
        assertEquals(1, tracker.legIndex)
        assertEquals("N2", tracker.trainNo)
        assertEquals(Phase.Waiting(4), tracker.phase)
        assertEquals(listOf("N1", "N2", "N3"), tracker.candidates.map { it.id })
        val next = requireNotNull(tracker.state.value.nextTrain(Instant.now()))
        assertEquals("N3", next.id)
        tracker.selectTrain(next.id)
        assertEquals("N3", tracker.trainNo)

        // 갈아탄 열차가 도착역에 닿으면 안내를 마치고, 위치 확인도 멈춘다.
        service.byLine[second.line.id] = listOf(train("N3", second.board, Train.Status.DEPARTED, second.increasing, "성수"))
        advanceTimeBy(10_000)
        runCurrent()
        assertEquals(Phase.Riding(second.stops), tracker.phase)
        service.byLine[second.line.id] = listOf(train("N3", second.dest, Train.Status.ARRIVED, second.increasing, "성수"))
        advanceTimeBy(20_000)
        runCurrent()
        assertEquals(Phase.Arrived, tracker.phase)
        assertEquals("이번 역에서 내리세요", notifier.sent.last())
        assertTrue(notifier.pending.isEmpty())

        val calls = service.calls
        advanceTimeBy(3_600_000)
        runCurrent()
        assertEquals(calls, service.calls)
        tracker.stop()
    }

    @Test
    fun backsOffWhenTheQuotaIsGoneAndRecoversWhenAsked() = runTest {
        val legs = RoutePlanner.options("합정", "잠실").first().legs
        service.failure = TrainServiceError.QuotaExceeded
        val tracker = TripTracker(legs, service = service, settings = settings, notifier = notifier, scope = backgroundScope)
        tracker.start()
        runCurrent()
        assertTrue(tracker.quotaExceeded)
        assertEquals(1, service.calls)

        // 불러도 소용없을 때는 5분 뒤에야 다시 해 본다.
        advanceTimeBy(299_000)
        runCurrent()
        assertEquals(1, service.calls)
        advanceTimeBy(2_000)
        runCurrent()
        assertEquals(2, service.calls)

        // 사용자가 다시 확인을 누르면 기다리지 않고 바로 묻는다.
        service.failure = null
        tracker.start()
        runCurrent()
        assertEquals(3, service.calls)
        assertFalse(tracker.quotaExceeded)
        assertFalse(tracker.isRefreshing)
        tracker.stop()
    }
}
