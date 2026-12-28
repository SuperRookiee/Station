import ActivityKit
import SwiftUI
import WidgetKit

/// 잠금 화면과 다이내믹 아일랜드의 안내 현황. 앱에서 고른 테마를 따른다.
/// 잠금 화면은 앱의 도착 예상 칸과 같은 색 판이고, 다이내믹 아일랜드는 검은 바탕에 흰 글씨다.
/// 노선 색은 노선 배지에만 쓴다.
struct TripLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            LockScreenView(context: context)
                .widgetURL(URL(string: "station-trip://current"))
                .activityBackgroundTint(context.state.spec.blockArrival.color)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state.displayed(isStale: context.isStale)
            let spec = state.spec
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        LineChip(state: state)
                        Text(state.isTransfer ? "환승" : "하차")
                            .font(state.typeface.font(.caption2).weight(.medium))
                            .tracking(0.6)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if state.stage != .arrived {
                        ArrivalClock(state: state)
                            .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(state.target)
                        .font(state.typeface.font(.headline).weight(.semibold))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(state.title)
                            .font(state.typeface.font(.title3).weight(spec.displayWeight))
                            .tracking(-0.3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(state.detail)
                            .font(state.typeface.font(.caption))
                            .lineLimit(1)
                        ProgressBar(value: state.progress, fill: .white, track: .white.opacity(0.22))
                    }
                    .padding(.horizontal, 4)
                    // 아래 모서리가 둥글어서 막대 양끝이 잘리지 않게 띄운다.
                    .padding(.bottom, 8)
                }
            } compactLeading: {
                LineChip(state: state)
            } compactTrailing: {
                StopsLabel(state: state)
            } minimal: {
                StopsLabel(state: state, short: true)
            }
            .widgetURL(URL(string: "station-trip://current"))
            .keylineTint(Color(lineHex: state.lineColor, lifted: true))
        }
    }
}

/// 잠금 화면과 알림 배너에 보이는 모양.
private struct LockScreenView: View {
    let context: ActivityViewContext<TripActivityAttributes>
    /// 화면이 어둡게 켜져 있는 상태(항상 켜짐). 이때는 밝은 색 판 대신 검은 바탕에 흰 글씨로 바꾼다.
    @Environment(\.isLuminanceReduced) private var dimmed
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let state = context.state.displayed(isStale: context.isStale)
        let spec = state.spec
        let ink: Color = dimmed ? .white : spec.onBlock.color
        let paper: Color = dimmed ? .black : spec.blockArrival.color
        content(state: state, spec: spec, ink: ink, paper: paper)
            // 앱에서 화면 모드를 따로 정했다면 잠금 화면의 색 판도 그 모드를 따른다.
            .environment(\.colorScheme, state.appearance == "light" ? .light : state.appearance == "dark" ? .dark : scheme)
    }

    private func content(state: TripActivityAttributes.ContentState, spec: ThemeSpec, ink: Color, paper: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // 맨 위 줄: 어느 노선으로 어디서 어디까지, 그리고 지금 값이 실제 위치인지.
            HStack(spacing: 6) {
                AppMark(size: 22, border: spec.hairline.color)
                LineChip(state: state)
                Text("\(context.attributes.origin) → \(context.attributes.destination)")
                    .font(state.typeface.font(.caption2).weight(.medium))
                    .tracking(0.6)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if state.stage != .arrived {
                    let estimated = context.isStale || state.stage == .lost || state.stage == .estimated
                    HStack(spacing: 4) {
                        Circle()
                            .fill(estimated ? Color.clear : spec.success.color)
                            .overlay { if estimated { Circle().strokeBorder(ink, lineWidth: 1) } }
                            .frame(width: 6, height: 6)
                        Group {
                            if let checked = state.checkedAt, !estimated {
                                Text("\(checked.formatted(date: .omitted, time: .standard)) 확인")
                                    .monospacedDigit()
                            } else {
                                Text(estimated ? "예상 시각 기준" : "위치 확인 중")
                            }
                        }
                        .font(state.typeface.font(.caption2).weight(estimated ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    }
                    .layoutPriority(1)
                }
            }

            HStack(alignment: .center, spacing: 12) {
                StopsBadge(state: state)
                    .foregroundStyle(paper)
                    .frame(width: 50, height: 50)
                    .background(ink, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(state.title)
                        .font(state.typeface.font(.title3).weight(spec.displayWeight))
                        .tracking(-0.3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(state.detail)
                        .font(state.typeface.font(.caption))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                if state.stage != .arrived {
                    ArrivalClock(state: state)
                }
            }

            if state.stage != .arrived {
                ProgressBar(value: state.progress, fill: ink, track: ink.opacity(0.16))
            }
        }
        .foregroundStyle(ink)
        .padding(16)
        .frame(maxWidth: .infinity)
        // 시스템의 바탕 색조는 반투명 유리로 처리되어 배경화면에 따라 어두워진다.
        // 검은 글씨가 묻히지 않게 색 판을 직접 불투명하게 칠한다.
        .background(paper)
    }
}

/// 도착 예상 시각과 남은 시간. 남은 시간은 갱신이 없어도 스스로 줄어든다.
private struct ArrivalClock: View {
    let state: TripActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(state.arrival, style: .time)
                .font(state.typeface.font(.title3).weight(state.spec.displayWeight))
                .tracking(-0.3)
                .monospacedDigit()
            if state.arrival > Date() {
                Text(timerInterval: Date()...state.arrival, countsDown: true)
                    .font(state.typeface.font(.caption2).monospaced())
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 60, alignment: .trailing)
            } else {
                Text("도착 예상")
                    .font(state.typeface.font(.caption2))
            }
        }
    }
}

