import CoreText
import Observation
import SwiftUI
import UIKit

/// 설정에서 고르는 테마. 테마마다 색·모서리·글씨 굵기가 다르고, 모두 라이트와 다크를 갖는다.
/// 노선 색은 이 앱의 내용이므로 어느 테마에서나 그대로 둔다. 글꼴은 테마와 따로 고른다 (`ThemeFont`).
enum ThemeStyle: String, CaseIterable, Identifiable, Codable {
    /// iOS 기본 화면을 닮은 것. 따로 고르지 않으면 이 테마다.
    case standard
    /// 흑백 바탕에 파스텔 색 판. getdesign.md의 디자인 분석(https://getdesign.md/figma/design-md)을 옮긴 것이다.
    case pastel
    case mono
    case paper
    case midnight
    case forest
    case board
    case blossom
    case ocean
    case sunset
    case lavender
    case terminal

    var id: String { rawValue }

    var spec: ThemeSpec { ThemeSpec.all[self]! }

    /// 저장해 둔 이름으로 테마를 찾는다. 이름을 바꾸기 전에 저장된 값도 알아본다.
    static func stored(_ name: String) -> ThemeStyle? {
        name == "figma" ? .pastel : ThemeStyle(rawValue: name)
    }
}

/// 테마 한 벌의 값
struct ThemeSpec {
    /// 라이트와 다크에서 쓸 색 한 쌍
    struct Tone {
        let light: UInt32
        let dark: UInt32

        init(_ light: UInt32, _ dark: UInt32) {
            self.light = light
            self.dark = dark
        }

        /// 두 모드에서 같은 색
        init(_ both: UInt32) { self.init(both, both) }

        var uiColor: UIColor {
            let light = light, dark = dark
            return UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
        }

        var color: Color { Color(uiColor: uiColor) }
    }

    let name: String
    /// 설정에서 이름 아래에 붙는 한 줄 설명
    let summary: String

    /// 화면 바탕
    let canvas: Tone
    /// 글씨와 주된 버튼
    let ink: Tone
    /// `ink` 바탕 위의 글씨
    let onInk: Tone
    /// 테두리를 두른 카드의 안쪽
    let card: Tone
    /// 목록의 줄
    let row: Tone
    /// 바탕에서 살짝 뜬 칸: 덜 중요한 버튼, 아이콘 버튼
    let surfaceSoft: Tone
    /// 카드 테두리와 구분선
    let hairline: Tone
    /// 스위치와 누를 수 있는 글씨의 색
    let tint: Tone

    // 색 판: 중요한 내용을 올리는 큼직한 칸. 쓰임새마다 하나씩 있다.
    /// 홈의 출발·경유·도착
    let blockRoute: Tone
    /// 도착 예상 시각, 잠금 화면
    let blockArrival: Tone
    /// 알아 둘 것
    let blockNotice: Tone
    /// 안내 완료
    let blockDone: Tone
    /// 알림 관련 아이콘
    let blockAlert: Tone
    /// 그 밖의 아이콘
    let blockExtra: Tone
    /// 색 판 위의 글씨
    let onBlock: Tone
    /// 색 판이 화면 모드를 따라 어두워지는지. 아니면 색 판은 늘 밝고 그 위의 글씨는 늘 어둡다.
    let blocksFollowScheme: Bool

    /// 한 화면에 한 번만 쓰는 강조색
    let accent: Tone
    let onAccent: Tone
    /// 켜짐·정상 표시
    let success: Tone

    /// 카드와 색 판의 모서리
    let radiusLarge: CGFloat
    /// 작은 칸의 모서리
    let radiusSmall: CGFloat
    /// 큰 제목과 시각의 굵기
    let displayWeight: Font.Weight

