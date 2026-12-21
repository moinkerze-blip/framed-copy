import XCTest
@testable import CameraFeature

final class GuideLabelLayoutTests: XCTestCase {
    func testCaptionMovesAboveBottomTargetAndAvoidsControls() {
        func y(_ top: CGFloat, _ bottom: CGFloat, ready: Bool = false) -> CGFloat {
            GuideLabelLayout.centerY(top: top, bottom: bottom, height: 400, labelHeight: 32, ready: ready)
        }
        XCTAssertEqual(y(50, 180), 200)
        XCTAssertEqual(y(220, 400), 200)
        XCTAssertEqual(y(0, 400), 324)
        XCTAssertEqual(y(75, 390, ready: true), 324)
        XCTAssertLessThanOrEqual(y(350, 400) + 16, 400 - 56)
    }

    func testFollowsRightEdgeAndStaysInsidePreview() {
        XCTAssertEqual(GuideLabelLayout.trailingEdge(target: 268, width: 320), 268)
        XCTAssertEqual(GuideLabelLayout.trailingEdge(target: 410, width: 320), 320)
        XCTAssertEqual(GuideLabelLayout.trailingEdge(target: -12, width: 320), 180)
        XCTAssertEqual(GuideLabelLayout.trailingEdge(target: 80, width: 140), 140)
    }
}
