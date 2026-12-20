import XCTest
@testable import CameraKit

final class FocusPointTests: XCTestCase {
    func testRearRotation() {
        XCTAssertEqual(FocusPoint.rear(.init(x: 0, y: 0), uprightAspect: 0.75), CGPoint(x: 0, y: 1))
        XCTAssertEqual(FocusPoint.rear(.init(x: 1, y: 0), uprightAspect: 0.75), .zero)
        XCTAssertEqual(FocusPoint.rear(.init(x: 1, y: 1), uprightAspect: 0.75), CGPoint(x: 1, y: 0))
    }

    func testCenteredCrop() {
        let corner = NormPoint(x: 0, y: 0)
        XCTAssertEqual(FocusPoint.rear(corner, uprightAspect: 9.0 / 16), CGPoint(x: 0.125, y: 1))
        XCTAssertEqual(FocusPoint.rear(corner, uprightAspect: 1), CGPoint(x: 0, y: 0.875))
        XCTAssertEqual(FocusPoint.rear(.center, uprightAspect: 1), CGPoint(x: 0.5, y: 0.5))
    }

    func testInvalidInputs() {
        for aspect in [0.0, -1, .infinity, .nan] {
            XCTAssertNil(FocusPoint.rear(.center, uprightAspect: aspect))
        }
        for value in [-0.1, 1.1, .nan, .infinity] {
            XCTAssertNil(FocusPoint.rear(.init(x: value, y: 0), uprightAspect: 0.75))
            XCTAssertNil(FocusPoint.rear(.init(x: 0, y: value), uprightAspect: 0.75))
        }
    }
}
