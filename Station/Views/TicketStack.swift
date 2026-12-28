import SwiftUI
import UIKit

// 묶음 높이와 각 장의 이동과 투명도가 같은 시점에 멈추도록 한 곡선을 쓴다.
enum TicketMotion {
    static let open = Animation.timingCurve(0.22, 0.32, 0.24, 1, duration: 0.48)
    static let close = Animation.timingCurve(0.28, 0.06, 0.32, 1, duration: 0.64)

    // 끝에서 당길 때는 표시를 고정하고, 두 장 사이에서는 강조할 길이를 나누어 전체 폭을 유지한다.
    static func pageWeight(index: Int, selected: Int, count: Int, offset: CGFloat) -> CGFloat {
        let position = min(CGFloat(count - 1), max(0, CGFloat(selected) + offset))
        return max(0, 1 - abs(CGFloat(index) - position))
    }

    // 베지어 곡선의 첫 기울기를 놓는 속도에 맞춘다. 반대로 끌거나 끝에 가까울 때도 목적지를 지나치지 않게 한다.
    static func controlY(distance: CGFloat, velocity: CGFloat, duration: Double) -> Double {
        guard distance != 0 else { return 0 }
        return min(0.95, max(0, 0.24 * duration * Double(velocity / distance)))
    }

    static func page(distance: CGFloat, velocity: CGFloat, moves: Bool) -> Animation {
        let duration = moves ? 0.40 : 0.28
        let y = controlY(distance: distance, velocity: velocity, duration: duration)
        return .timingCurve(0.24, y, 0.32, 1, duration: duration)
    }
}

/// 지갑 속 카드처럼 겹쳐 둔 승차권 묶음.
/// 평소에는 장마다 출발역과 도착역이 적힌 윗부분만 내밀고 맨 앞 장만 다 보인다.
/// 한 장을 누르면 그 장만 남아 맨 위로 올라오고 나머지는 사라진다. 그 아래에 무엇을 보일지는 부르는 쪽이 정한다.
/// 옆으로 넘기는 방식과 달리 넣어 둔 경로가 한눈에 다 보이고, 고른 뒤에는 그 한 장에만 눈이 간다.
/// 꺼낸 뒤에는 옆으로 밀어 이웃한 장으로 넘어갈 수 있어서, 다른 경로를 보려고 다시 겹쳤다 꺼내지 않아도 된다.
struct TicketStack<Card: View>: View {
    /// 뒤에서 앞 순서. 마지막이 맨 앞 장이다.
    let routes: [FavoriteRoute]
    /// 꺼낸 장. nil이면 모두 겹쳐 둔 상태다.
    let pulled: String?
    @Binding var turningPage: Bool
    let onPull: (String?) -> Void
    /// 장을 길게 눌렀을 때. 그 장 하나를 고치거나 빼는 길을 부르는 쪽이 연다.
    var onHold: (String) -> Void = { _ in }
    /// 길게 눌러 둔 장. 겹친 순서는 그대로 두고 이 장만 앞으로 내어, 무엇을 고치거나 빼려는지 다 보이게 한다.
    var held: String?
    let favoriteSpace: Namespace.ID
    @ViewBuilder var card: (FavoriteRoute) -> Card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 겹쳐 둔 장이 내미는 높이를 아직 재지 못했을 때 쓰는 어림값
    @ScaledMetric(relativeTo: .title) private var roughPeek: CGFloat = 124
    /// 장마다 잰, 큰 역 이름이 끝나는 높이
    @State private var nameEnds: [String: CGFloat] = [:]
    /// 장마다 잰 높이. 역 이름이 길어 위아래로 쌓인 장은 더 높다.
    @State private var heights: [String: CGFloat] = [:]
    /// 묶음의 폭. 옆으로 넘길 때 이웃한 장을 화면 밖 어디에 대기시킬지 정한다.
    @State private var width: CGFloat = 0
    /// 꺼낸 장을 옆으로 끈 거리
    @State private var dragX: CGFloat = 0
    /// 옆으로 넘기는 중인지. 그동안에만 이웃한 장을 꺼낸 장의 양옆에 세워 둔다.
    /// 늘 세워 두면 장을 꺼내고 넣을 때 나머지 장이 아래가 아니라 옆으로 날아다닌다.
    @State private var paging = false
    /// 끌기 시작한 방향이 옆인지. 위아래로 시작한 끌기는 목록을 미는 것이라 끝까지 건드리지 않는다.
    @State private var dragsSideways: Bool?
    @State private var settling = false
    @GestureState private var dragging = false
    private var stride: CGFloat { width + 24 }

