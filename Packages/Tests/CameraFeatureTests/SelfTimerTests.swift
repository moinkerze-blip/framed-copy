import XCTest
@testable import CameraFeature

final class SelfTimerTests: XCTestCase {
    func testOnlyThreeSecondsAreOffered() {
        XCTAssertEqual(SelfTimer.delay, 3)
    }

    func testCountsDownOncePerSecondAndEndsAtZero() {
        XCTAssertEqual(SelfTimer.remaining(after: 3), [2, 1, 0])
        XCTAssertEqual(SelfTimer.remaining(after: 1), [0])
        XCTAssertEqual(SelfTimer.remaining(after: 0), [])
    }
}
