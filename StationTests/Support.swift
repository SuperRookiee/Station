import XCTest
@testable import Station

/// 테스트에서 자주 쓰는 것들
enum Fixture {
    /// 이름이 같은 계통이 여럿이면(지선) 주어진 역들을 모두 지나는 계통을 고른다.
    static func line(_ name: String, through stations: String...) -> SubwayLine {
        SubwayLine.all.first { line in line.name == name && stations.allSatisfy { line.index(ofStationNamed: $0) != nil } }!
    }

    static func train(_ id: String, terminus: String, at index: Int = 0, increasing: Bool = true, express: Bool = true) -> Train {
        Train(id: id, stationIndex: index, status: .arrived, increasing: increasing, terminus: terminus, isExpress: express, isLast: false, receivedAt: nil)
    }

    /// "2027-03-03 08:00" 꼴의 서울 시각
    static func date(_ text: String) -> Date {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        return formatter.date(from: text)!
    }
}
