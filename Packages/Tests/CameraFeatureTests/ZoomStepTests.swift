import XCTest
@testable import CameraFeature

final class ZoomStepTests: XCTestCase {
    func testIntermediateValuePreservesLensTargets() {
        let steps = ZoomStep.display([2, 1, 0.5, 1, 4], current: 1.8)
        XCTAssertEqual(steps.map(\.id), [0.5, 1, 2, 4])
        XCTAssertEqual(steps.map(\.value), [0.5, 1, 1.8, 4])
        XCTAssertEqual(steps.filter(\.selected).map(\.id), [2])
    }

    func testWideShortcutRemainsVisibleAlongsideIntermediateReading() throws {
        for reading in [0.9, 1.2] {
            let steps = ZoomStep.display([0.5, 1], current: reading)
            let wide = try XCTUnwrap(steps.first { $0.id == 1 })
            XCTAssertTrue(wide.showsSeparateReading)
            XCTAssertEqual(wide.value, reading)
        }
        for reading in [0.5, 0.99, 1, 1.01] {
            XCTAssertFalse(ZoomStep.display([0.5, 1], current: reading).contains { $0.showsSeparateReading })
        }
    }

    func testOnlyReportedStepsAndNoInvalidReadings() {
        XCTAssertEqual(ZoomStep.display([0, 1, .nan, .infinity], current: 1).map(\.id), [1])
        XCTAssertTrue(ZoomStep.display([], current: 1).isEmpty)
        XCTAssertTrue(ZoomStep.display([1], current: .nan).isEmpty)
    }
}
