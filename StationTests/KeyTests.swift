import XCTest
@testable import Station

/// 어느 인증키를 쓰는지: 설정에 넣은 개인 키가 먼저고, 없으면 빌드에 넣은 키, 그것도 없으면 공개 샘플 키.
/// 키체인에 남는지는 여기서 보지 않는다. 서명 없이 빌드한 시험용 앱은 키체인에 쓰지 못한다.
@MainActor
final class KeyTests: XCTestCase {
    private let settings = AppSettings()
    private var saved = ""

    override func setUp() async throws { saved = settings.apiKey }
    override func tearDown() async throws { settings.apiKey = saved }

    func testPersonalKeyComesFirst() {
        settings.apiKey = "  abc123DEF  "
        XCTAssertTrue(settings.hasOwnKey)
        XCTAssertFalse(settings.keyLooksWrong)
        XCTAssertEqual(settings.effectiveKey, "abc123DEF", "앞뒤 빈칸은 떼고 쓴다")
        XCTAssertFalse(settings.usesBuiltInKey)
        XCTAssertFalse(settings.usesSampleKey)
    }

    func testFallsBackWhenEmpty() {
        settings.apiKey = "   "
        XCTAssertFalse(settings.hasOwnKey)
        XCTAssertEqual(settings.effectiveKey, AppSettings.builtInKey ?? SeoulTrainService.sampleKey)
        XCTAssertEqual(settings.usesSampleKey, AppSettings.builtInKey == nil)
    }

    func testFlagsAKeyThatCannotBeSent() {
        settings.apiKey = "abc/123"
        XCTAssertTrue(settings.keyLooksWrong, "주소를 바꿀 수 있는 글자가 섞인 키는 쓰지 않는다")
        settings.apiKey = "한글키"
        XCTAssertTrue(settings.keyLooksWrong)
    }
}
