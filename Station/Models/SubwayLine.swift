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
    /// 원래 노선 색 값 (0xRRGGBB). 잠금 화면 현황으로 넘길 때 쓴다.
    let hex: UInt32
    /// 노선 배지에 넣는 짧은 이름
    let badge: String
    let stations: [String]
    let isLoop: Bool
    /// 인덱스가 증가하는 방향으로 달리는 열차의 API `updnLine` 값. 행선지로 방향을 알 수 없을 때만 쓴다.
    let increasingCode: Int
    /// 정거장 사이 평균 소요 시간(초). 경로 선택과 도착 예상 시각에 쓰는 어림값이다.
    let secondsPerStop: Double
    private let indexByName: [String: Int]

    init(id: String, name: String, color: Color, hex: UInt32, badgeColor: Color, badge: String, isLoop: Bool, increasingCode: Int,
         secondsPerStop: Double, stations: [String]) {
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
        for (i, s) in stations.enumerated() { map[Self.normalize(s)] = i }
        indexByName = map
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

    func label(increasing: Bool) -> String {
        if isLoop { return increasing ? "내선순환" : "외선순환" }
        return "\(stations[increasing ? stations.count - 1 : 0]) 방면"
    }

    /// `from`에서 `to`까지 해당 방향으로 몇 정거장인지. 그 방향으로 갈 수 없으면 nil.
    func distance(from a: Int, to b: Int, increasing: Bool) -> Int? {
        let n = stations.count
        if isLoop { return increasing ? (b - a + n) % n : (a - b + n) % n }
        let d = increasing ? b - a : a - b
        return d >= 0 ? d : nil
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

    /// 이 열차가 `dest`역까지 가는지. 같은 노선의 다른 계통(지선)과 중간 종착 열차를 걸러낸다.
    /// 행선지를 어느 계통에서도 찾을 수 없으면 간다고 본다.
    func trainReaches(_ train: Train, dest: Int) -> Bool {
        if isLoop { return true }
        let current = stations[train.stationIndex], destName = stations[dest]
        var terminusKnown = false
        for route in SubwayLine.all where route.name == name && !route.isLoop {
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
    }

    private static let styles: [String: Style] = [
        "1호선": Style(color: 0x0052A4, badge: "1", minutes: 2.5),
        "2호선": Style(color: 0x00A84D, badge: "2", increasingCode: 0),
        "3호선": Style(color: 0xEF7C1C, badge: "3"),
        "4호선": Style(color: 0x00A5DE, badge: "4"),
        "5호선": Style(color: 0x996CAC, badge: "5"),
        "6호선": Style(color: 0xCD7C2F, badge: "6"),
        "7호선": Style(color: 0x747F00, badge: "7"),
        "8호선": Style(color: 0xE6186C, badge: "8"),
        "9호선": Style(color: 0xA99B6E, badge: "9"),
        "경의중앙선": Style(color: 0x4FAE8A, badge: "경의중앙", minutes: 3),
        "공항철도": Style(color: 0x0090D2, badge: "공항", minutes: 4.5),
        "경춘선": Style(color: 0x0C8E72, badge: "경춘", minutes: 4),
        "수인분당선": Style(color: 0xE0A000, badge: "수인분당", minutes: 2.5),
        "신분당선": Style(color: 0xD4003B, badge: "신분당", minutes: 3),
        "우이신설선": Style(color: 0x8FA800, badge: "우이신설", increasingCode: 0),
        "서해선": Style(color: 0x6FA516, badge: "서해", minutes: 3),
        "경강선": Style(color: 0x003DA5, badge: "경강", minutes: 5),
        "신림선": Style(color: 0x6789CA, badge: "신림"),
    ]

    /// 내장된 모든 운행 계통. 역 목록은 `LineCatalog`(생성 파일)에 있다.
    static let all: [SubwayLine] = LineCatalog.routes.enumerated().map { i, route in
        let style = styles[route.line] ?? Style(color: 0x888888, badge: route.line)
        return SubwayLine(id: "\(route.line)#\(i)", name: route.line, color: Color(hex: style.color), hex: style.color,
                          badgeColor: Color(red: Double((style.color >> 16) & 0xFF) / 255, green: Double((style.color >> 8) & 0xFF) / 255,
                                            blue: Double(style.color & 0xFF) / 255),
                          badge: style.badge,
                          isLoop: route.isLoop, increasingCode: style.increasingCode,
                          secondsPerStop: style.minutes * 60, stations: route.stations)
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
