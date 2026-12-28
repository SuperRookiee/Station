import SwiftUI

/// 한 노선의 운행 계통 하나와 그 역 순서. 역 배열의 인덱스가 곧 노선 위의 위치다.
/// 지선이 있는 노선(1호선 인천·신창 등)은 계통마다 하나씩, 같은 `name`으로 만든다.
struct SubwayLine: Identifiable {
    let id: String
    /// 서울시 API가 쓰는 노선 이름 (예: "2호선")
    let name: String
    /// 글자·선에 쓰는 색. 다크 모드에서는 어두운 노선 색을 밝게 올린다.
    let color: Color
    /// 흰 글자를 올리는 배지 바탕색. 모드와 상관없이 원래 노선 색이다.
    let badgeColor: Color
    /// 노선 색 바탕 위에 올릴 글씨·아이콘 색. 밝은 노선 색에서는 검정, 나머지는 흰색.
    var onBadge: Color { Color.onLine(hex) }
    /// 원래 노선 색 값 (0xRRGGBB). 잠금 화면 현황으로 넘길 때 쓴다.
    let hex: UInt32
    /// 노선 배지에 넣는 짧은 이름
    let badge: String
    let stations: [String]
    let isLoop: Bool
    /// 첫 역에서 끝 역 쪽으로만 달리는 계통. 6호선 응암순환처럼 한 방향으로만 도는 구간을 지나는 운행을
    /// 한 줄로 편 것이라, 같은 역이 두 번(들어갈 때와 나올 때) 나올 수 있다.
    let oneWay: Bool
    /// 한 방향 계통에서 순환 구간으로 들어가기 직전 역의 위치 (응암). 여기까지는 "○○순환"행으로 달린다.
    let turnIndex: Int?
    /// 인덱스가 증가하는 방향으로 달리는 열차의 API `updnLine` 값. 행선지로 방향을 알 수 없을 때만 쓴다.
    let increasingCode: Int
    /// 정거장 사이 평균 소요 시간(초). 구간별 자료가 없는 곳에 쓰는 어림값이다.
    let secondsPerStop: Double
    /// i번째 역에서 다음 역까지 걸리는 시간(초). 순환선은 마지막 칸이 끝 역에서 첫 역까지다.
    /// 자료가 있는 구간은 운행 시간에 정차 시간을 더한 값이고, 없는 구간은 `secondsPerStop`이다.
    private let segmentSeconds: [Double]
    /// 구간별 자료에 더하는 역 정차 시간(초). 자료에는 달리는 시간만 들어 있다.
    static let dwellSeconds = 30.0
    /// 이 노선으로 갈아타거나 이 노선에서 갈아탈 때 더 드는 시간(초). 승강장이 깊고 배차가 긴 노선에 둔다.
    let extraTransferSeconds: Int
    private let indexByName: [String: Int]
    private let positionsByName: [String: [Int]]

    init(id: String, name: String, color: Color, hex: UInt32, badgeColor: Color, badge: String, isLoop: Bool, oneWay: Bool = false,
         increasingCode: Int, secondsPerStop: Double, extraTransferSeconds: Int = 0, stations: [String]) {
        self.extraTransferSeconds = extraTransferSeconds
        self.id = id
        self.name = name
        self.color = color
        self.badgeColor = badgeColor
        self.hex = hex
        self.badge = badge
        self.isLoop = isLoop
        self.increasingCode = increasingCode
        self.secondsPerStop = secondsPerStop
        self.stations = stations
        var map: [String: Int] = [:]
        var positions: [String: [Int]] = [:]
        for (i, s) in stations.enumerated() {
            map[Self.normalize(s)] = i
            positions[Self.normalize(s), default: []].append(i)
        }
        indexByName = map
        positionsByName = positions
        self.oneWay = oneWay
        segmentSeconds = stations.indices.map { i in
            let a = stations[i], b = stations[(i + 1) % stations.count]
            let run = SegmentTimeData.seconds["\(name)|\(a)|\(b)"] ?? SegmentTimeData.seconds["\(name)|\(b)|\(a)"]
            return run.map { Double($0) + Self.dwellSeconds } ?? secondsPerStop
        }
        // 두 번 나오는 역 바로 뒤에 한 번만 나오는 역이 오는 첫 자리가 순환 구간의 입구다.
        turnIndex = oneWay ? stations.indices.dropLast().first { i in
            positions[Self.normalize(stations[i])]?.count == 2 && positions[Self.normalize(stations[i + 1])]?.count == 1
        } : nil
    }

