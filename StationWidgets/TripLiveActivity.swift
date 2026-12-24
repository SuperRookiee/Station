import ActivityKit
import SwiftUI
import WidgetKit

struct TripLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.82))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let color = Color(lineHex: state.lineColor, lifted: true)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        LineChip(state: state)
                        Text(state.isTransfer ? "환승" : "하차")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if state.stage != .arrived {
                        ArrivalClock(state: state, isStale: context.isStale)
                            .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(state.target)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(state.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(context.isStale && state.stage != .arrived ? "예상 시각 기준 · 앱을 열면 실제 위치로 갱신됩니다" : state.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        ProgressView(value: state.progress)
                            .tint(color)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                LineChip(state: state)
            } compactTrailing: {
                StopsLabel(state: state)
                    .foregroundStyle(color)
            } minimal: {
                StopsLabel(state: state, short: true)
                    .foregroundStyle(color)
            }
            .keylineTint(color)
        }
    }
}

/// 잠금 화면과 알림 배너에 보이는 모양.
private struct LockScreenView: View {
    let context: ActivityViewContext<TripActivityAttributes>

    var body: some View {
        let state = context.state
        let color = Color(lineHex: state.lineColor, lifted: true)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle().fill(color.opacity(0.22))
                    StopsBadge(state: state)
                        .foregroundStyle(color)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text(state.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(state.detail)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if state.stage != .arrived {
                    ArrivalClock(state: state, isStale: context.isStale)
                        .foregroundStyle(.white)
                }
            }

            if state.stage != .arrived {
                ProgressView(value: state.progress)
                    .tint(color)
                HStack(spacing: 6) {
                    LineChip(state: state)
                    Text("\(context.attributes.origin) → \(context.attributes.destination)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(freshness(isStale: context.isStale, isLive: state.isLive))
                        .font(.caption2)
                        .foregroundStyle(context.isStale ? Color.orange : Color.white.opacity(0.55))
                        .lineLimit(1)
                }
            }
        }
        .padding(16)
    }

    private func freshness(isStale: Bool, isLive: Bool) -> String {
        if isStale { return "예상 시각 기준 · 앱을 열면 갱신" }
        return isLive ? "실시간" : "시연용 데이터"
    }
}

/// 도착 예상 시각과 남은 시간. 남은 시간은 갱신이 없어도 스스로 줄어든다.
private struct ArrivalClock: View {
    let state: TripActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(state.arrival, style: .time)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            if state.arrival > Date() {
                Text(timerInterval: Date()...state.arrival, countsDown: true)
                    .font(.caption2)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 56, alignment: .trailing)
                    .opacity(0.7)
            } else {
                Text("도착 예상")
                    .font(.caption2)
                    .opacity(0.7)
            }
        }
    }
}

private struct LineChip: View {
    let state: TripActivityAttributes.ContentState

    var body: some View {
        Text(state.lineBadge)
            .font(.caption2.bold())
            .foregroundStyle(.white)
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
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("정거장")
                    .font(.system(size: 9, weight: .semibold))
            }
        default:
            Image(systemName: icon(for: state))
                .font(.title3.bold())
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
                .font(.caption.bold())
                .monospacedDigit()
        default:
            Image(systemName: icon(for: state))
                .font(.caption.bold())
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
    }
}
