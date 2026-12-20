#if os(iOS)
import AVFoundation
import XCTest
@testable import CameraKit

final class CameraDiscoveryTests: XCTestCase {
    func testRearPrefersVirtualDevicesBeforeWideFallback() {
        let types = CameraDiscovery.preferredTypes(for: .back)
        XCTAssertEqual(types.first { $0 == .builtInDualCamera || $0 == .builtInWideAngleCamera },
                       .builtInDualCamera)
        XCTAssertEqual(types.first, .builtInTripleCamera)
        XCTAssertTrue(types.contains(.builtInDualWideCamera))
        XCTAssertEqual(types.last, .builtInWideAngleCamera)
    }

    func testSelfieUsesOnlyFrontWide() {
        XCTAssertEqual(CameraDiscovery.preferredTypes(for: .front), [.builtInWideAngleCamera])
    }
}
#endif
