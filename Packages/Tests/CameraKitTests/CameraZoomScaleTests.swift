import XCTest
@testable import CameraKit

final class CameraZoomScaleTests: XCTestCase {
    func testDualCameraRetainsWideAndTwoTimesTelephoto() {
        let scale = CameraZoomScale(minimum: 1, maximum: 10, switches: [2], ultraWide: false)
        XCTAssertEqual(scale.steps, [1, 2])
        XCTAssertEqual(scale.target(2), 2)
        XCTAssertEqual(scale.range, 1...10)
    }

    func testTripleCameraUsesWideAsReference() {
        let scale = CameraZoomScale(minimum: 1, maximum: 12, switches: [2, 6], ultraWide: true)
        XCTAssertEqual(scale.steps, [0.5, 1, 3])
        XCTAssertEqual(scale.range, 0.5...6)
        XCTAssertEqual(scale.target(1), 2)
        XCTAssertEqual(scale.target(0.2), 1)
        XCTAssertEqual(scale.target(10), 12)
    }

    func testTelephotoSwitchDoesNotImplyUltraWide() {
        let scale = CameraZoomScale(minimum: 1, maximum: 4, switches: [3, 3, 6], ultraWide: false)
        XCTAssertEqual(scale.steps, [1, 3])
        XCTAssertEqual(scale.target(1), 1)
        XCTAssertNil(scale.target(.nan))
        XCTAssertNil(scale.target(.infinity))
        XCTAssertNil(scale.target(0))
    }

    func testRestrictedRangeRetainsReferenceButOmitsUnavailableLenses() {
        let scale = CameraZoomScale(minimum: 2, maximum: 4, switches: [2, 6], ultraWide: true)
        XCTAssertEqual(scale.steps, [1])
        XCTAssertEqual(scale.range, 1...2)
        XCTAssertEqual(scale.target(0.5), 2)
    }
}
