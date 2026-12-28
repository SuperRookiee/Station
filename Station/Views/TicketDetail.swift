import SwiftUI

/// 꺼낸 승차권 아래에 펼치는 상세: 어느 경로로 갈지 고르고, 타는 구간을 보고, 간편 알림을 켠다.
/// 승차권에는 버튼을 올리지 않으므로, 떠나기 전에 정할 것은 모두 여기에 모은다.
struct TicketDetail: View {
    let route: FavoriteRoute
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var model
    /// 이 승차권으로 고를 수 있는 경로들. 경로 찾기는 가볍지 않아서 승차권을 꺼낼 때 한 번만 한다.
    @State private var options: [RouteOption] = []

    var body: some View {
        @Bindable var model = model
        let chosen = model.previewRoute(for: route)
        VStack(alignment: .leading, spacing: 12) {
            // 고를 것이 하나뿐이어도 어떤 기준의 경로인지 보이게 그대로 적는다.
            if !options.isEmpty {
                section("경로") {
                    ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                        if index > 0 { rule }
                        Button {
                            // 경로 기준은 앱 전체의 설정이라, 여기서 고르면 다른 승차권에도 같은 기준이 쓰인다.
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) {
                                model.settings.routePreference = option.kind
                            }
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(option.kind.title)
                                        .font(Theme.font(.subheadline).weight(.semibold))
                                    Text("약 \(option.minutes)분 · \(option.transferText)")
                                        .font(Theme.font(.footnote))
                                }
                                Spacer(minLength: 8)
                                Image(systemName: option.kind == chosen?.kind ? "checkmark.circle.fill" : "circle")
                                    .font(Theme.font(.title3))
                                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                            }
                            .foregroundStyle(Theme.ink)
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableButtonStyle(feedback: .selection))
                        .accessibilityAddTraits(option.kind == chosen?.kind ? .isSelected : [])
                    }
                }
            }

            if let chosen {
                section("타는 구간") {
                    ForEach(Array(chosen.legs.enumerated()), id: \.offset) { index, leg in
                        if index > 0 { rule }
                        HStack(spacing: 12) {
                            LineBadge(line: leg.line)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(leg.boardName) → \(leg.destName)")
                                    .font(Theme.font(.subheadline).weight(.semibold))
                                Text("\(leg.stops)개 역 · 약 \(max(1, Int((leg.arrivalSeconds(remaining: leg.stops) / 60).rounded())))분"
                                     + (index < chosen.legs.count - 1 ? " · \(leg.destName)에서 환승" : ""))
                                    .font(Theme.font(.footnote))
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.vertical, 11)
                        .accessibilityElement(children: .combine)
                    }
                }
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
                    .hairlineCard()
                if model.simpleNextTrip {
                    Text("열차를 조회하지 않습니다. 탑승 후 ‘지금 출발’을 누르면 역간 운행 시간으로 알립니다.")
                        .finePrint()
                        .padding(.horizontal, 4)
                        .transition(.opacity)
                }
            }
        }
        .task(id: route.id) {
            options = RoutePlanner.options(from: route.from, to: route.to, via: route.via)
        }
    }

    private var rule: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }

    /// 작은 제목을 단 칸 하나
    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).eyebrow()
                .foregroundStyle(Theme.ink)
                .padding(.top, 14)
                .padding(.bottom, 2)
            rows()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hairlineCard()
    }
}
