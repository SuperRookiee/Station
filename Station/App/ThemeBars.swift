import SwiftUI
import UIKit

/// 내비게이션 막대의 제목을 고른 테마의 굵기와 글꼴 모양에 맞춘다.
/// 앱을 시작할 때와 테마를 바꿀 때 부른다.
@MainActor
enum ThemeBars {
    static func apply(_ style: ThemeStyle) {
        let spec = style.spec
        let thin = spec.displayWeight == .light
        let large: [NSAttributedString.Key: Any] = [
            .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: font(size: thin ? 40 : 34, weight: weight(spec.displayWeight), spec: spec)),
            .kern: thin ? -1.2 : -0.4,
            .foregroundColor: spec.ink.uiColor,
        ]
        let small: [NSAttributedString.Key: Any] = [
            .font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: font(size: 17, weight: thin ? .medium : .semibold, spec: spec)),
            .foregroundColor: spec.ink.uiColor,
        ]

        let proxy = UINavigationBar.appearance()
        proxy.largeTitleTextAttributes = large
        proxy.titleTextAttributes = small

        // 이미 떠 있는 막대는 위의 설정을 다시 읽지 않으므로 직접 바꿔 준다.
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                bars(under: window.rootViewController).forEach {
                    $0.largeTitleTextAttributes = large
                    $0.titleTextAttributes = small
                }
            }
        }
    }

    private static func bars(under controller: UIViewController?) -> [UINavigationBar] {
        guard let controller else { return [] }
        var found = (controller as? UINavigationController).map { [$0.navigationBar] } ?? []
        for child in controller.children { found += bars(under: child) }
        if let presented = controller.presentedViewController, presented.presentingViewController === controller {
            found += bars(under: presented)
        }
        return found
    }

    private static func font(size: CGFloat, weight: UIFont.Weight, spec: ThemeSpec) -> UIFont {
        let design = spec.fontDesign
        if let family = spec.fontFamily {
            ThemeFonts.register()
            let descriptor = UIFontDescriptor(fontAttributes: [.family: family,
                                                               .traits: [UIFontDescriptor.TraitKey.weight: weight]])
            return UIFont(descriptor: descriptor, size: size)
        }
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let wanted: UIFontDescriptor.SystemDesign = switch design {
        case .serif: .serif
        case .rounded: .rounded
        case .monospaced: .monospaced
        default: .default
        }
        guard let descriptor = base.fontDescriptor.withDesign(wanted) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    private static func weight(_ weight: Font.Weight) -> UIFont.Weight {
        switch weight {
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        default: .bold
        }
    }
}
