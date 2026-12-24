import Foundation

/// 급행 열차가 어떤 역에 서는지 판별한다.
/// 실시간 자료는 "급행인지"만 알려 주고 어떤 급행인지는 알려 주지 않으므로, 행선지로 패턴을 좁힌 뒤
/// 남은 패턴이 모두 서는 역만 "선다"고 본다. 확신할 수 없으면 사용자가 확인하도록 표시한다.
enum Express {
    enum Stop {
        /// 해당하는 모든 급행 패턴이 선다
        case stops
        /// 패턴에 따라 서기도 하고 지나치기도 한다
        case uncertain
        /// 어떤 패턴도 서지 않는다
        case passes
        /// 이 노선의 급행 정차역 자료가 없다
        case unknown

        /// 믿고 안내해도 되는지
        var isReliable: Bool { self == .stops }
    }

    private struct Pattern {
        let kind: String
        /// 항상 서는 역
        let stations: Set<String>
        /// 일부 열차만 서는 역
        let partial: Set<String>
        /// 패턴의 양 끝 역
        let ends: Set<String>
    }

    private static let byLine: [String: [Pattern]] = {
        var map: [String: [Pattern]] = [:]
        for p in ExpressData.patterns {
            map[p.line, default: []].append(Pattern(kind: p.kind, stations: Set(p.stations.map(SubwayLine.normalize)),
                                                    partial: Set(p.partial.map(SubwayLine.normalize)),
                                                    ends: Set([p.stations.first, p.stations.last].compactMap { $0 }.map(SubwayLine.normalize))))
        }
        return map
    }()

    static func hasPatterns(line: String) -> Bool { byLine[line] != nil }

    static func stop(of train: Train, on line: SubwayLine, at station: String) -> Stop {
        guard train.isExpress else { return .stops }
        guard var patterns = byLine[line.name], !patterns.isEmpty else { return .unknown }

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

        let name = SubwayLine.normalize(station)
        let always = patterns.filter { $0.stations.contains(name) }.count
        let sometimes = patterns.filter { $0.partial.contains(name) }.count
        if always == patterns.count { return .stops }
        return always + sometimes == 0 ? .passes : .uncertain
    }

    /// 타는 역과 내리는 역을 함께 본 결과. 둘 중 나쁜 쪽을 따른다.
    static func stop(of train: Train, for leg: Leg) -> Stop {
        let results = [stop(of: train, on: leg.line, at: leg.boardName), stop(of: train, on: leg.line, at: leg.destName)]
        if results.contains(.passes) { return .passes }
        if results.contains(.unknown) { return .unknown }
        return results.contains(.uncertain) ? .uncertain : .stops
    }
}
