import Foundation

protocol TrainService {
    func trains(on line: SubwayLine) async throws -> [Train]
    /// 그 역으로 오는 그 노선 열차들의 도착 예정 시각
    func arrivals(at station: String, on line: SubwayLine) async throws -> Arrivals
}

extension TrainService {
    func arrivals(at station: String, on line: SubwayLine) async throws -> Arrivals { Arrivals(due: [:], unsupported: true) }
}

/// 한 역으로 오는 열차들의 도착 예정 시각. 서버가 남은 시간을 초로 알려 주는 노선에서만 채워진다.
struct Arrivals: Equatable {
    /// 열차 번호(`key`로 다듬은 것) → 역에 들어올 시각
    var due: [String: Date]
    /// 이 노선은 남은 시간 없이 "몇 번째 전역"만 알려 준다. 다시 물어도 얻을 것이 없다.
    var unsupported: Bool

    /// 위치 정보와 도착 정보가 열차 번호 앞의 0을 다르게 적는 경우가 있어 떼고 견준다.
    static func key(_ trainNo: String) -> String {
        let trimmed = trainNo.drop { $0 == "0" }
        return trimmed.isEmpty ? trainNo : String(trimmed)
    }
}

enum TrainServiceError: LocalizedError {
    case invalidKey
    case quotaExceeded
    case offline
    case timeout
    case network
    case server(String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .invalidKey: "인증키가 올바르지 않습니다. 설정의 개인 API 키를 확인해 주세요."
        case .quotaExceeded: "오늘 쓸 수 있는 실시간 조회 횟수(하루 \(SeoulTrainService.dailyQuota.formatted())회)를 모두 썼습니다."
        case .offline: "인터넷에 연결되어 있지 않습니다."
        case .timeout: "서버 응답이 늦어지고 있습니다. 곧 다시 시도합니다."
        case .network: "열차 정보를 받아오지 못했습니다. 곧 다시 시도합니다."
        case .server(let code): "서울시 서버가 오류를 돌려주었습니다. (\(code))"
        case .badResponse: "서버 응답을 해석하지 못했습니다."
        }
    }
}

/// 서울 열린데이터광장 실시간 열차 위치 API.
struct SeoulTrainService: TrainService {
    static let sampleKey = "sample"
    /// 인증키 하나로 하루에 부를 수 있는 횟수. 위치 조회와 도착 조회를 합쳐 센다.
    static let dailyQuota = 1_000

    let key: String

    private struct Response: Decodable {
        struct Status: Decodable {
            let code: String?
            let message: String?
        }
        struct Row: Decodable {
            let statnNm: String
            let trainNo: String
            let updnLine: String
            let trainSttus: String
            let statnTnm: String?
            let directAt: String?
            let lstcarAt: String?
            let recptnDt: String?
        }
        let errorMessage: Status?
        let realtimePositionList: [Row]?
        // 오류 응답은 최상위에 code와 message가 온다.
        let code: String?
        let message: String?
    }

    /// 오류 응답에서 코드와 설명만 읽을 때 쓴다.
    private struct Envelope: Decodable {
        struct Status: Decodable {
            let code: String?
            let message: String?
        }
        let errorMessage: Status?
        let code: String?
        let message: String?
    }

    /// 서버가 돌려준 코드와 설명으로 오류의 종류를 가린다.
    /// 하루 한도를 넘으면 ERROR-337이 온다. 코드가 달라져도 알아볼 수 있게 설명의 낱말도 함께 본다.
    static func failure(code: String?, message: String?) -> TrainServiceError {
        if code == "INFO-100" { return .invalidKey }
        let text = message ?? ""
        let overLimit = text.contains("트래픽") || (text.contains("초과") && (text.contains("호출") || text.contains("건수")))
        if code == "ERROR-337" || overLimit { return .quotaExceeded }
        return .server(String((code ?? "알 수 없음").prefix(20)))
    }

