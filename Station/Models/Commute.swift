import Foundation

/// 출근·퇴근 경로와, 그 시각에 울릴 알림 설정.
struct Commute: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case work, home

        var title: String { self == .work ? "출근" : "퇴근" }
        var icon: String { self == .work ? "briefcase.fill" : "house.fill" }
    }

    var kind: Kind
    var from: String
    var to: String
    /// 거쳐 갈 역. 없으면 가장 빠른 길로 간다.
    var via: String?
    var alarm = false
    var hour: Int
    var minute: Int
    /// 알림을 울릴 요일. 달력 기준 1(일요일)…7(토요일)
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]

    var id: String { kind.rawValue }

    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]
    static let weekdayNames = [1: "일", 2: "월", 3: "화", 4: "수", 5: "목", 6: "금", 7: "토"]

    var time: Date {
        Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? Date()
    }

    var alarmSummary: String? {
        guard alarm, !weekdays.isEmpty else { return nil }
        let days: String
        if weekdays == [2, 3, 4, 5, 6] { days = "평일" }
        else if weekdays.count == 7 { days = "매일" }
        else { days = Self.weekdayOrder.filter(weekdays.contains).compactMap { Self.weekdayNames[$0] }.joined(separator: "·") }
        return "\(days) \(time.formatted(date: .omitted, time: .shortened))"
    }
}
