import CameraKit
import SceneGuide
import XCTest

// Hilfen
private func rect(_ x: Double, _ y: Double, size: Double = 0.3) -> NormRect {
    NormRect(center: NormPoint(x: x, y: y), width: size, height: size * 4 / 3)
}

private func suggestion(
    at center: NormRect,
    desiredZoom: Double = 1,
    analysisZoom: Double = 1
) -> SceneSuggestion {
    SceneSuggestion(
        subject: "sonnige palmen",
        rect: center,
        analysisZoom: analysisZoom,
        desiredZoom: desiredZoom,
        lightHintKey: "guide.light.golden"
    )
}

private func sample(
    _ generation: Int, _ rect: NormRect?, confidence: Double = 0.9, at time: TimeInterval = 0
) -> GuideEvent {
    .tracking(
        TrackingSample(generation: generation, rect: rect, confidence: confidence, timestamp: time))
}

extension GuidePhase {
    fileprivate var isReady: Bool { if case .ready = self { true } else { false } }
    fileprivate var isGuiding: Bool { if case .guiding = self { true } else { false } }
    fileprivate var isLost: Bool { if case .lost = self { true } else { false } }
    fileprivate var lossToken: Int? { if case .lost(_, let token) = self { token } else { nil } }
}

/// Startet einen Scan und liefert ein Ziel an `center`.
private func machineGuiding(to center: NormRect, desiredZoom: Double = 1, zoom: Double = 1)
    -> GuideStateMachine
{
    var machine = GuideStateMachine(zoom: zoom)
    machine.send(.scanTapped)
    machine.send(
        .analysisFinished(
            generation: 1, suggestion(at: center, desiredZoom: desiredZoom, analysisZoom: zoom)))
    return machine
}

// MARK: - Zustandsautomat

final class GuideStateMachineTests: XCTestCase {
    func testInvalidSuggestionFailsBeforeTrackingAndAllowsRetry() {
        let center = rect(0.5, 0.5)
        for invalid in [suggestion(at: center, analysisZoom: 0),
                        suggestion(at: center, analysisZoom: .leastNonzeroMagnitude),
                        suggestion(at: center, desiredZoom: .nan),
                        suggestion(at: center, desiredZoom: .infinity),
                        suggestion(at: rect(.nan, 0.5))] {
            var machine = GuideStateMachine()
            machine.send(.scanTapped)
            XCTAssertEqual(machine.send(.analysisFinished(generation: 1, invalid)), [.stopTracking])
            XCTAssertEqual(machine.phase, .failed(generation: 1, reason: .analysisFailed))
            XCTAssertEqual(machine.send(.scanTapped), [.startAnalysis(generation: 2)])
        }
    }

    func testInvalidZoomDoesNotCorruptSubsequentProjection() {
        XCTAssertEqual(GuideStateMachine(zoom: .nan).zoom, 1)
        var machine = machineGuiding(to: rect(0.3, 0.5))
        let before = machine.phase
        XCTAssertEqual(machine.send(.zoomChanged(.infinity)), [])
        XCTAssertEqual(machine.phase, before)
        XCTAssertEqual(machine.zoom, 1)
        machine.send(.zoomChanged(2))
        guard case .guiding(let target) = machine.phase else { return XCTFail() }
        XCTAssertEqual(target.rect.center.x, 0.1, accuracy: 1e-9)
    }

    func testScanStartsAnalysisAndShowsCancel() {
        var machine = GuideStateMachine()
        XCTAssertEqual(machine.viewState.button, .scan)
        XCTAssertEqual(machine.viewState.hintKey, .idle)

        let effects = machine.send(.scanTapped)
        XCTAssertEqual(machine.phase, .scanning(generation: 1))
        XCTAssertEqual(effects, [.startAnalysis(generation: 1)])
        XCTAssertEqual(machine.viewState.button, .cancel)
        XCTAssertEqual(machine.viewState.hintKey, .scanning)
        XCTAssertEqual(machine.viewState.tone, .guiding)
    }