    var body: some View {
        // 겹쳐 둔 장은 노선 줄과 큰 역 이름까지만 내민다. 장마다 어긋나지 않게 가장 큰 값 하나로 맞춘다.
        let restingScale: CGFloat = reduceMotion ? 1 : 0.98
        let nameEnd = routes.compactMap { nameEnds[$0.id] }.filter { $0 > 0 }.max() ?? roughPeek
        let peek = nameEnd * restingScale + 4
        // 꺼낸 경로가 그사이 지워졌으면 겹쳐 둔 상태로 본다.
        let selected = routes.firstIndex { $0.id == pulled }
        let active = selected.map { routes[$0].id }
        // 꺼낸 동안에는 가장 높은 장에 맞춰 둔다. 장마다 높이를 따라가면 옆으로 넘길 때 그 아래가 위아래로 출렁인다.
        let total = active == nil
            ? CGFloat(routes.count - 1) * peek + height(of: routes.last?.id)
            : routes.map { height(of: $0.id) }.max() ?? height(of: active)

        VStack(spacing: 12) {
        ZStack(alignment: .top) {
            ForEach(Array(routes.enumerated()), id: \.element.id) { index, route in
                let lifted = index == selected
                let shown = active == nil || lifted
                let below = selected.map { index > $0 } ?? false
                let rest = CGFloat(index) * peek
                // 넘기는 동안 꺼낸 장의 앞뒤 장은 그 왼쪽과 오른쪽 화면 밖에서 기다린다.
                let beside = paging && !lifted && selected.map { abs(index - $0) == 1 } == true
                let side: CGFloat = selected.map { index < $0 ? -1 : 1 } ?? 0
                card(route)
                    .zoomSource(route.id, in: favoriteSpace)
                    // 장의 높이는 묶음이 내준 높이와 상관없이 제 내용만으로 정해지게 한다.
                    // 묶음의 높이는 잰 장 높이로 정하는데, 장이 그 높이를 다시 받아 화소 단위로 맞추면
                    // 높이가 146과 146.33 사이를 오가며 서로를 끝없이 다시 그리게 해서 화면이 멈춘다.
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { Self.note($0, for: route.id, in: &heights) }
                    .onPreferenceChange(TicketPeekKey.self) { Self.note($0, for: route.id, in: &nameEnds) }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        // 길게 눌렀다 뗀 손가락을 누른 것으로도 세지 않는다. 세면 메뉴를 띄운 장이 곧바로 꺼내진다.
                        guard held == nil, !paging else { return }
                        // 출발하면서 자동으로 접히는 경우에는 출발 버튼의 진동만 남긴다.
                        let closing = route.id == active
                        UIImpactFeedbackGenerator(style: closing ? .soft : .medium)
                            .impactOccurred(intensity: closing ? 0.45 : 0.85)
                        onPull(closing ? nil : route.id)
                    }
                    // 탭이 끝나기를 기다리지 않고 누른 채로 메뉴를 연다. 옆으로 밀기 시작하면 선택하지 않는다.
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: lifted ? 0.20 : 0.16, maximumDistance: 10)
                            .onEnded { _ in
                                guard !paging, held == nil else { return }
                                UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.8)
                                onHold(route.id)
                            }
                    )
                    .simultaneousGesture(pageDrag(from: selected), including: lifted && routes.count > 1 ? .all : .subviews)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityActions {
                        if lifted, let selected {
                            if selected < routes.count - 1 { Button("다음 승차권") { page(from: selected, by: 1) } }
                            if selected > 0 { Button("이전 승차권") { page(from: selected, by: -1) } }
                        }
                    }
                    .accessibilityHint(route.id == active ? "다른 승차권과 다시 겹쳐 둡니다" : "이 승차권을 꺼내 자세히 봅니다")
                    // 승차권이 모두 같은 색이라, 뒤 장 위로 그림자를 드리워 장과 장의 경계를 가른다.
                    .shadow(color: .black.opacity(index > 0 && active == nil ? 0.22 : 0), radius: 7, y: -3)
                    // 겹친 순서를 유지해야 앞장이 내려가면서 가려졌던 승차권이 자연스럽게 드러난다.
                    .scaleEffect(reduceMotion || lifted || beside ? 1 : shown || below ? restingScale : 0.94, anchor: .top)
                    .offset(x: lifted ? dragX : beside ? side * stride + dragX : 0,
                            y: lifted || beside ? 0 : rest + (below && !reduceMotion ? 180 : 0))
                    .opacity(shown || beside ? 1 : 0)
                    .allowsHitTesting(shown)
                    .accessibilityHidden(!shown)
                    .zIndex(Double(index))
            }
        }
        .frame(height: total, alignment: .top)
        .overlay(alignment: .top) {
            // 원래 장들의 쌓인 순서는 그대로 둔다. 위에 띄운 장만 줄이며 걷어야 아래쪽이 갑자기 잘리지 않는다.
            if active == nil, let held, let index = routes.firstIndex(where: { $0.id == held }) {
                card(routes[index])
                    .fixedSize(horizontal: false, vertical: true)
                    .scaleEffect(reduceMotion ? 1 : 1.01, anchor: .top)
                    .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                    .offset(y: CGFloat(index) * peek)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .zIndex(1)

            if let selected, routes.count > 1 {
                pager(at: selected)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : (active == nil ? TicketMotion.close : TicketMotion.open), value: active != nil)
        .onChange(of: dragging) { _, down in
            // 목록이 끌기를 가져가면 끝 동작이 오지 않을 수 있어 옆 장을 원래 자리로 돌린다.
            if !down && dragsSideways != nil {
                dragsSideways = nil
                if paging, !settling, let selected { page(from: selected, by: 0) }
            }
        }
        .onChange(of: active) { _, current in
            if current == nil {
                turningPage = false
                dragX = 0
                paging = false
                settling = false
                dragsSideways = nil
            }
        }
    }

    /// 꺼낸 장 아래에 두는 점. 옆으로 넘길 장이 있다는 것과 지금 어디쯤인지를 알린다.
    /// 어느 승차권인지는 헤더의 이름이 알리므로 숫자는 적지 않는다.
    private func pager(at selected: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(routes.indices, id: \.self) { index in
                let weight = TicketMotion.pageWeight(index: index, selected: selected, count: routes.count,
                                                     offset: reduceMotion ? 0 : -dragX / stride)
                Capsule()
                    .fill(Theme.ink)
                    .opacity(0.28 + 0.72 * Double(weight))
                    .frame(width: 6 + 12 * weight, height: 6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("승차권 \(routes.count)장 가운데 \(selected + 1)번째")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1 : -1
            if routes.indices.contains(selected + step) { page(from: selected, by: step) }
        }
    }

    /// 꺼낸 장을 옆으로 끌어 이웃한 장으로 넘긴다. 목록을 위아래로 미는 것을 막지 않도록 함께 받는다.
    private func pageDrag(from selected: Int?) -> some Gesture {
        // 끄는 장이 손가락을 따라 움직이므로, 장이 아니라 화면을 기준으로 거리를 잰다. 장을 기준으로 재면 움직인 만큼이 도로 빠져 절반만 따라온다.
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($dragging) { _, state, _ in state = true }
            .onChanged { value in
                guard !settling, held == nil else { return }
                let sideways = dragsSideways ?? (abs(value.translation.width) > abs(value.translation.height))
                dragsSideways = sideways
                guard sideways, let selected else { return }
                paging = true
                // 더 넘길 장이 없는 쪽으로는 조금만 따라가서 끝이라는 것을 알린다.
                let pull = value.translation.width
                let open = pull < 0 ? selected < routes.count - 1 : selected > 0
                dragX = open ? min(stride, max(-stride, pull)) : pull * 0.16
            }
            .onEnded { value in
                let sideways = dragsSideways ?? false
                dragsSideways = nil
                guard sideways, let selected else { return }
                // 반쯤 끌었거나 빠르게 튕겼으면 넘긴다.
                let pull = value.translation.width, thrown = value.predictedEndTranslation.width
                let reach = max(width, 1)
                let step = pull < -reach * 0.3 || thrown < -reach * 0.6 ? 1 : pull > reach * 0.3 || thrown > reach * 0.6 ? -1 : 0
                let resisted = pull < 0 ? selected == routes.count - 1 : selected == 0
                page(from: selected, by: step, velocity: value.velocity.width * (resisted ? 0.16 : 1))
            }
    }

    /// 꺼낸 장에서 `step`만큼 옆 장으로 넘긴다. 0이거나 그쪽에 장이 없으면 제자리로 돌아온다.
    private func page(from selected: Int, by step: Int, velocity: CGFloat = 0) {
        guard !settling, width > 0 else { return }
        let target = selected + step
        let moves = step != 0 && routes.indices.contains(target)
        // 화살표는 버튼 자체가 진동하므로 손으로 밀었을 때만 따로 알린다.
        if paging && step != 0 {
            UIImpactFeedbackGenerator(style: moves ? .medium : .rigid)
                .impactOccurred(intensity: moves ? 0.7 : 0.5)
        }
        let prepare = !paging
        paging = true
        settling = true
        turningPage = moves && !reduceMotion

        // 두 장의 간격을 유지한 채 한 번만 이동한다. 선택을 먼저 바꾸면 놓는 순간 두 장의 기준점이 바뀐다.
        let settle = {
            guard settling else { return }
            let end = moves && !reduceMotion ? -CGFloat(step) * stride : 0
            let motion = TicketMotion.page(distance: end - dragX, velocity: velocity, moves: moves)
            withAnimation(reduceMotion ? nil : motion, completionCriteria: .removed) {
                dragX = end
            } completion: {
                guard settling else { return }
                dragX = 0
                paging = false
                settling = false
                if moves { onPull(routes[target].id) }
                turningPage = false
            }
        }
        if prepare {
            // 화살표로 넘길 때도 옆 장을 먼저 화면 밖에 놓고 시작한다.
            DispatchQueue.main.async(execute: settle)
        } else {
            settle()
        }
    }

    /// 잰 값을 적는다. 한 포인트도 안 되는 차이는 화소에 맞추다 생긴 것이라 적지 않는다.
    /// (그런 차이까지 따라가면 잰 값이 배치를 바꾸고 배치가 다시 잰 값을 바꾸는 일이 되풀이될 수 있다.)
    private static func note(_ value: CGFloat, for id: String, in measured: inout [String: CGFloat]) {
        if let known = measured[id], abs(known - value) < 1 { return }
        measured[id] = value
    }

    private func height(of id: String?) -> CGFloat {
        id.flatMap { heights[$0] } ?? 190
    }
}
