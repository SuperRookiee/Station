import XCTest
@testable import Station

/// 홈 맨 위의 승차권으로 어느 즐겨찾기를 올릴지 고르는 규칙
final class FavoriteFeaturedTests: XCTestCase {
    func testCardPreferenceSurvivesReloadWithoutChangingOtherCards() throws {
        let original = FavoriteRoute(from: "강남", to: "혜화")
        var selected = original
        selected.preferredKind = RouteOption.Kind.fewestTransfers.rawValue
        let data = try JSONEncoder().encode([selected, home])
        let cards = try JSONDecoder().decode([FavoriteRoute].self, from: data)
        XCTAssertEqual(cards[0].preference(default: .fastest), .fewestTransfers)
        XCTAssertEqual(cards[1].preference(default: .fastest), .fastest)
        XCTAssertNil(cards[1].preference(default: nil))
    }

    func testNamesUnnamedRoutesInOrderWithoutReusingTakenNames() {
        var custom = FavoriteRoute(from: "강남", to: "혜화")
        custom.name = "경로 1"
        let named = FavoriteRoute.named([FavoriteRoute(from: "삼성", to: "강남"), custom, FavoriteRoute(from: "잠실", to: "강남")])
        XCTAssertEqual(named.map(\.name), ["경로 2", "경로 1", "경로 3"])
        // 이미 붙은 이름은 다시 불러도 바뀌지 않는다.
        XCTAssertEqual(FavoriteRoute.named(named), named)
        XCTAssertEqual(FavoriteRoute(from: "강남", to: "혜화").label, "강남 → 혜화")
        // "경로 1"의 이름을 바꾸면 그 번호가 비므로 다음 경로가 다시 "경로 1"이 된다.
        var renamed = FavoriteRoute(from: "강남", to: "혜화")
        renamed.name = "출근"
        XCTAssertEqual(FavoriteRoute.nextName(among: [renamed]), "경로 1")
        XCTAssertEqual(FavoriteRoute.named([renamed, FavoriteRoute(from: "잠실", to: "강남")]).map(\.name), ["출근", "경로 1"])
        XCTAssertEqual(FavoriteRoute.nextName(among: named), "경로 4")
    }

    func testBarcodeDiffersByTicketAndStaysTheSame() {
        let a = Barcode.widths(seed: "강남-혜화"), b = Barcode.widths(seed: "강남-잠실")
        // 안드로이드의 같은 테스트와 기대값이 같다. 두 쪽의 규칙이 어긋나면 여기서 드러난다.
        XCTAssertEqual(a, [1, 1, 1, 1, 2, 4, 1, 1, 1, 2, 1, 2, 2, 1, 1, 1, 2, 2, 1, 1, 2, 1, 1, 1, 4, 1, 2, 3, 1, 1, 1])
        XCTAssertEqual(a, Barcode.widths(seed: "강남-혜화"))
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(a.count, b.count, "막대 수가 같아야 승차권마다 바코드의 촘촘함이 같다")
        XCTAssertEqual(Array(a.prefix(3)), Barcode.guardBars)
        XCTAssertEqual(Array(a.suffix(3)), Barcode.guardBars)
    }

    private let calendar = Calendar(identifier: .gregorian)

    /// 2026년 12월 28일은 월요일이다.
    private func monday(_ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: hour, minute: minute))!
    }

    private let work = FavoriteRoute(from: "삼성", to: "강남", alarm: true, hour: 8, minute: 10)
    private let home = FavoriteRoute(from: "강남", to: "삼성", alarm: true, hour: 18, minute: 30)
    private let trip = FavoriteRoute(from: "삼성", to: "홍대입구")

    private func featured(_ routes: [FavoriteRoute], at departure: String?, _ now: Date) -> FavoriteRoute? {
        FavoriteRoute.featured(among: routes, departure: departure, now: now, calendar: calendar)
    }

    func testPrefersRoutesLeavingFromHere() {
        // 알림 시각은 출근길이 더 가깝지만, 지금 강남에 있으면 강남에서 떠나는 길을 올린다.
        XCTAssertEqual(featured([work, home, trip], at: "강남", monday(8, 0))?.id, home.id)
    }

    func testPicksTheAlarmClosestToNow() {
        let lunch = FavoriteRoute(from: "삼성", to: "잠실", alarm: true, hour: 12, minute: 0)
        XCTAssertEqual(featured([trip, lunch, work], at: "삼성", monday(8, 0))?.id, work.id)
        XCTAssertEqual(featured([trip, lunch, work], at: "삼성", monday(11, 30))?.id, lunch.id)
    }

    func testIgnoresAlarmsThatDoNotRingToday() {
        // 토요일에는 평일 알림이 울리지 않으므로 목록의 순서를 따른다.
        let saturday = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 8, minute: 0))!
        XCTAssertEqual(featured([trip, work], at: "삼성", saturday)?.id, trip.id)
    }

    func testFallsBackWhenNothingLeavesFromHere() {
        // 출발역을 모르거나 그 역에서 떠나는 길이 없어도 승차권은 비워 두지 않는다.
        XCTAssertEqual(featured([trip, home], at: nil, monday(18, 0))?.id, home.id)
        XCTAssertEqual(featured([trip, work], at: "판교", monday(13, 0))?.id, work.id)
        XCTAssertNil(featured([], at: "삼성", monday(8, 0)))
    }

    func testMovesARouteToItsNewPlace() {
        let routes = [work, home, trip]
        XCTAssertEqual(FavoriteRoute.moved(routes, id: work.id, to: 2), [home, trip, work])
        XCTAssertEqual(FavoriteRoute.moved(routes, id: trip.id, to: 0), [trip, work, home])
        XCTAssertEqual(FavoriteRoute.moved(routes, id: home.id, to: 2), [work, trip, home])
        // 범위를 벗어난 자리는 끝으로 맞추고, 모르는 경로는 건드리지 않는다.
        XCTAssertEqual(FavoriteRoute.moved(routes, id: work.id, to: 9), [home, trip, work])
        XCTAssertEqual(FavoriteRoute.moved(routes, id: home.id, to: -3), [home, work, trip])
        XCTAssertEqual(FavoriteRoute.moved(routes, id: "없는 경로", to: 0), routes)
    }
}
