import CameraKit
import SceneGuide
import XCTest

// Hilfen (wie in GuideStateMachineTests, dort `private`).
private func box(_ x: Double, _ y: Double, size: Double = 0.3) -> NormRect {
    NormRect(center: NormPoint(x: x, y: y), width: size, height: size * 4 / 3)
}

private func track(_ rect: NormRect, generation: Int = 1) -> GuideEvent {
    .tracking(TrackingSample(generation: generation, rect: rect, confidence: 0.9, timestamp: 0))
}

private func guiding(at center: NormRect, desiredZoom: Double, zoom: Double = 1)
    -> (GuideStateMachine, [GuideEffect])
{
    var machine = GuideStateMachine(zoom: zoom)
    machine.send(.scanTapped)
    let effects = machine.send(
        .analysisFinished(
            generation: 1,
            SceneSuggestion(
                subject: "palmen im goldenen licht", rect: center, analysisZoom: zoom,
                desiredZoom: desiredZoom, lightHintKey: "guide.light.golden")))
    return (machine, effects)
}

private func zoomEffects(_ effects: [GuideEffect]) -> [GuideEffect] {
    effects.filter { if case .setZoom = $0 { true } else { false } }
}

// MARK: - Auto-Zoom

final class AutoZoomTests: XCTestCase {
    func testCenteredTargetStartsZoomOnce() {
        var (machine, effects) = guiding(at: box(0.5, 0.5), desiredZoom: 2)
        XCTAssertEqual(zoomEffects(effects), [.setZoom(2, animated: true)])

        // Weitere zentrierte Bilder lösen keine neue Fahrt aus.
        for x in [0.5, 0.51, 0.49, 0.5] {
            XCTAssertEqual(zoomEffects(machine.send(track(box(x, 0.5)))), [])
        }
    }

    func testOffCenterTargetZoomsOnlyAfterCentering() {
        var (machine, effects) = guiding(at: box(0.75, 0.6), desiredZoom: 2)
        XCTAssertEqual(zoomEffects(effects), [])
        XCTAssertEqual(machine.viewState.hintKey, .move)

        XCTAssertEqual(zoomEffects(machine.send(track(box(0.6, 0.55)))), [])
        // 0,045 Abstand: noch nicht unter der Eintrittsschwelle 0,04.
        XCTAssertEqual(zoomEffects(machine.send(track(box(0.545, 0.5)))), [])
        XCTAssertEqual(
            zoomEffects(machine.send(track(box(0.52, 0.5)))), [.setZoom(2, animated: true)])
    }

    func testZoomHoldsWhenFrameLeavesCenterAndResumes() {
        var (machine, _) = guiding(at: box(0.5, 0.5), desiredZoom: 2)
        machine.send(.zoomChanged(1.3))

        // Rahmen wandert über die Austrittsschwelle 0,07 → anhalten beim aktuellen Zoom.
        XCTAssertEqual(
            zoomEffects(machine.send(track(box(0.58, 0.5)))), [.setZoom(1.3, animated: false)])
        // Kein zweites Anhalten.
        XCTAssertEqual(zoomEffects(machine.send(track(box(0.6, 0.5)))), [])
        // Wieder zentriert → weiterfahren.
        XCTAssertEqual(
            zoomEffects(machine.send(track(box(0.5, 0.5)))), [.setZoom(2, animated: true)])
    }

    func testNoZoomFlickerWithNoiseBetweenThresholds() {
        var (machine, effects) = guiding(at: box(0.5, 0.5), desiredZoom: 2)
        XCTAssertEqual(zoomEffects(effects).count, 1)
        machine.send(.zoomChanged(1.2))

        // Abstand schwankt zwischen 0,041 und 0,069: weder anhalten noch neu starten.
        var generator = SeededGenerator(seed: 7)
        var all: [GuideEffect] = []
        for _ in 0..<500 {
            let offset = Double.random(in: 0.041...0.069, using: &generator)
            let angle = Double.random(in: 0..<(2 * .pi), using: &generator)
            all += machine.send(track(box(0.5 + offset * cos(angle), 0.5 + offset * sin(angle))))
        }
        XCTAssertEqual(zoomEffects(all), [])
    }

    func testReachingZoomMakesReadyWithoutFurtherZoomCommands() {
        var (machine, _) = guiding(at: box(0.5, 0.5, size: 0.4), desiredZoom: 2)
        var all: [GuideEffect] = []
        for zoom in stride(from: 1.1, through: 2.0, by: 0.1) {
            all += machine.send(.zoomChanged(zoom))
        }
        XCTAssertTrue(machine.phase.isReadyPhase)
        XCTAssertEqual(zoomEffects(all), [])
        XCTAssertEqual(all.filter { $0 == .hapticSuccess }.count, 1)
    }

