package io.github.superrookiee.station

import io.github.superrookiee.station.model.RoutePlanner
import io.github.superrookiee.station.model.SeoulTime
import io.github.superrookiee.station.model.Train
import io.github.superrookiee.station.service.Arrivals
import io.github.superrookiee.station.service.KeyChoice
import io.github.superrookiee.station.service.SeoulTrainService
import io.github.superrookiee.station.service.TrainServiceError
import io.github.superrookiee.station.trip.TripTracker
import java.time.Duration
import java.time.Instant
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// 역 도착 정보 응답 해석. 응답 모양은 2026-12-25에 실제로 받은 것을 줄인 것이다.
class ArrivalTest {
    private fun row(line: String, train: String, seconds: Int, code: String = "99", received: String = "2026-12-25 14:25:00") =
        """{"subwayId":"$line","updnLine":"내선","btrainNo":"$train","barvlDt":"$seconds","arvlCd":"$code","recptnDt":"$received","arvlMsg2":"-","totalCount":7}"""

    private fun arrivals(rows: List<String>, line: String, now: String = "2026-12-25 14:25"): Arrivals {
        val json = """{"errorMessage":{"status":200,"code":"INFO-000","total":7},"realtimeArrivalList":[""" + rows.joinToString(",") + "]}"
        return SeoulTrainService.arrivals(json, line, Fixture.date(now))
    }

    private fun secondsFrom(now: Instant, due: Instant?): Double = Duration.between(now, due!!).toMillis() / 1000.0

    @Test
    fun readsSecondsForTheLineOnly() {
        val now = Fixture.date("2026-12-25 14:25")
        val result = arrivals(listOf(row("1002", "2224", 150), row("1002", "2226", 330), row("1077", "22", 0)), "2호선")
        assertFalse(result.unsupported)
        assertEquals(listOf("2224", "2226"), result.due.keys.sorted())
        assertEquals(150.0, secondsFrom(now, result.due["2224"]), 0.5)
    }

    @Test
    fun takesOffTheTimeSinceTheServerHeard() {
        // 30초 전에 받은 값이면 그만큼 줄인다. 서버 시계가 앞서 있으면 그대로 둔다.
        val now = Fixture.date("2026-12-25 14:25")
        val old = arrivals(listOf(row("1002", "2224", 150, received = "2026-12-25 14:24:30")), "2호선")
        assertEquals(120.0, secondsFrom(now, old.due["2224"]), 0.5)
        val ahead = arrivals(listOf(row("1002", "2224", 150, received = "2026-12-25 14:29:46")), "2호선")
        assertEquals(150.0, secondsFrom(now, ahead.due["2224"]), 0.5)
        val stale = arrivals(listOf(row("1002", "2224", 150, received = "2026-12-25 13:00:00")), "2호선")
        assertEquals("아주 오래된 값이라도 한꺼번에 다 빼지는 않는다", 60.0, secondsFrom(now, stale.due["2224"]), 0.5)
    }

    @Test
    fun linesThatOnlyCountStopsAreUnsupported() {
        // 수인분당선·신분당선은 "[2]번째 전역"만 주고 남은 시간은 0으로 온다.
        val result = arrivals(listOf(row("1075", "6532", 0), row("1075", "6106", 0), row("1002", "2224", 150)), "수인분당선")
        assertTrue(result.unsupported)
        assertTrue(result.due.isEmpty())
    }

    @Test
    fun nothingToLearnFromArrivedTrainsOrEmptyAnswers() {
        // 이미 들어온 열차만 있으면 0이 맞는 값이라, 시간을 안 주는 노선이라고 단정하지 않는다.
        assertFalse(arrivals(listOf(row("1002", "2197", 0, code = "1")), "2호선").unsupported)
        assertFalse(arrivals(emptyList(), "2호선").unsupported)
        val empty = Arrivals(emptyMap(), unsupported = false)
        assertEquals(empty, SeoulTrainService.arrivals("""{"code":"INFO-200"}""", "2호선", Instant.now()))
        assertEquals(empty, SeoulTrainService.arrivals("엉뚱한 응답", "2호선", Instant.now()))
    }

