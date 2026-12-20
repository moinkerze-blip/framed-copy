import XCTest
@testable import CameraFeature

final class CameraSwitchTests: XCTestCase {
    func testSwitchRemainsReachableWithoutZoomSteps() {
        XCTAssertTrue(CameraSwitch.showsBar(demo: false, hasZoom: false))
        XCTAssertTrue(CameraSwitch.showsBar(demo: false, hasZoom: true))
        XCTAssertFalse(CameraSwitch.showsBar(demo: true, hasZoom: false))
        XCTAssertTrue(CameraSwitch.showsBar(demo: true, hasZoom: true))
    }

    func testRoundTrip() {
        XCTAssertEqual(CameraSwitch.other(.back), .front)
        XCTAssertEqual(CameraSwitch.other(.front), .back)
    }

    func testOnlyIdleLivePreviewAllowsSwitching() {
        XCTAssertTrue(CameraSwitch.allowed(live: true, takingPhoto: false, framing: false))
        XCTAssertFalse(CameraSwitch.allowed(live: false, takingPhoto: false, framing: false))
        XCTAssertFalse(CameraSwitch.allowed(live: true, takingPhoto: true, framing: false))
        XCTAssertFalse(CameraSwitch.allowed(live: true, takingPhoto: false, framing: true))
    }
}