    func testNoZoomWhenAlreadyAtDesiredZoom() {
        let (machine, effects) = guiding(at: box(0.5, 0.5), desiredZoom: 1.05)
        XCTAssertEqual(zoomEffects(effects), [])
        XCTAssertTrue(machine.phase.isReadyPhase)
    }

    func testLossDuringZoomHolds() {
        var (machine, _) = guiding(at: box(0.5, 0.5), desiredZoom: 3)
        machine.send(.zoomChanged(1.5))
        let effects = machine.send(
            .tracking(TrackingSample(generation: 1, rect: nil, confidence: 0, timestamp: 1)))
        XCTAssertEqual(zoomEffects(effects), [.setZoom(1.5, animated: false)])
    }

    func testCancelReturnsToManualZoom() {
        var (machine, _) = guiding(at: box(0.5, 0.5), desiredZoom: 2)
        machine.send(.zoomChanged(1.6))
        let effects = machine.send(.cancelTapped)
        XCTAssertEqual(effects, [.stopTracking, .setZoom(1, animated: true)])
        XCTAssertEqual(machine.phase, .idle)
    }

    func testCancelWithoutZoomChangeLeavesZoom() {
        var (machine, _) = guiding(at: box(0.7, 0.5), desiredZoom: 2)
        XCTAssertEqual(machine.send(.cancelTapped), [.stopTracking])
    }

    func testRescanKeepsOriginalManualZoom() {
        var (machine, _) = guiding(at: box(0.5, 0.5, size: 0.4), desiredZoom: 2)
        machine.send(.zoomChanged(2))
        XCTAssertTrue(machine.phase.isReadyPhase)

        // ↻ beim Zoom 2: × danach führt trotzdem zum Ausgangszoom 1 zurück.
        machine.send(.scanTapped)
        // Während der neuen Analyse läuft kein Tracking, also nur der Zoom zurück.
        XCTAssertEqual(machine.send(.cancelTapped), [.setZoom(1, animated: true)])
    }

    func testRescanDuringZoomHoldsBeforeNewAnalysis() {
        var (machine, _) = guiding(at: box(0.5, 0.5), desiredZoom: 3)
        machine.send(.zoomChanged(1.4))
        XCTAssertEqual(
            machine.send(.scanTapped),
            [.stopTracking, .setZoom(1.4, animated: false), .startAnalysis(generation: 2)])
    }

    func testShutterForgetsManualZoom() {
        var (machine, _) = guiding(at: box(0.5, 0.5), desiredZoom: 2)
        machine.send(.zoomChanged(1.5))
        machine.send(.shutterTapped)
        machine.send(.captureFinished)
        machine.send(.scanTapped)
        // Neuer Ausgangszoom ist 1,5.
        XCTAssertEqual(machine.send(.cancelTapped), [])
    }
}

// MARK: - Textschlüssel

final class GuideTextKeyTests: XCTestCase {
    func testEveryDirectionHasOwnKey() {
        let keys = GuideDirection.allCases.map(\.hintKey)
        XCTAssertEqual(Set(keys).count, 8)
        XCTAssertEqual(GuideDirection.downRight.hintKey, "guide.move.downRight")
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix("guide.move.") })
    }

    func testTextKeyFollowsPhase() {
        var (machine, _) = guiding(at: box(0.8, 0.8), desiredZoom: 1)
        XCTAssertEqual(machine.viewState.textKey, "guide.move.downRight")

        machine.send(track(box(0.2, 0.5)))
        XCTAssertEqual(machine.viewState.textKey, "guide.move.left")

        machine.send(track(box(0.5, 0.5)))
        XCTAssertEqual(machine.viewState.textKey, "guide.light.golden")

        machine.send(.cancelTapped)
        XCTAssertEqual(machine.viewState.textKey, "guide.idle")
    }

    func testEveryDirectionReachableFromViewState() {
        let positions: [(Double, Double, GuideDirection)] = [
            (0.5, 0.2, .up), (0.5, 0.8, .down), (0.2, 0.5, .left), (0.8, 0.5, .right),
            (0.2, 0.2, .upLeft), (0.8, 0.2, .upRight), (0.2, 0.8, .downLeft),
            (0.8, 0.8, .downRight),
        ]
        for (x, y, expected) in positions {
            let (machine, _) = guiding(at: box(x, y), desiredZoom: 1)
            XCTAssertEqual(machine.viewState.direction, expected)
            XCTAssertEqual(machine.viewState.textKey, expected.hintKey)
        }
    }

    func testCenteredButNotZoomedShowsFramingText() {
        let (machine, _) = guiding(at: box(0.5, 0.5), desiredZoom: 2)
        XCTAssertEqual(machine.viewState.textKey, "guide.framing")
    }
}

extension GuidePhase {
    fileprivate var isReadyPhase: Bool { if case .ready = self { true } else { false } }
}

/// Reproduzierbarer Zufall für Rauschtests.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