    func testAnalysisResultStartsTrackingAndGuides() {
        var machine = GuideStateMachine()
        machine.send(.scanTapped)
        let target = rect(0.72, 0.66)
        let effects = machine.send(.analysisFinished(generation: 1, suggestion(at: target)))

        XCTAssertTrue(machine.phase.isGuiding)
        XCTAssertEqual(effects, [.startTracking(generation: 1, rect: target)])
        let view = machine.viewState
        XCTAssertEqual(view.hintKey, .move)
        XCTAssertEqual(view.direction, .downRight)
        XCTAssertEqual(view.frameRect, target)
        XCTAssertEqual(view.subject, "sonnige palmen")
        XCTAssertFalse(view.showsReadyPill)
    }

    func testGuidanceFollowsSubjectAsCameraPansTowardIt() {
        var machine = machineGuiding(to: rect(0.8, 0.7))
        XCTAssertEqual(machine.viewState.direction, .downRight)

        let closer = rect(0.62, 0.58)
        machine.send(sample(1, closer))
        XCTAssertEqual(machine.viewState.frameRect, closer)
        XCTAssertEqual(machine.viewState.direction, .downRight)

        let opposite = rect(0.38, 0.42)
        machine.send(sample(1, opposite))
        XCTAssertEqual(machine.viewState.frameRect, opposite)
        XCTAssertEqual(machine.viewState.direction, .upLeft)

        let centered = rect(0.5, 0.5)
        machine.send(sample(1, centered))
        XCTAssertNil(machine.viewState.direction)
        XCTAssertTrue(machine.phase.isReady)
    }

    func testAnalysisAtOtherZoomIsScaledToCurrentZoom() {
        var machine = GuideStateMachine(zoom: 2)
        machine.send(.scanTapped)
        machine.send(
            .analysisFinished(generation: 1, suggestion(at: rect(0.6, 0.5), analysisZoom: 1)))
        guard case .guiding(let target) = machine.phase else { return XCTFail("\(machine.phase)") }
        XCTAssertEqual(target.rect.center.x, 0.7, accuracy: 1e-9)
    }

    func testAnalysisFailure() {
        var machine = GuideStateMachine()
        machine.send(.scanTapped)
        machine.send(.analysisFailed(generation: 1))
        XCTAssertEqual(machine.phase, .failed(generation: 1, reason: .analysisFailed))
        XCTAssertEqual(machine.viewState.hintKey, .failedAnalysis)
        XCTAssertEqual(machine.viewState.button, .scan)

        machine.send(.scanTapped)
        XCTAssertEqual(machine.phase, .scanning(generation: 2), "Neuer Scan ohne Neustart")
    }

    func testReadyWhenCenteredLevelAndZoomed() {
        var machine = machineGuiding(to: rect(0.7, 0.6))
        let effects = machine.send(sample(1, rect(0.51, 0.51)))
        XCTAssertTrue(machine.phase.isReady)
        XCTAssertEqual(effects, [.hapticSuccess])

        let view = machine.viewState
        XCTAssertNil(view.frameRect, "Rahmen blendet bei „bereit“ aus")
        XCTAssertTrue(view.showsReadyPill)
        XCTAssertEqual(view.tone, .success)
        XCTAssertEqual(view.button, .rescan)
        XCTAssertEqual(view.lightHintKey, "guide.light.golden")
    }

    func testCenteredButNotZoomedShowsFraming() {
        var machine = machineGuiding(to: rect(0.5, 0.5), desiredZoom: 2)
        XCTAssertTrue(machine.phase.isGuiding)
        XCTAssertEqual(machine.viewState.hintKey, .framing)
        XCTAssertNil(machine.viewState.direction)
        machine.send(.zoomChanged(2))
        XCTAssertTrue(machine.phase.isReady)
    }

