import XCTest
@testable import CameraFeature

final class ViewfinderTapTests: XCTestCase {
    func testTopLeftOriginAndIndependentAxes() throws {
        let size = CGSize(width: 300, height: 400)
        let top = try XCTUnwrap(ViewfinderTap.normalized(.zero, in: size))
        XCTAssertEqual(top.x, 0)
        XCTAssertEqual(top.y, 0)
        let point = try XCTUnwrap(ViewfinderTap.normalized(CGPoint(x: 225, y: 100), in: size))
        XCTAssertEqual(point.x, 0.75)
        XCTAssertEqual(point.y, 0.25)
        let bottom = try XCTUnwrap(ViewfinderTap.normalized(CGPoint(x: 300, y: 400), in: size))
        XCTAssertEqual(bottom.x, 1)
        XCTAssertEqual(bottom.y, 1)
    }

    func testRejectsInvalidViewportAndOutsideTouches() {
        let size = CGSize(width: 300, height: 400)
        XCTAssertNil(ViewfinderTap.normalized(.zero, in: .zero))
        XCTAssertNil(ViewfinderTap.normalized(CGPoint(x: -1, y: 20), in: size))
        XCTAssertNil(ViewfinderTap.normalized(CGPoint(x: 10, y: 401), in: size))
        XCTAssertNil(ViewfinderTap.normalized(CGPoint(x: CGFloat.nan, y: 20), in: size))
    }
}
