import XCTest
@testable import Station

/// 처음 실행 안내가 어느 단계에서 시작하고 어디로 넘어가는지 본다.
final class WelcomeStepTests: XCTestCase {
    func testStepsRunFromPermissionsToFavorite() {
        XCTAssertEqual(WelcomeStep.permissions.next, .theme)
        XCTAssertEqual(WelcomeStep.theme.next, .font)
        XCTAssertEqual(WelcomeStep.font.next, .favorite)
        XCTAssertNil(WelcomeStep.favorite.next)
    }

    /// 권한은 다시 물을 수 없으므로 테마에서는 되돌아갈 곳이 없다.
    func testBackNeverReturnsToPermissions() {
        XCTAssertNil(WelcomeStep.permissions.previous)
        XCTAssertNil(WelcomeStep.theme.previous)
        XCTAssertEqual(WelcomeStep.font.previous, .theme)
        XCTAssertEqual(WelcomeStep.favorite.previous, .font)
    }

    func testFreshInstallStartsWithPermissions() {
        XCTAssertEqual(WelcomeStep.resume(finished: false, saved: nil, canAskPermissions: true), .permissions)
    }

    func testFinishedGuideIsNotShownAgain() {
        XCTAssertNil(WelcomeStep.resume(finished: true, saved: nil, canAskPermissions: true))
        XCTAssertNil(WelcomeStep.resume(finished: true, saved: WelcomeStep.font.rawValue, canAskPermissions: false))
    }

    /// 이 안내가 생기기 전부터 쓰던 사람은 권한에 이미 답했고 적어 둔 단계가 없다.
    func testExistingUserIsNotGuided() {
        XCTAssertNil(WelcomeStep.resume(finished: false, saved: nil, canAskPermissions: false))
    }

    func testInterruptedGuideResumesWhereItStopped() {
        XCTAssertEqual(WelcomeStep.resume(finished: false, saved: WelcomeStep.font.rawValue, canAskPermissions: false), .font)
        XCTAssertEqual(WelcomeStep.resume(finished: false, saved: WelcomeStep.favorite.rawValue, canAskPermissions: false), .favorite)
        // 알 수 없는 값이 적혀 있으면 없는 것으로 본다.
        XCTAssertNil(WelcomeStep.resume(finished: false, saved: 99, canAskPermissions: false))
    }
}
