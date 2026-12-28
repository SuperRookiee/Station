import XCTest
@testable import Station

/// 안내 화면이 단계마다 무엇을 보일지 가르는 규칙
final class TripStageTests: XCTestCase {
    func testPickingUntilATrainIsChosen() {
        XCTAssertEqual(TripView.stage(phase: .choosing, simple: false, hasTrain: false), .picking)
        // 고른 열차를 놓쳤으면 다시 고르는 단계로 돌아간다.
        XCTAssertEqual(TripView.stage(phase: .lost, simple: false, hasTrain: false), .picking)
    }

    func testOnTrainWhileWaitingAndRiding() {
        XCTAssertEqual(TripView.stage(phase: .waiting(2), simple: false, hasTrain: true), .onTrain)
        XCTAssertEqual(TripView.stage(phase: .riding(3), simple: false, hasTrain: true), .onTrain)
    }

    func testSimpleNeverAsksForATrain() {
        XCTAssertEqual(TripView.stage(phase: .choosing, simple: true, hasTrain: false), .simple)
        XCTAssertEqual(TripView.stage(phase: .riding(1), simple: true, hasTrain: false), .simple)
    }

    func testArrivedWins() {
        XCTAssertEqual(TripView.stage(phase: .arrived, simple: true, hasTrain: true), .arrived)
        XCTAssertEqual(TripView.stage(phase: .arrived, simple: false, hasTrain: false), .arrived)
    }
}
