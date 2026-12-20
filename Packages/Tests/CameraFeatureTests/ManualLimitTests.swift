import XCTest
@testable import CameraFeature

final class ManualLimitTests: XCTestCase {
    func testLensRelativeCap() {
        XCTAssertEqual(ManualCrop.limit(steps: [1], hardware: 100), 2)
        XCTAssertEqual(ManualCrop.limit(steps: [0.5, 1, 5], hardware: 100), 10)
        XCTAssertEqual(ManualCrop.limit(steps: [1, 3], hardware: 4), 4)
        XCTAssertEqual(ManualCrop.limit(steps: [], hardware: 20), 2)
    }
}
