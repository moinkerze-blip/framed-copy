import XCTest

final class CameraUITests: XCTestCase {
    @MainActor
    private func launchDemo(vision: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = vision ? ["--demo-camera", "--vision-demo"] : ["--demo-camera"]
        app.launch()
        XCTAssertTrue(app.buttons["camera.scan"].waitForExistence(timeout: 30), visibleState(of: app))
        return app
    }

    /// Failure message only: tells a camera that is still starting from an error or an empty screen.
    @MainActor
    private func visibleState(of app: XCUIApplication) -> String {
        let texts = app.staticTexts.allElementsBoundByIndex.prefix(8).map(\.label)
        return "App-Zustand \(app.state.rawValue), sichtbare Texte: \(texts)"
    }

    @MainActor
    func testCameraPreviewCanRetryAfterRenderFailures() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-camera-render-retry"]
        app.launch()
        let retry = app.buttons["Erneut versuchen"]
        guard retry.waitForExistence(timeout: 30) else {
            return XCTFail(visibleState(of: app))
        }
        let scan = app.buttons["camera.scan"]
        XCTAssertFalse(scan.exists)
        retry.tap()
        XCTAssertTrue(scan.waitForExistence(timeout: 30), visibleState(of: app))
        XCTAssertFalse(retry.exists)

