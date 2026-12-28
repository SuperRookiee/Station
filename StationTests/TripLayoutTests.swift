import SwiftUI
import XCTest
@testable import Station

@MainActor
final class TripLayoutTests: XCTestCase {
    func testReturnToTripButtonFitsNarrowHome() throws {
        for size in [DynamicTypeSize.large, .accessibility3] {
            let view = ReturnToTripButton(destination: "동대문역사문화공원") {}.dynamicTypeSize(size)
            let renderer = ImageRenderer(content: view)
            renderer.proposedSize = ProposedViewSize(width: 280, height: nil)
            let measured = try XCTUnwrap(renderer.uiImage).size
            XCTAssertLessThanOrEqual(measured.width, 280)
            XCTAssertGreaterThanOrEqual(measured.height, 44)
        }
    }

    func testAlightNoticeWrapsOnNarrowScreens() throws {
        // 폭 320에서 화면 여백과 안내 카드 안쪽 여백을 뺀다.
        let width: CGFloat = 248
        for timing in ["1정거장 후 하차", "이번 역에서 내리세요"] {
            for size in [DynamicTypeSize.large, .accessibility3] {
                func measure(_ station: String) throws -> CGSize {
                    let view = AlightNotice(station: station, timing: timing).dynamicTypeSize(size)
                    let renderer = ImageRenderer(content: view)
                    renderer.proposedSize = ProposedViewSize(width: width, height: nil)
                    return try XCTUnwrap(renderer.uiImage).size
                }
                let short = try measure("강남")
                let long = try measure("동대문역사문화공원")
                XCTAssertLessThanOrEqual(long.width, width)
                XCTAssertGreaterThan(long.height, short.height)
            }
        }
    }
}
