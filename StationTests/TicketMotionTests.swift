import XCTest
@testable import Station

final class TicketMotionTests: XCTestCase {
    func testReleaseVelocityInBothDirections() {
        for distance: CGFloat in [-200, 200] {
            let y = TicketMotion.controlY(distance: distance, velocity: distance * 4, duration: 0.4)
            XCTAssertEqual(y / 0.24 / 0.4, 4, accuracy: 0.001)
            XCTAssertEqual(TicketMotion.controlY(distance: distance, velocity: -distance, duration: 0.4), 0)
        }
    }

    func testPagerFollowsDragAndStopsAtEdges() {
        func weights(_ selected: Int, _ offset: CGFloat) -> [CGFloat] {
            (0..<3).map { TicketMotion.pageWeight(index: $0, selected: selected, count: 3, offset: offset) }
        }
        XCTAssertEqual(weights(1, 0.25), [0, 0.75, 0.25])
        XCTAssertEqual(weights(1, -0.5), [0.5, 0.5, 0])
        XCTAssertEqual(weights(1, 1), weights(2, 0))
        XCTAssertEqual(weights(0, -0.2), [1, 0, 0])
        XCTAssertEqual(weights(2, 0.2), [0, 0, 1])
    }

    func testReleaseAtDestination() {
        XCTAssertEqual(TicketMotion.controlY(distance: 0, velocity: 2000, duration: 0.4), 0)
        XCTAssertLessThan(TicketMotion.controlY(distance: 1, velocity: 2000, duration: 0.4), 1)
    }
}