    func testShutterHoldsIntermediateZoomBeforeCapture() {
        var machine = machineGuiding(to: rect(0.5, 0.5), desiredZoom: 2)
        machine.send(.zoomChanged(1.4))
        XCTAssertEqual(machine.send(.shutterTapped), [
            .stopTracking, .setZoom(1.4, animated: false), .capturePhoto
        ])
        XCTAssertEqual(machine.send(.shutterTapped), [])
    }

    func testRollHysteresis() {
        var machine = machineGuiding(to: rect(0.5, 0.5))
        machine.send(.motion(rollDegrees: 1.6))
        XCTAssertTrue(
            machine.phase.isReady, "War schon bereit, 1,6° liegt unter der Austrittsschwelle")

        machine = machineGuiding(to: rect(0.5, 0.5))
        machine.send(.motion(rollDegrees: 2.5))
        XCTAssertTrue(machine.phase.isReady)
        XCTAssertFalse(machine.viewState.isLevel)
        machine.send(.motion(rollDegrees: 3.1))
        XCTAssertTrue(machine.phase.isGuiding)
        machine.send(.motion(rollDegrees: 2.0))
        XCTAssertTrue(machine.phase.isGuiding, "Eintritt erst wieder bei ≤ 1,5°")
        machine.send(.motion(rollDegrees: -1.4))
        XCTAssertTrue(machine.phase.isReady)
        XCTAssertTrue(machine.viewState.isLevel)
    }

    /// Abgestimmt in PR #2: Zielzoom 2,0×, sonst ideale Werte.
    func testZoomHysteresis() {
        var machine = machineGuiding(to: rect(0.5, 0.5), desiredZoom: 2, zoom: 2)
        XCTAssertTrue(machine.phase.isReady, "2,0× → bereit")
        machine.send(.zoomChanged(2.20))
        XCTAssertTrue(machine.phase.isReady, "2,20× (10 %) → bleibt bereit")
        machine.send(.zoomChanged(2.26))
        XCTAssertTrue(machine.phase.isGuiding, "2,26× (13 %) → Führung")
        machine.send(.zoomChanged(2.14))
        XCTAssertTrue(machine.phase.isReady, "2,14× (7 %) → wieder bereit")
    }

    func testCenterHysteresisDoesNotFlicker() {
        // Abweichung schwankt zwischen Eintritts- (0,04) und Austrittsschwelle (0,07).
        var generator = SplitMix64(seed: 42)
        var ready = machineGuiding(to: rect(0.5, 0.5))
        XCTAssertTrue(ready.phase.isReady)
        var guiding = machineGuiding(to: rect(0.6, 0.5))
        XCTAssertTrue(guiding.phase.isGuiding)

        for _ in 0..<500 {
            let offset = 0.045 + generator.nextUnit() * 0.02
            let angle = generator.nextUnit() * 2 * Double.pi
            let center = rect(0.5 + offset * cos(angle), 0.5 + offset * sin(angle))
            ready.send(sample(1, center))
            guiding.send(sample(1, center))
            XCTAssertTrue(ready.phase.isReady)
            XCTAssertTrue(guiding.phase.isGuiding)
        }
    }

    /// Abgestimmt in PR #5: die Ausgaben, die C4 zeichnet, über die Neigungs-Hysterese hinweg.
    func testVisibleOutputsAcrossRollHysteresis() {
        var machine = machineGuiding(to: rect(0.5, 0.5), desiredZoom: 2, zoom: 2)
        XCTAssertTrue(machine.phase.isReady)

        machine.send(.motion(rollDegrees: 2))
        var view = machine.viewState
        XCTAssertTrue(view.showsReadyPill, "2°: Pille bleibt")
        XCTAssertFalse(view.isLevel, "2°: Wasserwaage nicht gerade")
        XCTAssertNil(view.frameRect)

        machine.send(.motion(rollDegrees: 3.1))
        view = machine.viewState
        XCTAssertFalse(view.showsReadyPill, "3,1°: Pille verschwindet")
        XCTAssertEqual(view.hintKey, .framing)
        XCTAssertNil(view.direction, "zentriert: kein Richtungspfeil")
        XCTAssertNotNil(view.frameRect, "Rahmen kehrt zurück")
        XCTAssertEqual(view.button, .cancel)

        machine.send(sample(1, nil))
        view = machine.viewState
        XCTAssertNil(view.frameRect, "Verlust: Rahmen weg im selben Schritt")
        XCTAssertFalse(view.showsReadyPill)
        XCTAssertEqual(view.hintKey, .lost)
    }

