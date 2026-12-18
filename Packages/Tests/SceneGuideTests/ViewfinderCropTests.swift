import CameraKit
import XCTest

@testable import SceneGuide

final class ViewfinderCropTests: XCTestCase {
    private func assertEqual(
        _ a: NormRect, _ b: NormRect, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(a.x, b.x, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(a.width, b.width, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(a.height, b.height, accuracy: 1e-12, file: file, line: line)
    }

    /// Aufrechtes 9:16-Bild, mittiger 3:4-Sucher: Oberkante bei y = 0,125, Unterkante 0,875.
    func testNineBySixteenFrameWithThreeByFourViewfinder() {
        let crop = ViewfinderCrop(imageAspect: 9.0 / 16, viewfinderAspect: 0.75)
        assertEqual(crop.rect, NormRect(x: 0, y: 0.125, width: 1, height: 0.75))
        let topEdge = crop.toImage(NormRect(x: 0, y: 0, width: 1, height: 0))
        let bottomEdge = crop.toImage(NormRect(x: 0, y: 1, width: 1, height: 0))
        XCTAssertEqual(topEdge.y, 0.125, accuracy: 1e-12)
        XCTAssertEqual(bottomEdge.y, 0.875, accuracy: 1e-12)
    }

    /// Ein Motiv nahe der Oberkante: Hier unterscheiden sich die Räume deutlich
    /// (in der Mitte sind sie gleich).
    func testSubjectNearTopEdge() {
        let crop = ViewfinderCrop(imageAspect: 9.0 / 16, viewfinderAspect: 0.75)
        let inViewfinder = NormRect(x: 0.4, y: 0.05, width: 0.2, height: 0.1)
        let inImage = crop.toImage(inViewfinder)
        assertEqual(inImage, NormRect(x: 0.4, y: 0.1625, width: 0.2, height: 0.075))
        assertEqual(crop.toViewfinder(inImage), inViewfinder)
        // Mitte bleibt Mitte.
        let center = NormRect(center: NormPoint(x: 0.5, y: 0.5), width: 0.2, height: 0.2)
        XCTAssertEqual(crop.toImage(center).center.y, 0.5, accuracy: 1e-12)
    }

    /// Außerhalb des Suchers wird nicht begrenzt.
    func testOutsideViewfinderIsNotClamped() {
        let crop = ViewfinderCrop(imageAspect: 9.0 / 16, viewfinderAspect: 0.75)
        let aboveViewfinder = NormRect(x: 0.4, y: 0.0, width: 0.2, height: 0.05)
        XCTAssertLessThan(crop.toViewfinder(aboveViewfinder).y, 0)
    }

    /// Breiteres Bild (z. B. 4:3 quer gehaltenes Gerät mit 3:4-Sucher): links und rechts schneiden.
    func testWiderFrameCropsSides() {
        let crop = ViewfinderCrop(imageAspect: 1, viewfinderAspect: 0.75)
        assertEqual(crop.rect, NormRect(x: 0.125, y: 0, width: 0.75, height: 1))
        let r = NormRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
        assertEqual(crop.toViewfinder(crop.toImage(r)), r)
    }

    func testSameAspectAndInvalidInputAreIdentity() {
        XCTAssertEqual(ViewfinderCrop(imageAspect: 0.75, viewfinderAspect: 0.75), .identity)
        XCTAssertEqual(ViewfinderCrop(imageAspect: 0, viewfinderAspect: 0.75), .identity)
        XCTAssertEqual(ViewfinderCrop(imageAspect: .nan, viewfinderAspect: 0.75), .identity)
    }
}
