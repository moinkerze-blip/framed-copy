import XCTest

final class CameraUITests: XCTestCase {
    @MainActor
    func testLaunchShowsCameraRoot() {
        let app = XCUIApplication()
        app.launch()
        let root = app.descendants(matching: .any)["camera.root"]
        XCTAssertTrue(root.waitForExistence(timeout: 10))
        XCTAssertEqual(app.state, .runningForeground)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