    static let all: [ThemeStyle: ThemeSpec] = [
        // 무채색 화면: 바탕보다 한 단계 짙거나 밝은 회색 카드로 칸을 가른다. 굵은 제목.
        // 다크는 새까만 바탕 대신 어두운 회색을 깔고 카드를 그보다 밝게 올린다 (디스코드처럼). 검은 바탕에서는 카드가 선으로만 갈려 덩어리로 읽히지 않는다.
        // 색 판도 회색으로 두어, 이 테마에서 색을 띠는 것은 노선 색과 켜짐 표시뿐이다.
        .standard: ThemeSpec(
            name: "기본", summary: "무채색 바탕과 회색 카드",
            canvas: Tone(0xFFFFFF, 0x1E1F22), ink: Tone(0x0A0A0A, 0xF2F3F5), onInk: Tone(0xFAFAFA, 0x1E1F22),
            card: Tone(0xF3F3F5, 0x2B2D31), row: Tone(0xF3F3F5, 0x2B2D31), surfaceSoft: Tone(0xE8E8EB, 0x383A40), hairline: Tone(0xDEDEE2, 0x3F4147), tint: Tone(0x171717, 0xE5E5E5),
            blockRoute: Tone(0xEDEDF0, 0x2B2D31), blockArrival: Tone(0xE6E6EA, 0x313338), blockNotice: Tone(0xF3F3F5, 0x2B2D31),
            blockDone: Tone(0xE6E6EA, 0x35373C), blockAlert: Tone(0xE1E1E5, 0x383A40), blockExtra: Tone(0xE4E4E8, 0x404249),
            onBlock: Tone(0x0A0A0A, 0xF2F3F5), blocksFollowScheme: true,
            accent: Tone(0x171717, 0xE5E5E5), onAccent: Tone(0xFAFAFA, 0x1E1F22), success: Tone(0x34C759, 0x30D158),
            radiusLarge: 20, radiusSmall: 8, displayWeight: .bold),

        // 흑백 바탕, 파스텔 색 판, 가는 제목. 색 판은 두 모드에서 같은 색이고 그 위의 글씨는 늘 검다.
        // (원본은 라이트 화면만 다뤄서, 다크는 그 뒤집은 판으로 정했다.)
        .pastel: ThemeSpec(
            name: "파스텔", summary: "흑백 바탕과 파스텔 색 판",
            canvas: Tone(0xFFFFFF, 0x000000), ink: Tone(0x000000, 0xFFFFFF), onInk: Tone(0xFFFFFF, 0x000000),
            card: Tone(0xFFFFFF, 0x000000), row: Tone(0xF7F7F5, 0x171717), surfaceSoft: Tone(0xF7F7F5, 0x171717), hairline: Tone(0xE6E6E6, 0x2E2E2E), tint: Tone(0x000000, 0xFFFFFF),
            blockRoute: Tone(0xDCEEB1), blockArrival: Tone(0xC5B0F4), blockNotice: Tone(0xF4ECD6),
            blockDone: Tone(0xC8E6CD), blockAlert: Tone(0xF3C9B6), blockExtra: Tone(0xEFD4D4),
            onBlock: Tone(0x000000), blocksFollowScheme: false,
            accent: Tone(0xFF3D8B), onAccent: Tone(0xFFFFFF), success: Tone(0x1EA64A),
            radiusLarge: 24, radiusSmall: 8, displayWeight: .light),

        // 색을 쓰지 않는다. 밝기와 굵기로만 나눈다.
        .mono: ThemeSpec(
            name: "모노", summary: "색 없이 흑백만",
            canvas: Tone(0xFFFFFF, 0x000000), ink: Tone(0x111111, 0xF5F5F5), onInk: Tone(0xFFFFFF, 0x000000),
            card: Tone(0xFFFFFF, 0x000000), row: Tone(0xF2F2F2, 0x1A1A1A), surfaceSoft: Tone(0xF2F2F2, 0x1A1A1A), hairline: Tone(0xD9D9D9, 0x363636), tint: Tone(0x111111, 0xF5F5F5),
            blockRoute: Tone(0xE8E8E8, 0xF2F2F2), blockArrival: Tone(0xDADADA, 0xFFFFFF), blockNotice: Tone(0xF0F0F0, 0xE4E4E4),
            blockDone: Tone(0xE2E2E2, 0xF2F2F2), blockAlert: Tone(0xD4D4D4, 0xDADADA), blockExtra: Tone(0xEBEBEB, 0xEDEDED),
            onBlock: Tone(0x111111), blocksFollowScheme: false,
            accent: Tone(0x111111, 0xF5F5F5), onAccent: Tone(0xFFFFFF, 0x000000), success: Tone(0x2B2B2B, 0x8E8E93),
            radiusLarge: 10, radiusSmall: 5, displayWeight: .semibold),

        // 따뜻한 종이 바탕에 흙빛 색 판.
        .paper: ThemeSpec(
            name: "종이", summary: "따뜻한 종이와 흙빛",
            canvas: Tone(0xF5ECD9, 0x2A2118), ink: Tone(0x2A2420, 0xF3E8D2), onInk: Tone(0xF5ECD9, 0x2A2118),
            card: Tone(0xF5ECD9, 0x2A2118), row: Tone(0xEBDFC6, 0x382C20), surfaceSoft: Tone(0xEBDFC6, 0x382C20), hairline: Tone(0xD6C6A6, 0x54432F), tint: Tone(0x2A2420, 0xF3E8D2),
            blockRoute: Tone(0xE6CFA3), blockArrival: Tone(0xE8BFA0), blockNotice: Tone(0xF2E2B4),
            blockDone: Tone(0xD3DBB4), blockAlert: Tone(0xE9B595), blockExtra: Tone(0xE2CBBB),
            onBlock: Tone(0x2A2420), blocksFollowScheme: false,
            accent: Tone(0xB84A24, 0xE07A52), onAccent: Tone(0xFFFFFF, 0x2A2118), success: Tone(0x5E8C4A, 0x8DBA78),
            radiusLarge: 14, radiusSmall: 6, displayWeight: .regular),

        // 짙은 남색 바탕에 선명한 색 판.
        .midnight: ThemeSpec(
            name: "미드나이트", summary: "짙은 남색과 선명한 색",
            canvas: Tone(0xECF0FC, 0x0A1030), ink: Tone(0x0B1226, 0xEAF0FF), onInk: Tone(0xFFFFFF, 0x0A1030),
            card: Tone(0xECF0FC, 0x0A1030), row: Tone(0xDDE4F8, 0x161F4A), surfaceSoft: Tone(0xDDE4F8, 0x161F4A), hairline: Tone(0xC3CEEC, 0x2E3B73), tint: Tone(0x4B4DFF, 0x9C9EFF),
            blockRoute: Tone(0x9FE8FF), blockArrival: Tone(0xB9B4FF), blockNotice: Tone(0xFFE58A),
            blockDone: Tone(0x9FF5C8), blockAlert: Tone(0xFFB4A1), blockExtra: Tone(0xF5B8FF),
            onBlock: Tone(0x0B1226), blocksFollowScheme: false,
            accent: Tone(0x4B4DFF, 0x9C9EFF), onAccent: Tone(0xFFFFFF, 0x0A1030), success: Tone(0x0FA97C, 0x2EE6B8),
            radiusLarge: 20, radiusSmall: 8, displayWeight: .medium),

        // 풀빛 바탕에 잎과 볏짚 색, 둥근 모서리.
        .forest: ThemeSpec(
            name: "숲", summary: "풀빛과 둥근 모서리",
            canvas: Tone(0xEAF3E3, 0x0E2217), ink: Tone(0x16241A, 0xE3EEE5), onInk: Tone(0xEAF3E3, 0x0E2217),
            card: Tone(0xEAF3E3, 0x0E2217), row: Tone(0xDBE9D2, 0x183325), surfaceSoft: Tone(0xDBE9D2, 0x183325), hairline: Tone(0xC0D4B6, 0x2F5240), tint: Tone(0x1F7A45, 0x6FD694),
            blockRoute: Tone(0xCFE8A8), blockArrival: Tone(0xA9DDB8), blockNotice: Tone(0xF2E6B4),
            blockDone: Tone(0xBFE3D0), blockAlert: Tone(0xF4C9A0), blockExtra: Tone(0xE3D5BB),
            onBlock: Tone(0x16241A), blocksFollowScheme: false,
            accent: Tone(0xE8702A, 0xFF9655), onAccent: Tone(0x16241A, 0x0E2217), success: Tone(0x2F9E5B, 0x5FCB88),
            radiusLarge: 28, radiusSmall: 10, displayWeight: .medium),

        // 역 전광판: 다크에서는 검은 판에 호박색 글씨, 모서리는 각지게.
        .board: ThemeSpec(
            name: "전광판", summary: "검은 판에 호박색 글씨",
            canvas: Tone(0xF6F4EC, 0x000000), ink: Tone(0x111111, 0xFFB000), onInk: Tone(0xFFFFFF, 0x000000),
            card: Tone(0xF6F4EC, 0x000000), row: Tone(0xEAE7DC, 0x151105), surfaceSoft: Tone(0xEAE7DC, 0x151105), hairline: Tone(0xD3CFC0, 0x3D300A), tint: Tone(0x111111, 0xFFB000),
            blockRoute: Tone(0xFFD23F, 0xFFB000), blockArrival: Tone(0xFFB000, 0xFFC93C), blockNotice: Tone(0xFFE9A8, 0xFFE08A),
            blockDone: Tone(0xB8F2A0, 0x9BE86E), blockAlert: Tone(0xFF9E80, 0xFF8A65), blockExtra: Tone(0xFFD9B0, 0xFFCF99),
            onBlock: Tone(0x111111), blocksFollowScheme: false,
            accent: Tone(0xD93025, 0xFF5A4F), onAccent: Tone(0xFFFFFF, 0x000000), success: Tone(0x2E9E3F, 0x7CFF6B),
            radiusLarge: 6, radiusSmall: 3, displayWeight: .bold),

        // 연분홍 바탕에 꽃잎 색 판, 둥근 모서리.
        .blossom: ThemeSpec(
            name: "벚꽃", summary: "연분홍 바탕과 꽃잎 색",
            canvas: Tone(0xFDF1F3, 0x2A141B), ink: Tone(0x3A1F28, 0xFBE6EB), onInk: Tone(0xFDF1F3, 0x2A141B),
            card: Tone(0xFDF1F3, 0x2A141B), row: Tone(0xF8E1E6, 0x3B1F29), surfaceSoft: Tone(0xF8E1E6, 0x3B1F29), hairline: Tone(0xEBC6CF, 0x5E3443), tint: Tone(0xC2456B, 0xFF9DB8),
            blockRoute: Tone(0xFFC9D6), blockArrival: Tone(0xF7B5C8), blockNotice: Tone(0xFFE9C9),
            blockDone: Tone(0xCDE8C9), blockAlert: Tone(0xFFC2A8), blockExtra: Tone(0xE5CFF2),
            onBlock: Tone(0x3A1F28), blocksFollowScheme: false,
            accent: Tone(0xD6336C, 0xFF7FA5), onAccent: Tone(0xFFFFFF, 0x2A141B), success: Tone(0x3E9B5F, 0x7BD49A),
            radiusLarge: 26, radiusSmall: 10, displayWeight: .medium),

        // 옅은 물빛 바탕에 바다와 모래 색, 강조는 산호색.
        .ocean: ThemeSpec(
            name: "바다", summary: "물빛 바탕과 산호색 강조",
            canvas: Tone(0xE8F5F7, 0x06222B), ink: Tone(0x0C2A33, 0xDFF3F7), onInk: Tone(0xE8F5F7, 0x06222B),
            card: Tone(0xE8F5F7, 0x06222B), row: Tone(0xD5EBEF, 0x0F3440), surfaceSoft: Tone(0xD5EBEF, 0x0F3440), hairline: Tone(0xB5D5DC, 0x245563), tint: Tone(0x0B7A8F, 0x5FD3E6),
            blockRoute: Tone(0xA5E4EC), blockArrival: Tone(0x9CCBF5), blockNotice: Tone(0xF6E7B8),
            blockDone: Tone(0xA9E8CF), blockAlert: Tone(0xFFC4AE), blockExtra: Tone(0xC9D8F0),
            onBlock: Tone(0x0C2A33), blocksFollowScheme: false,
            accent: Tone(0xE4572E, 0xFF8A65), onAccent: Tone(0xFFFFFF, 0x06222B), success: Tone(0x0E9F7A, 0x3DDBB0),
            radiusLarge: 18, radiusSmall: 8, displayWeight: .semibold),

        // 해 질 녘: 라이트는 살구빛 하늘, 다크는 보랏빛 땅거미. 굵은 제목.
        .sunset: ThemeSpec(
            name: "노을", summary: "살구빛 하늘과 보랏빛 땅거미",
            canvas: Tone(0xFFF0E4, 0x241232), ink: Tone(0x34182A, 0xFFE7D6), onInk: Tone(0xFFF0E4, 0x241232),
            card: Tone(0xFFF0E4, 0x241232), row: Tone(0xFBE0CC, 0x351C47), surfaceSoft: Tone(0xFBE0CC, 0x351C47), hairline: Tone(0xEBC4A8, 0x56326E), tint: Tone(0xC2410C, 0xFFA366),
            blockRoute: Tone(0xFFC48A), blockArrival: Tone(0xFFA98F), blockNotice: Tone(0xFFE3A3),
            blockDone: Tone(0xD9E4A6), blockAlert: Tone(0xF7A8B8), blockExtra: Tone(0xD9B8F0),
            onBlock: Tone(0x34182A), blocksFollowScheme: false,
            accent: Tone(0x7C3AED, 0xC4A1FF), onAccent: Tone(0xFFFFFF, 0x241232), success: Tone(0x4F9A3F, 0x9BD67C),
            radiusLarge: 22, radiusSmall: 8, displayWeight: .bold),

        // 연보라 바탕에 차분한 보라와 하늘색, 강조는 청록.
        .lavender: ThemeSpec(
            name: "라벤더", summary: "연보라 바탕과 청록 강조",
            canvas: Tone(0xF3F0FB, 0x181230), ink: Tone(0x221A3D, 0xECE7FB), onInk: Tone(0xF3F0FB, 0x181230),
            card: Tone(0xF3F0FB, 0x181230), row: Tone(0xE6E0F6, 0x251C47), surfaceSoft: Tone(0xE6E0F6, 0x251C47), hairline: Tone(0xCDC3EA, 0x403470), tint: Tone(0x6A4BD1, 0xB6A2FF),
            blockRoute: Tone(0xD3C5FA), blockArrival: Tone(0xBFC9FA), blockNotice: Tone(0xF5E8C8),
            blockDone: Tone(0xC4E8D5), blockAlert: Tone(0xF7C6D6), blockExtra: Tone(0xE7C9F2),
            onBlock: Tone(0x221A3D), blocksFollowScheme: false,
            accent: Tone(0x0F9B8E, 0x4FE0D0), onAccent: Tone(0xFFFFFF, 0x181230), success: Tone(0x2E9E6B, 0x6FDDA6),
            radiusLarge: 16, radiusSmall: 7, displayWeight: .regular),

        // 옛 단말기 화면: 다크에서는 검은 바탕에 초록 글씨, 모서리는 각지게. 전광판과 달리 강조만 호박색이다.
        .terminal: ThemeSpec(
            name: "터미널", summary: "검은 화면에 초록 글씨",
            canvas: Tone(0xF1F5EE, 0x050A06), ink: Tone(0x0F2A14, 0x4AF26A), onInk: Tone(0xF1F5EE, 0x050A06),
            card: Tone(0xF1F5EE, 0x050A06), row: Tone(0xE2EADC, 0x0D1A10), surfaceSoft: Tone(0xE2EADC, 0x0D1A10), hairline: Tone(0xC4D2BC, 0x1D3D24), tint: Tone(0x1B7A2E, 0x4AF26A),
            blockRoute: Tone(0xB9F2B0, 0x4AF26A), blockArrival: Tone(0x8FE8A0, 0x7CFF9A), blockNotice: Tone(0xE4F5B8, 0xD6F58A),
            blockDone: Tone(0xA8EBD8, 0x6FE8C8), blockAlert: Tone(0xFFD08A, 0xFFC04D), blockExtra: Tone(0xCFE3C8, 0xB8E0B0),
            onBlock: Tone(0x0F2A14), blocksFollowScheme: false,
            accent: Tone(0xB85C00, 0xFFB000), onAccent: Tone(0xFFFFFF, 0x050A06), success: Tone(0x1B8A34, 0x4AF26A),
            radiusLarge: 4, radiusSmall: 2, displayWeight: .semibold),
    ]
}

