import XCTest
@testable import CameraFeature

final class ScanTimingTests: XCTestCase {
    func testOnlyFirstScanInProcessIsMarkedFirst() {
        var launch = ScanTiming.Sequence()
        let now = ContinuousClock().now
        XCTAssertTrue(launch.begin(at: now).first)
        XCTAssertFalse(launch.begin(at: now).first)
        XCTAssertFalse(launch.begin(at: now).first)

        var relaunch = ScanTiming.Sequence()
        XCTAssertTrue(relaunch.begin(at: now).first)
    }

    func testPhaseDurationsAndRestart() {
        let start = ContinuousClock().now
        var scan = ScanTiming(first: true, start: start)
        scan.record(.waitingForFrame, at: start.advanced(by: .milliseconds(10)))
        let frame = scan.record(.analyzing, at: start.advanced(by: .milliseconds(90)))
        XCTAssertEqual(frame.step, .milliseconds(80))
        let tracker = scan.record(.startingTracker, at: start.advanced(by: .milliseconds(2090)))
        XCTAssertEqual(tracker.step, .seconds(2))
        let result = scan.record(.delivered, at: start.advanced(by: .milliseconds(2120)))
        XCTAssertEqual(result.step, .milliseconds(30))
        XCTAssertEqual(result.total, .milliseconds(2120))

        var restart = ScanTiming(first: false, start: start.advanced(by: .seconds(3)))
        let failure = restart.record(.failed, at: start.advanced(by: .milliseconds(3010)))
        XCTAssertEqual(failure.total, .milliseconds(10))
        XCTAssertEqual(failure.step, failure.total)
    }
}