    func testLossEndsReadyInSameEvent() {
        var machine = machineGuiding(to: rect(0.5, 0.5))
        XCTAssertTrue(machine.phase.isReady)
        let effects = machine.send(sample(1, nil))
        XCTAssertTrue(machine.phase.isLost)
        XCTAssertFalse(machine.viewState.showsReadyPill)
        XCTAssertNil(machine.viewState.frameRect)
        XCTAssertEqual(machine.viewState.hintKey, .lost)
        XCTAssertEqual(effects, [.scheduleLossTimeout(token: 1, after: 1.0)])
    }

    func testInvalidTrackingCannotKeepOrRestoreReady() {
        let center = rect(0.5, 0.5)
        var machine = machineGuiding(to: center)
        XCTAssertTrue(machine.phase.isReady)
        let effects = machine.send(sample(1, center, confidence: .nan))
        XCTAssertEqual(effects, [.scheduleLossTimeout(token: 1, after: 1)])
        XCTAssertFalse(machine.viewState.showsReadyPill)
        for value in [Double.infinity, -.infinity, .nan] {
            machine.send(sample(1, center, confidence: value))
            XCTAssertTrue(machine.phase.isLost)
            var invalid = center
            invalid.x = value
            machine.send(sample(1, invalid))
            XCTAssertEqual(machine.phase.lossToken, 1)
        }
        machine.send(sample(1, center))
        XCTAssertTrue(machine.phase.isReady)
    }

    func testLossRules() {
        let configuration = GuideConfiguration()
        func lost(_ rect: NormRect?, confidence: Double = 0.9) -> Bool {
            TrackingSample(generation: 1, rect: rect, confidence: confidence, timestamp: 0).isLost(
                configuration)
        }
        XCTAssertTrue(lost(nil))
        XCTAssertTrue(lost(rect(0.5, 0.5), confidence: 0.29))
        XCTAssertFalse(lost(rect(0.5, 0.5), confidence: 0.3))
        XCTAssertFalse(lost(NormRect(x: 0.75, y: 0.2, width: 0.4, height: 0.4)), "62,5 % sichtbar")
        XCTAssertTrue(lost(NormRect(x: 0.84, y: 0.2, width: 0.4, height: 0.4)), "40 % sichtbar")
        XCTAssertTrue(
            lost(NormRect(x: 0.2, y: -0.3, width: 0.4, height: 0.5)), "40 % sichtbar oben")
    }

    func testPartlyOutsideFrameIsLostEvenThoughClampedWouldBeVisible() {
        var machine = machineGuiding(to: rect(0.7, 0.5))
        machine.send(sample(1, NormRect(x: 0.9, y: 0.3, width: 0.3, height: 0.4)))
        XCTAssertTrue(machine.phase.isLost)
    }

    func testReturnBeforeTimeoutMakesOldTokenIneffective() {
        var machine = machineGuiding(to: rect(0.5, 0.5))
        machine.send(sample(1, nil))
        let firstToken = machine.phase.lossToken
        XCTAssertNotNil(firstToken)

        machine.send(sample(1, rect(0.5, 0.5)))
        XCTAssertTrue(machine.phase.isReady)
        machine.send(.lossTimeoutElapsed(token: firstToken!))
        XCTAssertTrue(machine.phase.isReady, "Alte Frist nach Rückkehr wirkungslos")

        machine.send(sample(1, nil))
        let secondToken = machine.phase.lossToken
        XCTAssertNotEqual(secondToken, firstToken)
        machine.send(.lossTimeoutElapsed(token: firstToken!))
        XCTAssertTrue(machine.phase.isLost, "Alte Frist auch nach erneutem Verlust wirkungslos")
        machine.send(.lossTimeoutElapsed(token: secondToken!))
        XCTAssertEqual(machine.phase, .failed(generation: 1, reason: .subjectLost))
        XCTAssertEqual(machine.viewState.button, .scan)
    }

