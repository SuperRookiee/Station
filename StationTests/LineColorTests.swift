import XCTest
import SwiftUI
@testable import Station

/// 노선 색 바탕 위에 올리는 글씨 색
final class LineColorTests: XCTestCase {
    func testWhiteContrastMatchesKnownValues() {
        XCTAssertEqual(Color.whiteContrast(onLine: 0x000000), 21, accuracy: 0.01)
        XCTAssertEqual(Color.whiteContrast(onLine: 0xFFFFFF), 1, accuracy: 0.01)
        XCTAssertEqual(Color.whiteContrast(onLine: 0xE0A000), 2.3, accuracy: 0.1, "수인분당선 노랑")
    }

    func testBrightLinesGetDarkText() {
        let dark = Set(SubwayLine.all.filter { $0.onBadge == .black }.map(\.name))
        XCTAssertEqual(dark, ["3호선", "4호선", "9호선", "경의중앙선", "수인분당선", "우이신설선", "서해선"])
    }

    /// 어느 쪽 글씨를 쓰든 노선 색과의 대비가 3:1은 넘어야 한다.
    func testEveryLineKeepsReadableContrast() {
        for line in SubwayLine.all {
            let white = Color.whiteContrast(onLine: line.hex)
            // 검은 글씨의 대비는 21 / (흰 글씨 대비)
            let chosen = line.onBadge == .black ? 21 / white : white
            XCTAssertGreaterThanOrEqual(chosen, 3, "\(line.name)")
        }
    }
}
