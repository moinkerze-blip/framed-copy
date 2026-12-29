@testable import CameraFeature
import SceneGuide
import XCTest

final class DemoSceneTests: XCTestCase {
    func testTrackingFollowsDisplayedZoomAcrossIndependentStreams() throws {
        let sample = TrackingSample(generation: 4, rect: DemoScene.rect(at: 0),
                                    confidence: 0.8, timestamp: 2)
        let projected = sample.projected(from: 2, to: 1)
        let rect = try XCTUnwrap(projected.rect)
        XCTAssertEqual(rect.center.x, 0.675, accuracy: 1e-9)
        XCTAssertEqual(rect.width, 0.15, accuracy: 1e-9)
        var expected = sample
        expected.rect = rect
        XCTAssertEqual(projected, expected)
        XCTAssertEqual(try XCTUnwrap(projected.projected(from: 1, to: 2).rect).width, 0.3, accuracy: 1e-9)
        var lost = sample
        lost.rect = nil
        XCTAssertEqual(lost.projected(from: 1, to: 2), lost)
    }

    @MainActor
    func testFixtureDrivesReadyLossTimeoutAndRescan() async throws {
        let clock = ManualGuideClock()
        let guide = GuideController(clock: clock)
        guide.send(.scanTapped)
        guide.send(.analysisFinished(generation: 1, try XCTUnwrap(DemoScene.suggestion(at: 0.4))))
        XCTAssertEqual(guide.viewState.direction, .right)
        guide.send(.tracking(TrackingSample(generation: 1, rect: DemoScene.rect(at: 3), confidence: 1, timestamp: 3)))
        XCTAssertTrue(guide.viewState.showsReadyPill)
        guide.send(.tracking(TrackingSample(generation: 1, rect: DemoScene.rect(at: 6), confidence: 0, timestamp: 6)))
        XCTAssertFalse(guide.viewState.showsReadyPill)
        XCTAssertNil(guide.viewState.frameRect)
        clock.advance(by: 1.1)
        XCTAssertEqual(guide.viewState.hintKey, .failedLost)
        guide.send(.scanTapped)
        guide.send(.analysisFinished(generation: 2, try XCTUnwrap(DemoScene.suggestion(at: 9))))
        XCTAssertTrue(guide.viewState.showsReadyPill)
        guide.send(.tracking(TrackingSample(generation: 1, rect: nil, confidence: 0, timestamp: 10)))
        XCTAssertTrue(guide.viewState.showsReadyPill)
    }

    @MainActor
    func testCancelledScanStaysIdleAfterHintAndLateResult() async throws {
        let clock = ManualGuideClock()
        let guide = GuideController(clock: clock)
        guide.send(.scanTapped)
        guide.send(.cancelTapped)
        clock.advance(by: 2.1)
        let stale = try XCTUnwrap(DemoScene.suggestion(at: 0.4))
        guide.send(.analysisFinished(generation: 1, stale))
        XCTAssertEqual(guide.viewState.hintKey, .idle)
        XCTAssertNil(guide.viewState.frameRect)
        XCTAssertFalse(guide.viewState.showsReadyPill)
    }

    func testCaptureLookFollowsSubjectAtShutterTime() throws {
        var guide = GuideStateMachine()
        guide.send(.scanTapped)
        guide.send(.analysisFinished(generation: 1, try XCTUnwrap(DemoScene.suggestion(at: 0.4))))
        XCTAssertEqual(guide.phase.captureLookID, "sommer")

        guide.send(.tracking(TrackingSample(generation: 1, rect: DemoScene.rect(at: 3), confidence: 1, timestamp: 3)))
        XCTAssertTrue(guide.viewState.showsReadyPill)
        XCTAssertEqual(guide.phase.captureLookID, "sommer")

        guide.send(.tracking(TrackingSample(generation: 1, rect: nil, confidence: 0, timestamp: 6)))
        guard case .lost = guide.phase else { return XCTFail("Expected temporary subject loss") }
        XCTAssertNil(guide.phase.captureLookID)

        var recovered = guide
        recovered.send(.tracking(TrackingSample(generation: 1, rect: DemoScene.rect(at: 3), confidence: 1, timestamp: 6.2)))
        XCTAssertEqual(recovered.phase.captureLookID, "sommer")

        XCTAssertTrue(guide.send(.shutterTapped).contains(.capturePhoto))
        guide.send(.captureFinished)
        XCTAssertNil(guide.phase.captureLookID)
    }

    func testLoopAndOcclusionMatchFixture() {
        XCTAssertEqual(DemoScene.rect(at: 0), DemoScene.rect(at: 12))
        XCTAssertNil(DemoScene.rect(at: 6))
        XCTAssertNil(DemoScene.rect(at: 7.9))
        XCTAssertNil(DemoScene.suggestion(at: 8))
        XCTAssertEqual(DemoScene.rect(at: 9)?.center.x, 0.5)
    }
}
