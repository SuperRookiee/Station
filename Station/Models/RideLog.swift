import Foundation

/// 안내를 끝까지 마친 탑승을 더해 둔 기록. 내 승차권 화면 맨 위의 승차권에 적는다.
/// 어느 역을 다녔는지는 남기지 않고 합계만 둔다. 재미로 보는 숫자에 이동 경로까지 쌓아 둘 까닭이 없다.
struct RideLog: Codable, Equatable {
    /// 도착까지 안내를 마친 횟수
    var trips = 0
    /// 지나온 역 수. 탄 역은 세지 않고 내린 역은 센다.
    var stations = 0
    var transfers = 0
    /// 열차를 탄 시간. 실제로 걸린 시간이 아니라 경로의 운행 시간을 더한 어림값이다.
    var seconds = 0.0
    /// 처음 기록한 날
    var since: Date?

    /// 2호선 순환선 한 바퀴의 역 수. 지나온 역을 실감 나는 크기로 바꿔 말하는 데 쓴다.
    static let loopStations = 43

    /// 구간마다 지난 역 수(`stops`)와 운행 시간으로 탑승 하나를 더한다.
    mutating func add(stops: [Int], seconds: Double, now: Date) {
        guard !stops.isEmpty else { return }
        trips += 1
        stations += stops.reduce(0, +)
        transfers += stops.count - 1
        self.seconds += seconds
        if since == nil { since = now }
    }

    mutating func add(legs: [Leg], now: Date) {
        add(stops: legs.map(\.stops), seconds: RoutePlanner.seconds(for: legs), now: now)
    }

    /// 탄 시간을 "3시간 20분"처럼 적는다.
    var durationText: String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return "\(minutes)분" }
        return minutes % 60 == 0 ? "\(minutes / 60)시간" : "\(minutes / 60)시간 \(minutes % 60)분"
    }

    /// 지나온 역을 2호선 순환선에 견준 한마디
    var remark: String {
        if trips == 0 { return "첫 도착을 기다리는 중" }
        let loop = Self.loopStations
        if stations < loop { return "2호선 한 바퀴까지 \(loop - stations)역" }
        return "2호선을 \(stations / loop)바퀴 돈 셈"
    }
}
