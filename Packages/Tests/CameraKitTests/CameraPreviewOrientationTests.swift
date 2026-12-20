import XCTest
@testable import CameraKit

final class CameraPreviewOrientationTests: XCTestCase {
    func testUprightBuffersOnlyMirrorSelfies() {
        XCTAssertEqual(CameraPreviewOrientation.resolve(front: false, upright: true), .up)
        XCTAssertEqual(CameraPreviewOrientation.resolve(front: true, upright: true), .upMirrored)
    }

    func testNativeBuffersRotateIntoPortrait() {
        XCTAssertEqual(CameraPreviewOrientation.resolve(front: false, upright: false), .right)
        XCTAssertEqual(CameraPreviewOrientation.resolve(front: true, upright: false), .leftMirrored)
    }
}
