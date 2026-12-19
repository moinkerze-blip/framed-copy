#if canImport(SwiftUI)
import DesignSystem
import SwiftUI
import XCTest

final class EditorPaletteTests: XCTestCase {
    func testTabColorsMatchDesign() {
        XCTAssertEqual(CameraTokens.surface, Color(red: 28/255, green: 28/255, blue: 30/255))
        XCTAssertEqual(CameraTokens.surfaceRaised, Color(red: 58/255, green: 58/255, blue: 60/255))
        XCTAssertEqual(CameraTokens.textPrimary, Color.white)
        XCTAssertEqual(CameraTokens.secondary, Color(red: 142/255, green: 142/255, blue: 147/255))
    }
}
#endif