    /// API와 내장 데이터의 역 이름 표기 차이
    private static let aliases: [String: String] = [
        "서울역": "서울",
        "당고개": "불암산",
        // 행선지로만 오는 표기
        "성수지선": "성수",
        "신정지선": "까치산",
        "응암순환": "응암",
    ]

    /// 노선마다 이름이 다른 환승역을 하나로 묶는다.
    private static let transferAliases: [String: String] = [
        "이수": "총신대입구",
    ]

    /// 같은 노선 안에서 역을 찾을 때 쓰는 이름. ("총신대입구(이수)" → "총신대입구")
    static func normalize(_ raw: String) -> String {
        var s = raw
        if let p = s.firstIndex(of: "(") { s = String(s[..<p]) }
        // API는 "4·19민주묘지"처럼 가운뎃점을 쓰기도 한다.
        s = s.replacingOccurrences(of: "·", with: ".").trimmingCharacters(in: .whitespaces)
        return aliases[s] ?? s
    }

    /// 노선 사이 환승을 찾을 때 쓰는 이름.
    static func transferKey(_ raw: String) -> String {
        // 괄호로 노선을 밝힌 이름은 다른 노선의 동명이역과 다른 역이다. ("신촌(경의중앙)" ≠ 2호선 "신촌")
        if raw.contains("(") { return raw }
        let s = normalize(raw)
        return transferAliases[s] ?? s
    }

    func index(ofStationNamed name: String) -> Int? { indexByName[Self.normalize(name)] }

    /// 그 이름의 역이 놓인 모든 위치. 한 방향 계통에서만 둘일 수 있다.
    func positions(ofStationNamed name: String) -> [Int] { positionsByName[Self.normalize(name)] ?? [] }

    /// 한 방향 계통에서 열차가 지금 어느 위치인지. 같은 역이 두 번 나오면 행선지가 더 가까운 쪽으로 본다.
    /// 행선지로 가릴 수 없으면 상·하행 코드(`outbound`: 끝 역 쪽으로 가는 열차)를 따른다.
    func position(ofStationNamed name: String, terminus: String, outbound: Bool) -> Int? {
        let here = positions(ofStationNamed: name)
        guard here.count > 1 else { return here.first }
        let ends = positions(ofStationNamed: terminus)
        let gaps = here.map { h in ends.filter { $0 >= h }.map { $0 - h }.min() }
        if let a = gaps[0], let b = gaps[1], a != b { return a < b ? here[0] : here[1] }
        if gaps[0] != nil, gaps[1] == nil { return here[0] }
        if gaps[0] == nil, gaps[1] != nil { return here[1] }
        return outbound ? here[1] : here[0]
    }

    /// `board`는 타는 역의 위치. 한 방향 계통은 어디서 타느냐에 따라 열차의 행선지 표기가 다르다.
    func label(increasing: Bool, from board: Int? = nil) -> String {
        if isLoop { return increasing ? "내선순환" : "외선순환" }
        if let turnIndex, let board, board <= turnIndex { return "\(stations[turnIndex])순환 방면" }
        return "\(stations[increasing ? stations.count - 1 : 0]) 방면"
    }

    /// `from`에서 `to`까지 해당 방향으로 몇 정거장인지. 그 방향으로 갈 수 없으면 nil.
    func distance(from a: Int, to b: Int, increasing: Bool) -> Int? {
        let n = stations.count
        if oneWay && !increasing { return nil }
        if isLoop { return increasing ? (b - a + n) % n : (a - b + n) % n }
        let d = increasing ? b - a : a - b
        return d >= 0 ? d : nil
    }

