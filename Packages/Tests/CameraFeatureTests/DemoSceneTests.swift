import CameraFeature
import SceneGuide
import XCTest

final class DemoSceneTests: XCTestCase {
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

    func testLoopAndOcclusionMatchFixture() {
        XCTAssertEqual(DemoScene.rect(at: 0), DemoScene.rect(at: 12))
        XCTAssertNil(DemoScene.rect(at: 6))
        XCTAssertNil(DemoScene.rect(at: 7.9))
        XCTAssertNil(DemoScene.suggestion(at: 8))
        XCTAssertEqual(DemoScene.rect(at: 9)?.center.x, 0.5)
    }
}
