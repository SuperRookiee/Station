import UserNotifications

/// 안내 중 알림을 보내고 취소하는 창구. 테스트에서는 기록만 하는 것으로 바꿔 끼운다.
protocol TripNotifying: AnyObject {
    /// `after`가 nil이면 즉시 보낸다. 같은 `id`로 다시 보내면 이전 예약을 대체한다.
    func send(id: String, title: String, body: String, after: TimeInterval?)
    func cancel(id: String)
}

extension TripNotifying {
    /// 지금 바로 보내는 알림
    func send(title: String, body: String) {
        send(id: UUID().uuidString, title: title, body: body, after: nil)
    }
}

/// 로컬 알림 전송. 앱이 화면에 떠 있을 때도 배너가 보이도록 delegate를 겸한다.
final class Notifier: NSObject, UNUserNotificationCenterDelegate, TripNotifying {
    private let center = UNUserNotificationCenter.current()
    /// 앱이 화면에 떠 있을 때 알림이 오면 불린다. 정해 두면 시스템 배너 대신 앱이 직접 배너를 그린다.
    /// (시스템 배너는 앱의 화면 모드가 아니라 기기 설정을 따르기 때문)
    @MainActor var onForeground: ((_ title: String, _ body: String) -> Void)?
    /// 사용자가 알림을 눌러 앱을 열면, 그 알림에 실어 둔 값과 함께 불린다.
    @MainActor var onOpen: ((_ info: [String: String]) -> Void)?

    override init() {
        super.init()
        center.delegate = self
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// 사용자가 알림을 꺼 두었는지. 아직 묻지 않은 상태는 꺼진 것으로 보지 않는다.
    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// `after`가 nil이면 즉시 보낸다. 같은 `id`로 다시 보내면 이전 예약을 대체한다.
    func send(id: String = UUID().uuidString, title: String, body: String, after: TimeInterval? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = after.map { UNTimeIntervalNotificationTrigger(timeInterval: max($0, 1), repeats: false) }
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// 매주 정해진 요일·시각에 울리는 알림을 건다.
    func scheduleWeekly(id: String, title: String, body: String, weekday: Int, hour: Int, minute: Int, info: [String: String]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = info
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute, weekday: weekday), repeats: true)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// 식별자가 `prefix`로 시작하는 예약 알림을 모두 지운다.
    func cancelAll(prefix: String) async {
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func cancel(id: String) {
        center.removePendingNotificationRequests(withIdentifiers: [id])
    }

    /// 메인 스레드에서 돌게 한다. 그러지 않으면 시스템에 처리가 끝났다고 알리는 일이 다른 스레드에서 일어나,
    /// UIKit이 그 자리에서 화면 스냅샷을 고치려다 앱을 죽인다(알림을 눌러 앱을 열 때 꺼지던 원인).
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let raw = response.notification.request.content.userInfo
        var info: [String: String] = [:]
        for (key, value) in raw {
            if let key = key as? String, let value = value as? String { info[key] = value }
        }
        onOpen?(info)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let content = notification.request.content
        let handled = await MainActor.run { () -> Bool in
            guard let onForeground else { return false }
            onForeground(content.title, content.body)
            return true
        }
        // 소리와 알림 센터 기록은 그대로 두고, 배너만 앱이 그린다.
        return handled ? [.sound, .list] : [.banner, .sound, .list]
    }
}
