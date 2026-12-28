import ActivityKit
import Foundation
import OSLog
import UIKit

/// 안내 상황을 잠금 화면과 다이내믹 아일랜드에 띄운다.
/// 앱이 깨어 있는 동안(`Speaker.staysAwake`)에는 화면을 잠가도 실제 위치로 갱신한다. 앱이 잠들면 마지막 예상 시각을 기준으로
/// 남은 시간만 줄어들고, 그 사실이 화면에 표시되도록 내용마다 유효 시한을 붙인다.
@MainActor
final class LiveActivityController {
    private let log = Logger(subsystem: "io.github.superrookiee.Station", category: "LiveActivity")
    private var activity: Activity<TripActivityAttributes>?
    private var updating = false
    private var pending: (content: Content, force: Bool)?

    /// 앱을 다시 열 때 복원한 안내와 이전 현황이 겹치지 않게 한다.
    /// 복원한 안내의 현황은 지우지 않고 이어 쓴다. 앱이 뒤에서 다시 시작됐다면 새로 띄울 수 없기 때문이다.
    func endLeftovers(keeping tracker: TripTracker? = nil) {
        if let tracker { adopt(tracker) }
        for old in Activity<TripActivityAttributes>.activities where old.id != activity?.id {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// 앱이 다시 시작되면 이전 실행에서 띄운 현황과의 연결이 끊긴다. 같은 경로의 현황이 떠 있으면 그것을 이어 쓴다.
    /// 현황은 앱이 화면에 있을 때만 새로 띄울 수 있어서, 잇지 않으면 잠긴 동안 갱신할 길이 없다.
    private func adopt(_ tracker: TripTracker) {
        guard activity == nil else { return }
        activity = Activity<TripActivityAttributes>.activities.first {
            $0.activityState != .ended && $0.activityState != .dismissed
                && $0.attributes.origin == tracker.originName && $0.attributes.destination == tracker.destName
        }
    }

    func sync(_ tracker: TripTracker, enabled: Bool, force: Bool = false) {
        guard enabled, !tracker.simple || tracker.boarded, ActivityAuthorizationInfo().areActivitiesEnabled else {
            end()
            return
        }
        adopt(tracker)
        guard let activity, activity.activityState != .ended else {
            _ = restart(tracker)
            return
        }
        // 열차 선택과 위치 조회가 겹쳐도 이전 역이 새 역을 덮지 않게 한 번에 하나씩 보낸다.
        let content = tracker.activityContent
        guard updating || force || Self.needsUpdate(from: activity.content, to: content) else { return }
        pending = (content, force || pending?.force == true)
        guard !updating else { return }
        updating = true
        // 잠기는 순간 앱이 중단돼도 마지막 위치를 전달할 시간은 확보한다.
        let app = UIApplication.shared
        var taskID = UIBackgroundTaskIdentifier.invalid
        func finish() {
            guard taskID != .invalid else { return }
            app.endBackgroundTask(taskID)
            taskID = .invalid
        }
        taskID = app.beginBackgroundTask(withName: "안내 현황 갱신") { finish() }
        Task {
            defer { finish() }
            while self.activity?.id == activity.id, let next = pending {
                pending = nil
                if next.force || Self.needsUpdate(from: activity.content, to: next.content) {
                    await activity.update(next.content)
                    log.info("잠금 화면 갱신 요청 완료")
                }
            }
            if self.activity?.id == activity.id { updating = false }
        }
    }

    typealias Content = ActivityContent<TripActivityAttributes.ContentState>

    static func needsUpdate(from current: Content, to next: Content) -> Bool {
        // 요청이 반영되지 않았으면 다음 조회 때 같은 역이라도 다시 보낸다.
        guard current.state.sameDisplay(as: next.state) else { return true }
        guard let old = current.staleDate, let new = next.staleDate else {
            return current.staleDate != next.staleDate
        }
        // 같은 역에서 오래 기다려도 실제로 위치를 확인했다면 만료 전에 연장한다.
        return new < old || new.timeIntervalSince(old) >= renewAfter
    }

    /// 마지막으로 확인한 내용을 잠금 화면이 믿고 보여 주는 시간(초). 이 안에 다시 보내지 못하면 화면이 지연으로 바뀐다.
    /// 앱이 뒤에 있을 때 자주 보내면 시스템이 갱신을 버리기 시작해 정작 역이 바뀐 것까지 반영되지 않는다.
    /// 그래서 시한을 넉넉히 두고, 내용이 그대로면 `renewAfter`마다 한 번만 시한을 늘린다.
    static let validFor: TimeInterval = 180
    static let renewAfter: TimeInterval = 90

    /// 새 현황을 띄우지 못해도 기존 안내와 잠금 화면은 유지한다.
    func restart(_ tracker: TripTracker) -> Bool {
        let attributes = TripActivityAttributes(origin: tracker.originName, destination: tracker.destName)
        guard let replacement = try? Activity.request(attributes: attributes, content: tracker.activityContent, pushType: nil) else {
            return false
        }
        end()
        activity = replacement
        return true
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        pending = nil
        updating = false
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}

private extension TripActivityAttributes.ContentState {
    func sameDisplay(as other: Self) -> Bool {
        var a = self, b = other
        // 확인 시각은 조회할 때마다 바뀐다. 이것만 달라졌을 때는 보내지 않고, 시한을 늘릴 때 함께 실어 보낸다.
        b.checkedAt = a.checkedAt
        // 1분 안쪽의 예상 시각 차이는 같은 것으로 본다.
        if abs(a.arrival.timeIntervalSince(b.arrival)) < 60 { b.arrival = a.arrival }
        a.progress = 0
        b.progress = 0
        return a == b && abs(progress - other.progress) < 0.01
    }
}

extension TripTracker {
    var activityContent: LiveActivityController.Content {
        ActivityContent(state: activityState, staleDate: activityExpiration)
    }

    var activityExpiration: Date? {
        guard phase != .arrived, !simple else { return nil }
        if recovering, let lastFailure { return lastFailure.addingTimeInterval(LiveActivityController.validFor) }
        let limit = (lastUpdated ?? .distantPast).addingTimeInterval(LiveActivityController.validFor)
        // 복구 중에는 지난 열차 위치를 표시하지 않으므로 최근 조회 결과의 유효 시한만 적용한다.
        guard !recovering, let received = train?.receivedAt else { return limit }
        return min(limit, received.addingTimeInterval(delayLimit))
    }

    private var activityTitle: String {
        guard recovering else { return headline }
        if quotaExceeded { return "오늘 조회 한도 초과" }
        if errorMessage != nil { return "위치 조회 실패" }
        if lastUpdated != nil { return "열차를 찾는 중" }
        return headline
    }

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
            title: activityTitle,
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
            font: Theme.typeface.rawValue,
            checkedAt: simple || recovering || errorMessage != nil ? nil : lastUpdated).displayed(isStale: false, serverLate: !recovering && positionDelayed)
    }
}
