import Foundation

protocol TrainService {
    func trains(on line: SubwayLine) async throws -> [Train]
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
        case .invalidKey: "인증키가 올바르지 않습니다. 설정에서 키를 확인해 주세요."
        case .quotaExceeded: "오늘 쓸 수 있는 실시간 조회 횟수를 모두 썼습니다."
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

    let key: String

    private struct Response: Decodable {
        struct Status: Decodable {
            let code: String?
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
        // 오류 응답은 최상위에 code가 온다.
        let code: String?
    }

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
        guard Self.isWellFormed(key: key) else { throw TrainServiceError.invalidKey }
        // sample 키는 0/5 범위만 허용된다.
        let count = key == Self.sampleKey ? 5 : 200
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        guard let name = line.name.addingPercentEncoding(withAllowedCharacters: allowed),
              // 서울시 서버는 HTTPS를 받지 않는다. (Info.plist에 이 호스트만 예외로 둠)
              let url = URL(string: "http://\(Self.host)/api/subway/\(key)/json/realtimePosition/0/\(count)/\(name)"),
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

        guard response is HTTPURLResponse, data.count <= Self.maxResponseBytes,
              let decoded = try? JSONDecoder().decode(Response.self, from: data) else { throw TrainServiceError.badResponse }

        let code = decoded.errorMessage?.code ?? decoded.code
        if code == "INFO-200" { return [] }   // 해당하는 데이터 없음 (운행 종료 등)
        guard let rows = decoded.realtimePositionList else {
            switch code {
            case "INFO-100": throw TrainServiceError.invalidKey
            case "ERROR-337": throw TrainServiceError.quotaExceeded
            default: throw TrainServiceError.server(String((code ?? "알 수 없음").prefix(20)))
            }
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