    func testStaleEventsFromPreviousScanAreIgnored() {
        var machine = machineGuiding(to: rect(0.7, 0.6))
        machine.send(.scanTapped)
        XCTAssertEqual(machine.phase, .scanning(generation: 2))

        machine.send(.analysisFinished(generation: 1, suggestion(at: rect(0.5, 0.5))))
        XCTAssertEqual(machine.phase, .scanning(generation: 2), "Verspätete Analyse von Scan 1")

        machine.send(.analysisFinished(generation: 2, suggestion(at: rect(0.5, 0.5))))
        XCTAssertTrue(machine.phase.isReady)
        let before = machine.phase
        machine.send(sample(1, nil))
        XCTAssertEqual(
            machine.phase, before, "Verspätetes tracking(1, nil) darf Scan 2 nicht verlieren")
        machine.send(sample(1, rect(0.9, 0.9)))
        XCTAssertEqual(machine.phase, before)
    }

    func testRescanWhileTrackingStopsTracking() {
        var machine = machineGuiding(to: rect(0.7, 0.6))
        let effects = machine.send(.scanTapped)
        XCTAssertEqual(effects, [.stopTracking, .startAnalysis(generation: 2)])
    }

    func testCancel() {
        var machine = machineGuiding(to: rect(0.7, 0.6))
        XCTAssertEqual(machine.send(.cancelTapped), [.stopTracking])
        XCTAssertEqual(machine.phase, .idle)
        machine.send(sample(1, rect(0.5, 0.5)))
        XCTAssertEqual(machine.phase, .idle)

        machine.send(.scanTapped)
        XCTAssertEqual(machine.send(.cancelTapped), [])
        machine.send(.analysisFinished(generation: 2, suggestion(at: rect(0.5, 0.5))))
        XCTAssertEqual(machine.phase, .idle, "Abgebrochener Scan liefert nichts mehr")
    }

    func testShutter() {
        var machine = machineGuiding(to: rect(0.5, 0.5))
        XCTAssertEqual(machine.send(.shutterTapped), [.stopTracking, .capturePhoto])
        XCTAssertEqual(machine.phase, .capturing)
        XCTAssertEqual(machine.viewState.button, .disabled)
        XCTAssertEqual(machine.send(.scanTapped), [])
        XCTAssertEqual(machine.send(.shutterTapped), [])
        machine.send(.captureFinished)
        XCTAssertEqual(machine.phase, .idle)

        var idle = GuideStateMachine()
        XCTAssertEqual(idle.send(.shutterTapped), [.capturePhoto], "Auslösen ohne Scan")
    }

    func testDirections() {
        let deadZone = 0.02
        XCTAssertNil(GuideDirection.toward(NormPoint(x: 0.51, y: 0.49), deadZone: deadZone))
        XCTAssertEqual(GuideDirection.toward(NormPoint(x: 0.8, y: 0.5), deadZone: deadZone), .right)
        XCTAssertEqual(GuideDirection.toward(NormPoint(x: 0.2, y: 0.5), deadZone: deadZone), .left)
        XCTAssertEqual(GuideDirection.toward(NormPoint(x: 0.5, y: 0.2), deadZone: deadZone), .up)
        XCTAssertEqual(GuideDirection.toward(NormPoint(x: 0.5, y: 0.8), deadZone: deadZone), .down)
        XCTAssertEqual(
            GuideDirection.toward(NormPoint(x: 0.8, y: 0.8), deadZone: deadZone), .downRight)
        XCTAssertEqual(
            GuideDirection.toward(NormPoint(x: 0.2, y: 0.2), deadZone: deadZone), .upLeft)
        XCTAssertEqual(
            GuideDirection.toward(NormPoint(x: 0.8, y: 0.2), deadZone: deadZone), .upRight)
        XCTAssertEqual(
            GuideDirection.toward(NormPoint(x: 0.2, y: 0.8), deadZone: deadZone), .downLeft)
    }

