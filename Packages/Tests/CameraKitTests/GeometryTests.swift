import CameraKit
import XCTest

final class GeometryTests: XCTestCase {
    func testCenterAndArea() {
        let rect = NormRect(x: 0.2, y: 0.4, width: 0.4, height: 0.2)
        XCTAssertEqual(rect.center.x, 0.4, accuracy: 1e-12)
        XCTAssertEqual(rect.center.y, 0.5, accuracy: 1e-12)
        XCTAssertEqual(rect.area, 0.08, accuracy: 1e-12)
    }

    func testVisibleFractionUsesUnclampedRect() {
        // Halb rechts aus dem Sucher gewandert.
        let rect = NormRect(x: 0.8, y: 0.2, width: 0.4, height: 0.4)
        XCTAssertEqual(rect.visibleFraction, 0.5, accuracy: 1e-12)
        // Nach dem Begrenzen wäre der Anteil 1 – deshalb nie auf dem begrenzten Rechteck prüfen.
        XCTAssertEqual(rect.clampedToUnit().visibleFraction, 1, accuracy: 1e-12)
    }

    func testVisibleFractionOutside() {
        XCTAssertEqual(NormRect(x: 1.2, y: 0, width: 0.2, height: 0.2).visibleFraction, 0)
        XCTAssertEqual(NormRect(x: 0.3, y: 0.3, width: 0, height: 0.2).visibleFraction, 0)
    }

    func testZoomScalesAroundCenter() {
        let rect = NormRect(center: NormPoint(x: 0.6, y: 0.5), width: 0.2, height: 0.2)
        let zoomed = rect.scaledAroundViewfinderCenter(by: 2)
        XCTAssertEqual(zoomed.center.x, 0.7, accuracy: 1e-12)
        XCTAssertEqual(zoomed.center.y, 0.5, accuracy: 1e-12)
        XCTAssertEqual(zoomed.width, 0.4, accuracy: 1e-12)
    }

    func testPortraitOrientation() {
        XCTAssertEqual(ImageOrientation.portrait(for: .back), .right)
        XCTAssertEqual(ImageOrientation.portrait(for: .front), .leftMirrored)
        XCTAssertTrue(ImageOrientation.leftMirrored.isMirrored)
        XCTAssertFalse(ImageOrientation.right.isMirrored)
    }
}