/// 설정에서 고르는 글꼴. 테마와 따로 골라서 어느 테마에나 얹을 수 있다.
/// 시스템 글꼴 말고는 앱에 넣어 둔 것이고(`Shared/Fonts`), 그 글꼴에 없는 글자는 시스템 글꼴로 나온다.
enum ThemeFont: String, CaseIterable, Identifiable, Codable {
    /// 기기의 글꼴. 따로 고르지 않으면 이 글꼴이다.
    case system
    case myeongjo
    case orbit
    case sunflower
    case dohyeon

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: "시스템"
        case .myeongjo: "나눔명조"
        case .orbit: "오르빗"
        case .sunflower: "해바라기"
        case .dohyeon: "도현"
        }
    }

    /// 설정에서 이름 아래에 붙는 한 줄 설명
    var summary: String {
        switch self {
        case .system: "기기의 기본 글꼴"
        case .myeongjo: "또박또박한 명조"
        case .orbit: "반듯하고 가벼운 글씨"
        case .sunflower: "둥글고 부드러운 글씨"
        case .dohyeon: "굵고 네모난 간판 글씨"
        }
    }

    /// 넣어 둔 글꼴의 이름. nil이면 시스템 글꼴을 쓴다.
    var family: String? {
        switch self {
        case .system: nil
        case .myeongjo: "NanumMyeongjo"
        case .orbit: "Orbit"
        case .sunflower: "Sunflower"
        case .dohyeon: "Do Hyeon"
        }
    }

    /// 여러 줄 글의 줄 사이에 더 띄울 간격. 넣어 둔 글꼴 가운데 줄이 바짝 붙어 나오는 것만 띄운다.
    var lineSpacing: CGFloat {
        switch self {
        case .myeongjo: 3
        case .sunflower: 5
        default: 0
        }
    }

    /// 글꼴 설정이 없던 때에 그 테마에 묶여 있던 글꼴. 그때 고른 테마의 모습이 업데이트 뒤에도 그대로이도록, 글꼴을 고른 적이 없으면 이것으로 시작한다.
    static func formerly(of theme: ThemeStyle) -> ThemeFont {
        switch theme {
        case .paper: .myeongjo
        case .midnight: .orbit
        case .forest: .sunflower
        case .board: .dohyeon
        default: .system
        }
    }

    /// 글씨 크기 단계에 맞는 글꼴. 기기의 글씨 크기 설정을 따라 커진다.
    func font(_ style: Font.TextStyle) -> Font {
        guard let family else { return .system(style) }
        ThemeFonts.register()
        let font = Font.custom(family, size: Self.baseSize(style), relativeTo: style)
        return style == .headline ? font.weight(.semibold) : font
    }

    /// 크기를 고정한 글꼴. 미리 보기처럼 줄여 그린 그림에만 쓴다.
    func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        guard let family else { return .system(size: size, weight: weight) }
        ThemeFonts.register()
        return Font.custom(family, fixedSize: size).weight(weight)
    }

    /// 시스템 글꼴의 단계별 기본 크기
    private static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
    }
}

