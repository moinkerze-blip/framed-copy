import XCTest
import CameraKit
@testable import SceneGuide

final class ManualTargetTests: XCTestCase {
    func testOffCenterTracksWithoutScanOrImmediateZoom() {
        var machine = GuideStateMachine()
        let rect = NormRect(x: 0, y: 0, width: 0.5, height: 0.5)
        let event = GuideEvent.manualTarget(rect, desiredZoom: 2)
        XCTAssertEqual(machine.send(event), [.startTracking(generation: 1, rect: rect)])
        guard case .guiding(let target) = machine.phase else { return XCTFail("Expected guiding") }
        XCTAssertEqual(target.subject, "motiv im fokus")
        XCTAssertTrue(machine.send(event).isEmpty)
    }

    func testCenteredZoomAndCancelRestoreInitialZoom() {
        var machine = GuideStateMachine(zoom: 0.5)
        let rect = NormRect(center: .center, width: 0.5, height: 0.5)
        let effects = machine.send(.manualTarget(rect, desiredZoom: 1))
        XCTAssertTrue(effects.contains(.setZoom(1, animated: true)))
        _ = machine.send(.zoomChanged(1))
        XCTAssertTrue(machine.send(.cancelTapped).contains(.setZoom(0.5, animated: true)))
        XCTAssertEqual(machine.phase, .idle)
    }
}