    @Test
    fun trainNumbersMatchWithOrWithoutLeadingZeros() {
        val result = arrivals(listOf(row("1001", "0096", 200)), "1호선")
        assertNotNull(result.due[Arrivals.key("96")])
        assertNotNull(result.due[Arrivals.key("0096")])
        assertEquals("000", Arrivals.key("000"))
    }
}

// 어느 인증키를 쓰는지: 설정에 넣은 개인 키가 먼저고, 없으면 빌드에 넣은 키, 그것도 없으면 공개 샘플 키.
class KeyTest {
    @Test
    fun personalKeyComesFirst() {
        val choice = KeyChoice("  abc123DEF  ", builtIn = "built")
        assertTrue(choice.hasOwnKey)
        assertFalse(choice.keyLooksWrong)
        assertEquals("앞뒤 빈칸은 떼고 쓴다", "abc123DEF", choice.effectiveKey)
        assertFalse(choice.usesBuiltInKey)
        assertFalse(choice.usesSampleKey)
    }

    @Test
    fun fallsBackWhenEmpty() {
        val withBuiltIn = KeyChoice("   ", builtIn = "built")
        assertFalse(withBuiltIn.hasOwnKey)
        assertEquals("built", withBuiltIn.effectiveKey)
        assertTrue(withBuiltIn.usesBuiltInKey)
        assertFalse(withBuiltIn.usesSampleKey)

        val bare = KeyChoice("", builtIn = null)
        assertEquals(SeoulTrainService.SAMPLE_KEY, bare.effectiveKey)
        assertTrue(bare.usesSampleKey)
    }

    @Test
    fun flagsAKeyThatCannotBeSent() {
        assertTrue("주소를 바꿀 수 있는 글자가 섞인 키는 쓰지 않는다", KeyChoice("abc/123", null).keyLooksWrong)
        assertTrue(KeyChoice("한글키", null).keyLooksWrong)
    }

    @Test
    fun builtInKeyMustBeWellFormed() {
        assertEquals("abc123", KeyChoice.builtIn(" abc123\n"))
        assertNull(KeyChoice.builtIn(""))
        assertNull(KeyChoice.builtIn(null))
        assertNull(KeyChoice.builtIn("abc/123"))
    }
}

// 하루 조회 한도를 넘었을 때: 서버의 답을 알아보고, 안내 중이면 한 번 알리고, 다시 받게 되면 경고를 거둔다.
class QuotaTest {
    private fun isQuota(error: TrainServiceError?) = error is TrainServiceError.QuotaExceeded

    @Test
    fun recognizesTheOverLimitAnswer() {
        assertTrue(isQuota(SeoulTrainService.failure("ERROR-337", null)))
        assertTrue("코드가 달라도 설명으로 알아본다", isQuota(SeoulTrainService.failure("ERROR-999", "일별 트래픽 제한을 초과한 호출입니다.")))
        assertTrue(isQuota(SeoulTrainService.failure(null, "일일 호출 건수를 초과하였습니다.")))
        assertFalse(isQuota(SeoulTrainService.failure("ERROR-336", "데이터요청은 한번에 최대 1000건을 넘을 수 없습니다.")))
        assertFalse(isQuota(SeoulTrainService.failure("INFO-100", "인증키가 유효하지 않습니다.")))

        assertTrue(isQuota(SeoulTrainService.failure("""{"status":500,"code":"ERROR-337","message":"일별 트래픽 제한을 초과한 호출입니다.","total":0}""")))
        assertTrue(isQuota(SeoulTrainService.failure("""{"errorMessage":{"status":500,"code":"ERROR-337","message":"한도 초과"}}""")))
    }