        // Restoring the scan control alone does not prove the restarted session can capture.
        let shutter = app.buttons["camera.shutter"]
        guard shutter.waitForExistence(timeout: 10), shutter.isEnabled else {
            return XCTFail(visibleState(of: app))
        }
        shutter.tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        guard preview.waitForExistence(timeout: 30) else {
            let state = shutter.exists ? (shutter.isEnabled ? "aktiv" : "gesperrt") : "fehlt"
            return XCTFail("Vorschau nach 30 s nicht sichtbar. camera.shutter \(state). \(visibleState(of: app))")
        }
        XCTAssertEqual(preview.label, "Aufgenommenes Foto")
    }

    @MainActor
    func testDeniedCameraOffersSettingsWithoutCaptureControls() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-camera-denied"]
        app.launch()
        let settings = app.buttons["Einstellungen öffnen"]
        guard settings.waitForExistence(timeout: 15) else { return XCTFail(visibleState(of: app)) }
        let explanation = app.staticTexts["Erlaube den Kamerazugriff, um dein Motiv im Sucher zu sehen."]
        XCTAssertTrue(explanation.exists)
        XCTAssertTrue(settings.isHittable)
        XCTAssertFalse(explanation.frame.intersects(settings.frame))
        for identifier in ["camera.shutter", "camera.scan", "camera.timer"] {
            XCTAssertFalse(app.buttons[identifier].exists, identifier)
        }
        snapshot(app, name: "Sucher – Kamerazugriff verweigert")
    }

    @MainActor
    func testLaunchShowsCameraRoot() {
        let app = launchDemo()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(shutter.frame.maxY, app.frame.maxY - 8,
                                 "Der Auslöser muss ohne Scrollen vollständig sichtbar sein.")
        XCTAssertLessThanOrEqual(app.buttons["camera.scan"].frame.maxY, app.frame.maxY - 8)
        XCTAssertTrue(app.descendants(matching: .any)["camera.root"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["camera.scan"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["camera.scan"].label, "Szene scannen")
        XCTAssertTrue(app.staticTexts["Simulator · Demo"].exists)
        XCTAssertEqual(app.state, .runningForeground)
        let level = app.descendants(matching: .any)["camera.level"]
        XCTAssertTrue(level.waitForExistence(timeout: 10))
        XCTAssertEqual(level.label, "Wasserwaage")
        let angle = level.value as? String
        XCTAssertEqual(angle?.replacingOccurrences(of: ",", with: "."), "0.0°")
        let zoom = app.buttons["camera.zoom.1.0"]
        XCTAssertTrue(zoom.waitForExistence(timeout: 5))
        XCTAssertTrue(zoom.isSelected)
        XCTAssertFalse(zoom.isEnabled)
        XCTAssertFalse(app.buttons["camera.flash"].exists)
        XCTAssertFalse(app.buttons["camera.zoom.2.0"].exists)
        let controls = ["camera.shutter", "camera.scan", "camera.timer", "camera.settings"]
        var frames: [String: CGRect] = [:]
        for identifier in controls {
            let button = app.buttons[identifier]
            guard button.exists else {
                XCTFail("Fehlendes Bedienelement \(identifier)")
                continue
            }
            let frame = button.frame
            XCTAssertTrue(button.isEnabled && button.isHittable, identifier)
            XCTAssertTrue(!frame.isEmpty && app.frame.contains(frame), "\(identifier) außerhalb des Fensters: \(frame)")
            for (other, bounds) in frames {
                XCTAssertTrue(frame.intersection(bounds).isEmpty, "\(identifier) überlappt \(other)")
            }
            frames[identifier] = frame
        }
        snapshot(app, name: "Sucher – Leerlauf")
    }

    @MainActor
    func testSettingsReturnToViewfinder() {
        let app = launchDemo()
        let settings = app.buttons["camera.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let done = app.buttons["settings.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["settings.permissions"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["settings.version"].exists)
        for id in ["settings.cameraAccess", "settings.photoAddAccess"] {
            let row = app.descendants(matching: .any)[id]
            XCTAssertTrue(row.exists)
            XCTAssertTrue(row.isHittable)
            XCTAssertEqual((row.value as? String) == "Simuliert", id == "settings.cameraAccess")
        }
        XCTAssertEqual(app.alerts.count, 0)
        XCTAssertEqual(done.label, "Fertig")
        XCTAssertTrue(done.isHittable)
        XCTAssertTrue(app.navigationBars["Einstellungen"].exists)
        snapshot(app, name: "Einstellungen – Dunkelmodus")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["camera.shutter"].isHittable)
    }

    @MainActor
    func testSimulatedLibraryIsMarkedInSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-denied"]
        app.launch()
        let settings = app.buttons["camera.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 30))
        settings.tap()
        let photos = app.descendants(matching: .any)["settings.photoAddAccess"]
        XCTAssertTrue(photos.waitForExistence(timeout: 5))
        XCTAssertEqual(photos.value as? String, "Simuliert")
    }

    @MainActor
    func testVisionScanOnVideoReturnsAResultAndCanRestart() {
        let app = launchDemo(vision: true)
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        let hint = app.staticTexts["guide.hint"]
        let idle = "Tippe unten rechts, um eine Szene zu scannen"
        let pending = [idle, "Suche dein Motiv…", "Halte still für das beste Ergebnis", ""]
        let finished = NSPredicate(format: "exists == true AND NOT (label IN %@)", pending as NSArray)

        for attempt in 1...2 {
            if attempt == 2 {
                backgroundAndResume(app)
                guard scan.waitForExistence(timeout: 10), hint.label == idle else {
                    return XCTFail("Der Sucher ist nach der Rückkehr nicht im Leerlauf.")
                }
            }
            scan.tap()
            let result = XCTNSPredicateExpectation(predicate: finished, object: hint)
            guard XCTWaiter.wait(for: [result], timeout: 20) == .completed else {
                return XCTFail("Vision-Scan \(attempt) blieb ohne Ergebnis.")
            }
            XCTAssertTrue(app.buttons["camera.shutter"].isEnabled)
        }
    }

    @MainActor
    func testManualFrameWaitsForConfirmationAndCanBeAdjusted() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-manual-frame"]
        app.launch()
        XCTAssertTrue(app.buttons["camera.scan"].waitForExistence(timeout: 30))
        let finder = app
        let start = finder.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.25))
        let end = finder.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.45))
        start.press(forDuration: 0.1, thenDragTo: end)
        let accept = app.buttons["manual.accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5))
        func dimensions() -> [Double] {
            (accept.value as? String ?? "").components(separatedBy: " × ").compactMap(Double.init)
        }
        let before = dimensions()
        XCTAssertEqual(before.count, 2)
        let right = finder.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.35))
        right.press(forDuration: 0.1, thenDragTo: finder.coordinate(withNormalizedOffset: CGVector(dx: 0.54, dy: 0.35)))
        let after = dimensions()
        guard before.count == 2, after.count == 2 else { return XCTFail("Rahmenmaße fehlen") }
        XCTAssertLessThan(after[0], before[0])
        XCTAssertEqual(after[1], before[1], accuracy: 0.01)
        XCTAssertTrue(accept.exists)
        let middle = finder.coordinate(withNormalizedOffset: CGVector(dx: 0.39, dy: 0.35))
        middle.press(forDuration: 0.1, thenDragTo: finder.coordinate(withNormalizedOffset: CGVector(dx: 0.47, dy: 0.40)))
        XCTAssertEqual(dimensions(), after)
        snapshot(app, name: "Sucher – Manueller Rahmen bearbeitbar")
        app.buttons["manual.reject"].tap()
        XCTAssertTrue(accept.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["camera.shutter"].isEnabled)
    }

    @MainActor
    private func startHeldScan(_ scan: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        scan.tap()
        // Allow the accessibility tree to update without sending a second tap.
        let label = labelAfterWaiting(for: "Scan abbrechen", on: scan, timeout: 5)
        guard label == "Scan abbrechen" else {
            XCTFail("Nach dem Scan-Tipp fehlt „Scan abbrechen“ (Taste: \(label))", file: file, line: line)
            return false
        }
        return true
    }

    /// Only for states that stay until the test acts. On a stalled runner the waiter may evaluate just once
    /// before its timeout, so the label is read once more afterwards.
    @MainActor
    private func labelAfterWaiting(for expected: String, on element: XCUIElement, timeout: TimeInterval) -> String {
        let reached = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", expected), object: element
        )
        if XCTWaiter.wait(for: [reached], timeout: timeout) == .completed { return expected }
        return element.exists ? element.label : "fehlt"
    }

    @MainActor
    private func waitForHeldGuidance(_ hint: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let expected = "Schwenke nach rechts"
        let actual = labelAfterWaiting(for: expected, on: hint, timeout: 10)
        guard actual == expected else {
            XCTFail("Führung erwartet „\(expected)“, angezeigt „\(actual)“", file: file, line: line)
            return false
        }
        return true
    }

    @MainActor
    func testSlowScanCanBeCancelledAndRestarted() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--hold-guidance-frame", "--test-slow-demo-scan"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        guard scan.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
        let hint = app.staticTexts["guide.hint"]
        guard hint.waitForExistence(timeout: 10) else { return XCTFail(visibleState(of: app)) }
        let idle = hint.label
        guard startHeldScan(scan) else { return }
        let hold = "Halte still für das beste Ergebnis"
        XCTAssertEqual(labelAfterWaiting(for: hold, on: hint, timeout: 10), hold)
        XCTAssertTrue(app.frame.contains(hint.frame))
        XCTAssertTrue(scan.isEnabled && scan.isHittable)
        XCTAssertFalse(hint.frame.intersects(scan.frame))
        snapshot(app, name: "Sucher – Laufende Analyse")

        scan.tap()
        XCTAssertEqual(labelAfterWaiting(for: idle, on: hint, timeout: 10), idle)
        XCTAssertEqual(scan.label, "Szene scannen")
        guard startHeldScan(scan) else { return }
        XCTAssertTrue(waitForHeldGuidance(hint))
    }

    @MainActor
    func testShutterDuringSlowScanOpensOriginalAndAllowsFreshScan() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--hold-guidance-frame", "--test-slow-demo-scan"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        let hint = app.staticTexts["guide.hint"]
        guard scan.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
        guard startHeldScan(scan) else { return }
        let hold = "Halte still für das beste Ergebnis"
        XCTAssertEqual(labelAfterWaiting(for: hold, on: hint, timeout: 10), hold)

        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.isEnabled && shutter.isHittable)
        shutter.tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        guard preview.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
        XCTAssertEqual(preview.value as? String, "Original")
        XCTAssertTrue(app.buttons["look.original"].isSelected)
        XCTAssertFalse(app.buttons["editor.undo"].isEnabled)
        app.buttons["photo.discard"].tap()

        guard scan.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
        XCTAssertEqual(scan.label, "Szene scannen")
        guard startHeldScan(scan) else { return }
        XCTAssertTrue(waitForHeldGuidance(hint))
    }

    @MainActor
    func testAnalysisFailureAllowsFreshScan() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--hold-guidance-frame", "--test-analysis-retry"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        guard scan.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
        let hint = app.staticTexts["guide.hint"]
        scan.tap()
        let failed = "Kein Motiv gefunden. Versuch es noch mal."
        XCTAssertEqual(labelAfterWaiting(for: failed, on: hint, timeout: 10), failed)
        XCTAssertEqual(scan.label, "Szene scannen")
        XCTAssertTrue(scan.isHittable)
        XCTAssertFalse(app.staticTexts["guide.ready"].exists)
        snapshot(app, name: "Sucher – Kein Motiv gefunden")

        guard startHeldScan(scan) else { return }
        XCTAssertTrue(waitForHeldGuidance(hint))
    }

    @MainActor
    func testGuidanceToRightAndCancel() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--hold-guidance-frame"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 30))
        let hint = app.staticTexts["guide.hint"]
        let idle = hint.label
        guard startHeldScan(scan) else { return }
        XCTAssertFalse(app.buttons["proposal.accept"].exists)
        XCTAssertFalse(app.buttons["proposal.reject"].exists)
        guard waitForHeldGuidance(hint) else { return }
        XCTAssertEqual(scan.label, "Scan abbrechen")
        XCTAssertFalse(app.staticTexts["guide.ready"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["camera.level"].exists)
        snapshot(app, name: "Sucher – Führung nach rechts")
        scan.tap()
        expectation(for: NSPredicate(format: "label == %@", idle), evaluatedWith: hint)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(scan.label, "Szene scannen")
    }

    @MainActor
    func testTemporarySubjectLossCanBeCancelled() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--hold-lost-frame"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        let hint = app.staticTexts["guide.hint"]
        guard scan.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
        let lost = "Motiv verloren – schwenke zurück"
        // A scan started during the two-second gap may find no subject. Retry only that case.
        for _ in 0..<3 {
            scan.tap()
            let result = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label IN %@", [lost, "Kein Motiv gefunden. Versuch es noch mal."] as NSArray),
                object: hint)
            // Same limit as testDemoReadyLossAndRescan: a loaded simulator may skip one occlusion.
            guard XCTWaiter.wait(for: [result], timeout: 26) == .completed else {
                return XCTFail(visibleState(of: app))
            }
            if hint.label == lost { break }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 2.1))
        }
        guard hint.label == lost else { return XCTFail(visibleState(of: app)) }
        XCTAssertFalse(app.staticTexts["guide.ready"].exists)
        XCTAssertTrue(app.frame.contains(hint.frame))
        XCTAssertEqual(scan.label, "Scan abbrechen")
        XCTAssertTrue(scan.isHittable)
        snapshot(app, name: "Sucher – Motiv kurz verloren")
        scan.tap()
        let idle = "Tippe unten rechts, um eine Szene zu scannen"
        XCTAssertEqual(labelAfterWaiting(for: idle, on: hint, timeout: 10), idle)
        XCTAssertEqual(scan.label, "Szene scannen")
    }

    @MainActor
    func testDemoReadyLossAndRescan() throws {
        let app = launchDemo()
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        let ready = app.staticTexts["guide.ready"]
        var captured: XCUIElementSnapshot?
        let reachedReady = scanUntilReady(app: app, scan: scan, ready: ready) {
            guard let state = try? app.snapshot(), self.find("guide.ready", in: state) != nil else {
                return false
            }
            captured = state
            return true
        }
        XCTAssertTrue(reachedReady)
        let state = try XCTUnwrap(captured)
        let badge = try XCTUnwrap(find("guide.ready", in: state))
        XCTAssertTrue(badge.label.hasSuffix(" · Bereit"))
        XCTAssertEqual(find("camera.scan", in: state)?.label, "Szene scannen")
        XCTAssertNotNil(find("camera.level", in: state), "Die Wasserwaage fehlt im Zustand Bereit.")
        let level = app.descendants(matching: .any)["camera.level"]
        snapshot(app, name: "Sucher – Bereit")
        let failed = NSPredicate(format: "label == %@", "Motiv aus dem Blick. Scanne neu.")
        let hint = app.staticTexts["guide.hint"]
        expectation(for: failed, evaluatedWith: hint)
        // The 12-second clip may skip the occlusion under simulator load.
        // Allow one more loop, still requiring the actual lost-subject message.
        waitForExpectations(timeout: 26)
        XCTAssertFalse(ready.exists)
        XCTAssertEqual(scan.label, "Szene scannen")
        XCTAssertFalse(level.exists, "Nach Motivverlust muss die Wasserwaage ausgeblendet sein.")
        snapshot(app, name: "Sucher – Motiv verloren")
        XCTAssertTrue(scanUntilReady(app: app, scan: scan, ready: ready))
    }

    @MainActor
    func testBackgroundClearsAutomaticGuidanceAndAllowsFreshScan() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--hold-guidance-frame", "--test-slow-demo-scan"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        let hint = app.staticTexts["guide.hint"]
        XCTAssertTrue(scan.waitForExistence(timeout: 30))
        // In-memory setting distinguishes resume from a fresh launch with an idle camera.
        let timer = app.buttons["camera.timer"]
        XCTAssertTrue(timer.waitForExistence(timeout: 10))
        timer.tap()
        XCTAssertEqual(timer.value as? String, "3 s")
        let idle = hint.label
        // Interrupt the first scan before a result, then interrupt active tracking.
        for phase in ["Halte still für das beste Ergebnis", "Schwenke nach rechts"] {
            guard startHeldScan(scan) else { return }
            let actual = labelAfterWaiting(for: phase, on: hint, timeout: 10)
            guard actual == phase else {
                return XCTFail("Vor dem App-Wechsel erwartet „\(phase)“, angezeigt „\(actual)“")
            }
            backgroundAndResume(app)
            guard scan.waitForExistence(timeout: 30) else { return XCTFail(phase) }
            XCTAssertTrue(timer.waitForExistence(timeout: 10), phase)
            XCTAssertEqual(timer.value as? String, "3 s", phase)
            XCTAssertEqual(scan.label, "Szene scannen", phase)
            XCTAssertEqual(labelAfterWaiting(for: idle, on: hint, timeout: 10), idle, phase)
            XCTAssertFalse(app.buttons["proposal.accept"].exists, phase)
        }
        guard startHeldScan(scan) else { return }
        guard waitForHeldGuidance(hint) else { return }
        scan.tap()
        XCTAssertEqual(hint.label, idle)

    }

    @MainActor
    func testCancelAndReturnFromBackground() {
        let app = launchDemo()
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10), visibleState(of: app))
        scan.tap()
        // Leave the scan active. Scene deactivation itself must reset guidance.
        backgroundAndResume(app)
        XCTAssertTrue(scan.waitForExistence(timeout: 10), visibleState(of: app))
        XCTAssertEqual(app.staticTexts["guide.hint"].label, "Tippe unten rechts, um eine Szene zu scannen")
        XCTAssertEqual(scan.label, "Szene scannen")
        XCTAssertFalse(app.staticTexts["guide.ready"].exists)
        snapshot(app, name: "Sucher – Wiederaufnahme")
    }

    @MainActor
    func testCaptureFailureKeepsCameraAvailableForRetry() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-capture-retry"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        guard shutter.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
        shutter.tap()

        let error = app.staticTexts["camera.captureError"]
        guard error.waitForExistence(timeout: 10) else { return XCTFail(visibleState(of: app)) }
        XCTAssertEqual(error.label, "Die Aufnahme ist fehlgeschlagen. Bitte versuche es erneut.")
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertFalse(preview.exists)
        XCTAssertTrue(shutter.isEnabled && shutter.isHittable)
        XCTAssertFalse(error.frame.intersects(shutter.frame))
        snapshot(app, name: "Sucher – Aufnahme fehlgeschlagen")

        shutter.tap()
        guard preview.waitForExistence(timeout: 15) else { return XCTFail(visibleState(of: app)) }
        XCTAssertEqual(preview.label, "Aufgenommenes Foto")
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 15))
        XCTAssertFalse(error.exists)
    }

    @MainActor
    func testCapturePreviewBackgroundDiscardAndCaptureAgain() {
        let app = launchDemo()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        XCTAssertEqual(shutter.label, "Foto aufnehmen")
        shutter.tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertEqual(preview.label, "Aufgenommenes Foto")
        XCTAssertEqual(app.staticTexts["photo.title"].label, "Deine Aufnahme")
        XCTAssertFalse(shutter.exists)
        XCTAssertFalse(app.buttons["editor.undo"].isEnabled)
        XCTAssertFalse(app.buttons["editor.redo"].isEnabled)
        snapshot(app, name: "Aufnahme – Vorschau")
        backgroundAndResume(app)
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertEqual(preview.label, "Aufgenommenes Foto")
        XCTAssertEqual(app.staticTexts["photo.title"].label, "Deine Aufnahme")
        XCTAssertEqual(app.buttons["photo.discard"].label, "Verwerfen")
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        shutter.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertEqual(preview.label, "Aufgenommenes Foto")
        XCTAssertEqual(app.staticTexts["photo.title"].label, "Deine Aufnahme")
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        snapshot(app, name: "Aufnahme – Zurück im Sucher")
    }

    @MainActor
    func testBackgroundCancelsPendingSelfTimerButKeepsSetting() throws {
        let app = launchDemo()
        let timer = app.buttons["camera.timer"]
        let shutter = app.buttons["camera.shutter"]
        let countdown = app.descendants(matching: .any)["camera.timer.countdown"]
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(timer.waitForExistence(timeout: 10))
        timer.tap()
        XCTAssertEqual(timer.value as? String, "3 s")
        shutter.tap()
        guard countdown.waitForExistence(timeout: 2) else {
            return XCTFail("Countdown wurde nicht gestartet")
        }
        backgroundAndResume(app)
        XCTAssertTrue(shutter.waitForExistence(timeout: 15))
        XCTAssertFalse(countdown.exists)
        XCTAssertEqual(shutter.label, "Foto aufnehmen")
        XCTAssertTrue(timer.isEnabled)
        XCTAssertEqual(timer.value as? String, "3 s")
        // A suspended countdown must not fire after the preview resumes.
        XCTAssertFalse(preview.waitForExistence(timeout: 4))
        XCTAssertTrue(shutter.isEnabled)

        // The retained setting must drive a fresh countdown on the restarted camera.
        shutter.tap()
        let restarted = try countdownSnapshot(app)
        XCTAssertNil(find("photo.preview", in: restarted))
        XCTAssertEqual(find("camera.shutter", in: restarted)?.label, "Selbstauslöser abbrechen")
        XCTAssertTrue(preview.waitForExistence(timeout: 15), visibleState(of: app))
        XCTAssertFalse(countdown.exists)
    }

    // Inspect controls in the first snapshot that actually shows the countdown.
    @MainActor
    private func countdownSnapshot(_ app: XCUIApplication) throws -> XCUIElementSnapshot {
        let deadline = ProcessInfo.processInfo.systemUptime + 2
        var state = try app.snapshot()
        while find("camera.timer.countdown", in: state) == nil,
              ProcessInfo.processInfo.systemUptime < deadline {
            state = try app.snapshot()
        }
        let shutterLabel = find("camera.shutter", in: state)?.label
        let details = "Auslöser: \(shutterLabel ?? "fehlt"), Vorschau: \(find("photo.preview", in: state) != nil)"
        let digit = try XCTUnwrap(find("camera.timer.countdown", in: state), details)
        XCTAssertFalse(digit.frame.isEmpty, details)
        return state
    }

    @MainActor
    func testCountdownKeepsGuidanceCancellationEnabled() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--hold-guidance-frame"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 30))
        let timer = app.buttons["camera.timer"]
        timer.tap()
        XCTAssertEqual(timer.value as? String, "3 s")
        guard startHeldScan(scan) else { return }
        guard waitForHeldGuidance(app.staticTexts["guide.hint"]) else { return }

        app.buttons["camera.shutter"].tap()
        let state = try countdownSnapshot(app)
        let cancel = try XCTUnwrap(find("camera.scan", in: state))
        XCTAssertEqual(cancel.label, "Scan abbrechen")
        XCTAssertTrue(cancel.isEnabled)
    }

    @MainActor
    func testSelfTimerCountsDownCancelsAndTakesPhoto() throws {
        let app = launchDemo()
        let timer = app.buttons["camera.timer"]
        let shutter = app.buttons["camera.shutter"]
        let countdown = app.descendants(matching: .any)["camera.timer.countdown"]
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(timer.waitForExistence(timeout: 10))
        XCTAssertEqual(timer.label, "Selbstauslöser")
        XCTAssertEqual(timer.value as? String, "Aus")
        timer.tap()
        XCTAssertEqual(timer.value as? String, "3 s")

        shutter.tap()
        // Avoid a polling delay before cancellation. Both controls must be present together.
        let started = try app.snapshot()
        let shutterLabel = find("camera.shutter", in: started)?.label
        let firstDigit = try XCTUnwrap(find("camera.timer.countdown", in: started),
                                       "Auslöser: \(shutterLabel ?? "fehlt"), Vorschau: \(find("photo.preview", in: started) != nil)")
        XCTAssertFalse(firstDigit.frame.isEmpty)
        XCTAssertEqual(shutterLabel, "Selbstauslöser abbrechen")
        shutter.tap()
        XCTAssertTrue(countdown.waitForNonExistence(timeout: 2))
        XCTAssertEqual(shutter.label, "Foto aufnehmen")
        XCTAssertFalse(preview.waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["camera.scan"].isEnabled)

        shutter.tap()
        // Alle Zustände aus demselben Zeitpunkt lesen, auch auf langsamen Simulatoren.
        let state = try app.snapshot()
        let digit = try XCTUnwrap(find("camera.timer.countdown", in: state))
        XCTAssertTrue(["3", "2", "1"].contains(digit.label), "Ungültiger Countdown: \(digit.label)")
        XCTAssertNil(find("photo.preview", in: state))
        let cancel = try XCTUnwrap(find("camera.shutter", in: state))
        XCTAssertTrue(cancel.isEnabled)
        XCTAssertEqual(cancel.label, "Selbstauslöser abbrechen")
        XCTAssertFalse(try XCTUnwrap(find("camera.timer", in: state)).isEnabled)
        XCTAssertFalse(try XCTUnwrap(find("camera.settings", in: state)).isEnabled)
        XCTAssertFalse(try XCTUnwrap(find("camera.scan", in: state)).isEnabled)
        snapshot(app, name: "Selbstauslöser – Countdown")
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertFalse(countdown.exists)
        app.buttons["photo.discard"].tap()

        XCTAssertTrue(timer.waitForExistence(timeout: 10))
        XCTAssertEqual(timer.value as? String, "3 s")
        timer.tap()
        XCTAssertEqual(timer.value as? String, "Aus")
        shutter.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertFalse(countdown.exists)
    }

    @MainActor
    private func backgroundAndResume(_ app: XCUIApplication) {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCUIDevice.shared.press(.home)
        // The press itself can block for seconds, so the waiting time starts after it returns.
        var deadline = ProcessInfo.processInfo.systemUptime + 10
        var retried = false
        repeat {
            let state = app.state
            if state == .runningBackground || state == .runningBackgroundSuspended {
                app.activate()
                XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
                return
            }
            if state == .notRunning { break }
            // A busy simulator can drop Home. Never send it again once backgrounded.
            if !retried, state == .runningForeground, ProcessInfo.processInfo.systemUptime > deadline - 5 {
                retried = true
                XCUIDevice.shared.press(.home)
                deadline = ProcessInfo.processInfo.systemUptime + 10
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        } while ProcessInfo.processInfo.systemUptime < deadline
        XCTFail("No background transition, state = \(app.state.rawValue)")
    }

    @MainActor
    func testLargerTextCameraAndEditor() {
        for category in ["UICTContentSizeCategoryXXXL", "UICTContentSizeCategoryAccessibilityL"] {
            let accessibility = category == "UICTContentSizeCategoryAccessibilityL"
            let app = XCUIApplication()
            for denied in [false, true] {
                app.launchArguments = ["--demo-camera", "-UIPreferredContentSizeCategoryName", category]
                app.launchArguments += denied ? ["--test-photo-denied"] : ["--test-photo-write-retry", "--test-preview-retry"]
                app.launch()
                let shutter = app.buttons["camera.shutter"]
                guard shutter.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
                XCTAssertTrue(shutter.isHittable, category)
                if !denied {
                    if accessibility {
                        snapshot(app, name: "Sucher – Accessibility L")
                    } else {
                        snapshot(app, name: "Sucher – XXXL")
                    }

                    // Show the persistent timer value without racing the three-second countdown.
                    let timer = app.buttons["camera.timer"]
                    XCTAssertTrue(timer.isHittable, category)
                    timer.tap()
                    XCTAssertEqual(timer.value as? String, "3 s", category)
                    XCTAssertTrue(app.frame.contains(timer.frame), category)
                    XCTAssertFalse(timer.frame.intersects(shutter.frame), category)
                    if accessibility {
                        snapshot(app, name: "Sucher – Timer aktiv – Accessibility L")
                    } else {
                        snapshot(app, name: "Sucher – Timer aktiv – XXXL")
                    }
                    timer.tap()
                    XCTAssertEqual(timer.value as? String, "Aus", category)
                }
                shutter.tap()
                let discard = app.buttons["photo.discard"]
                let save = app.buttons["photo.save"]
                if !denied {
                    let retry = app.buttons["photo.retryPreview"]
                    guard retry.waitForExistence(timeout: 15) else { return XCTFail(visibleState(of: app)) }
                    let message = app.staticTexts["photo.previewError"]
                    XCTAssertTrue(message.exists, category)
                    XCTAssertTrue(app.frame.contains(message.frame), category)
                    XCTAssertFalse(message.frame.intersects(retry.frame), category)
                    XCTAssertTrue(retry.isHittable, category)
                    XCTAssertTrue(discard.isHittable, category)
                    XCTAssertFalse(save.isEnabled, category)
                    if accessibility {
                        snapshot(app, name: "Vorschaufehler – Accessibility L")
                    } else {
                        snapshot(app, name: "Vorschaufehler – XXXL")
                    }
                    retry.tap()
                }
                let preview = app.descendants(matching: .any)["photo.preview"]
                guard preview.waitForExistence(timeout: 15) else { return XCTFail(visibleState(of: app)) }
                XCTAssertTrue(save.isEnabled && save.isHittable, category)
                XCTAssertTrue(discard.isHittable, category)
                if !denied {
                    if accessibility {
                        snapshot(app, name: "Editor – Accessibility L")
                    } else {
                        snapshot(app, name: "Editor – XXXL")
                    }
                }
                save.tap()
                let error = app.staticTexts["photo.saveError"]
                guard error.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
                XCTAssertEqual(error.label.contains("Einstellungen"), denied, category)
                XCTAssertTrue(save.isHittable && discard.isHittable, category)
                XCTAssertTrue(app.frame.contains(save.frame), category)
                XCTAssertFalse(save.frame.intersects(app.buttons["editor.redo"].frame), category)
                XCTAssertTrue(app.frame.contains(error.frame), category)
                XCTAssertFalse(error.frame.intersects(save.frame), category)
                switch (denied, accessibility) {
                case (true, true): snapshot(app, name: "Fotozugriff verweigert – Accessibility L")
                case (true, false): snapshot(app, name: "Fotozugriff verweigert – XXXL")
                case (false, true): snapshot(app, name: "Schreibfehler – Accessibility L")
                case (false, false): snapshot(app, name: "Schreibfehler – XXXL")
                }
                app.terminate()
            }
        }
    }

    @MainActor
    func testDeniedSaveKeepsPreviewAndAllowsDiscard() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-denied",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()
        let save = app.buttons["photo.save"]
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        let summer = app.buttons["look.sommer"]
        summer.tap()
        app.buttons["editor.frames"].tap()
        let white = app.buttons["frame.white"]
        white.tap()
        let message = app.staticTexts["photo.saveError"]
        for attempt in 1...2 {
            let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: save)
            guard XCTWaiter.wait(for: [enabled], timeout: 15) == .completed else {
                return XCTFail("Speichern vor Versuch \(attempt) nicht verfügbar")
            }
            save.tap()
            XCTAssertTrue(message.waitForExistence(timeout: 30))
            XCTAssertTrue(message.label.contains("Einstellungen"))
            XCTAssertEqual(save.label, "Erneut versuchen")
            XCTAssertTrue(preview.exists)
            XCTAssertTrue(save.isEnabled)
            XCTAssertTrue(white.isSelected)
            if attempt == 1 {
                let discard = app.buttons["photo.discard"]
                XCTAssertTrue(save.isHittable)
                XCTAssertEqual(save.frame.height, 44, accuracy: 1)
                XCTAssertTrue(discard.isHittable)
                XCTAssertTrue(app.frame.contains(message.frame))
                XCTAssertFalse(message.frame.intersects(save.frame))
                XCTAssertFalse(message.frame.intersects(discard.frame))
                snapshot(app, name: "Editor – Fotozugriff verweigert – Groß")
            }
        }

        // A failed save must not append a history entry or reset the edit.
        app.buttons["editor.undo"].tap()
        XCTAssertTrue(app.buttons["frame.original"].isSelected)
        app.buttons["editor.redo"].tap()
        XCTAssertTrue(white.isSelected)
        app.buttons["editor.looks"].tap()
        XCTAssertTrue(summer.isSelected)
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
    }

    @MainActor
    func testPreviewFailureBlocksSaveUntilRetryLoadsPhoto() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-library", "--test-preview-retry",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()

        let message = app.staticTexts["photo.previewError"]
        guard message.waitForExistence(timeout: 15) else { return XCTFail("Vorschaufehler fehlt") }
        XCTAssertEqual(message.label, "Die Vorschau konnte nicht geladen werden.")
        let save = app.buttons["photo.save"]
        XCTAssertTrue(save.exists)
        XCTAssertFalse(save.isEnabled)
        let retry = app.buttons["photo.retryPreview"]
        XCTAssertEqual(retry.label, "Erneut versuchen")
        XCTAssertTrue(retry.isHittable)
        XCTAssertTrue(app.frame.contains(message.frame))
        XCTAssertFalse(message.frame.intersects(retry.frame))
        snapshot(app, name: "Editor – Vorschaufehler – Groß")
        retry.tap()

        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertEqual(preview.value as? String, "Original")
        XCTAssertFalse(message.exists)
        XCTAssertFalse(retry.exists)
        XCTAssertTrue(save.isEnabled)
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 15))
    }

    @MainActor
    func testDiscardFailureKeepsEditUntilRetry() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-discard-retry"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        guard shutter.waitForExistence(timeout: 30) else { return XCTFail(visibleState(of: app)) }
        shutter.tap()
        let summer = app.buttons["look.sommer"]
        guard summer.waitForExistence(timeout: 15) else { return XCTFail(visibleState(of: app)) }
        let undo = app.buttons["editor.undo"]
        let redo = app.buttons["editor.redo"]
        let winter = app.buttons["look.winter"]
        summer.tap()
        winter.tap()
        undo.tap()
        XCTAssertTrue(summer.isSelected)
        XCTAssertTrue(undo.isEnabled && redo.isEnabled)
        let discard = app.buttons["photo.discard"]
        discard.tap()

        let error = app.staticTexts["photo.discardError"]
        guard error.waitForExistence(timeout: 10) else { return XCTFail(visibleState(of: app)) }
        XCTAssertEqual(error.label, "Die Aufnahme konnte nicht verworfen werden. Bitte versuche es erneut.")
        XCTAssertTrue(summer.isSelected)
        XCTAssertTrue(discard.isHittable)
        XCTAssertTrue(app.frame.contains(error.frame))
        XCTAssertFalse(error.frame.intersects(discard.frame))
        let preview = app.descendants(matching: .any)["photo.preview"]
        expectation(for: NSPredicate(format: "value == %@", "Sommer"), evaluatedWith: preview)
        waitForExpectations(timeout: 15)
        snapshot(app, name: "Editor – Fehler beim Verwerfen")

        // A failed discard must keep both sides of the edit history.
        XCTAssertTrue(undo.isEnabled && redo.isEnabled)
        redo.tap()
        XCTAssertTrue(winter.isSelected)
        undo.tap()
        XCTAssertTrue(summer.isSelected)

        discard.tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["camera.captureError"].exists)
        shutter.tap()
        XCTAssertTrue(summer.waitForExistence(timeout: 15))
        XCTAssertFalse(error.exists)
        XCTAssertFalse(summer.isSelected)
        XCTAssertTrue(app.buttons["look.original"].isSelected)
        XCTAssertTrue(undo.exists && redo.exists)
        XCTAssertFalse(undo.isEnabled)
        XCTAssertFalse(redo.isEnabled)
        discard.tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
    }

    @MainActor
    func testWriteFailureKeepsEditAndAllowsRetryWithoutPermissionChange() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-write-retry",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()
        let summer = app.buttons["look.sommer"]
        XCTAssertTrue(summer.waitForExistence(timeout: 15))
        summer.tap()
        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        save.tap()

        let error = app.staticTexts["photo.saveError"]
        guard error.waitForExistence(timeout: 30) else { return XCTFail("Schreibfehler fehlt") }
        XCTAssertEqual(error.label, "Speichern fehlgeschlagen. Bitte versuche es erneut.")
        XCTAssertTrue(summer.isSelected)
        XCTAssertEqual(save.label, "Erneut versuchen")
        XCTAssertTrue(save.isEnabled)
        XCTAssertTrue(save.isHittable)
        XCTAssertTrue(app.frame.contains(error.frame))
        XCTAssertFalse(error.frame.intersects(save.frame))
        snapshot(app, name: "Editor – Schreibfehler – Groß")
        save.tap()

        let last = app.buttons["camera.lastPhoto"]
        XCTAssertTrue(last.waitForExistence(timeout: 30))
        XCTAssertEqual(last.value as? String, "Sommer")
        XCTAssertFalse(error.exists)
    }

    @MainActor
    func testRetryAfterPermissionChangeReopensEditedPhoto() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-retry"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()
        let summer = app.buttons["look.sommer"]
        XCTAssertTrue(summer.waitForExistence(timeout: 15))
        summer.tap()
        app.buttons["editor.frames"].tap()
        let white = app.buttons["frame.white"]
        white.tap()

        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        save.tap()
        let error = app.staticTexts["photo.saveError"]
        guard error.waitForExistence(timeout: 30) else { return XCTFail("Erste Ablehnung fehlt") }
        XCTAssertTrue(error.label.contains("Einstellungen"))
        XCTAssertEqual(save.label, "Erneut versuchen")
        let last = app.buttons["camera.lastPhoto"]
        XCTAssertFalse(last.exists)

        // Changing access in Settings takes the editor through the background.
        backgroundAndResume(app)
        XCTAssertTrue(white.waitForExistence(timeout: 15))
        XCTAssertTrue(white.isSelected)
        XCTAssertEqual(save.label, "Erneut versuchen")
        app.buttons["editor.looks"].tap()
        XCTAssertTrue(summer.isSelected)

        // The retry must save the current edit, not the failed attempt's snapshot.
        let fresh = app.buttons["look.frisch"]
        fresh.tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        expectation(for: NSPredicate(format: "value == %@", "Frisch"), evaluatedWith: preview)
        waitForExpectations(timeout: 15)
        XCTAssertTrue(save.isEnabled)
        save.tap()
        guard last.waitForExistence(timeout: 30) else { return XCTFail("Erneutes Speichern fehlgeschlagen") }
        XCTAssertEqual(last.value as? String, "Frisch")
        last.tap()
        XCTAssertTrue(fresh.waitForExistence(timeout: 15))
        XCTAssertTrue(fresh.isSelected)
        XCTAssertFalse(summer.isSelected)
        app.buttons["editor.frames"].tap()
        XCTAssertTrue(white.isSelected)
        XCTAssertFalse(error.exists)
    }

    @MainActor
    func testHistoryRevealsOffscreenLookAfterTabSwitch() {
        let app = launchDemo()
        app.buttons["camera.shutter"].tap()
        let strip = app.scrollViews["editor.tiles"]
        XCTAssertTrue(strip.waitForExistence(timeout: 15))
        let grafit = app.buttons["look.grafit"]
        for _ in 0..<3 {
            if grafit.isHittable { break }
            strip.swipeLeft()
        }
        XCTAssertTrue(grafit.isHittable)
        grafit.tap()
        app.buttons["editor.frames"].tap()
        app.buttons["editor.looks"].tap()
        XCTAssertTrue(grafit.isSelected && grafit.isHittable)
        app.buttons["editor.undo"].tap()
        let original = app.buttons["look.original"]
        XCTAssertTrue(original.isSelected && original.isHittable)
        app.buttons["editor.redo"].tap()
        XCTAssertTrue(grafit.isSelected && grafit.isHittable)
    }

    @MainActor
    func testHistoryAcrossLooksAndFrames() {
        let app = launchDemo()
        app.buttons["camera.shutter"].tap()
        let undo = app.buttons["editor.undo"]
        let redo = app.buttons["editor.redo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 15))
        XCTAssertFalse(undo.isEnabled)
        XCTAssertFalse(redo.isEnabled)
        let summer = app.buttons["look.sommer"]
        summer.tap()
        app.buttons["editor.frames"].tap()
        let white = app.buttons["frame.white"]
        expectation(for: NSPredicate(format: "value == %@", "Sommer"), evaluatedWith: white)
        waitForExpectations(timeout: 15)
        white.tap()
        undo.tap()
        XCTAssertTrue(app.buttons["frame.original"].isSelected)
        redo.tap()
        XCTAssertTrue(white.isSelected)
        undo.tap()
        app.buttons["editor.looks"].tap()
        XCTAssertTrue(summer.isSelected)
        undo.tap()
        XCTAssertTrue(app.buttons["look.original"].isSelected)
        XCTAssertFalse(undo.isEnabled)
        XCTAssertTrue(redo.isEnabled)
        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        snapshot(app, name: "Editor – Nur Wiederholen aktiv")

        // Replay each edit separately, switching tabs between the two steps.
        redo.tap()
        XCTAssertTrue(summer.isSelected)
        XCTAssertTrue(undo.isEnabled)
        XCTAssertTrue(redo.isEnabled)
        app.buttons["editor.frames"].tap()
        XCTAssertTrue(app.buttons["frame.original"].isSelected)
        expectation(for: NSPredicate(format: "value == %@", "Sommer"), evaluatedWith: white)
        waitForExpectations(timeout: 15)
        snapshot(app, name: "Editor – Beide Verlaufspfeile aktiv")
        redo.tap()
        XCTAssertTrue(white.isSelected)
        XCTAssertFalse(redo.isEnabled)

        // Return to the start and branch the history with a different look.
        undo.tap()
        undo.tap()
        XCTAssertTrue(app.buttons["frame.original"].isSelected)
        app.buttons["editor.looks"].tap()
        XCTAssertTrue(app.buttons["look.original"].isSelected)
        XCTAssertTrue(redo.isEnabled)
        app.buttons["look.frisch"].tap()
        XCTAssertFalse(redo.isEnabled)
        app.buttons["editor.frames"].tap()
        expectation(for: NSPredicate(format: "value == %@", "Frisch"), evaluatedWith: white)
        waitForExpectations(timeout: 15)
    }

    @MainActor
    func testCancelledAutomaticGuidanceLeavesNextPhotoUnedited() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--hold-guidance-frame", "--test-photo-library"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 30))
        guard startHeldScan(scan) else { return }
        let hint = app.staticTexts["guide.hint"]
        guard waitForHeldGuidance(hint) else { return }
        scan.tap()
        expectation(for: NSPredicate(format: "label == %@", "Szene scannen"), evaluatedWith: scan)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.buttons["proposal.accept"].exists)

        app.buttons["camera.shutter"].tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertEqual(preview.value as? String, "Original")
        XCTAssertTrue(app.buttons["look.original"].isSelected)
        XCTAssertFalse(app.buttons["editor.undo"].isEnabled)
    }

    @MainActor
    func testGuidedCaptureStartsWithRecommendationAndNextShotResets() {
        let app = XCUIApplication()
        // The running clip can lose the subject between the ready check and the shutter tap.
        app.launchArguments = ["--demo-camera", "--hold-ready-frame", "--test-photo-library"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        guard scanUntilReady(app: app, scan: app.buttons["camera.scan"], ready: app.staticTexts["guide.ready"])
        else { return XCTFail("Demo wurde nicht bereit") }
        shutter.tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertEqual(preview.value as? String, "Sommer")
        XCTAssertTrue(app.buttons["look.sommer"].isSelected)
        XCTAssertFalse(app.buttons["editor.undo"].isEnabled)
        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        save.tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertEqual(preview.value as? String, "Original")
    }

    @MainActor
    func testLastPhotoReopensSavedEditAndDiscardRemovesIt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-library"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        let last = app.buttons["camera.lastPhoto"]
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        XCTAssertFalse(last.exists)

        // Exercise the timed capture through save and reopen, using only the test library.
        let timer = app.buttons["camera.timer"]
        XCTAssertTrue(timer.waitForExistence(timeout: 10))
        timer.tap()
        XCTAssertEqual(timer.value as? String, "3 s")
        shutter.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        app.buttons["look.frisch"].tap()
        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        save.tap()
        XCTAssertTrue(last.waitForExistence(timeout: 30))
        XCTAssertEqual(timer.value as? String, "3 s")
        XCTAssertTrue(timer.isEnabled)
        XCTAssertEqual(shutter.label, "Foto aufnehmen")
        XCTAssertTrue(last.isEnabled)
        XCTAssertEqual(last.label, "Letztes Foto öffnen")
        XCTAssertEqual(last.value as? String, "Frisch")
        snapshot(app, name: "Kamera – Letztes Foto")

        // A new countdown locks the thumbnail. Discarding the new shot keeps the saved edit.
        shutter.tap()
        let state = try countdownSnapshot(app)
        XCTAssertFalse(try XCTUnwrap(find("camera.lastPhoto", in: state)).isEnabled)
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(last.waitForExistence(timeout: 15))
        XCTAssertTrue(last.isEnabled)
        XCTAssertEqual(last.value as? String, "Frisch")

        last.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["look.frisch"].isSelected)
        XCTAssertFalse(app.buttons["editor.undo"].isEnabled)

        // Save the current edit with changes on both sides of the history cursor.
        let undo = app.buttons["editor.undo"]
        let redo = app.buttons["editor.redo"]
        app.buttons["look.sommer"].tap()
        app.buttons["look.winter"].tap()
        undo.tap()
        XCTAssertTrue(undo.isEnabled)
        XCTAssertTrue(redo.isEnabled)
        expectation(for: NSPredicate(format: "value == %@", "Sommer"), evaluatedWith: preview)
        waitForExpectations(timeout: 15)
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(last.waitForExistence(timeout: 30))
        XCTAssertEqual(last.value as? String, "Sommer")
        snapshot(app, name: "Kamera – Letztes Foto nach erneuter Bearbeitung")
        last.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertEqual(preview.value as? String, "Sommer")
        XCTAssertTrue(app.buttons["look.sommer"].isSelected)
        XCTAssertFalse(undo.isEnabled)
        XCTAssertFalse(redo.isEnabled)

        // Undo now returns to the saved Sommer, with no route back to Frisch.
        app.buttons["look.original"].tap()
        undo.tap()
        XCTAssertTrue(app.buttons["look.sommer"].isSelected)
        XCTAssertFalse(undo.isEnabled)
        XCTAssertTrue(redo.isEnabled)
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 15))
        XCTAssertFalse(last.waitForExistence(timeout: 2))
    }

    @MainActor
    func testLastPhotoSurvivesResumeButNotRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-library"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        let last = app.buttons["camera.lastPhoto"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()
        let summer = app.buttons["look.sommer"]
        XCTAssertTrue(summer.waitForExistence(timeout: 15))
        summer.tap()
        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        save.tap()
        XCTAssertTrue(last.waitForExistence(timeout: 30))
        XCTAssertEqual(last.value as? String, "Sommer")

        backgroundAndResume(app)
        XCTAssertTrue(last.waitForExistence(timeout: 30))
        XCTAssertEqual(last.value as? String, "Sommer")
        XCTAssertTrue(last.isEnabled)

        // Relaunch without discarding. The shortcut belongs to this process only.
        app.terminate()
        app.launch()
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        XCTAssertFalse(last.waitForExistence(timeout: 3))
    }

    @MainActor
    func testPendingSaveLocksEditorAndPreventsSecondSave() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-pending"]
        app.launch()
        defer { app.terminate() }

        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()
        let summer = app.buttons["look.sommer"]
        XCTAssertTrue(summer.waitForExistence(timeout: 15))
        summer.tap()
        // Put Sommer between two edits so both history actions are available.
        app.buttons["look.winter"].tap()
        app.buttons["editor.undo"].tap()
        XCTAssertTrue(summer.isSelected)
        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertEqual(preview.value as? String, "Sommer")
        let controls = ["photo.discard", "editor.undo", "editor.redo", "editor.frames", "look.original"]
        for id in controls {
            XCTAssertTrue(app.buttons[id].isEnabled, id)
        }

        save.tap()
        expectation(for: NSPredicate(format: "enabled == false"), evaluatedWith: save)
        waitForExpectations(timeout: 10)
        func assertLocked(file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertTrue(summer.isSelected, file: file, line: line)
            XCTAssertEqual(preview.value as? String, "Sommer", file: file, line: line)
            XCTAssertFalse(app.staticTexts["photo.saveError"].exists, file: file, line: line)
            for id in controls + ["photo.save"] {
                let button = app.buttons[id]
                XCTAssertTrue(button.exists, id, file: file, line: line)
                XCTAssertFalse(button.isEnabled, id, file: file, line: line)
            }
        }
        assertLocked()
        snapshot(app, name: "Editor – Speichern läuft")

        backgroundAndResume(app)
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        assertLocked()
    }

    @MainActor
    func testSaveSelectedLookReturnsToCamera() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera", "--test-photo-library"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()
        let summer = app.buttons["look.sommer"]
        XCTAssertTrue(summer.waitForExistence(timeout: 15))
        summer.tap()
        let looksTab = app.buttons["editor.looks"]
        let framesTab = app.buttons["editor.frames"]
        XCTAssertTrue(looksTab.isSelected)
        XCTAssertFalse(framesTab.isSelected)
        framesTab.tap()
        let white = app.buttons["frame.white"]
        XCTAssertTrue(white.waitForExistence(timeout: 10))
        XCTAssertTrue(framesTab.isSelected)
        XCTAssertFalse(looksTab.isSelected)
        white.tap()
        XCTAssertTrue(white.isSelected)
        snapshot(app, name: "Editor – Rahmen Weiß")
        looksTab.tap()
        XCTAssertTrue(summer.waitForExistence(timeout: 10))
        XCTAssertTrue(looksTab.isSelected)
        XCTAssertFalse(framesTab.isSelected)
        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        XCTAssertTrue(summer.isSelected)
        XCTAssertGreaterThanOrEqual(save.frame.width, 110)
        XCTAssertGreaterThanOrEqual(save.frame.height, 44)
        XCTAssertTrue(app.buttons["editor.undo"].isEnabled)
        XCTAssertFalse(app.buttons["editor.redo"].isEnabled)
        snapshot(app, name: "Editor – Speichern mit Sommer")
        save.tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        XCTAssertFalse(save.exists)
    }

    @MainActor
    func testLookPreviewReturnsToOriginal() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        shutter.tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        for (id, name) in [("sommer", "Sommer"), ("winter", "Winter"), ("original", "Original")] {
            let tile = app.buttons["look." + id]
            XCTAssertTrue(tile.waitForExistence(timeout: 10))
            tile.tap()
            expectation(for: NSPredicate(format: "value == %@", name), evaluatedWith: preview)
            waitForExpectations(timeout: 15)
            XCTAssertTrue(tile.isSelected)
        }
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
    }

    @MainActor
    func testRapidLookSwitchKeepsLastSelection() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        shutter.tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        let summer = app.buttons["look.sommer"]
        let fresh = app.buttons["look.frisch"]
        XCTAssertTrue(summer.waitForExistence(timeout: 10))
        summer.tap()
        fresh.tap()
        expectation(for: NSPredicate(format: "value == %@", "Frisch"), evaluatedWith: preview)
        waitForExpectations(timeout: 15)
        XCTAssertTrue(fresh.isSelected)
        snapshot(app, name: "Filter – Auswahlrahmen Frisch")
        XCTAssertFalse(summer.isSelected)
        backgroundAndResume(app)
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertEqual(preview.value as? String, "Frisch")
        XCTAssertTrue(fresh.isSelected)
        summer.tap()
        expectation(for: NSPredicate(format: "value == %@", "Sommer"), evaluatedWith: preview)
        waitForExpectations(timeout: 15)
        XCTAssertTrue(summer.isSelected)
        app.buttons["photo.discard"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
    }

    /// The video loops independently of UI-test launch timing. Only retry a scan
    /// after a real analysis failure, never cancel a guide that is in progress.
    @MainActor
    private func find(_ id: String, in node: XCUIElementSnapshot) -> XCUIElementSnapshot? {
        if node.identifier == id { return node }
        for child in node.children {
            if let match = find(id, in: child) { return match }
        }
        return nil
    }

    @MainActor
    private func scanUntilReady(
        app: XCUIApplication, scan: XCUIElement, ready: XCUIElement,
        confirmReady: () -> Bool = { true }
    ) -> Bool {
        let deadline = Date().addingTimeInterval(24)
        while Date() < deadline {
            if ready.exists {
                if confirmReady() { return true }
                continue
            }
            if scan.exists, scan.label == "Szene scannen" { scan.tap() }
            if ready.waitForExistence(timeout: 1), confirmReady() { return true }
        }
        return false
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
