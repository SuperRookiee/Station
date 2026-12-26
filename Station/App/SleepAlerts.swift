import Foundation

/// 열차 위치가 갱신돼도 이미 지난 수면 알림을 다시 예약하지 않도록 시각을 기억한다.
final class SleepAlerts {
    static let lastWarning = 20
    private enum Warning: String, CaseIterable {
        case threeStops = "wake-three"
        case oneStop = "wake-one"
        case early = "wake-45"
        case last = "wake-20"

        func lead(leg: Leg, train: Train?, remaining: Int, normalWarning: Int) -> TimeInterval? {
            switch self {
            case .early: return 45
            case .last: return Double(SleepAlerts.lastWarning)
            case .threeStops, .oneStop:
                let stops = self == .threeStops ? 3 : 1
                guard stops != normalWarning, stops < remaining else { return nil }
                return leg.arrivalSeconds(remaining: stops, train: train)
            }
        }
    }

    private let notifier: TripNotifying
    private var scheduled: [Warning: Date] = [:]

    init(notifier: TripNotifying) {
        self.notifier = notifier
    }

    func cancel() {
        scheduled.removeAll()
        // 앱이 재시작되면 메모리에 없는 예약도 시스템에 남아 있을 수 있다.
        for warning in Warning.allCases { notifier.cancel(id: warning.rawValue) }
    }

    func update(leg: Leg, train: Train?, remaining: Int, normalWarning: Int, isLastLeg: Bool, end: Date, now: Date) {
        for warning in Warning.allCases {
            if let old = scheduled[warning], old <= now { continue }
            guard let lead = warning.lead(leg: leg, train: train, remaining: remaining, normalWarning: normalWarning),
                  end.timeIntervalSince(now) > lead else {
                scheduled[warning] = now
                notifier.cancel(id: warning.rawValue)
                continue
            }
            let due = end.addingTimeInterval(-lead)
            if let old = scheduled[warning], abs(old.timeIntervalSince(due)) < 1 { continue }
            scheduled[warning] = due
            notifier.send(id: warning.rawValue, title: "수면 모드 · \(leg.destName)역 \(isLastLeg ? "하차" : "환승") 준비",
                          body: "예상 시각 기준입니다. 깨어 있다면 앱에서 추가 알림을 끄세요.", after: due.timeIntervalSince(now))
        }
    }
}
