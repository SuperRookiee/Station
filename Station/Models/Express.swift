import Foundation

/// 급행 열차가 어떤 역에 서는지 판별한다.
/// 코레일 노선은 시각표의 열차 번호로 어느 급행 계통인지 알 수 있다. 번호를 모르는 열차는 행선지로 계통을 좁힌 뒤
/// 남은 계통이 모두 서는 역만 "선다"고 본다. 확신할 수 없으면 사용자가 확인하도록 표시한다.
enum Express {
    enum Stop {
        /// 선다
        case stops
        /// 열차에 따라 서기도 하고 지나치기도 하는데, 이 열차가 어느 쪽인지 알 수 없다
        case uncertain
        /// 서지 않는다
        case passes
        /// 이 노선의 급행 정차역 자료가 없다
        case unknown

        /// 믿고 안내해도 되는지
        var isReliable: Bool { self == .stops }
    }

    private struct Pattern {
        let name: String
        let kind: String
        /// 항상 서는 역
        let stations: Set<String>
        /// 일부 열차만 서는 역
        let partial: Set<String>
        /// 패턴의 양 끝 역
        let ends: Set<String>
        let trains: Set<String>
        let partialTrains: [String: ExpressData.Partial]
    }

    private static let byLine: [String: [Pattern]] = {
        var map: [String: [Pattern]] = [:]
        for p in ExpressData.patterns {
            var details: [String: ExpressData.Partial] = [:]
            for (station, value) in p.partialTrains { details[SubwayLine.normalize(station)] = value }
            map[p.line, default: []].append(Pattern(
                name: p.name, kind: p.kind, stations: Set(p.stations.map(SubwayLine.normalize)), partial: Set(p.partial.map(SubwayLine.normalize)),
                ends: Set([p.stations.first, p.stations.last].compactMap { $0 }.map(SubwayLine.normalize)),
                trains: p.trains, partialTrains: details))
        }
        return map
    }()

    static func hasPatterns(line: String) -> Bool { byLine[line] != nil }

    /// 시각표에서 급행으로 확인된 열차 번호인지.
    /// 실시간 자료는 급행인데도 급행 표시(directAt)가 빠져 오는 열차가 있어, 번호로도 급행을 가려낸다.
    static func isTimetabled(_ number: String, line: String) -> Bool {
        byLine[line]?.contains { $0.trains.contains(number) } ?? false
    }

    /// 이 급행 열차가 속할 수 있는 계통. 시각표에 있는 번호면 그 계통 하나이고,
    /// 번호를 모르면 종류(특급·급행)와 행선지로 좁힌 것들이다.
    private static func patterns(for train: Train, on line: SubwayLine) -> (known: Bool, patterns: [Pattern]) {
        guard var patterns = byLine[line.name], !patterns.isEmpty else { return (false, []) }
        if let own = patterns.first(where: { $0.trains.contains(train.id) }) { return (true, [own]) }

        // 특급과 급행은 정차역이 다르다. 같은 종류의 패턴이 있으면 그것만 본다.
        let kind = train.isLimited ? "특급" : "급행"
        let sameKind = patterns.filter { $0.kind == kind }
        if !sameKind.isEmpty { patterns = sameKind }

        // 행선지가 끝 역인 패턴이 있으면 그것만 본다. 없으면 행선지에 서는 패턴으로 좁힌다(중간 종착).
        let terminus = SubwayLine.normalize(train.terminus)
        let endsAtTerminus = patterns.filter { $0.ends.contains(terminus) }
        if !endsAtTerminus.isEmpty { patterns = endsAtTerminus }
        let toTerminus = patterns.filter { $0.stations.contains(terminus) || $0.partial.contains(terminus) }
        if !toTerminus.isEmpty { patterns = toTerminus }
        return (false, patterns)
    }

    /// 급행 열차의 계통 이름. 하나로 정해지지 않으면 nil. 계통별 운행 시간을 고를 때 쓴다.
    static func patternName(of train: Train, on line: SubwayLine) -> String? {
        guard train.isExpress else { return nil }
        let found = patterns(for: train, on: line).patterns
        return found.count == 1 ? found[0].name : nil
    }

    static func stop(of train: Train, on line: SubwayLine, at station: String, now: Date = Date()) -> Stop {
        guard train.isExpress else { return .stops }
        let (known, patterns) = patterns(for: train, on: line)
        guard let first = patterns.first else { return .unknown }
        let name = SubwayLine.normalize(station)

        // 시각표에 있는 번호면 그 계통의 정차역을 그대로 따른다.
        if known {
            if first.stations.contains(name) { return .stops }
            guard first.partial.contains(name) else { return .passes }
            return first.partialTrains[name].map { resolve(train.id, $0, now: now) } ?? .uncertain
        }

        let always = patterns.filter { $0.stations.contains(name) }.count
        let sometimes = patterns.filter { $0.partial.contains(name) }.count
        if always == patterns.count { return .stops }
        return always + sometimes == 0 ? .passes : .uncertain
    }

    /// 일부 열차만 서는 역에 이 번호의 열차가 서는지.
    /// 평일인지 휴일인지 아는 날은 그날의 시각표를 그대로 따른다.
    /// 공휴일 목록이 없는 날의 월~금은 공휴일일 수 있으므로, 휴일 시각표와 어긋나는 번호는 확정하지 않는다.
    private static func resolve(_ number: String, _ partial: ExpressData.Partial, now: Date) -> Stop {
        switch Holidays.dayType(at: now) {
        case .holiday:
            if partial.holidayStop.contains(number) { return .stops }
            return partial.holidayPass.contains(number) ? .passes : .uncertain
        case .weekday:
            if partial.weekdayStop.contains(number) { return .stops }
            return partial.weekdayPass.contains(number) ? .passes : .uncertain
        case .unknown:
            if partial.weekdayStop.contains(number), !partial.holidayPass.contains(number) { return .stops }
            if partial.weekdayPass.contains(number), !partial.holidayStop.contains(number) { return .passes }
            return .uncertain
        }
    }

    /// 타는 역과 내리는 역을 함께 본 결과. 둘 중 나쁜 쪽을 따른다.
    static func stop(of train: Train, for leg: Leg) -> Stop {
        let results = [stop(of: train, on: leg.line, at: leg.boardName), stop(of: train, on: leg.line, at: leg.destName)]
        if results.contains(.passes) { return .passes }
        if results.contains(.unknown) { return .unknown }
        return results.contains(.uncertain) ? .uncertain : .stops
    }
}
