import Foundation

/// 열차 한 대의 위치. 좌표가 아니라 "어느 역에 대해 어떤 상태인지"로 표현된다.
struct Train: Identifiable, Hashable {
    enum Status: Hashable {
        case approaching, arrived, departed

        var text: String {
            switch self {
            case .approaching: "접근 중"
            case .arrived: "도착"
            case .departed: "출발"
            }
        }
    }

    let id: String
    let stationIndex: Int
    let status: Status
    let increasing: Bool
    let terminus: String
    let isExpress: Bool
    /// 급행 가운데 특급인지 (정차역이 더 적다)
    var isLimited = false
    let isLast: Bool
    let receivedAt: Date?

    /// 역에 도착했다고 알려진 열차가 이 시간이 지나도록 그대로면 이미 떠난 것으로 본다.
    /// 수인분당선 같은 코레일 노선은 "출발"을 알려 주지 않아, 다음 역에 들어설 때까지 몇 분이고 "도착"으로 남는다.
    /// 소식이 서버에 들어와 앱에 닿기까지 30초쯤 걸리고 열차는 30초쯤 서 있으므로, 그 둘을 더한 값이다.
    static let platformSeconds: TimeInterval = 60

    /// 열차가 지금 상태(어느 역에 진입·도착·출발)가 된 때. 서버가 그 소식을 받은 시각이며, 없거나 믿기 어려우면 `now`다.
    func since(_ now: Date) -> Date {
        guard let receivedAt else { return now }
        let age = now.timeIntervalSince(receivedAt)
        return age >= 0 && age <= 600 ? receivedAt : now
    }

    /// "도착"이라고만 알려졌지만 시간이 지나 이미 역을 떠났을 열차인지.
    func hasLeftPlatform(at now: Date) -> Bool {
        status == .arrived && now.timeIntervalSince(since(now)) > Self.platformSeconds
    }
}

/// 승차역으로 오고 있는 열차와, 승차역까지 남은 정거장 수.
struct Candidate: Identifiable {
    let train: Train
    let stops: Int
    /// 급행이 타는 역·내리는 역에 서는지. 일반 열차는 항상 `.stops`
    var express: Express.Stop = .stops
    var id: String { train.id }
}