    @Test
    fun ordinaryAnswersAreNotFailures() {
        assertNull(SeoulTrainService.failure("""{"errorMessage":{"status":200,"code":"INFO-000","message":"정상 처리되었습니다."},"realtimeArrivalList":[]}"""))
        assertNull("자료 없음은 운행이 끝난 것이지 오류가 아니다", SeoulTrainService.failure("""{"status":500,"code":"INFO-200","message":"해당하는 데이터가 없습니다."}"""))
        assertNull(SeoulTrainService.failure("서버 점검 중"))
    }

    private fun TestScope.tracker(service: ScriptedService, notifier: RecordingNotifier): TripTracker {
        val option = RoutePlanner.options("합정", "잠실").first()
        return TripTracker(option.legs, service = service, settings = FixedSettings(), notifier = notifier, scope = backgroundScope)
    }

    // 안내 중이면 한 번 알리고, 다시 받게 되면 경고를 거둔다.
    @Test
    fun warnsOnceWhileRidingAndKeepsTheEstimatedAlerts() = runTest {
        val notifier = RecordingNotifier()
        val service = ScriptedService()
        val tracker = tracker(service, notifier)
        tracker.restore(TripTracker.Saved(legIndex = 0, trainNo = "T1", boarded = true, soonSent = false, endSent = false, lastAnnouncedStation = null, stops = null))
        val leg = tracker.leg
        service.trains = listOf(
            Train(
                id = "T1", stationIndex = leg.path[leg.stops - 8], status = Train.Status.DEPARTED, increasing = leg.increasing,
                terminus = leg.line.stations[0], isExpress = false, isLast = false, receivedAt = Instant.now(),
            ),
        )
        tracker.refresh()
        assertFalse(tracker.quotaExceeded)
        assertNotNull(notifier.pending[TripTracker.ARRIVAL_ID])

        service.failure = TrainServiceError.QuotaExceeded
        tracker.refresh()
        tracker.refresh()
        assertTrue(tracker.quotaExceeded)
        assertEquals("같은 경고를 되풀이해 보내지 않는다", 1, notifier.sent.count { it == TripTracker.QUOTA_TITLE })
        assertNotNull("예상 시각 알림은 그대로 남아 내릴 때를 알린다", notifier.pending[TripTracker.ARRIVAL_ID])
        assertEquals("진행 알림도 한도 때문임을 알린다", "오늘 조회 한도 초과", tracker.state.value.noticeTitle)

        service.failure = null
        tracker.refresh()
        assertEquals(tracker.state.value.headline, tracker.state.value.noticeTitle)
        assertFalse("다시 받게 되면 경고를 거둔다", tracker.quotaExceeded)
        assertNull(tracker.errorMessage)
    }

    @Test
    fun doesNotNotifyBeforeATrainIsChosen() = runTest {
        val notifier = RecordingNotifier()
        val service = ScriptedService()
        service.failure = TrainServiceError.QuotaExceeded
        val tracker = tracker(service, notifier)
        tracker.refresh()
        assertTrue("화면에는 경고가 뜬다", tracker.quotaExceeded)
        assertTrue(notifier.sent.isEmpty())
    }

    @Test
    fun otherErrorsAreNotTheQuotaWarning() = runTest {
        val service = ScriptedService()
        service.failure = TrainServiceError.Offline
        val tracker = tracker(service, RecordingNotifier())
        tracker.refresh()
        assertFalse(tracker.quotaExceeded)
        assertNotNull(tracker.errorMessage)
    }

    @Test
    fun theWarningOnTheHomeScreenEndsWhenTheDayChanges() {
        val evening = Fixture.date("2027-03-03 23:50")
        assertTrue(SeoulTime.isSameDay(evening, Fixture.date("2027-03-03 23:59")))
        assertFalse(SeoulTime.isSameDay(evening, Fixture.date("2027-03-04 00:01")))
    }
}
