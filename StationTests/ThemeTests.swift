import XCTest
@testable import Station

/// 테마마다 글씨가 읽히는지, 값이 빠짐없이 있는지 본다.
final class ThemeTests: XCTestCase {
    /// 두 색의 명도 대비 (WCAG 기준, 1...21)
    private func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ hex: UInt32) -> Double {
            func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(Double((hex >> 16) & 0xFF) / 255) + 0.7152 * linear(Double((hex >> 8) & 0xFF) / 255) + 0.0722 * linear(Double(hex & 0xFF) / 255)
        }
        let (hi, lo) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (hi + 0.05) / (lo + 0.05)
    }

    func testThereAreEnoughThemesAndEachHasItsOwnName() {
        XCTAssertGreaterThanOrEqual(ThemeStyle.allCases.count, 7)
        XCTAssertEqual(ThemeSpec.all.count, ThemeStyle.allCases.count)
        XCTAssertEqual(Set(ThemeStyle.allCases.map(\.spec.name)).count, ThemeStyle.allCases.count)
        XCTAssertEqual(ThemeStyle.standard.spec.name, "기본")
        XCTAssertEqual(ThemeStyle.pastel.spec.name, "파스텔")
        // 이름을 바꾸기 전에 저장된 값으로도 같은 테마를 찾는다.
        XCTAssertEqual(ThemeStyle.stored("figma"), .pastel)
        XCTAssertEqual(ThemeStyle.stored("pastel"), .pastel)
        XCTAssertNil(ThemeStyle.stored("없는 테마"))
    }

    /// 본문 글씨는 4.5:1, 강조색 버튼의 글씨는 3:1 이상이어야 한다. 라이트와 다크 모두.
    func testTextIsReadableInEveryThemeInLightAndDark() {
        for style in ThemeStyle.allCases {
            let spec = style.spec
            for dark in [false, true] {
                func hex(_ tone: ThemeSpec.Tone) -> UInt32 { dark ? tone.dark : tone.light }
                let where_ = "\(spec.name) \(dark ? "다크" : "라이트")"
                for (name, ground) in [("바탕", spec.canvas), ("카드", spec.card), ("목록 줄", spec.row), ("옅은 칸", spec.surfaceSoft)] {
                    XCTAssertGreaterThanOrEqual(contrast(hex(spec.ink), hex(ground)), 4.5, "\(where_): \(name) 위의 글씨")
                }
                XCTAssertGreaterThanOrEqual(contrast(hex(spec.onInk), hex(spec.ink)), 4.5, "\(where_): 주된 버튼의 글씨")
                XCTAssertGreaterThanOrEqual(contrast(hex(spec.onAccent), hex(spec.accent)), 3, "\(where_): 강조색 버튼의 글씨")
                XCTAssertGreaterThanOrEqual(contrast(hex(spec.tint), hex(spec.canvas)), 3, "\(where_): 누를 수 있는 글씨")
                for (name, block) in [("경로", spec.blockRoute), ("도착 예상", spec.blockArrival), ("알림 글", spec.blockNotice),
                                      ("안내 완료", spec.blockDone), ("알림", spec.blockAlert), ("그 밖", spec.blockExtra)] {
                    XCTAssertGreaterThanOrEqual(contrast(hex(spec.onBlock), hex(block)), 4.5, "\(where_): \(name) 색 판 위의 글씨")
                }
            }
        }
    }

    /// 늘 밝은 색 판을 쓰는 테마는 색 판 위 글씨가 두 모드에서 같아야 한다.
    func testBlockTextIsFixedWhenBlocksStayBright() {
        for style in ThemeStyle.allCases where !style.spec.blocksFollowScheme {
            XCTAssertEqual(style.spec.onBlock.light, style.spec.onBlock.dark, style.spec.name)
            // 색 판 안에서는 라이트 화면의 글씨 색이 쓰이므로 둘이 같아야 한다.
            XCTAssertEqual(style.spec.onBlock.light, style.spec.ink.light, style.spec.name)
        }
    }

    /// 잠금 화면은 모르는 테마 이름을 받으면 기본 테마로 그린다.
    func testLockScreenFallsBackToStandardTheme() {
        var state = TripActivityAttributes.ContentState(
            stage: .riding, title: "", detail: "", stopsLeft: 1, target: "", isTransfer: false, lineBadge: "2", lineColor: 0x00A84D,
            arrival: Date(), progress: 0, theme: "없는 테마", appearance: "system")
        XCTAssertEqual(state.spec.name, "기본")
        state.theme = ThemeStyle.board.rawValue
        XCTAssertEqual(state.spec.name, "전광판")
    }
}

/// 앱에 넣어 둔 글꼴이 실제로 들어 있는지 본다.
final class ThemeFontTests: XCTestCase {
    func testBundledFontsAreAvailableForEveryThemeThatNamesOne() {
        ThemeFonts.register()
        let families = ThemeStyle.allCases.compactMap(\.spec.fontFamily)
        XCTAssertEqual(Set(families), ["NanumMyeongjo", "Sunflower", "Do Hyeon", "Orbit"])
        for family in families {
            XCTAssertFalse(UIFont.fontNames(forFamilyName: family).isEmpty, "\(family) 글꼴이 앱에 들어 있지 않습니다")
        }
    }

    /// 기본·파스텔·모노는 시스템 글꼴을 쓴다.
    func testSystemThemesNameNoFont() {
        for style in [ThemeStyle.standard, .pastel, .mono] {
            XCTAssertNil(style.spec.fontFamily, style.spec.name)
        }
    }
}
