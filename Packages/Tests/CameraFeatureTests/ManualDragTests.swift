import XCTest
@testable import CameraFeature

final class ManualDragTests: XCTestCase {
    func testThresholdInScreenPoints() {
        for width in [300.0, 600.0] {
            let size = CGSize(width: width, height: width * 4 / 3)
            XCTAssertNil(ManualCrop.drag(from: .zero, to: CGPoint(x: 8, y: 8), in: size,
                                         currentZoom: 1, maximumZoom: 4))
            XCTAssertNotNil(ManualCrop.drag(from: .zero, to: CGPoint(x: 12, y: 0), in: size,
                                            currentZoom: 1, maximumZoom: 4))
        }
    }

    func testLeavingViewportClampsEndOnly() throws {
        let size = CGSize(width: 300, height: 400)
        let center = CGPoint(x: 150, y: 200)
        let outside = CGPoint(x: 350, y: 400)
        let crop = try XCTUnwrap(ManualCrop.drag(from: center, to: outside, in: size,
                                                  currentZoom: 1, maximumZoom: 4))
        XCTAssertEqual(crop.targetZoom, 2)
        XCTAssertEqual(crop.rect.minY, 0.5)
        XCTAssertNil(ManualCrop.drag(from: outside, to: center, in: size,
                                     currentZoom: 1, maximumZoom: 4))
    }
}
