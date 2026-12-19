import XCTest

final class CameraUITests: XCTestCase {
    @MainActor
    func testLaunchShowsCameraRoot() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["camera.root"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["camera.scan"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["camera.scan"].label, "Szene scannen")
        XCTAssertTrue(app.staticTexts["Simulator · Demo"].exists)
        XCTAssertEqual(app.state, .runningForeground)
        snapshot(app, name: "Sucher – Leerlauf")
    }

    @MainActor
    func testDemoReadyLossAndRescan() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        let ready = app.staticTexts["guide.ready"]
        XCTAssertTrue(scanUntilReady(scan: scan, ready: ready))
        XCTAssertTrue(ready.label.hasSuffix(" · Bereit"))
        snapshot(app, name: "Sucher – Bereit")
        let failed = NSPredicate(format: "label == %@", "Motiv aus dem Blick. Scanne neu.")
        let hint = app.staticTexts["guide.hint"]
        expectation(for: failed, evaluatedWith: hint)
        // The 12-second clip may skip the occlusion under simulator load.
        // Allow one more loop, still requiring the actual lost-subject message.
        waitForExpectations(timeout: 26)
        XCTAssertFalse(ready.exists)
        snapshot(app, name: "Sucher – Motiv verloren")
        XCTAssertTrue(scanUntilReady(scan: scan, ready: ready))
    }

    @MainActor
    func testCancelAndReturnFromBackground() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        scan.tap()
        // Leave the scan active. Scene deactivation itself must reset guidance.
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["guide.hint"].label, "Tippe ✦, um eine Szene zu scannen")
        XCTAssertEqual(scan.label, "Szene scannen")
        XCTAssertFalse(app.staticTexts["guide.ready"].exists)
        snapshot(app, name: "Sucher – Wiederaufnahme")
    }

    @MainActor
    func testCapturePreviewBackgroundDiscardAndCaptureAgain() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera"]
        app.launch()
        let shutter = app.buttons["camera.shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 10))
        XCTAssertEqual(shutter.label, "Foto aufnehmen")
        shutter.tap()
        let preview = app.descendants(matching: .any)["photo.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertEqual(preview.label, "Aufgenommenes Foto")
        XCTAssertEqual(app.staticTexts["photo.title"].label, "Deine Aufnahme")
        XCTAssertFalse(shutter.exists)
        snapshot(app, name: "Aufnahme – Vorschau")
        XCUIDevice.shared.press(.home)
        app.activate()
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
        let save = app.buttons["photo.save"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 15)
        XCTAssertTrue(summer.isSelected)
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
        for (id, name) in [("sommer", "Sommer"), ("original", "Original")] {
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
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
        app.activate()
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
    private func scanUntilReady(scan: XCUIElement, ready: XCUIElement) -> Bool {
        let deadline = Date().addingTimeInterval(24)
        while Date() < deadline {
            if ready.exists { return true }
            if scan.exists, scan.label == "Szene scannen" { scan.tap() }
            if ready.waitForExistence(timeout: 1) { return true }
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
