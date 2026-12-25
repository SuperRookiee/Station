import Observation
import SwiftUI
import UIKit

/// 설정에서 고르는 테마. 테마마다 색·모서리·글씨 굵기·숫자 글꼴이 다르고, 모두 라이트와 다크를 갖는다.
/// 노선 색은 이 앱의 내용이므로 어느 테마에서나 그대로 둔다.
enum ThemeStyle: String, CaseIterable, Identifiable, Codable {
    /// iOS 기본 화면을 닮은 것. 따로 고르지 않으면 이 테마다.
    case standard
    /// getdesign.md의 Figma 디자인 분석(https://getdesign.md/figma/design-md)을 옮긴 것
    case figma
    case mono
    case paper
    case midnight
    case forest
    case board

    var id: String { rawValue }

    var spec: ThemeSpec { ThemeSpec.all[self]! }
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
    /// 글꼴 모양. 한글은 시스템 고딕으로 나오고, 숫자와 영문에서 차이가 난다.
    let fontDesign: Font.Design

    static let all: [ThemeStyle: ThemeSpec] = [
        // iOS의 묶음 목록 화면: 옅은 회색 바탕에 흰 칸, 파랑 강조, 굵은 제목.
        .standard: ThemeSpec(
            name: "기본", summary: "iOS 기본 화면",
            canvas: Tone(0xF2F2F7, 0x000000), ink: Tone(0x000000, 0xFFFFFF), onInk: Tone(0xFFFFFF, 0x000000),
            card: Tone(0xFFFFFF, 0x1C1C1E), row: Tone(0xFFFFFF, 0x1C1C1E), surfaceSoft: Tone(0xE4E4EA, 0x2C2C2E), hairline: Tone(0xD1D1D6, 0x38383A), tint: Tone(0x007AFF, 0x0A84FF),
            blockRoute: Tone(0xFFFFFF, 0x1C1C1E), blockArrival: Tone(0xDCEBFF, 0x0B2A4A), blockNotice: Tone(0xFFF3CF, 0x3A2E08),
            blockDone: Tone(0xDDF5E3, 0x0F3019), blockAlert: Tone(0xFFE1DB, 0x3D1611), blockExtra: Tone(0xECE3FF, 0x2A1B45),
            onBlock: Tone(0x000000, 0xFFFFFF), blocksFollowScheme: true,
            accent: Tone(0x007AFF, 0x0A84FF), onAccent: Tone(0xFFFFFF), success: Tone(0x34C759, 0x30D158),
            radiusLarge: 20, radiusSmall: 8, displayWeight: .bold, fontDesign: .default),

        // 흑백 바탕, 파스텔 색 판, 가는 제목. 색 판은 두 모드에서 같은 색이고 그 위의 글씨는 늘 검다.
        // (원본은 라이트 화면만 다뤄서, 다크는 그 뒤집은 판으로 정했다.)
        .figma: ThemeSpec(
            name: "피그마", summary: "흑백 바탕과 파스텔 색 판",
            canvas: Tone(0xFFFFFF, 0x000000), ink: Tone(0x000000, 0xFFFFFF), onInk: Tone(0xFFFFFF, 0x000000),
            card: Tone(0xFFFFFF, 0x000000), row: Tone(0xF7F7F5, 0x171717), surfaceSoft: Tone(0xF7F7F5, 0x171717), hairline: Tone(0xE6E6E6, 0x2E2E2E), tint: Tone(0x000000, 0xFFFFFF),
            blockRoute: Tone(0xDCEEB1), blockArrival: Tone(0xC5B0F4), blockNotice: Tone(0xF4ECD6),
            blockDone: Tone(0xC8E6CD), blockAlert: Tone(0xF3C9B6), blockExtra: Tone(0xEFD4D4),
            onBlock: Tone(0x000000), blocksFollowScheme: false,
            accent: Tone(0xFF3D8B), onAccent: Tone(0xFFFFFF), success: Tone(0x1EA64A),
            radiusLarge: 24, radiusSmall: 8, displayWeight: .light, fontDesign: .default),

        // 색을 쓰지 않는다. 밝기와 굵기로만 나눈다.
        .mono: ThemeSpec(
            name: "모노", summary: "색 없이 흑백만",
            canvas: Tone(0xFFFFFF, 0x000000), ink: Tone(0x111111, 0xF5F5F5), onInk: Tone(0xFFFFFF, 0x000000),
            card: Tone(0xFFFFFF, 0x000000), row: Tone(0xF2F2F2, 0x1A1A1A), surfaceSoft: Tone(0xF2F2F2, 0x1A1A1A), hairline: Tone(0xD9D9D9, 0x363636), tint: Tone(0x111111, 0xF5F5F5),
            blockRoute: Tone(0xE8E8E8, 0xF2F2F2), blockArrival: Tone(0xDADADA, 0xFFFFFF), blockNotice: Tone(0xF0F0F0, 0xE4E4E4),
            blockDone: Tone(0xE2E2E2, 0xF2F2F2), blockAlert: Tone(0xD4D4D4, 0xDADADA), blockExtra: Tone(0xEBEBEB, 0xEDEDED),
            onBlock: Tone(0x111111), blocksFollowScheme: false,
            accent: Tone(0x111111, 0xF5F5F5), onAccent: Tone(0xFFFFFF, 0x000000), success: Tone(0x2B2B2B, 0x8E8E93),
            radiusLarge: 10, radiusSmall: 5, displayWeight: .semibold, fontDesign: .default),

        // 따뜻한 종이 바탕에 흙빛 색 판, 숫자는 명조풍.
        .paper: ThemeSpec(
            name: "종이", summary: "따뜻한 종이와 흙빛",
            canvas: Tone(0xFBF7EF, 0x1B1815), ink: Tone(0x2A2420, 0xF1E9DC), onInk: Tone(0xFBF7EF, 0x1B1815),
            card: Tone(0xFBF7EF, 0x1B1815), row: Tone(0xF3ECDF, 0x26221D), surfaceSoft: Tone(0xF3ECDF, 0x26221D), hairline: Tone(0xE0D5C2, 0x3C352D), tint: Tone(0x2A2420, 0xF1E9DC),
            blockRoute: Tone(0xDDE2C0), blockArrival: Tone(0xE8CDB5), blockNotice: Tone(0xF0E4C4),
            blockDone: Tone(0xCFDCC3), blockAlert: Tone(0xEBC4A6), blockExtra: Tone(0xE6CFC9),
            onBlock: Tone(0x2A2420), blocksFollowScheme: false,
            accent: Tone(0xC2542D, 0xE07A52), onAccent: Tone(0xFFFFFF, 0x1B1815), success: Tone(0x5E8C4A, 0x8DBA78),
            radiusLarge: 14, radiusSmall: 6, displayWeight: .regular, fontDesign: .serif),

        // 짙은 남색 바탕에 선명한 색 판.
        .midnight: ThemeSpec(
            name: "미드나이트", summary: "짙은 남색과 선명한 색",
            canvas: Tone(0xF5F7FC, 0x0A0F1E), ink: Tone(0x0B1226, 0xEAF0FF), onInk: Tone(0xFFFFFF, 0x0A0F1E),
            card: Tone(0xF5F7FC, 0x0A0F1E), row: Tone(0xE9EDF7, 0x141B30), surfaceSoft: Tone(0xE9EDF7, 0x141B30), hairline: Tone(0xD3DAEB, 0x28324F), tint: Tone(0x4B4DFF, 0x9C9EFF),
            blockRoute: Tone(0x9FE8FF), blockArrival: Tone(0xB9B4FF), blockNotice: Tone(0xFFE58A),
            blockDone: Tone(0x9FF5C8), blockAlert: Tone(0xFFB4A1), blockExtra: Tone(0xF5B8FF),
            onBlock: Tone(0x0B1226), blocksFollowScheme: false,
            accent: Tone(0x4B4DFF, 0x9C9EFF), onAccent: Tone(0xFFFFFF, 0x0A0F1E), success: Tone(0x0FA97C, 0x2EE6B8),
            radiusLarge: 20, radiusSmall: 8, displayWeight: .medium, fontDesign: .default),

        // 풀빛 바탕에 잎과 볏짚 색, 둥근 모서리와 둥근 숫자.
        .forest: ThemeSpec(
            name: "숲", summary: "풀빛과 둥근 모서리",
            canvas: Tone(0xF4F8F1, 0x0D1410), ink: Tone(0x16241A, 0xE3EEE5), onInk: Tone(0xF4F8F1, 0x0D1410),
            card: Tone(0xF4F8F1, 0x0D1410), row: Tone(0xE8F0E4, 0x17211A), surfaceSoft: Tone(0xE8F0E4, 0x17211A), hairline: Tone(0xD1DDCC, 0x2B3B2F), tint: Tone(0x1F7A45, 0x6FD694),
            blockRoute: Tone(0xCFE8A8), blockArrival: Tone(0xA9DDB8), blockNotice: Tone(0xF2E6B4),
            blockDone: Tone(0xBFE3D0), blockAlert: Tone(0xF4C9A0), blockExtra: Tone(0xE3D5BB),
            onBlock: Tone(0x16241A), blocksFollowScheme: false,
            accent: Tone(0xE8702A, 0xFF9655), onAccent: Tone(0x16241A, 0x0D1410), success: Tone(0x2F9E5B, 0x5FCB88),
            radiusLarge: 28, radiusSmall: 10, displayWeight: .regular, fontDesign: .rounded),

        // 역 전광판: 다크에서는 검은 판에 호박색 글씨, 모서리는 각지게.
        .board: ThemeSpec(
            name: "전광판", summary: "검은 판에 호박색 글씨",
            canvas: Tone(0xF6F4EC, 0x000000), ink: Tone(0x111111, 0xFFB000), onInk: Tone(0xFFFFFF, 0x000000),
            card: Tone(0xF6F4EC, 0x000000), row: Tone(0xEAE7DC, 0x151105), surfaceSoft: Tone(0xEAE7DC, 0x151105), hairline: Tone(0xD3CFC0, 0x3D300A), tint: Tone(0x111111, 0xFFB000),
            blockRoute: Tone(0xFFD23F, 0xFFB000), blockArrival: Tone(0xFFB000, 0xFFC93C), blockNotice: Tone(0xFFE9A8, 0xFFE08A),
            blockDone: Tone(0xB8F2A0, 0x9BE86E), blockAlert: Tone(0xFF9E80, 0xFF8A65), blockExtra: Tone(0xFFD9B0, 0xFFCF99),
            onBlock: Tone(0x111111), blocksFollowScheme: false,
            accent: Tone(0xD93025, 0xFF5A4F), onAccent: Tone(0xFFFFFF, 0x000000), success: Tone(0x2E9E3F, 0x7CFF6B),
            radiusLarge: 6, radiusSmall: 3, displayWeight: .bold, fontDesign: .default),
    ]
}