    func testCoordinateMapper() {
        let vision = CoordinateMapper.fromVision(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
        XCTAssertEqual(vision.y, 0.4, accuracy: 1e-12, "Ursprung unten links → oben links")
        let back = CoordinateMapper.toVision(vision)
        XCTAssertEqual(back.y, 0.2, accuracy: 1e-12)

        let screen = CoordinateMapper.toViewfinder(
            NormRect(x: 0.5, y: 0.25, width: 0.5, height: 0.5),
            viewfinderOrigin: (20, 100), viewfinderSize: (400, 533))
        XCTAssertEqual(screen.x, 220, accuracy: 1e-9)
        XCTAssertEqual(screen.y, 233.25, accuracy: 1e-9)
        let norm = CoordinateMapper.fromViewfinder(
            x: screen.x, y: screen.y, width: screen.width, height: screen.height,
            viewfinderOrigin: (20, 100), viewfinderSize: (400, 533))
        XCTAssertEqual(norm.x, 0.5, accuracy: 1e-12)
        XCTAssertEqual(norm.y, 0.25, accuracy: 1e-12)
    }

    // MARK: Zweiter Scan-Hinweis (SCREENS.md S1, Freigabe 2026-12-18)

    func testScanHintSwitchesToHoldStill() {
        var machine = GuideStateMachine()
        _ = machine.send(.scanTapped)
        XCTAssertEqual(machine.viewState.hintKey, .scanning)
        XCTAssertEqual(machine.send(.scanHintElapsed(generation: 1)), [])
        XCTAssertEqual(machine.viewState.hintKey, .scanningHold)
        XCTAssertEqual(machine.viewState.button, .cancel)
    }

    func testCaptureInterruptsScanAndLateSuggestionCannotEnterNextScan() {
        var machine = GuideStateMachine()
        _ = machine.send(.scanTapped)
        _ = machine.send(.scanHintElapsed(generation: 1))
        XCTAssertEqual(machine.send(.shutterTapped), [.capturePhoto])
        XCTAssertEqual(machine.phase, .capturing)
        _ = machine.send(.captureFinished)
        XCTAssertEqual(machine.phase, .idle)
        _ = machine.send(.scanTapped)
        let late = suggestion(at: rect(0.5, 0.5))
        XCTAssertEqual(machine.send(.analysisFinished(generation: 1, late)), [])
        XCTAssertEqual(machine.phase, .scanning(generation: 2))
        XCTAssertEqual(machine.viewState.hintKey, .scanning)
    }

    func testStaleScanHintIsIgnored() {
        var machine = GuideStateMachine()
        _ = machine.send(.scanTapped)
        _ = machine.send(.cancelTapped)
        _ = machine.send(.scanTapped)  // Generation 2
        _ = machine.send(.scanHintElapsed(generation: 1))
        XCTAssertEqual(machine.viewState.hintKey, .scanning)
    }

    func testRescanStartsWithFirstHintAgain() {
        var machine = GuideStateMachine()
        _ = machine.send(.scanTapped)
        _ = machine.send(.scanHintElapsed(generation: 1))
        _ = machine.send(.analysisFailed(generation: 1))
        _ = machine.send(.scanTapped)
        XCTAssertEqual(machine.viewState.hintKey, .scanning)
    }

    func testScanHintAfterAnalysisHasNoEffect() {
        var machine = GuideStateMachine()
        _ = machine.send(.scanTapped)
        _ = machine.send(.analysisFinished(generation: 1, suggestion(at: rect(0.5, 0.5))))
        let before = machine.phase
        _ = machine.send(.scanHintElapsed(generation: 1))
        XCTAssertEqual(machine.phase, before)
        XCTAssertNotEqual(machine.viewState.hintKey, .scanningHold)
    }
}

// MARK: - Controller mit Testuhr

final class GuideControllerTests: XCTestCase {

