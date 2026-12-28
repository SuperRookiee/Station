import SwiftUI
import UIKit

/// 지갑 속 카드처럼 겹쳐 둔 승차권 묶음.
/// 평소에는 장마다 출발역과 도착역이 적힌 윗부분만 내밀고 맨 앞 장만 다 보인다.
/// 한 장을 누르면 그 장만 남아 맨 위로 올라오고 나머지는 사라진다. 그 아래에 무엇을 보일지는 부르는 쪽이 정한다.
/// 옆으로 넘기는 방식과 달리 넣어 둔 경로가 한눈에 다 보이고, 고른 뒤에는 그 한 장에만 눈이 간다.
struct TicketStack<Card: View>: View {
    /// 뒤에서 앞 순서. 마지막이 맨 앞 장이다.
    let routes: [FavoriteRoute]
    /// 꺼낸 장. nil이면 모두 겹쳐 둔 상태다.
    let pulled: String?
    let onPull: (String?) -> Void
    @ViewBuilder var card: (FavoriteRoute) -> Card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 겹쳐 둔 장이 내미는 높이를 아직 재지 못했을 때 쓰는 어림값
    @ScaledMetric(relativeTo: .title) private var roughPeek: CGFloat = 112
    /// 장마다 잰, 큰 역 이름이 끝나는 높이
    @State private var nameEnds: [String: CGFloat] = [:]
    /// 장마다 잰 높이. 역 이름이 길어 위아래로 쌓인 장은 더 높다.
    @State private var heights: [String: CGFloat] = [:]

    private var motion: Animation? { reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.86) }

    var body: some View {
        // 겹쳐 둔 장은 노선 줄과 큰 역 이름까지만 내민다. 장마다 어긋나지 않게 가장 큰 값 하나로 맞춘다.
        let peek = routes.compactMap { nameEnds[$0.id] }.filter { $0 > 0 }.max().map { $0 + 1 } ?? roughPeek
        // 꺼낸 경로가 그사이 지워졌으면 겹쳐 둔 상태로 본다.
        let active = routes.first { $0.id == pulled }?.id
        let total = active == nil
            ? CGFloat(routes.count - 1) * peek + height(of: routes.last?.id)
            : height(of: active)

        ZStack(alignment: .top) {
            ForEach(Array(routes.enumerated()), id: \.element.id) { index, route in
                let shown = active == nil || route.id == active
                card(route)
                    // 장의 높이는 묶음이 내준 높이와 상관없이 제 내용만으로 정해지게 한다.
                    // 묶음의 높이는 잰 장 높이로 정하는데, 장이 그 높이를 다시 받아 화소 단위로 맞추면
                    // 높이가 146과 146.33 사이를 오가며 서로를 끝없이 다시 그리게 해서 화면이 멈춘다.
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { Self.note($0, for: route.id, in: &heights) }
                    .onPreferenceChange(TicketPeekKey.self) { Self.note($0, for: route.id, in: &nameEnds) }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        // 출발하면서 자동으로 접히는 경우에는 출발 버튼의 진동만 남긴다.
                        let closing = route.id == active
                        UIImpactFeedbackGenerator(style: closing ? .soft : .medium)
                            .impactOccurred(intensity: closing ? 0.45 : 0.85)
                        onPull(closing ? nil : route.id)
                    }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(route.id == active ? "다른 승차권과 다시 겹쳐 둡니다" : "이 승차권을 꺼내 자세히 봅니다")
                    // 승차권이 모두 같은 색이라, 뒤 장 위로 그림자를 드리워 장과 장의 경계를 가른다.
                    .shadow(color: .black.opacity(index > 0 && active == nil ? 0.22 : 0), radius: 7, y: -3)
                    // 꺼낸 장만 맨 위로 올리고, 나머지는 제자리에서 사라지게 해서 움직임을 하나로 줄인다.
                    .scaleEffect(shown || reduceMotion ? 1 : 0.96, anchor: .top)
                    .offset(y: route.id == active ? 0 : CGFloat(index) * peek)
                    .opacity(shown ? 1 : 0)
                    .allowsHitTesting(shown)
                    .accessibilityHidden(!shown)
                    .zIndex(Double(index))
            }
        }
        .frame(height: total, alignment: .top)
        .animation(motion, value: active)
    }

    /// 잰 값을 적는다. 한 포인트도 안 되는 차이는 화소에 맞추다 생긴 것이라 적지 않는다.
    /// (그런 차이까지 따라가면 잰 값이 배치를 바꾸고 배치가 다시 잰 값을 바꾸는 일이 되풀이될 수 있다.)
    private static func note(_ value: CGFloat, for id: String, in measured: inout [String: CGFloat]) {
        if let known = measured[id], abs(known - value) < 1 { return }
        measured[id] = value
    }

    private func height(of id: String?) -> CGFloat {
        id.flatMap { heights[$0] } ?? 170
    }
}
