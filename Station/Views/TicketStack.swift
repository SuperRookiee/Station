import SwiftUI

/// 지갑 속 카드처럼 겹쳐 둔 승차권 묶음.
/// 평소에는 장마다 출발역과 도착역이 적힌 윗부분만 내밀고 맨 앞 장만 다 보인다.
/// 한 장을 누르면 그 장이 맨 위로 올라와 펼쳐지고, 나머지는 아래로 내려가 한 묶음이 된다.
/// 옆으로 넘기는 방식과 달리 넣어 둔 경로가 한눈에 다 보이고, 고른 뒤에는 그 한 장에만 눈이 간다.
struct TicketStack<Card: View>: View {
    /// 뒤에서 앞 순서. 마지막이 맨 앞 장이다.
    let routes: [FavoriteRoute]
    /// 꺼내 펼친 장. nil이면 모두 겹쳐 둔 상태다.
    @Binding var pulled: String?
    @ViewBuilder var card: (FavoriteRoute) -> Card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 겹쳐 둔 장이 내미는 높이를 아직 재지 못했을 때 쓰는 어림값
    @ScaledMetric(relativeTo: .title) private var roughPeek: CGFloat = 112
    /// 장마다 잰, 큰 역 이름이 끝나는 높이
    @State private var nameEnds: [String: CGFloat] = [:]
    /// 장마다 잰 높이. 역 이름이 길어 위아래로 쌓인 장은 더 높다.
    @State private var heights: [String: CGFloat] = [:]

    /// 아래로 내려간 묶음에서 장마다 어긋나는 높이
    private static var pileStep: CGFloat { 12 }
    /// 묶음의 맨 앞 장이 보이는 높이
    private static var pileShown: CGFloat { 40 }
    /// 펼친 장과 묶음 사이
    private static var gap: CGFloat { 14 }

    private var motion: Animation? { reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.82) }

    var body: some View {
        // 꺼낸 경로가 그사이 지워졌으면 겹쳐 둔 상태로 본다.
        // 겹쳐 둔 장은 노선 줄과 큰 역 이름까지만 내민다. 장마다 어긋나지 않게 가장 큰 값 하나로 맞춘다.
        let peek = routes.compactMap { nameEnds[$0.id] }.filter { $0 > 0 }.max().map { $0 + 1 } ?? roughPeek
        let active = routes.count > 1 ? routes.first { $0.id == pulled }?.id : nil
        let rest = routes.filter { $0.id != active }
        let activeHeight = height(of: active)
        let total = active == nil
            ? CGFloat(routes.count - 1) * peek + height(of: routes.last?.id)
            : activeHeight + Self.gap + CGFloat(rest.count - 1) * Self.pileStep + Self.pileShown

        ZStack(alignment: .top) {
            ForEach(Array(routes.enumerated()), id: \.element.id) { index, route in
                let piled = active != nil && route.id != active
                let order = rest.firstIndex { $0.id == route.id } ?? 0
                // 다 보이는 장만 안의 버튼을 누를 수 있다.
                let full = active == nil ? index == routes.count - 1 : !piled
                let y: CGFloat = active == nil ? CGFloat(index) * peek
                    : piled ? activeHeight + Self.gap + CGFloat(order) * Self.pileStep : 0
                // 묶음은 뒤로 갈수록 작게 해서 여러 장이 포개진 것으로 보이게 한다.
                let scale: CGFloat = piled ? max(0.8, 1 - 0.04 * CGFloat(rest.count - order)) : 1

                card(route)
                    .allowsHitTesting(full)
                    .accessibilityHidden(!full)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[route.id] = $0 }
                    .onPreferenceChange(TicketPeekKey.self) { nameEnds[route.id] = $0 }
                    .overlay(alignment: .top) {
                        if routes.count > 1 {
                            handle(route, piled: piled, isActive: route.id == active, peek: peek)
                        }
                    }
                    // 승차권이 모두 같은 색이라, 뒤 장 위로 그림자를 드리워 장과 장의 경계를 가른다.
                    .shadow(color: .black.opacity(index > 0 ? 0.22 : 0), radius: 7, y: -3)
                    .scaleEffect(scale, anchor: .top)
                    .offset(y: y)
                    .zIndex(Double(index))
                    // 한꺼번에 움직이지 않고 차례로 따라가게 조금씩 늦춘다.
                    .animation(motion?.delay(piled || active == nil ? Double(order) * 0.03 : 0), value: active)
            }
        }
        .frame(height: total, alignment: .top)
        // 묶음은 윗부분만 보이게 아래를 자른다. 그림자가 잘리지 않게 나머지 쪽은 넉넉히 둔다.
        .mask {
            Rectangle()
                .padding(.horizontal, -40)
                .padding(.top, -40)
                .padding(.bottom, active == nil ? -40 : 0)
        }
        .animation(motion, value: active)
        // 장을 꺼내고 넣는 것을 손끝으로도 알 수 있게 약하게 울린다.
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: active)
    }

    private func height(of id: String?) -> CGFloat {
        id.flatMap { heights[$0] } ?? 270
    }

    /// 장의 윗부분에 덮는 누르는 자리. 겹쳐 둔 장은 꺼내고, 꺼낸 장이나 묶음은 다시 겹쳐 둔다.
    private func handle(_ route: FavoriteRoute, piled: Bool, isActive: Bool, peek: CGFloat) -> some View {
        Color.clear
            .frame(height: piled ? Self.pileShown : peek)
            .contentShape(Rectangle())
            .onTapGesture { pulled = piled || isActive ? nil : route.id }
            .accessibilityElement()
            .accessibilityLabel("\(route.from)에서 \(route.to)")
            .accessibilityHint(piled ? "승차권을 모두 다시 펼쳐 놓습니다" : isActive ? "다른 승차권과 다시 겹쳐 둡니다" : "이 승차권을 꺼내 펼칩니다")
            .accessibilityAddTraits(.isButton)
    }
}
