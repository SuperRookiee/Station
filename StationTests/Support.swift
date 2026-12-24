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

/// 테스트에서 쓰는 가짜 운행 데이터. 시각의 함수라서 상태를 들고 있지 않아도 열차가 꾸준히 움직인다.
struct MockTrainService: TrainService {
    /// 한 정거장을 지나는 데 걸리는 시간(초). 실제보다 훨씬 빠르다.
    var secondsPerStop: Double = 12

    func trains(on line: SubwayLine) async throws -> [Train] {
        let n = line.stations.count
        let span = Double(line.isLoop ? n : n - 1)
        let perDirection = max(n / 5, 2)
        let clock = Date().timeIntervalSince1970 / secondsPerStop
        var result: [Train] = []

        for increasing in line.oneWay ? [true] : [true, false] {
            for k in 0..<perDirection {
                let progress = (clock + Double(k) * span / Double(perDirection)).truncatingRemainder(dividingBy: span)
                var step = Int(progress)
                let fraction = progress - Double(step)
                var status: Train.Status = .arrived
                if fraction >= 0.6 {
                    step += 1
                    status = .approaching
                } else if fraction >= 0.35 {
                    status = .departed
                }
                let index = increasing ? step % n : ((n - (line.isLoop ? 0 : 1) - step) % n + n) % n
                var terminus = line.isLoop
                    ? line.label(increasing: increasing)
                    : line.stations[increasing ? n - 1 : 0]
                if let turn = line.turnIndex, index <= turn { terminus = "\(line.stations[turn])순환" }
                result.append(Train(
                    // 실제 열차 번호(숫자 4자리)와 겹치지 않게 앞에 글자를 붙인다. 겹치면 시각표의 급행으로 잘못 가려진다.
                    id: "가짜\(line.name.prefix(1))\(increasing ? 0 : 5)\(String(format: "%02d", k + 1))",
                    stationIndex: index,
                    status: status,
                    increasing: increasing,
                    terminus: terminus,
                    // 급행 정차역 자료가 있는 노선에서는 셋 중 한 대를 급행으로 만들어, 걸러내는 동작을 볼 수 있게 한다.
                    isExpress: k % 3 == 2 && Express.hasPatterns(line: line.name),
                    isLast: false,
                    receivedAt: Date()))
            }
        }
        return result
    }
}
