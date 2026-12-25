import XCTest
@testable import Station

/// 하루 조회 한도를 넘었을 때: 서버의 답을 알아보고, 안내 중이면 한 번 알리고, 다시 받게 되면 경고를 거둔다.
@MainActor
final class QuotaTests: XCTestCase {
    func testRecognizesTheOverLimitAnswer() {
        func isQuota(_ error: TrainServiceError?) -> Bool {
            if case .quotaExceeded = error { return true }
            return false
        }
        XCTAssertTrue(isQuota(SeoulTrainService.failure(code: "ERROR-337", message: nil)))
        XCTAssertTrue(isQuota(SeoulTrainService.failure(code: "ERROR-999", message: "일별 트래픽 제한을 초과한 호출입니다.")), "코드가 달라도 설명으로 알아본다")
        XCTAssertTrue(isQuota(SeoulTrainService.failure(code: nil, message: "일일 호출 건수를 초과하였습니다.")))
        XCTAssertFalse(isQuota(SeoulTrainService.failure(code: "ERROR-336", message: "데이터요청은 한번에 최대 1000건을 넘을 수 없습니다.")))
        XCTAssertFalse(isQuota(SeoulTrainService.failure(code: "INFO-100", message: "인증키가 유효하지 않습니다.")))

        let overLimit = Data(#"{"status":500,"code":"ERROR-337","message":"일별 트래픽 제한을 초과한 호출입니다.","total":0}"#.utf8)
        XCTAssertTrue(isQuota(SeoulTrainService.failure(in: overLimit)))
        let nested = Data(#"{"errorMessage":{"status":500,"code":"ERROR-337","message":"한도 초과"}}"#.utf8)
        XCTAssertTrue(isQuota(SeoulTrainService.failure(in: nested)))
    }

    func testOrdinaryAnswersAreNotFailures() {
        let ok = Data(#"{"errorMessage":{"status":200,"code":"INFO-000","message":"정상 처리되었습니다."},"realtimeArrivalList":[]}"#.utf8)
        XCTAssertNil(SeoulTrainService.failure(in: ok))
        let empty = Data(#"{"status":500,"code":"INFO-200","message":"해당하는 데이터가 없습니다."}"#.utf8)
        XCTAssertNil(SeoulTrainService.failure(in: empty), "자료 없음은 운행이 끝난 것이지 오류가 아니다")
        XCTAssertNil(SeoulTrainService.failure(in: Data("서버 점검 중".utf8)))
    }

    func testWarnsOnceWhileRidingAndKeepsTheEstimatedAlerts() async throws {
        let notifier = TripAlertTests.RecordingNotifier()
        let service = TripAlertTests.ScriptedService()
        let option = try XCTUnwrap(RoutePlanner.options(from: "합정", to: "잠실").first)
        let tracker = TripTracker(legs: option.legs, service: service, settings: AppSettings(), notifier: notifier)
        tracker.restore(TripTracker.Saved(legIndex: 0, trainNo: "T1", boarded: true, soonSent: false, endSent: false,
                                          lastAnnouncedStation: nil, stops: nil))
        let leg = tracker.leg
        service.trains = [Train(id: "T1", stationIndex: leg.path[leg.stops - 8], status: .departed, increasing: leg.increasing,
                                terminus: leg.line.stations[0], isExpress: false, isLast: false, receivedAt: Date())]
        await tracker.refresh()
        XCTAssertFalse(tracker.quotaExceeded)
        XCTAssertNotNil(notifier.pending[TripTracker.arrivalID])

        service.failure = TrainServiceError.quotaExceeded
        await tracker.refresh()
        await tracker.refresh()
        XCTAssertTrue(tracker.quotaExceeded)
        XCTAssertEqual(notifier.sent.filter { $0 == TripTracker.quotaTitle }.count, 1, "같은 경고를 되풀이해 보내지 않는다")
        XCTAssertNotNil(notifier.pending[TripTracker.arrivalID], "예상 시각 알림은 그대로 남아 내릴 때를 알린다")

        service.failure = nil
        await tracker.refresh()
        XCTAssertFalse(tracker.quotaExceeded, "다시 받게 되면 경고를 거둔다")
        XCTAssertNil(tracker.errorMessage)
    }

    func testDoesNotNotifyBeforeATrainIsChosen() async throws {
        let notifier = TripAlertTests.RecordingNotifier()
        let service = TripAlertTests.ScriptedService()
        service.failure = TrainServiceError.quotaExceeded
        let option = try XCTUnwrap(RoutePlanner.options(from: "합정", to: "잠실").first)
        let tracker = TripTracker(legs: option.legs, service: service, settings: AppSettings(), notifier: notifier)
        await tracker.refresh()
        XCTAssertTrue(tracker.quotaExceeded, "화면에는 경고가 뜬다")
        XCTAssertTrue(notifier.sent.isEmpty)
    }

    func testOtherErrorsAreNotTheQuotaWarning() async throws {
        let service = TripAlertTests.ScriptedService()
        service.failure = TrainServiceError.offline
        let option = try XCTUnwrap(RoutePlanner.options(from: "합정", to: "잠실").first)
        let tracker = TripTracker(legs: option.legs, service: service, settings: AppSettings(), notifier: TripAlertTests.RecordingNotifier())
        await tracker.refresh()
        XCTAssertFalse(tracker.quotaExceeded)
        XCTAssertNotNil(tracker.errorMessage)
    }

    func testTheWarningOnTheHomeScreenEndsWhenTheDayChanges() {
        let evening = Fixture.date("2027-03-03 23:50")
        XCTAssertTrue(AppModel.isSameSeoulDay(evening, Fixture.date("2027-03-03 23:59")))
        XCTAssertFalse(AppModel.isSameSeoulDay(evening, Fixture.date("2027-03-04 00:01")))
    }
}
