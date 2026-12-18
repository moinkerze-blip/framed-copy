import CameraKit
import Framing
import XCTest

final class CaptionTests: XCTestCase {
    func testExposureTimes() {
        XCTAssertEqual(CaptionFormatter.exposureTime(0.000125), "1/8000s")
        XCTAssertEqual(CaptionFormatter.exposureTime(1.0 / 120), "1/120s")
        XCTAssertEqual(CaptionFormatter.exposureTime(0.5), "1/2s")
        XCTAssertEqual(CaptionFormatter.exposureTime(1.0 / 3), "1/3s")
        XCTAssertEqual(CaptionFormatter.exposureTime(0.8), "0.8s")
        XCTAssertEqual(CaptionFormatter.exposureTime(0.4), "0.4s")
        XCTAssertEqual(CaptionFormatter.exposureTime(0.3), "0.3s")
        XCTAssertEqual(CaptionFormatter.exposureTime(0.25), "1/4s")
        XCTAssertEqual(CaptionFormatter.exposureTime(0.66), "0.66s")
        XCTAssertEqual(CaptionFormatter.exposureTime(0.999), "1s")
        XCTAssertEqual(CaptionFormatter.exposureTime(1), "1s")
        XCTAssertEqual(CaptionFormatter.exposureTime(2.5), "2.5s")
        XCTAssertNil(CaptionFormatter.exposureTime(0))
        XCTAssertNil(CaptionFormatter.exposureTime(-1))
        XCTAssertNil(CaptionFormatter.exposureTime(.nan))
    }

    func testApertureFocalIso() {
        XCTAssertEqual(CaptionFormatter.aperture(1.8), "f/1.8")
        XCTAssertEqual(CaptionFormatter.aperture(1.78), "f/1.8")
        XCTAssertEqual(CaptionFormatter.aperture(2.0), "f/2")
        XCTAssertEqual(CaptionFormatter.aperture(2.2), "f/2.2")
        XCTAssertNil(CaptionFormatter.aperture(0))
        XCTAssertEqual(CaptionFormatter.focalLength(43), "43mm")
        XCTAssertNil(CaptionFormatter.focalLength(0))
        XCTAssertEqual(CaptionFormatter.iso(80), "ISO80")
        XCTAssertNil(CaptionFormatter.iso(0))
    }

    func testFullCaption() {
        let caption = CaptionFormatter.caption(
            for: CaptureMetadata(
                make: "Apple", model: "iPhone 16 Pro", focalLength35mm: 24, aperture: 1.78,
                exposureTime: 0.000125, iso: 80))
        XCTAssertEqual(
            caption.modelLine,
            [
                CaptionSegment("Aufgenommen mit "), CaptionSegment("iPhone 16 Pro", strong: true),
                CaptionSegment(" Apple"),
            ])
        XCTAssertEqual(caption.exposureLine, "24mm   f/1.8   1/8000s   ISO80")
    }

    func testMissingValuesAreLeftOut() {
        let caption = CaptionFormatter.caption(
            for: CaptureMetadata(model: "  ", aperture: 2.0, iso: 400))
        XCTAssertEqual(caption.modelLine, [])
        XCTAssertEqual(caption.exposureLine, "f/2   ISO400")
        XCTAssertTrue(CaptionFormatter.caption(for: CaptureMetadata()).isEmpty)
    }

    func testMakeNotRepeated() {
        let line = CaptionFormatter.modelLine(
            CaptureMetadata(make: "Google", model: "Google Pixel 9"))
        XCTAssertEqual(
            line,
            [CaptionSegment("Aufgenommen mit "), CaptionSegment("Google Pixel 9", strong: true)])
        let makeOnly = CaptionFormatter.modelLine(CaptureMetadata(make: "Apple"))
        XCTAssertEqual(
            makeOnly, [CaptionSegment("Aufgenommen mit "), CaptionSegment("Apple", strong: true)])
    }

    func testWhiteLayoutInThreeSizes() {
        for (width, height) in [(3024.0, 4032.0), (1080, 1440), (4000, 3000)] {
            let layout = WhiteFrameLayout(photoWidth: width, photoHeight: height)
            XCTAssertEqual(layout.photoX, width * 0.025, accuracy: 1e-9)
            XCTAssertEqual(layout.photoY, width * 0.025, accuracy: 1e-9)
            XCTAssertEqual(layout.canvasWidth, width * 1.05, accuracy: 1e-9)
            XCTAssertEqual(layout.canvasHeight, height + width * 0.145, accuracy: 1e-9)
            // Unterschrift in der Mitte des unteren Randes.
            let bottomTop = layout.photoY + height
            XCTAssertEqual(
                layout.captionCenterY, bottomTop + (layout.canvasHeight - bottomTop) / 2,
                accuracy: 1e-9)
            XCTAssertEqual(layout.modelFontSize, layout.canvasWidth * 0.032, accuracy: 1e-9)
            XCTAssertEqual(layout.exposureFontSize, layout.canvasWidth * 0.023, accuracy: 1e-9)
            // Zeilenabstand 0,6 × EXIF-Schrift, Zeilenblock mittig im unteren Rand.
            XCTAssertEqual(layout.lineGap, layout.exposureFontSize * 0.6, accuracy: 1e-9)
            let gapBetweenLines =
                (layout.exposureLineCenterY - layout.exposureFontSize / 2)
                - (layout.modelLineCenterY + layout.modelFontSize / 2)
            XCTAssertEqual(gapBetweenLines, layout.lineGap, accuracy: 1e-9)
            let blockTop = layout.modelLineCenterY - layout.modelFontSize / 2
            let blockBottom = layout.exposureLineCenterY + layout.exposureFontSize / 2
            XCTAssertEqual((blockTop + blockBottom) / 2, layout.captionCenterY, accuracy: 1e-9)
            XCTAssertGreaterThan(blockTop, bottomTop)
            XCTAssertLessThan(blockBottom, layout.canvasHeight)
        }
    }
}
