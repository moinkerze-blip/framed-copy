import XCTest
@testable import CameraFeature

final class ManualCropTests: XCTestCase {
    func testReverseDragUsesLongerAxisAndCurrentZoom() throws {
        let crop = try XCTUnwrap(ManualCrop(from: .init(x: 0.75, y: 0.75),
                                            to: .init(x: 0.25, y: 0.5),
                                            currentZoom: 2, maximumZoom: 8))
        XCTAssertEqual(crop.rect, .init(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        XCTAssertEqual(crop.targetZoom, 4)
    }

    func testSmallDragAtEdgeExpandsWithoutClipping() throws {
        let crop = try XCTUnwrap(ManualCrop(from: .init(x: 0.95, y: 0.98),
                                            to: .init(x: 1.2, y: 1.1),
                                            currentZoom: 0.5, maximumZoom: 2))
        XCTAssertEqual(crop.rect, .init(x: 0.75, y: 0.75, width: 0.25, height: 0.25))
        XCTAssertEqual(crop.targetZoom, 2)
    }

    func testAtZoomLimitUsesFullFrame() throws {
        let crop = try XCTUnwrap(ManualCrop(from: .center, to: .init(x: 0, y: 0.5),
                                            currentZoom: 4, maximumZoom: 4))
        XCTAssertEqual(crop.rect, .unit)
        XCTAssertEqual(crop.targetZoom, 4)
    }

    func testRejectsTapAndInvalidInputs() {
        XCTAssertNil(ManualCrop(from: .center, to: .center, currentZoom: 1, maximumZoom: 2))
        XCTAssertNil(ManualCrop(from: .center, to: .init(x: .nan, y: 0), currentZoom: 1, maximumZoom: 2))
        XCTAssertNil(ManualCrop(from: .center, to: .init(x: 0, y: 0), currentZoom: 2, maximumZoom: 1))
    }
}