    /// 응답이 오류를 알리는 것이면 그 오류. 정상 응답이거나 "자료 없음"이면 nil.
    static func failure(in data: Data) -> TrainServiceError? {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              let code = envelope.errorMessage?.code ?? envelope.code, code != "INFO-000", code != "INFO-200" else { return nil }
        return failure(code: code, message: envelope.errorMessage?.message ?? envelope.message)
    }

    private struct ArrivalResponse: Decodable {
        struct Row: Decodable {
            let subwayId: String?
            let btrainNo: String?
            /// 도착까지 남은 초. 주지 않는 노선은 "0"
            let barvlDt: String?
            /// 99면 아직 몇 정거장 떨어져 운행 중
            let arvlCd: String?
            let recptnDt: String?
        }
        let realtimeArrivalList: [Row]?
    }

    /// 도착 정보에서 노선을 가리는 번호
    private static let subwayIDs: [String: String] = [
        "1호선": "1001", "2호선": "1002", "3호선": "1003", "4호선": "1004", "5호선": "1005",
        "6호선": "1006", "7호선": "1007", "8호선": "1008", "9호선": "1009",
        "GTX-A": "1032", "경의중앙선": "1063", "공항철도": "1065", "경춘선": "1067",
        "수인분당선": "1075", "신분당선": "1077", "경강선": "1081", "우이신설선": "1092",
        "서해선": "1093", "신림선": "1094",
    ]