/// 지금 고른 테마. 화면이 이 값을 읽어 두었다가, 바뀌면 스스로 다시 그린다.
@Observable
final class ThemeStore {
    static let shared = ThemeStore()
    var style: ThemeStyle = .standard
    /// 앱에서 고른 화면 모드: "system", "light", "dark". 잠금 화면에 함께 보내려고 둔다.
    var appearance = "system"
}

/// 지금 고른 테마의 색·글꼴·모양. 화면은 테마를 직접 가리지 않고 여기서 값을 꺼내 쓴다.
///
/// 어느 테마에서나 지키는 규칙:
/// - 회색 글씨를 쓰지 않고 굵기와 크기로 위아래를 나눈다.
/// - 중요한 내용은 큼직한 색 판 하나에 올린다. 한 화면에 색 판은 되도록 하나만 둔다.
/// - 누르는 것은 알약 모양, 아이콘 버튼은 동그라미다.
/// - 그림자 대신 가는 선과 색으로 구분한다.
enum Theme {
    static var style: ThemeStyle {
        get { ThemeStore.shared.style }
        set { if ThemeStore.shared.style != newValue { ThemeStore.shared.style = newValue } }
    }

    static var spec: ThemeSpec { style.spec }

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

    static var radiusLarge: CGFloat { spec.radiusLarge }
    static var radiusSmall: CGFloat { spec.radiusSmall }
    static var displayWeight: Font.Weight { spec.displayWeight }
    /// 큰 글씨 옆에 붙는 덜 중요한 글씨의 굵기. 가는 제목을 쓰는 테마에서만 가늘다.
    static var detailWeight: Font.Weight { spec.displayWeight == .light ? .light : .regular }
    static var fontDesign: Font.Design { spec.fontDesign }
}

