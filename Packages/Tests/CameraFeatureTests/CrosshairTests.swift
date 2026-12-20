import SceneGuide
import XCTest
@testable import CameraFeature

final class CrosshairTests: XCTestCase {
    func testIdleRequiresActualLevelReading() {
        let idle = GuideStateMachine().viewState
        XCTAssertFalse(idle.crosshairAligned(level: nil))
        XCTAssertFalse(idle.crosshairAligned(level: false))
        XCTAssertTrue(idle.crosshairAligned(level: true))
    }

    func testLevelAloneDoesNotSignalReadyDuringGuidance() {
        var machine = GuideStateMachine()
        _ = machine.send(.scanTapped)
        XCTAssertFalse(machine.viewState.crosshairAligned(level: true))
        var state = machine.viewState
        state.hintKey = .move
        XCTAssertFalse(state.crosshairAligned(level: true))
        state.hintKey = .ready
        state.showsReadyPill = true
        XCTAssertTrue(state.crosshairAligned(level: nil))
    }
}
