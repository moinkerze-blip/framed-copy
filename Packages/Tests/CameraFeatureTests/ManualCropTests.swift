import XCTest
@testable import CameraFeature

final class ManualCropTests: XCTestCase {
    func testReverseDragPreservesIndependentAxesAndCurrentZoom() throws {
        let crop = try XCTUnwrap(ManualCrop(from: .init(x: 0.75, y: 0.75),
                                            to: .init(x: 0.25, y: 0.5),
                                            currentZoom: 2, maximumZoom: 8))
        XCTAssertEqual(crop.rect, .init(x: 0.25, y: 0.5, width: 0.5, height: 0.25))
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
    func testAdjustmentsPreserveIndependentAxesAndZoomLimits() throws {
        let crop = try XCTUnwrap(ManualCrop(from: .init(x: 0.2, y: 0.2),
                                            to: .init(x: 0.7, y: 0.7), currentZoom: 1, maximumZoom: 4))
        let moved = crop.moved(dx: 2, dy: -2)
        XCTAssertEqual(moved.rect.maxX, 1, accuracy: 0.0001)
        XCTAssertEqual(moved.rect.minY, 0, accuracy: 0.0001)
        XCTAssertEqual(moved.targetZoom, crop.targetZoom)
        let narrower = crop.resized(dx: -0.2, dy: 0, maximumZoom: 4)
        XCTAssertEqual(narrower.rect.width, 0.3, accuracy: 0.0001)
        XCTAssertEqual(narrower.rect.height, 0.5, accuracy: 0.0001)
        XCTAssertEqual(narrower.targetZoom, 2, accuracy: 0.0001)
        let shorter = narrower.resized(dx: 0, dy: -0.1, maximumZoom: 4)
        XCTAssertEqual(shorter.rect.width, 0.3, accuracy: 0.0001)
        XCTAssertEqual(shorter.rect.height, 0.4, accuracy: 0.0001)
        let smaller = crop.resized(dx: -1, dy: -1, maximumZoom: 4)
        XCTAssertEqual(smaller.rect.width, 0.25, accuracy: 0.0001)
        XCTAssertEqual(smaller.targetZoom, 4, accuracy: 0.0001)
        let larger = smaller.resized(dx: 2, dy: 2, maximumZoom: 4)
        XCTAssertEqual(larger.rect.width, 0.8, accuracy: 0.0001)
        XCTAssertEqual(larger.rect.width, larger.rect.height)
        XCTAssertEqual(larger.targetZoom, 1.25, accuracy: 0.0001)
    }
    func testResizeHandlesOnlyRespondNearFrameEdges() throws {
        let crop = try XCTUnwrap(ManualCrop(from: .init(x: 0.2, y: 0.2),
                                            to: .init(x: 0.7, y: 0.7), currentZoom: 1, maximumZoom: 4))
        let size = CGSize(width: 300, height: 400)
        let right = crop.resizeAxes(at: CGPoint(x: 210, y: 180), in: size)
        XCTAssertTrue(right.horizontal)
        XCTAssertFalse(right.vertical)
        let bottom = crop.resizeAxes(at: CGPoint(x: 135, y: 280), in: size)
        XCTAssertFalse(bottom.horizontal)
        XCTAssertTrue(bottom.vertical)
        let corner = crop.resizeAxes(at: CGPoint(x: 210, y: 280), in: size)
        XCTAssertTrue(corner.horizontal && corner.vertical)
        let outside = crop.resizeAxes(at: CGPoint(x: 210, y: 20), in: size)
        XCTAssertFalse(outside.horizontal || outside.vertical)
    }
}
