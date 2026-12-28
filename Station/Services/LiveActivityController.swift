import ActivityKit
import Foundation

/// 안내 상황을 잠금 화면과 다이내믹 아일랜드에 띄운다.
/// 앱이 깨어 있는 동안(`Speaker.staysAwake`)에는 화면을 잠가도 실제 위치로 갱신한다. 앱이 잠들면 마지막 예상 시각을 기준으로
/// 남은 시간만 줄어들고, 그 사실이 화면에 표시되도록 내용마다 유효 시한을 붙인다.
@MainActor
final class LiveActivityController {
    private var activity: Activity<TripActivityAttributes>?
    private var lastState: TripActivityAttributes.ContentState?

    /// 앱이 꺼지면서 남은 현황을 치운다. (안내 상태는 다시 켤 때 복원하지 않는다)
    func endLeftovers() {
        for old in Activity<TripActivityAttributes>.activities where old.id != activity?.id {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func sync(_ tracker: TripTracker, enabled: Bool) {
        guard enabled, !tracker.simple || tracker.boarded, ActivityAuthorizationInfo().areActivitiesEnabled else {
            end()
            return
        }
        let state = tracker.activityState
        // 예상 시각은 매번 조금씩 달라지므로, 보이는 내용이 같으면 다시 보내지 않는다.
        if let last = lastState, activity != nil, last.sameDisplay(as: state) { return }
        lastState = state

        // 다음 갱신이 오지 않으면(앱이 잠듦) 이 시각부터 "예상 시각 기준"으로 표시된다.
        let staleDate = tracker.phase == .arrived || tracker.simple ? nil : Date().addingTimeInterval(75)
        let content = ActivityContent(state: state, staleDate: staleDate)

        if let activity {
            Task { await activity.update(content) }
        } else {
            let attributes = TripActivityAttributes(origin: tracker.originName, destination: tracker.destName)
            activity = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        lastState = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}

private extension TripActivityAttributes.ContentState {
    func sameDisplay(as other: Self) -> Bool {
        var a = self, b = other
        // 1분 안쪽의 예상 시각 차이는 같은 것으로 본다.
        if abs(a.arrival.timeIntervalSince(b.arrival)) < 60 { b.arrival = a.arrival }
        a.progress = 0
        b.progress = 0
        return a == b && abs(progress - other.progress) < 0.01
    }
}

extension TripTracker {
    var activityState: TripActivityAttributes.ContentState {
        let stage: TripActivityAttributes.ContentState.Stage = switch phase {
        case .choosing: .choosing
        case .waiting: .waiting
        case .riding(0): .alighting
        case .riding: .riding
        case .arrived: .arrived
        case .lost: .lost
        }
        // 잠금 화면은 한 줄이 짧아서, 앱 화면보다 줄인 문구를 쓴다.
        let detail: String = switch phase {
        case .arrived: "안내를 마쳤습니다."
        case .lost: "앱에서 다른 열차를 골라 주세요."
        case .riding(0): subheadline
        default: isLastLeg ? "\(destName)까지 \(stopsToFinal)정거장" : "\(leg.destName) 환승 · \(destName)까지 \(stopsToFinal)정거장"
        }
        return .init(
            stage: simple && phase != .arrived ? .estimated : recovering ? .lost : stage,
            title: headline,
            detail: recovering || simple && phase != .arrived ? "열차 안에서 역 이름을 확인하세요" : detail,
            stopsLeft: stopsToLegEnd,
            target: leg.destName,
            isTransfer: !isLastLeg,
            lineBadge: leg.line.badge,
            lineColor: leg.line.hex,
            arrival: Date().addingTimeInterval(simple || recovering ? secondsToLegEnd : secondsToFinal),
            progress: progress,
            theme: Theme.style.rawValue,
            appearance: ThemeStore.shared.appearance,
            font: Theme.typeface.rawValue)
    }
}
