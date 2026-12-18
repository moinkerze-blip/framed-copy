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
        scan.tap()
        let ready = app.staticTexts["guide.ready"]
        XCTAssertTrue(ready.waitForExistence(timeout: 15))
        XCTAssertTrue(ready.label.hasSuffix(" · Bereit"))
        snapshot(app, name: "Sucher – Bereit")
        let failed = NSPredicate(format: "label == %@", "Motiv aus dem Blick. Scanne neu.")
        let hint = app.staticTexts["guide.hint"]
        expectation(for: failed, evaluatedWith: hint)
        waitForExpectations(timeout: 12)
        XCTAssertFalse(ready.exists)
        snapshot(app, name: "Sucher – Motiv verloren")
        scan.tap()
        // A scan during occlusion is allowed to fail; rescan after the fixture returns.
        if !ready.waitForExistence(timeout: 4) { scan.tap() }
        XCTAssertTrue(ready.waitForExistence(timeout: 15))
    }

    @MainActor
    func testCancelAndReturnFromBackground() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-camera"]
        app.launch()
        let scan = app.buttons["camera.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        scan.tap()
        if scan.label == "Scan abbrechen" { scan.tap() }
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["guide.hint"].label, "Tippe ✦, um eine Szene zu scannen")
        snapshot(app, name: "Sucher – Wiederaufnahme")
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
