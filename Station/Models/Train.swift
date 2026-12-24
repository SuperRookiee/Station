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
    let isLast: Bool
    let receivedAt: Date?
}

/// 승차역으로 오고 있는 열차와, 승차역까지 남은 정거장 수.
struct Candidate: Identifiable {
    let train: Train
    let stops: Int
    var id: String { train.id }
}