/// 앱에 넣어 둔 글꼴을 쓸 수 있게 등록한다. 앱과 위젯이 각자 자기 묶음 안의 파일을 등록한다.
enum ThemeFonts {
    private static let registered: Void = {
        for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    static func register() { _ = registered }
}

/// 지금 고른 테마와 글꼴. 화면이 이 값을 읽어 두었다가, 바뀌면 스스로 다시 그린다.
@Observable
final class ThemeStore {
    static let shared = ThemeStore()
    var style: ThemeStyle = .standard
    /// 지금 고른 글꼴
    var font: ThemeFont = .system
    /// 앱에서 고른 화면 모드: "system", "light", "dark". 잠금 화면에 함께 보내려고 둔다.
    var appearance = "system"
}

/// 지금 고른 테마의 색·글꼴·모양. 화면은 테마를 직접 가리지 않고 여기서 값을 꺼내 쓴다.
///
/// 어느 테마에서나 지키는 규칙:
/// - 회색 글씨를 쓰지 않고 굵기와 크기로 위아래를 나눈다.
/// - 중요한 내용은 큼직한 색 판 하나에 올린다. 한 화면에 색 판은 되도록 하나만 둔다.
/// - 누르는 것은 알약 모양, 아이콘 버튼은 동그라미다.
/// - 카드는 색과 가는 선으로 구분하고, 바탕에서 살짝 떠 보일 만큼만 옅은 그림자를 깐다. (`cardShadow`)
enum Theme {
    static var style: ThemeStyle {
        get { ThemeStore.shared.style }
        set { if ThemeStore.shared.style != newValue { ThemeStore.shared.style = newValue } }
    }