    @MainActor
    func testScanHintAppearsAfterTwoSeconds() async {
        let clock = ManualGuideClock()
        let controller = GuideController(clock: clock)
        controller.send(.scanTapped)
        XCTAssertEqual(clock.pendingCount, 1, "Nur die Frist für den zweiten Hinweis")
        clock.advance(by: 1.9)
        XCTAssertEqual(controller.viewState.hintKey, .scanning)
        clock.advance(by: 0.1)
        XCTAssertEqual(controller.viewState.hintKey, .scanningHold)
        controller.send(.analysisFinished(generation: 1, suggestion(at: rect(0.5, 0.5))))
        XCTAssertNotEqual(controller.viewState.hintKey, .scanningHold)
    }

    @MainActor
    func testScanHintTimerEndsWithScan() async {
        let clock = ManualGuideClock()
        let controller = GuideController(clock: clock)
        controller.send(.scanTapped)
        controller.send(.analysisFinished(generation: 1, suggestion(at: rect(0.5, 0.5))))
        XCTAssertEqual(clock.pendingCount, 0, "Kein Hinweis-Timer nach dem Scan")
    }

    @MainActor
    func testScanHintTimerRestartsOnRescan() async {
        let clock = ManualGuideClock()
        let controller = GuideController(clock: clock)
        controller.send(.scanTapped)
        clock.advance(by: 1.5)
        controller.send(.cancelTapped)
        controller.send(.scanTapped)
        clock.advance(by: 1.0)  // 2,5 s seit dem ersten, 1,0 s seit dem zweiten Scan
        XCTAssertEqual(controller.viewState.hintKey, .scanning)
        clock.advance(by: 1.0)
        XCTAssertEqual(controller.viewState.hintKey, .scanningHold)
    }
    /// Der abgestimmte Ablauf aus PR #2, Schritt für Schritt.
    @MainActor
    func testAgreedScenario() async {
        let clock = ManualGuideClock()
        let controller = GuideController(clock: clock)
        var effects: [GuideEffect] = []
        controller.onEffect = { effects.append($0) }

        // 1. Scan
        controller.send(.scanTapped)
        XCTAssertEqual(controller.phase, .scanning(generation: 1))
        XCTAssertEqual(effects, [.startAnalysis(generation: 1)])

        // 2. Motiv rechts unten
        clock.advance(to: 0.4)
        controller.send(.analysisFinished(generation: 1, suggestion(at: rect(0.72, 0.66))))
        XCTAssertTrue(controller.phase.isGuiding)
        XCTAssertEqual(controller.viewState.direction, .downRight)

        // 3. Schwenk zur Mitte, leicht geneigt
        controller.send(.motion(rollDegrees: 0.5))
        for index in 1...10 {
            clock.advance(to: 0.4 + 0.1 * Double(index))
            let progress = Double(index) / 10
            controller.send(
                sample(1, rect(0.72 - 0.22 * progress, 0.66 - 0.16 * progress), at: clock.now))
        }
        XCTAssertTrue(controller.phase.isReady)
        XCTAssertTrue(effects.contains(.hapticSuccess))

        // 4. Motiv verloren: „bereit“ endet sofort
        clock.advance(to: 1.6)
        controller.send(sample(1, nil, at: 1.6))
        XCTAssertTrue(controller.phase.isLost)
        XCTAssertFalse(controller.viewState.showsReadyPill)

        // 5. Keine Kamerabilder mehr: nach 1 s Fehler
        clock.advance(to: 2.59)
        XCTAssertTrue(controller.phase.isLost)
        clock.advance(to: 2.6)
        XCTAssertEqual(controller.phase, .failed(generation: 1, reason: .subjectLost))
        XCTAssertEqual(controller.viewState.button, .scan)
        XCTAssertEqual(effects.last, .stopTracking)

        // 6. Neuer Scan; verspätete Analyse von Scan 1 wird ignoriert
        clock.advance(to: 2.8)
        controller.send(.scanTapped)
        XCTAssertEqual(controller.phase, .scanning(generation: 2))
        controller.send(.analysisFinished(generation: 1, suggestion(at: rect(0.5, 0.5))))
        XCTAssertEqual(controller.phase, .scanning(generation: 2))
    }

