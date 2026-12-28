import ActivityKit
import SwiftUI
import Foundation

/// 잠금 화면과 다이내믹 아일랜드에 띄우는 안내 현황. 앱과 위젯 확장이 함께 쓴다.
struct TripActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Stage: String, Codable {
            case choosing, waiting, riding, alighting, arrived, lost, estimated
        }

        var stage: Stage
        /// 큰 글씨 한 줄 ("이번 정거장은 교대")
        var title: String
        /// 작은 글씨 한 줄 ("환승역 충무로까지 9정거장")
        var detail: String
        /// 지금 구간의 끝(환승역 또는 도착역)까지 남은 정거장 수
        var stopsLeft: Int
        /// 지금 구간의 끝 역 이름
        var target: String
        var isTransfer: Bool
        var lineBadge: String
        var lineColor: UInt32
        /// 최종 도착 예상 시각
        var arrival: Date
        /// 전체 경로에서 지나온 비율 (0...1)
        var progress: Double
        /// 앱에서 고른 테마 (`ThemeStyle`의 값). 위젯은 앱의 설정을 읽지 못하므로 함께 보낸다.
        var theme: String
        /// 앱에서 고른 화면 모드: "system", "light", "dark"
        var appearance: String
        /// 앱에서 고른 글꼴 (`ThemeFont`의 값). 이 값이 생기기 전에 띄운 안내에는 없다.
        var font: String?
        /// 시계가 계속 움직여도 마지막으로 조회에 성공한 시각은 그대로 남아야 한다.
        var checkedAt: Date?
    }

    var origin: String
    var destination: String
}

extension TripActivityAttributes.ContentState {
    /// 갱신이 끊기면 지난 역과 정거장 수가 지금 위치로 읽히지 않게 한다.
    /// `isStale`은 앱이 꺼지거나 멈춰 현황을 더 보내지 못하는 경우다. 내릴 역과 도착 예상 시각은 여전히 쓸모가 있으므로
    /// 큰 글씨로 남기고, 실시간이 아니라는 것과 앱을 열면 된다는 것은 작은 글씨로 알린다.
    /// `serverLate`는 앱은 조회하고 있는데 서버가 묵은 위치만 돌려주는 경우다. 앱을 열어도 달라지지 않으므로 문구를 달리한다.
    func displayed(isStale: Bool, serverLate: Bool = false) -> Self {
        guard isStale || serverLate, stage != .arrived, stage != .estimated else { return self }
        var result = self
        result.stage = .lost
        if isStale {
            result.title = "\(target)에서 \(isTransfer ? "환승" : "하차")"
            result.detail = Self.staleNote
        } else {
            result.title = "열차 소식 지연"
            result.detail = "차내 역명을 확인하세요"
        }
        return result
    }

    /// 앱이 꺼져 있으면 잠금 화면은 열차 위치를 받지 못한다. 한 줄에 들어가게 짧게 쓴다.
    static let staleNote = "실시간 위치 멈춤 · 눌러서 앱 열기"

    /// 앱에서 고른 테마의 값. 모르는 이름이면 기본 테마로 그린다.
    var spec: ThemeSpec { (ThemeStyle.stored(theme) ?? .standard).spec }

    /// 앱에서 고른 글꼴. 없거나 모르는 이름이면 시스템 글꼴로 그린다.
    var typeface: ThemeFont { font.flatMap(ThemeFont.init(rawValue:)) ?? .system }
}

extension Color {
    /// 노선 색. 어두운 바탕(다이내믹 아일랜드 등)에서 묻히는 어두운 색은 `lifted`로 밝게 올린다.
    init(lineHex hex: UInt32, lifted: Bool = false) {
        var r = Double((hex >> 16) & 0xFF) / 255, g = Double((hex >> 8) & 0xFF) / 255, b = Double(hex & 0xFF) / 255
        if lifted {
            let lift = max(0, 0.45 - (0.299 * r + 0.587 * g + 0.114 * b))
            r += (1 - r) * lift
            g += (1 - g) * lift
            b += (1 - b) * lift
        }
        self.init(red: r, green: g, blue: b)
    }

    /// 노선 색 바탕 위에 올릴 글씨·아이콘 색.
    /// 수인분당선의 노랑처럼 밝은 노선 색에서는 흰 글씨가 묻히므로, 흰 글씨의 대비가 3:1에 못 미치면 검은 글씨를 쓴다.
    static func onLine(_ hex: UInt32) -> Color {
        whiteContrast(onLine: hex) < 3 ? .black : .white
    }

    /// 그 노선 색 바탕에 흰 글씨를 올렸을 때의 명도 대비 (WCAG 기준, 1...21).
    static func whiteContrast(onLine hex: UInt32) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let r = linear(Double((hex >> 16) & 0xFF) / 255), g = linear(Double((hex >> 8) & 0xFF) / 255), b = linear(Double(hex & 0xFF) / 255)
        return 1.05 / (0.2126 * r + 0.7152 * g + 0.0722 * b + 0.05)
    }
}