    static var spec: ThemeSpec { style.spec }

    /// 지금 고른 글꼴
    static var typeface: ThemeFont {
        get { ThemeStore.shared.font }
        set { if ThemeStore.shared.font != newValue { ThemeStore.shared.font = newValue } }
    }

    static var canvas: Color { spec.canvas.color }
    static var ink: Color { spec.ink.color }
    static var onInk: Color { spec.onInk.color }
    static var card: Color { spec.card.color }
    static var row: Color { spec.row.color }
    static var surfaceSoft: Color { spec.surfaceSoft.color }
    static var hairline: Color { spec.hairline.color }
    static var tint: Color { spec.tint.color }

    static var blockRoute: Color { spec.blockRoute.color }
    static var blockArrival: Color { spec.blockArrival.color }
    static var blockNotice: Color { spec.blockNotice.color }
    static var blockDone: Color { spec.blockDone.color }
    static var blockAlert: Color { spec.blockAlert.color }
    static var blockExtra: Color { spec.blockExtra.color }
    static var onBlock: Color { spec.onBlock.color }
    /// 색 판 위의 구분선
    static var blockRule: Color { onBlock.opacity(0.14) }
    /// 색 판 위에 놓는 동그란 버튼의 바탕
    static var blockControl: Color { spec.blocksFollowScheme ? onBlock.opacity(0.1) : Color.white.opacity(0.6) }