    /// 인증키가 주소에 들어가므로 응답과 주소를 디스크에 남기지 않는 세션을 쓴다.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        return URLSession(configuration: config, delegate: SameHostOnly(), delegateQueue: nil)
    }()

    /// 인증키가 든 요청이 다른 서버로 넘어가지 않도록 리디렉션을 따라가지 않는다.
    private final class SameHostOnly: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    private static let host = "swopenapi.seoul.go.kr"
    private static let maxResponseBytes = 1_000_000

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    /// 인증키는 영문·숫자로만 이루어진다. 다른 글자가 섞이면 주소가 바뀔 수 있으므로 보내지 않는다.
    static func isWellFormed(key: String) -> Bool {
        !key.isEmpty && key.count <= 64 && key.unicodeScalars.allSatisfy {
            $0.isASCII && (CharacterSet.alphanumerics.contains($0))
        }
    }

    func trains(on line: SubwayLine) async throws -> [Train] {
        // sample 키는 0/5 범위만 허용된다.
        let data = try await fetch("realtimePosition", count: key == Self.sampleKey ? 5 : 200, name: line.name)
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else { throw TrainServiceError.badResponse }
        return try Self.trains(from: decoded, on: line)
    }

    func arrivals(at station: String, on line: SubwayLine) async throws -> Arrivals {
        // 시험용 키는 정해진 역만 답하므로 묻지 않는다.
        guard key != Self.sampleKey, Self.subwayIDs[line.name] != nil else { return Arrivals(due: [:], unsupported: true) }
        let data = try await fetch("realtimeStationArrival", count: 30, name: SubwayLine.normalize(station))
        // 도착 정보는 없어도 안내가 되므로 다른 오류는 빈 값으로 넘기지만, 한도 초과는 알려야 한다.
        if case .quotaExceeded = Self.failure(in: data) { throw TrainServiceError.quotaExceeded }
        return Self.arrivals(from: data, lineName: line.name, now: Date())
    }

    /// 도착 정보 응답에서 그 노선 열차의 도착 시각을 뽑는다. 응답이 비었거나 해석할 수 없으면 빈 값.
    static func arrivals(from data: Data, lineName: String, now: Date) -> Arrivals {
        guard let id = subwayIDs[lineName] else { return Arrivals(due: [:], unsupported: true) }
        let rows = ((try? JSONDecoder().decode(ArrivalResponse.self, from: data))?.realtimeArrivalList ?? []).filter { $0.subwayId == id }
        var due: [String: Date] = [:]
        for row in rows {
            guard let number = row.btrainNo, !number.isEmpty, let seconds = row.barvlDt.flatMap(Double.init), seconds > 0, seconds < 3600 else { continue }
            // 남은 시간은 서버가 받은 시각 기준이다. 서버 시계가 조금 어긋나 있기도 해서 지난 시간은 범위를 두고 뺀다.
            let age = row.recptnDt.flatMap(dateFormatter.date(from:)).map { min(max(now.timeIntervalSince($0), 0), 90) } ?? 0
            due[Arrivals.key(String(number.prefix(12)))] = now.addingTimeInterval(max(seconds - age, 0))
        }
        // 아직 몇 정거장 떨어진 열차가 있는데도 남은 시간이 하나도 없으면, 시간을 주지 않는 노선이다.
        return Arrivals(due: due, unsupported: due.isEmpty && rows.contains { $0.arvlCd == "99" })
    }

    private func fetch(_ service: String, count: Int, name: String) async throws -> Data {
        guard Self.isWellFormed(key: key) else { throw TrainServiceError.invalidKey }
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        guard let name = name.addingPercentEncoding(withAllowedCharacters: allowed),
              // 서울시 서버는 HTTPS를 받지 않는다. (Info.plist에 이 호스트만 예외로 둠)
              let url = URL(string: "http://\(Self.host)/api/subway/\(key)/json/\(service)/0/\(count)/\(name)"),
              url.host == Self.host else { throw TrainServiceError.badResponse }

        let data: Data, response: URLResponse
        do {
            (data, response) = try await Self.session.data(from: url)
        } catch let error as URLError {
            // 원래 오류 설명에는 인증키가 든 주소가 섞일 수 있어 그대로 내보내지 않는다.
            switch error.code {
            case .cancelled: throw CancellationError()
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: throw TrainServiceError.offline
            case .timedOut: throw TrainServiceError.timeout
            default: throw TrainServiceError.network
            }
        } catch {
            throw TrainServiceError.network
        }

        guard let http = response as? HTTPURLResponse, data.count <= Self.maxResponseBytes else { throw TrainServiceError.badResponse }
        if http.statusCode == 429 { throw TrainServiceError.quotaExceeded }
        return data
    }

    private static func trains(from decoded: Response, on line: SubwayLine) throws -> [Train] {
        let code = decoded.errorMessage?.code ?? decoded.code
        if code == "INFO-200" { return [] }   // 해당하는 데이터 없음 (운행 종료 등)
        guard let rows = decoded.realtimePositionList else {
            throw failure(code: code, message: decoded.errorMessage?.message ?? decoded.message)
        }

        return rows.compactMap { row in
            // 지선 등 내장 역 목록에 없는 역의 열차는 건너뛴다.
            guard let updn = Int(row.updnLine) else { return nil }
            let terminus = String((row.statnTnm ?? "").replacingOccurrences(of: "종착", with: "").prefix(20))
            let located = line.oneWay
                ? line.position(ofStationNamed: row.statnNm, terminus: terminus, outbound: updn == line.increasingCode)
                : line.index(ofStationNamed: row.statnNm)
            guard let index = located else { return nil }
            let status: Train.Status = switch row.trainSttus {
            case "1": .arrived
            case "2": .departed
            default: .approaching   // 0: 진입, 3: 전역 출발
            }
            // 방향은 행선지가 현재 역의 어느 쪽인지로 정하고, 알 수 없을 때만 상·하행 코드를 쓴다.
            var increasing = line.oneWay || updn == line.increasingCode
            if !line.isLoop, !line.oneWay, let t = line.index(ofStationNamed: terminus), t != index { increasing = t > index }
            return Train(
                id: String(row.trainNo.prefix(12)),
                stationIndex: index,
                status: status,
                increasing: increasing,
                terminus: terminus,
                // 급행 표시가 빠져 오는 급행이 있어, 시각표의 급행 번호도 함께 본다.
                isExpress: row.directAt == "1" || row.directAt == "7" || Express.isTimetabled(row.trainNo, line: line.name),
                isLimited: row.directAt == "7",
                isLast: row.lstcarAt == "1",
                receivedAt: row.recptnDt.flatMap(Self.dateFormatter.date(from:)))
        }
    }
}
