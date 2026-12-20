import XCTest
@testable import CameraFeature

final class GuideLabelLayoutTests: XCTestCase {
    func testFollowsRightEdgeAndStaysInsidePreview() {
        XCTAssertEqual(GuideLabelLayout.trailingEdge(target: 268, width: 320), 268)
        XCTAssertEqual(GuideLabelLayout.trailingEdge(target: 410, width: 320), 320)
        XCTAssertEqual(GuideLabelLayout.trailingEdge(target: -12, width: 320), 180)
        XCTAssertEqual(GuideLabelLayout.trailingEdge(target: 80, width: 140), 140)
    }
}
