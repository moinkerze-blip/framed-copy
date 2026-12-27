import XCTest
@testable import CameraFeature

final class PreviewFailuresTests: XCTestCase {
    func testValidFrameRestartsRecoveryWindow() {
        var failures = PreviewFailures()
        for _ in 1..<30 {
            XCTAssertFalse(failures.shouldStopAfterFailure(capturing: false))
        }
        failures.reset()
        for _ in 1..<30 {
            XCTAssertFalse(failures.shouldStopAfterFailure(capturing: false))
        }
        XCTAssertTrue(failures.shouldStopAfterFailure(capturing: false))
    }

    func testCaptureProtectsPendingPhotoAtThreshold() {
        var failures = PreviewFailures()
        for _ in 1..<PreviewFailures.limit {
            XCTAssertFalse(failures.shouldStopAfterFailure(capturing: false))
        }
        for _ in 0...PreviewFailures.limit {
            XCTAssertFalse(failures.shouldStopAfterFailure(capturing: true))
        }
        XCTAssertFalse(failures.shouldStopAfterFailure(capturing: false))
    }
}