    @MainActor
    func testTimeoutFiresWithoutFrames() async {
        let clock = ManualGuideClock()
        let controller = GuideController(clock: clock)
        controller.send(.scanTapped)
        controller.send(.analysisFinished(generation: 1, suggestion(at: rect(0.5, 0.5))))
        controller.send(sample(1, nil))
        XCTAssertEqual(clock.pendingCount, 1)
        clock.advance(by: 1.0)
        XCTAssertEqual(controller.phase, .failed(generation: 1, reason: .subjectLost))
        XCTAssertEqual(clock.pendingCount, 0)
    }

    @MainActor
    func testLeavingLostCancelsDeadlineImmediately() async {
        for event in [GuideEvent.cancelTapped, .shutterTapped, .scanTapped] {
            let clock = ManualGuideClock()
            let controller = GuideController(clock: clock)
            controller.send(.scanTapped)
            controller.send(.analysisFinished(generation: 1, suggestion(at: rect(0.5, 0.5))))
            controller.send(sample(1, nil))
            XCTAssertEqual(clock.pendingCount, 1)
            controller.send(event)
            if case .scanning = controller.phase {
                XCTAssertEqual(clock.pendingCount, 1, "Nur der zweite Scan-Hinweis bleibt geplant")
                clock.advance(by: 2)
                XCTAssertEqual(controller.viewState.hintKey, .scanningHold)
            } else {
                XCTAssertEqual(clock.pendingCount, 0, "Veraltete Frist nach \(event)")
            }
        }
    }

    @MainActor
    func testReturnAfter0_9sThenLossAgain() async {
        let clock = ManualGuideClock()
        let controller = GuideController(clock: clock)
        controller.send(.scanTapped)
        controller.send(.analysisFinished(generation: 1, suggestion(at: rect(0.5, 0.5))))

        controller.send(sample(1, nil))  // t = 0, Frist bis 1,0
        clock.advance(to: 0.9)
        controller.send(sample(1, rect(0.5, 0.5)))
        XCTAssertTrue(controller.phase.isReady)

        XCTAssertEqual(clock.pendingCount, 0, "Keine Frist nach Rückkehr des Motivs")
        clock.advance(to: 1.0)
        XCTAssertTrue(controller.phase.isReady, "Alte Frist ohne Wirkung")

        clock.advance(to: 1.2)
        controller.send(sample(1, nil))  // neue Frist bis 2,2
        clock.advance(to: 2.1)
        XCTAssertTrue(controller.phase.isLost)
        clock.advance(to: 2.2)
        XCTAssertEqual(controller.phase, .failed(generation: 1, reason: .subjectLost))
    }

    @MainActor
    func testDemoFeed() async {
        let clock = ManualGuideClock()
        let controller = GuideController(clock: clock)
        let phases = FakeSceneFeed.sunsetDemo().play(on: controller, clock: clock, until: 3.0)
        XCTAssertTrue(phases.contains { $0.isGuiding })
        XCTAssertTrue(phases.contains { $0.isReady })
        XCTAssertTrue(phases.last?.isLost ?? false)
        XCTAssertEqual(controller.phase, .failed(generation: 1, reason: .subjectLost))
    }
}

/// Kleiner deterministischer Zufallsgenerator für reproduzierbare Rauschtests.
private struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func nextUnit() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
