import XCTest
@testable import CameraKit

final class FocusPointTests: XCTestCase {
    private func rear(_ point: NormPoint, uprightAspect: Double) -> CGPoint? {
        FocusPoint.devicePoint(point, uprightAspect: uprightAspect, mirrored: false)
    }

    func testSelfieMirrorsOnlyTheHorizontalPreviewAxis() {
        let point = NormPoint(x: 0.25, y: 0.75)
        XCTAssertEqual(FocusPoint.devicePoint(point, uprightAspect: 0.75, mirrored: true),
                       CGPoint(x: 0.75, y: 0.25))
        for aspect in [0.75, 9.0 / 16, 1] {
            XCTAssertEqual(FocusPoint.devicePoint(point, uprightAspect: aspect, mirrored: true),
                           rear(.init(x: 0.75, y: 0.75), uprightAspect: aspect))
        }
    }

    func testSelfieCropAndInvalidPoint() {
        XCTAssertEqual(FocusPoint.devicePoint(.init(x: 0, y: 0), uprightAspect: 9.0 / 16, mirrored: true),
                       CGPoint(x: 0.125, y: 0))
        XCTAssertNil(FocusPoint.devicePoint(.init(x: -0.1, y: 0), uprightAspect: 1, mirrored: true))
    }

    func testRearRotation() {
        XCTAssertEqual(rear(.init(x: 0, y: 0), uprightAspect: 0.75), CGPoint(x: 0, y: 1))
        XCTAssertEqual(rear(.init(x: 1, y: 0), uprightAspect: 0.75), .zero)
        XCTAssertEqual(rear(.init(x: 1, y: 1), uprightAspect: 0.75), CGPoint(x: 1, y: 0))
    }

    func testCenteredCrop() {
        let corner = NormPoint(x: 0, y: 0)
        XCTAssertEqual(rear(corner, uprightAspect: 9.0 / 16), CGPoint(x: 0.125, y: 1))
        XCTAssertEqual(rear(corner, uprightAspect: 1), CGPoint(x: 0, y: 0.875))
        XCTAssertEqual(rear(.center, uprightAspect: 1), CGPoint(x: 0.5, y: 0.5))
    }

    func testInvalidInputs() {
        for aspect in [0.0, -1, .infinity, .nan] {
            XCTAssertNil(rear(.center, uprightAspect: aspect))
        }
        for value in [-0.1, 1.1, .nan, .infinity] {
            XCTAssertNil(rear(.init(x: value, y: 0), uprightAspect: 0.75))
            XCTAssertNil(rear(.init(x: 0, y: value), uprightAspect: 0.75))
        }
    }
}