/// 지나온 만큼 채워지는 가는 막대
private struct ProgressBar: View {
    let value: Double
    let fill: Color
    let track: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill)
                    .frame(width: max(proxy.size.height, proxy.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

private struct LineChip: View {
    let state: TripActivityAttributes.ContentState

    var body: some View {
        Text(state.lineBadge)
            .font(state.typeface.font(.caption2).bold())
            .foregroundStyle(Color.onLine(state.lineColor))
            .lineLimit(1)
            .padding(.horizontal, state.lineBadge.count > 1 ? 6 : 0)
            .frame(minWidth: 22, minHeight: 22)
            .background(Color(lineHex: state.lineColor), in: Capsule())
    }
}

/// 큰 원 안에 넣는 표시: 탑승 중에는 남은 정거장 수, 그 밖에는 상황 아이콘.
private struct StopsBadge: View {
    let state: TripActivityAttributes.ContentState

    var body: some View {
        switch state.stage {
        case .riding:
            VStack(spacing: -2) {
                Text("\(state.stopsLeft)")
                    .font(state.typeface.font(size: 22, weight: .medium))
                    .monospacedDigit()
                Text("정거장")
                    .font(state.typeface.font(size: 9, weight: .medium))
            }
        default:
            Image(systemName: icon(for: state))
                .font(state.typeface.font(.title3).weight(.medium))
        }
    }
}

/// 다이내믹 아일랜드의 좁은 칸에 넣는 표시.
private struct StopsLabel: View {
    let state: TripActivityAttributes.ContentState
    var short = false

    var body: some View {
        switch state.stage {
        case .riding:
            Text(short ? "\(state.stopsLeft)" : "\(state.stopsLeft)정거장")
                .font(state.typeface.font(.caption).weight(.semibold))
                .monospacedDigit()
        default:
            Image(systemName: icon(for: state))
                .font(state.typeface.font(.caption).weight(.semibold))
        }
    }
}

private func icon(for state: TripActivityAttributes.ContentState) -> String {
    switch state.stage {
    case .choosing: "hand.tap.fill"
    case .waiting: "tram.fill"
    case .riding: "tram.fill"
    case .alighting: state.isTransfer ? "arrow.triangle.swap" : "figure.walk"
    case .arrived: "checkmark"
    case .lost: "questionmark"
    case .estimated: "timer"
    }
}