    /// 이웃한 두 역 사이를 가는 데 걸리는 시간(초).
    /// `pattern`(급행 계통 이름)을 주면, 그 계통의 급행 시각 자료가 있는 구간은 그 값을 쓴다.
    func seconds(between a: Int, and b: Int, pattern: String? = nil) -> Double {
        let low = min(a, b), high = max(a, b)
        // 순환선에서 끝 역과 첫 역은 이웃이다.
        let i = isLoop && low == 0 && high == stations.count - 1 ? high : low
        if let pattern {
            let from = stations[i], to = stations[(i + 1) % stations.count]
            let express = SegmentTimeData.express["\(name)|\(pattern)|\(from)|\(to)"] ?? SegmentTimeData.express["\(name)|\(pattern)|\(to)|\(from)"]
            if let express { return Double(express) }
        }
        return segmentSeconds[i]
    }

    /// 열차의 위치 소식이 이보다 묵으면 갱신이 늦는 것으로 본다(초).
    /// 열차는 역에 닿을 때만 소식을 보내고 코레일 노선은 출발도 알리지 않으므로, 다음 역까지 가는 동안은 소식이 없는 것이 정상이다.
    /// 거기에 정차 시간, 소식이 서버를 거쳐 오는 시간, 조회 간격을 `silenceMargin`으로 더한다.
    func silenceLimit(after train: Train) -> TimeInterval {
        let n = stations.count
        var next = train.stationIndex + (train.increasing ? 1 : -1)
        if isLoop { next = (next + n) % n }
        guard stations.indices.contains(train.stationIndex), stations.indices.contains(next) else { return Self.silenceMargin }
        return Self.silenceMargin + seconds(between: train.stationIndex, and: next)
    }

    /// 실제 응답을 재 보면 방금 역에 닿은 열차의 소식도 1분 넘게 묵어 있다.
    static let silenceMargin: TimeInterval = 150

    /// 역 위치를 차례로 지나는 데 걸리는 시간(초). 열차가 급행이면 그 급행 계통의 시각으로 잰다.
    func seconds(along path: [Int], by train: Train? = nil) -> Double {
        let pattern = train.flatMap { Express.patternName(of: $0, on: self) }
        return zip(path, path.dropFirst()).reduce(0) { $0 + seconds(between: $1.0, and: $1.1, pattern: pattern) }
    }

    func seconds(from a: Int, to b: Int, increasing: Bool, by train: Train? = nil) -> Double {
        seconds(along: path(from: a, to: b, increasing: increasing), by: train)
    }

    func path(from a: Int, to b: Int, increasing: Bool) -> [Int] {
        guard let d = distance(from: a, to: b, increasing: increasing) else { return [] }
        let n = stations.count
        let sign = increasing ? 1 : -1
        return (0...d).map { k in
            let raw = a + k * sign
            return isLoop ? ((raw % n) + n) % n : raw
        }
    }

    /// `board`역으로 들어오는 쪽의 역들을 먼 곳부터 `count`개까지. 노선 끝이면 있는 만큼만 준다.
    func approach(to board: Int, increasing: Bool, count: Int) -> [Int] {
        let n = stations.count, sign = increasing ? 1 : -1
        return stride(from: count, to: 0, by: -1).compactMap { k in
            let raw = board - k * sign
            if isLoop { return ((raw % n) + n) % n }
            return (0..<n).contains(raw) ? raw : nil
        }
    }

    /// 이 열차가 `dest`역까지 가는지. 같은 노선의 다른 계통(지선)과 중간 종착 열차를 걸러낸다.
    /// 행선지를 어느 계통에서도 찾을 수 없으면 간다고 본다.
    func trainReaches(_ train: Train, dest: Int) -> Bool {
        if isLoop { return true }
        if oneWay {
            guard dest >= train.stationIndex else { return false }
            guard let end = positions(ofStationNamed: train.terminus).first(where: { $0 >= train.stationIndex }) else { return true }
            // "○○순환"행은 순환 구간을 돌고 번호를 바꿔 끝 역 쪽으로 다시 나간다.
            return end >= dest || end == turnIndex
        }
        let current = stations[train.stationIndex], destName = stations[dest]
        var terminusKnown = false
        for route in SubwayLine.all where route.name == name && !route.isLoop && !route.oneWay {
            guard let t = route.index(ofStationNamed: train.terminus) else { continue }
            terminusKnown = true
            if let c = route.index(ofStationNamed: current), let d = route.index(ofStationNamed: destName),
               route.distance(from: c, to: d, increasing: train.increasing) != nil,
               route.distance(from: d, to: t, increasing: train.increasing) != nil {
                return true
            }
        }
        return !terminusKnown
    }
}