    static var accent: Color { spec.accent.color }
    static var onAccent: Color { spec.onAccent.color }
    static var success: Color { spec.success.color }
    /// 되돌릴 수 없는 동작과 오류를 알리는 빨강. 노선 색처럼 어느 테마에서나 같아야 알아보므로 시스템의 것을 그대로 쓴다.
    static var danger: Color { .red }

    static var radiusLarge: CGFloat { spec.radiusLarge }
    static var radiusSmall: CGFloat { spec.radiusSmall }
    static var displayWeight: Font.Weight { spec.displayWeight }
    /// 큰 글씨 옆에 붙는 덜 중요한 글씨의 굵기. 가는 제목을 쓰는 테마에서만 가늘다.
    static var detailWeight: Font.Weight { spec.displayWeight == .light ? .light : .regular }
    /// 글씨 크기 단계에 맞는 지금 고른 글꼴
    static func font(_ style: Font.TextStyle) -> Font { typeface.font(style) }
    /// 크기를 고정한 지금 고른 글꼴. 줄여 그린 그림이나 노선도처럼 글씨 크기를 따로 다루는 곳에만 쓴다.
    static func font(size: CGFloat, weight: Font.Weight = .regular) -> Font { typeface.font(size: size, weight: weight) }
    static var lineSpacing: CGFloat { typeface.lineSpacing }
}

private struct ThemeStyleKey: EnvironmentKey {
    static let defaultValue = ThemeStyle.standard
}

private struct ThemeFontKey: EnvironmentKey {
    static let defaultValue = ThemeFont.system
}

extension EnvironmentValues {
    /// 지금 고른 테마. 버튼 모양처럼 스스로 다시 그려지지 않는 것들이 테마가 바뀐 것을 알도록 맨 위 화면에서 넣어 준다.
    var themeStyle: ThemeStyle {
        get { self[ThemeStyleKey.self] }
        set { self[ThemeStyleKey.self] = newValue }
    }

