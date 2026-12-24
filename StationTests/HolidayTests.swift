import XCTest
@testable import Station

final class HolidayTests: XCTestCase {
    func testDayTypes() {
        let cases: [(String, Holidays.DayType)] = [
            ("2027-03-03 08:00", .weekday),
            ("2027-03-06 10:00", .holiday),   // 토요일
            ("2027-03-01 08:00", .holiday),   // 3.1절
            ("2027-02-09 12:00", .holiday),   // 설날 대체공휴일
            ("2027-09-15 12:00", .holiday),   // 추석
            ("2027-03-02 00:40", .holiday),   // 3.1절 운행일의 막차
            ("2027-03-02 05:30", .weekday),   // 그날 첫차부터는 평일
            ("2027-03-08 01:00", .holiday),   // 월요일 새벽 1시는 일요일 운행일
            ("2028-03-01 08:00", .unknown),   // 목록이 없는 해의 평일
            ("2028-03-04 08:00", .holiday),   // 목록이 없어도 토요일은 휴일
        ]
        for (text, want) in cases {
            XCTAssertEqual(Holidays.dayType(at: Fixture.date(text)), want, text)
        }
    }

    func testListStaysInsideItsCoverage() {
        for date in Holidays.dates {
            XCTAssertTrue(date >= Holidays.coveredFrom && date <= Holidays.coveredThrough, date)
        }
    }
}
