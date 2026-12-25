import SwiftUI
import UIKit

/// 화면의 색·글꼴·모양.
/// getdesign.md의 Figma 디자인 분석(https://getdesign.md/figma/design-md)을 이 앱에 맞게 옮긴 것이다.
///
/// - 바탕과 글씨는 흑백뿐이다. 회색 글씨를 쓰지 않고 굵기로 위아래를 나눈다.
/// - 중요한 내용은 큼직한 파스텔 색 판 하나에 올린다. 한 화면에 색 판은 되도록 하나만 둔다.
/// - 누르는 것은 모두 알약 모양, 아이콘 버튼은 동그라미다.
/// - 그림자 대신 가는 선과 색으로 구분한다.
///
/// 원본은 라이트 화면만 다룬다. 다크는 그 뒤집은 판(검은 바탕·흰 글씨)으로 정했다.
/// 색 판은 두 모드에서 같은 색이고, 그 위의 글씨는 늘 검다.
/// 글꼴은 원본의 전용 글꼴 대신, 그 대체 목록에 있는 시스템 글꼴을 쓴다.
/// 노선 색은 이 앱의 내용이므로 테마와 상관없이 그대로 둔다.
enum Theme {
    // MARK: 흑백

    /// 화면 바탕
    static let canvas = dynamic(light: 0xFFFFFF, dark: 0x000000)
    /// 글씨와 주된 버튼
    static let ink = dynamic(light: 0x000000, dark: 0xFFFFFF)
    /// `ink` 바탕 위의 글씨
    static let onInk = dynamic(light: 0xFFFFFF, dark: 0x000000)
    /// 바탕에서 살짝 뜬 칸: 목록의 줄, 아이콘 버튼
    static let surfaceSoft = dynamic(light: 0xF7F7F5, dark: 0x171717)
    /// 카드 테두리와 구분선
    static let hairline = dynamic(light: 0xE6E6E6, dark: 0x2E2E2E)
    /// 더 옅은 구분선
    static let hairlineSoft = dynamic(light: 0xF1F1F1, dark: 0x202020)

    // MARK: 색 판

    static let lime = fixed(0xDCEEB1)
    static let lilac = fixed(0xC5B0F4)
    static let cream = fixed(0xF4ECD6)
    static let pink = fixed(0xEFD4D4)
    static let mint = fixed(0xC8E6CD)
    static let coral = fixed(0xF3C9B6)

    // MARK: 강조

    /// 한 화면에 한 번만 쓰는 강조색
    static let magenta = fixed(0xFF3D8B)
    /// 켜짐·정상 표시
    static let success = fixed(0x1EA64A)
    /// 색 판 위의 구분선
    static let blockRule = Color.black.opacity(0.14)

    // MARK: 모양

    /// 카드와 색 판의 모서리
    static let radiusLarge: CGFloat = 24
    /// 작은 칸의 모서리
    static let radiusSmall: CGFloat = 8

    private static func fixed(_ hex: UInt32) -> Color { Color(uiColor: UIColor(hex: hex)) }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    /// 내비게이션 막대의 제목도 같은 글씨 모양으로 맞춘다. 앱을 시작할 때 한 번 부른다.
    @MainActor
    static func applyBarAppearance() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 40, weight: .light)),
                                        .kern: -1.2]
        bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: .systemFont(ofSize: 17, weight: .medium))]
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension View {
    /// 구역을 알리는 작은 이름표: 작게, 자간을 벌려 적는다.
    /// (원본은 고정폭 글꼴이지만 한글에서는 띄어쓰기만 벌어져 보여서, 고정폭은 숫자·영문 표기에만 쓴다.)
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

    /// 바탕색에 가는 테두리를 두른 카드
    func hairlineCard(radius: CGFloat = Theme.radiusLarge) -> some View {
        background(Theme.canvas, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1) }
    }

    /// 파스텔 색 판. 그 안의 글씨와 버튼은 화면 모드와 상관없이 검다.
    func colorBlock(_ color: Color, radius: CGFloat = Theme.radiusLarge) -> some View {
        foregroundStyle(Color.black)
            .tint(.black)
            .background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .environment(\.colorScheme, .light)
    }
}

/// 알약 모양 버튼. 글씨로 된 버튼은 모두 이 모양이다.
struct PillButtonStyle: ButtonStyle {
    enum Kind {
        /// 검은(다크에서는 흰) 바탕: 그 화면의 주된 동작
        case primary
        /// 옅은 바탕: 그 밖의 동작
        case secondary
        /// 색 판 위에 놓는 흰 버튼
        case onBlock
        /// 강조색 버튼. 한 화면에 하나만.
        case promo
    }

    var kind: Kind = .primary
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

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
        case .onBlock: .black
        case .promo: .white
        }
    }

    private var background: Color {
        switch kind {
        case .primary: Theme.ink
        case .secondary: Theme.surfaceSoft
        case .onBlock: .white
        case .promo: Theme.magenta
        }
    }
}

/// 동그란 아이콘 버튼
struct CircleIconButtonStyle: ButtonStyle {
    var size: CGFloat = 40
    /// 색 판 위에 놓을 때
    var onBlock = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(onBlock ? Color.black : Theme.ink)
            .frame(width: size, height: size)
            .background(onBlock ? Color.white.opacity(0.6) : Theme.surfaceSoft, in: Circle())
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(Circle())
    }
}