    /// 지금 고른 글꼴. `themeStyle`과 같은 까닭으로 넣어 준다.
    var themeFont: ThemeFont {
        get { self[ThemeFontKey.self] }
        set { self[ThemeFontKey.self] = newValue }
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// 카드가 바탕에서 살짝 떠 보이게 하는 그림자: 넓고 옅은 것 하나와 바로 밑의 가는 것 하나.
/// 어두운 화면에서는 같은 세기로는 보이지 않아 더 짙게 깐다.
private struct CardShadow: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        content
            .shadow(color: .black.opacity(dark ? 0.35 : 0.06), radius: 5, y: 2)
            .shadow(color: .black.opacity(dark ? 0.2 : 0.04), radius: 1, y: 1)
    }
}

/// 색 판 안의 화면 모드. 늘 밝은 색 판이면 그 안의 스위치·입력 칸도 밝은 모양으로 그린다.
private struct BlockScheme: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, Theme.spec.blocksFollowScheme ? scheme : .light)
    }
}

extension View {
    /// 구역을 알리는 작은 이름표: 작게, 자간을 벌려 적는다.
    func eyebrow() -> some View {
        font(Theme.font(.caption).weight(.medium))
            .tracking(0.6)
            // 목록 머리글이 영문을 대문자로 바꾸지 않게 한다 ("Siri"가 "SIRI"가 되지 않도록).
            .textCase(nil)
            .foregroundStyle(Theme.ink)
    }

    /// 덧붙이는 설명. 회색으로 죽이지 않고 작은 글씨로만 낮춘다.
    func note() -> some View {
        font(Theme.font(.footnote))
            .foregroundStyle(Theme.ink)
    }

    /// 구역의 제목. 이름표(`eyebrow`)보다 크고 굵게 적어, 그 아래 카드가 무엇인지 먼저 읽히게 한다.
    func sectionTitle() -> some View {
        font(Theme.font(.headline).weight(Theme.displayWeight))
            .textCase(nil)
            .foregroundStyle(Theme.ink)
    }

    /// 카드 아래에 붙이는 작은 도움말. 설명(`note`)보다 한 단계 작다.
    func finePrint() -> some View {
        font(Theme.font(.caption))
            .foregroundStyle(Theme.ink)
    }

    /// 위쪽 막대에 놓는 버튼의 글씨. 테마의 강조색은 막대의 유리 바탕 위에서 흐려 보이므로, 본문과 같은 글씨 색으로 굵게 적는다.
    func barButtonText(color: Color = Theme.ink) -> some View {
        modifier(BarButtonText(color: color))
    }

    /// 구역 제목 옆에 두는 작은 알약 단추의 모양. 메뉴처럼 단추 모양을 따로 줄 수 없는 곳의 글자에 쓴다.
    func headerPill() -> some View {
        font(Theme.font(.footnote).weight(.semibold))
            .textCase(nil)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Theme.surfaceSoft, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
            .contentShape(Capsule())
    }

    /// 카드 바탕에 까는 옅은 그림자. 글씨에까지 드리우지 않도록 카드의 바탕 모양에만 건다.
    func cardShadow() -> some View {
        modifier(CardShadow())
    }

    /// 옅은 그림자를 깐 카드 바탕
    func cardBackground(_ color: Color, radius: CGFloat = Theme.radiusLarge) -> some View {
        background { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(color).cardShadow() }
    }

    /// 가는 테두리를 두른 카드
    func hairlineCard(radius: CGFloat = Theme.radiusLarge) -> some View {
        cardBackground(Theme.card, radius: radius)
            .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1) }
    }

    /// 색 판 안에 놓인 것들의 글씨 색과 화면 모드를 맞춘다. 바탕은 칠하지 않는다.
    func onBlock() -> some View {
        foregroundStyle(Theme.onBlock)
            .tint(Theme.onBlock)
            .modifier(BlockScheme())
    }

    /// 색 판. 그 안의 글씨와 버튼은 테마가 정한 색 판 위 글씨 색을 따른다.
    func colorBlock(_ color: Color, radius: CGFloat = Theme.radiusLarge) -> some View {
        onBlock()
            .cardBackground(color, radius: radius)
    }
}

