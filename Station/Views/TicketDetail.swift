import SwiftUI

/// 꺼낸 승차권 아래에 펼치는 상세: 어느 경로로 갈지 고르고, 타는 구간을 보고, 간편 알림을 켠다.
/// 승차권에는 버튼을 올리지 않으므로, 떠나기 전에 정할 것은 모두 여기에 모은다.
struct TicketDetail: View {
    let route: FavoriteRoute
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var model
    @State private var expanded = false
    /// 펼친 구간의 글이 드러났는지. 높이와 따로 움직인다.
    @State private var legsShown = false
    @State private var revealed = false

    var body: some View {
        @Bindable var model = model
        // 앞 장의 선택지가 잠깐 남지 않도록 저장해 둔 경로와 구간을 같은 시점에 읽는다.
        let options = RoutePlanner.options(from: route.from, to: route.to, via: route.via)
        let chosen = model.previewRoute(for: route)
        VStack(alignment: .leading, spacing: 4) {
            if options.count > 1 {
                RouteChoices(options: options, selected: chosen?.kind) { kind in
                    model.chooseFavoriteRoute(route, kind: kind)
                }
            }

            if let chosen, let first = chosen.legs.first {
                VStack(spacing: 0) {
                    Button {
                        // 줄의 높이는 움직임 없이 바꾼다. 높이를 움직이면 목록이 줄 전체를 다시 놓으면서 위의 승차권까지 흔들린다.
                        // 대신 펼친 구간의 글만 흐렸다가 드러낸다.
                        var still = Transaction(animation: nil)
                        still.disablesAnimations = true
                        withTransaction(still) {
                            expanded.toggle()
                            legsShown = false
                        }
                        if expanded { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { legsShown = true } }
                    } label: {
                        HStack(spacing: 8) {
                            LineBadge(line: first.line)
                            Text(first.line.label(increasing: first.increasing, from: first.board))
                                .font(Theme.font(.subheadline).weight(.semibold))
                            Spacer(minLength: 0)
                            Text("구간 상세").font(Theme.font(.footnote))
                            Image(systemName: "chevron.down")
                                .font(Theme.font(.footnote).weight(.semibold))
                                .rotationEffect(.degrees(expanded ? 180 : 0))
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: expanded)
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle(feedback: .selection))
                    .accessibilityValue(expanded ? "펼쳐짐" : "접힘")
                    if expanded {
                        ForEach(Array(chosen.legs.enumerated()), id: \.offset) { index, leg in
                            rule
                            HStack(spacing: 12) {
                                LineBadge(line: leg.line)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(leg.boardName) → \(leg.destName)" + (index < chosen.legs.count - 1 ? " 환승" : ""))
                                        .font(Theme.font(.subheadline).weight(.semibold))
                                    Text("\(leg.stops)개 역 · 약 \(max(1, Int((leg.arrivalSeconds(remaining: leg.stops) / 60).rounded())))분")
                                        .font(Theme.font(.footnote))
                                }
                                Spacer(minLength: 0)
                            }
                            .foregroundStyle(Theme.ink)
                            .padding(.vertical, 11)
                            .accessibilityElement(children: .combine)
                            .opacity(legsShown ? 1 : 0)
                        }
                    }
                }
                .padding(.horizontal, 16)
                rule
            } else {
                Text("이 경로는 찾지 못했습니다. 편집에서 역을 바꿔 보세요.")
                    .font(Theme.font(.subheadline))
                    .foregroundStyle(Theme.ink)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hairlineCard()
            }

            VStack(alignment: .leading, spacing: 8) {
                Toggle("간편 알림", isOn: $model.simpleNextTrip.animation(.snappy))
                    .font(Theme.font(.subheadline).weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .tint(Theme.tint)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                if model.simpleNextTrip {
                    Text("실시간 조회 없이 예상 시간에 알립니다. 탑승 후 ‘지금 출발’을 누르세요.")
                        .finePrint()
                        .padding(.horizontal, 4)
                        .transition(.opacity)
                }
            }
        }
        // 앞장이 내려가는 동안 상세가 비치지 않도록 자리는 먼저 잡고 글은 뒤늦게 드러낸다.
        .opacity(revealed || reduceMotion ? 1 : 0)
        .blur(radius: revealed || reduceMotion ? 0 : 4)
        .offset(y: revealed || reduceMotion ? 0 : 18)
        .allowsHitTesting(revealed || reduceMotion)
        .onChange(of: route.id) { expanded = false }
        .task {
            guard !revealed else { return }
            if !reduceMotion {
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.30)) { revealed = true }
        }
    }

    private var rule: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }
}

/// 경로 기준을 고르는 탭. 카드 상세와 안내 화면이 함께 쓴다.
/// 따로 떨어진 단추 두 개가 아니라 한 띠 안의 칸으로 두어, 둘 중 하나를 고르는 것임이 보이고 자리도 덜 차지한다.
struct RouteChoices: View {
    let options: [RouteOption]
    let selected: RouteOption.Kind?
    let choose: (RouteOption.Kind) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var space

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(options) { option in
                let active = option.kind == selected
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { choose(option.kind) }
                } label: {
                    VStack(spacing: 1) {
                        // 비교하는 것은 시간과 환승 횟수다. 경로의 종류는 그 아래에 작게 적는다.
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(option.minutes)분")
                                .font(Theme.font(.headline).weight(.bold))
                                .monospacedDigit()
                            Text(option.transferText).font(Theme.font(.footnote).weight(.medium))
                        }
                        Text(option.kind.shortTitle).font(Theme.font(.caption2))
                    }
                    .foregroundStyle(active ? Theme.onInk : Theme.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.ink)
                                .matchedGeometryEffect(id: "selected", in: space)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle(feedback: .selection))
                .accessibilityLabel("\(option.kind.title), 약 \(option.minutes)분, \(option.transferText)")
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.surfaceSoft, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    }
}