private struct ThemeStyleKey: EnvironmentKey {
    static let defaultValue = ThemeStyle.standard
}

extension EnvironmentValues {
    /// 지금 고른 테마. 버튼 모양처럼 스스로 다시 그려지지 않는 것들이 테마가 바뀐 것을 알도록 맨 위 화면에서 넣어 준다.
    var themeStyle: ThemeStyle {
        get { self[ThemeStyleKey.self] }
        set { self[ThemeStyleKey.self] = newValue }
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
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
        font(.caption.weight(.medium))
            .tracking(0.6)
            // 목록 머리글이 영문을 대문자로 바꾸지 않게 한다 ("Siri"가 "SIRI"가 되지 않도록).
            .textCase(nil)
            .foregroundStyle(Theme.ink)
    }

    /// 덧붙이는 설명. 회색으로 죽이지 않고 작은 글씨로만 낮춘다.
    func note() -> some View {
        font(.footnote)
            .foregroundStyle(Theme.ink)
    }

    /// 가는 테두리를 두른 카드
    func hairlineCard(radius: CGFloat = Theme.radiusLarge) -> some View {
        background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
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
            .background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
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
    @Environment(\.isEnabled) private var isEnabled
    /// 테마가 바뀌면 다시 그리도록 읽어 둔다.
    @Environment(\.themeStyle) private var themeStyle

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font((compact ? Font.footnote : .body).weight(.medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 7 : 11)
            .background(background, in: Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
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
    /// 테마가 바뀌면 다시 그리도록 읽어 둔다.
    @Environment(\.themeStyle) private var themeStyle

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(onBlock ? Theme.onBlock : Theme.ink)
            .frame(width: size, height: size)
            .background(onBlock ? Theme.blockControl : Theme.surfaceSoft, in: Circle())
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(Circle())
    }
}
