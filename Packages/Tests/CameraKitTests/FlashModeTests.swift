import CameraKit
import XCTest

final class FlashModeTests: XCTestCase {
    func testSupportedModesAndUnavailableFlash() {
        for mode in FlashMode.allCases {
            XCTAssertEqual(mode.supported(in: FlashMode.allCases), mode)
            XCTAssertEqual(mode.supported(in: [.off]), .off)
            XCTAssertEqual(mode.supported(in: []), .off)
        }
        XCTAssertEqual(FlashMode.auto.supported(in: [.off, .on]), .off)
        XCTAssertEqual(FlashMode.on.supported(in: [.off, .auto]), .off)
    }
}