extension SubwayLine {
    private struct Style {
        let color: UInt32
        let badge: String
        /// 역 목록의 첫 역에서 멀어지는 방향의 `updnLine` 값
        var increasingCode = 1
        /// 정거장 사이 평균 소요 시간(분)
        var minutes = 2.0
        /// 환승에 더 드는 시간(분)
        var transferExtra = 0.0
    }

    private static let styles: [String: Style] = [
        "1호선": Style(color: 0x0B4086, badge: "1", minutes: 2.5),
        "2호선": Style(color: 0x00A144, badge: "2", increasingCode: 0),
        "3호선": Style(color: 0xED6A00, badge: "3"),
        "4호선": Style(color: 0x009BD1, badge: "4"),
        "5호선": Style(color: 0x764798, badge: "5"),
        "6호선": Style(color: 0x71381D, badge: "6"),
        "7호선": Style(color: 0x696E2E, badge: "7"),
        "8호선": Style(color: 0xD72271, badge: "8"),
        "9호선": Style(color: 0xA49E88, badge: "9"),
        "경의중앙선": Style(color: 0x63C1B1, badge: "경의중앙", minutes: 3),
        "공항철도": Style(color: 0x006090, badge: "공항", minutes: 4.5),
        "경춘선": Style(color: 0x036450, badge: "경춘", minutes: 4),
        "수인분당선": Style(color: 0xE1A40D, badge: "수인분당", minutes: 2.5),
        "신분당선": Style(color: 0xC32D2F, badge: "신분당", minutes: 3),
        "우이신설선": Style(color: 0xB9CB05, badge: "우이신설", increasingCode: 0),
        "서해선": Style(color: 0x23AD40, badge: "서해", minutes: 3),
        "경강선": Style(color: 0x1D2A54, badge: "경강", minutes: 5),
        "신림선": Style(color: 0x6776B9, badge: "신림"),
        "GTX-A": Style(color: 0x9A6292, badge: "GTX-A", minutes: 5, transferExtra: 5),
    ]

    /// 내장된 모든 운행 계통. 역 목록은 `LineCatalog`(생성 파일)에 있다.
    static let all: [SubwayLine] = LineCatalog.routes.enumerated().map { i, route in
        let style = styles[route.line] ?? Style(color: 0x888888, badge: route.line)
        return SubwayLine(id: "\(route.line)#\(i)", name: route.line, color: Color(hex: style.color), hex: style.color,
                          badgeColor: Color(red: Double((style.color >> 16) & 0xFF) / 255, green: Double((style.color >> 8) & 0xFF) / 255,
                                            blue: Double(style.color & 0xFF) / 255),
                          badge: style.badge,
                          isLoop: route.isLoop, oneWay: route.oneWay, increasingCode: style.increasingCode,
                          secondsPerStop: style.minutes * 60, extraTransferSeconds: Int(style.transferExtra * 60),
                          stations: route.stations)
    }
}

extension Color {
    /// 라이트 모드에서는 원래 색, 다크 모드에서는 밝기를 올린 색.
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255, g = Double((hex >> 8) & 0xFF) / 255, b = Double(hex & 0xFF) / 255
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        // 어두운 노선 색일수록 다크 모드에서 더 많이 밝힌다.
        let lift = max(0, 0.45 - luminance)
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: r + (1 - r) * lift, green: g + (1 - g) * lift, blue: b + (1 - b) * lift, alpha: 1)
                : UIColor(red: r, green: g, blue: b, alpha: 1)
        })
    }
}
