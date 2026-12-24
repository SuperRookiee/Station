import ActivityKit
import SwiftUI

/// 잠금 화면과 다이내믹 아일랜드에 띄우는 안내 현황. 앱과 위젯 확장이 함께 쓴다.
struct TripActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Stage: String, Codable {
            case choosing, waiting, riding, alighting, arrived, lost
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
        /// 실제 운행 데이터인지 (시연 모드가 아닌지)
        var isLive: Bool
    }

    var origin: String
    var destination: String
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
}