private struct BarButtonText: ViewModifier {
    /// 색을 직접 정하면 시스템이 못 누르는 버튼을 흐리게 해 주지 않으므로 여기서 흐리게 한다.
    @Environment(\.isEnabled) private var isEnabled
    var color = Theme.ink

    func body(content: Content) -> some View {
        content
            .font(Theme.font(.body).weight(.semibold))
            .foregroundStyle(color)
            .opacity(isEnabled ? 1 : 0.4)
    }
}

extension View {
    /// 누르는 동안의 모습. 바탕에 글씨 색을 덧씌우고 조금 줄인다.
    /// 바탕만 어둡게 하면 바탕이 원래 어두운 테마에서는 티가 나지 않으므로, 어느 테마에서나 바탕과 가장 다른 색인 글씨 색을 섞는다.
    /// 누를 때는 곧바로 바뀌고 뗄 때만 천천히 돌아와서, 짧게 톡 눌러도 눌린 것이 보인다. 손끝으로도 알 수 있게 가볍게 진동한다.
    func pressFeedback(_ pressed: Bool, wash: Color, in shape: some Shape, scale: CGFloat = 0.95, feedback: SensoryFeedback = .impact(weight: .light)) -> some View {
        overlay { shape.fill(wash).opacity(pressed ? 0.24 : 0).allowsHitTesting(false) }
            .scaleEffect(pressed ? scale : 1)
            .animation(pressed ? nil : .easeOut(duration: 0.3), value: pressed)
            .sensoryFeedback(feedback, trigger: pressed) { _, now in now }
    }
}

/// 카드·줄·그림처럼 제 모양을 가진 것을 버튼으로 쓸 때의 눌림 표시. 모양을 알 수 없으니 통째로 흐리게 하고 조금 줄인다.
struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    var feedback: SensoryFeedback = .impact(weight: .light)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(configuration.isPressed ? nil : .easeOut(duration: 0.3), value: configuration.isPressed)
            .sensoryFeedback(feedback, trigger: configuration.isPressed) { _, now in now }
    }
}

/// 알약 모양 버튼. 글씨로 된 버튼은 모두 이 모양이다.
struct PillButtonStyle: ButtonStyle {
    enum Kind {
        /// 글씨 색 바탕: 그 화면의 주된 동작
        case primary
        /// 옅은 바탕: 그 밖의 동작
        case secondary
        /// 강조색 버튼. 한 화면에 하나만.
        case promo
    }

    var kind: Kind = .primary
    var compact = false
    var feedback: SensoryFeedback = .impact(weight: .light)
    @Environment(\.isEnabled) private var isEnabled
    /// 테마나 글꼴이 바뀌면 다시 그리도록 읽어 둔다.
    @Environment(\.themeStyle) private var themeStyle
    @Environment(\.themeFont) private var themeFont

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // 버튼의 글씨는 둘레의 글보다 한 단계 굵게 해서, 옅은 바탕 위에서도 또렷하게 읽히게 한다.
            .font(Theme.font(compact ? .footnote : .body).weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 7 : 11)
            .background(background, in: Capsule())
            .pressFeedback(configuration.isPressed, wash: foreground, in: Capsule(), feedback: feedback)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
    }

    private var foreground: Color {
        switch kind {
        case .primary: Theme.onInk
        case .secondary: Theme.ink
        case .promo: Theme.onAccent
        }
    }

    private var background: Color {
        switch kind {
        case .primary: Theme.ink
        case .secondary: Theme.surfaceSoft
        case .promo: Theme.accent
        }
    }
}

/// 동그란 아이콘 버튼
struct CircleIconButtonStyle: ButtonStyle {
    var size: CGFloat = 40
    /// 색 판 위에 놓을 때
    var onBlock = false
    @Environment(\.isEnabled) private var isEnabled
    /// 테마나 글꼴이 바뀌면 다시 그리도록 읽어 둔다.
    @Environment(\.themeStyle) private var themeStyle
    @Environment(\.themeFont) private var themeFont

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(.subheadline).weight(.semibold))
            .foregroundStyle(onBlock ? Theme.onBlock : Theme.ink)
            .frame(width: size, height: size)
            .background(onBlock ? Theme.blockControl : Theme.surfaceSoft, in: Circle())
            .pressFeedback(configuration.isPressed, wash: onBlock ? Theme.onBlock : Theme.ink, in: Circle(), scale: 0.9)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Circle())
    }
}
