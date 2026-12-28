import Foundation

/// 즐겨찾기에 둔 경로 하나와, 정해진 시각에 울릴 알림 설정.
struct FavoriteRoute: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var from: String
    var to: String
    /// 거쳐 갈 역. 없으면 가장 빠른 길로 간다.
    var via: String?
    var alarm = false
    var hour = 8
    var minute = 0
    /// 알림을 울릴 요일. 달력 기준 1(일요일)…7(토요일)
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]

    var preferredKind: String?
    /// 승차권에 붙인 이름. 비워서 저장하면 "경로 1"처럼 차례로 붙인다(`named`).
    var name: String?

    /// 화면에 적는 이름. 아직 이름이 없는 경로는 출발역과 도착역으로 대신한다.
    var label: String { name ?? title }

    /// 이름이 없는 경로에 "경로 1", "경로 2"…를 붙인 목록. 이미 쓰인 이름은 건너뛴다.
    /// 지운 경로의 번호를 다시 쓰더라도 남아 있는 이름과는 겹치지 않는다.
    static func named(_ routes: [FavoriteRoute]) -> [FavoriteRoute] {
        var result = routes
        for index in result.indices where result[index].name == nil {
            result[index].name = nextName(among: result)
        }
        return result
    }

    /// 이름 없이 저장하면 붙을 이름: 아직 쓰이지 않은 가장 작은 번호의 "경로 N".
    /// 경로의 수로 세지 않는다. "경로 1"의 이름을 바꿨으면 다음 경로가 다시 "경로 1"이 된다.
    /// 편집 화면의 안내도 이 값을 써서, 안내한 이름과 실제로 붙는 이름이 어긋나지 않게 한다.
    static func nextName(among routes: [FavoriteRoute]) -> String {
        let used = Set(routes.compactMap(\.name))
        var number = 1
        while used.contains("경로 \(number)") { number += 1 }
        return "경로 \(number)"
    }

    func preference(default fallback: RouteOption.Kind?) -> RouteOption.Kind? {
        preferredKind.flatMap(RouteOption.Kind.init(rawValue:)) ?? fallback
    }

    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]
    static let weekdayNames = [1: "일", 2: "월", 3: "화", 4: "수", 5: "목", 6: "금", 7: "토"]

    /// "강남 → 잠실"
    var title: String { "\(from) → \(to)" }

    var time: Date {
        Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? Date()
    }

    /// 같은 길인지. 환승역은 노선마다 이름이 달라도 같은 역으로 본다.
    func matches(from: String, to: String, via: String?) -> Bool {
        let key = SubwayLine.transferKey
        return key(self.from) == key(from) && key(self.to) == key(to) && self.via.map(key) == via.map(key)
    }

    /// 한 줄 요약: 거치는 역과 알림 시각. 둘 다 없으면 nil.
    var detail: String? {
        var parts: [String] = []
        if let via { parts.append("\(via) 경유") }
        if let alarmSummary { parts.append("\(alarmSummary) 알림") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var alarmSummary: String? {
        guard alarm, !weekdays.isEmpty else { return nil }
        let days: String
        if weekdays == [2, 3, 4, 5, 6] { days = "평일" }
        else if weekdays.count == 7 { days = "매일" }
        else { days = Self.weekdayOrder.filter(weekdays.contains).compactMap { Self.weekdayNames[$0] }.joined(separator: "·") }
        return "\(days) \(time.formatted(date: .omitted, time: .shortened))"
    }

    /// 오늘 `now`에서 이 경로의 알림 시각까지 몇 분 떨어져 있는지. 오늘 울리는 알림이 없으면 nil.
    func alarmDistance(from now: Date, calendar: Calendar = .current) -> Int? {
        guard alarm, weekdays.contains(calendar.component(.weekday, from: now)) else { return nil }
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        return abs((parts.hour ?? 0) * 60 + (parts.minute ?? 0) - (hour * 60 + minute))
    }

    /// `id`인 경로를 `index`번째 자리로 옮긴 목록. 그런 경로가 없으면 그대로 돌려준다.
    /// `index`는 옮긴 뒤의 자리이고, 범위를 벗어나면 맨 앞이나 맨 뒤로 맞춘다.
    static func moved(_ routes: [FavoriteRoute], id: String, to index: Int) -> [FavoriteRoute] {
        guard let from = routes.firstIndex(where: { $0.id == id }) else { return routes }
        var result = routes
        let route = result.remove(at: from)
        result.insert(route, at: min(max(index, 0), result.count))
        return result
    }

    /// 홈 맨 위의 승차권으로 올릴 경로.
    /// 지금 있는 역에서 떠나는 경로를 먼저 보고, 그 안에서는 오늘 알림 시각이 지금과 가장 가까운 경로를 고른다.
    /// 새로 기록하는 것 없이 이미 저장된 것만으로 "지금 탈 경로"을 짐작하려는 것이다. 비기면 목록의 순서를 따른다.
    static func featured(among routes: [FavoriteRoute], departure: String?, now: Date, calendar: Calendar = .current) -> FavoriteRoute? {
        let here = departure.map(SubwayLine.transferKey)
        return routes.enumerated().min { a, b in
            let key = { (item: (offset: Int, element: FavoriteRoute)) -> (Int, Int, Int) in
                (here != nil && SubwayLine.transferKey(item.element.from) == here ? 0 : 1,
                 item.element.alarmDistance(from: now, calendar: calendar) ?? .max, item.offset)
            }
            return key(a) < key(b)
        }?.element
    }

    /// 예전 버전이 저장해 둔 출근·퇴근 경로와 자주 가는 역을 경로로 옮긴다.
    /// 역만 저장돼 있던 것은 출발역을 알 때만 옮길 수 있다.
    static func migrated(commutes: Data?, stations: [String], departure: String?, known: Set<String>) -> [FavoriteRoute] {
        struct Old: Decodable {
            var from: String
            var to: String
            var via: String?
            var alarm: Bool?
            var hour: Int
            var minute: Int
            var weekdays: Set<Int>?
        }
        var routes = (commutes.flatMap { try? JSONDecoder().decode([Old].self, from: $0) } ?? []).map {
            FavoriteRoute(from: $0.from, to: $0.to, via: $0.via, alarm: $0.alarm ?? false, hour: $0.hour, minute: $0.minute,
                          weekdays: $0.weekdays ?? [2, 3, 4, 5, 6])
        }
        if let departure {
            for station in stations where !routes.contains(where: { $0.matches(from: departure, to: station, via: nil) })
                && SubwayLine.transferKey(station) != SubwayLine.transferKey(departure) {
                routes.append(FavoriteRoute(from: departure, to: station))
            }
        }
        return routes.filter { known.contains($0.from) && known.contains($0.to) && $0.via.map(known.contains) != false }
    }
}
