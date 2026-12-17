#if canImport(Vision) && canImport(CoreVideo)
    import CameraKit
    import CoreVideo
    import Foundation
    import SceneGuide
    import XCTest

    /// Tracking auf einem gezeichneten Video (C3): ein Motiv wandert über eine strukturierte
    /// Fläche. Läuft nur auf Apple-Plattformen.
    final class VisionTrackerTests: XCTestCase {
        static let width = 480
        static let height = 640

        /// Motiv: Quadrat mit Schachbrettmuster (gut verfolgbar), Mitte bei (cx, cy).
        static func frame(cx: Double, cy: Double, size: Double = 0.18, time: Double) throws
            -> CameraFrame
        {
            var created: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &created)
            let buffer = try XCTUnwrap(created)
            CVPixelBufferLockBaseAddress(buffer, [])
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            let base = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer))
            let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
            let halfW = size / 2
            let halfH = size / 2 * Double(width) / Double(height)
            for y in 0..<height {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt8.self)
                let v = (Double(y) + 0.5) / Double(height)
                for x in 0..<width {
                    let u = (Double(x) + 0.5) / Double(width)
                    var c: (UInt8, UInt8, UInt8)
                    if abs(u - cx) <= halfW, abs(v - cy) <= halfH {
                        let checker =
                            (Int((u - cx + halfW) / halfW * 4) + Int((v - cy + halfH) / halfH * 4))
                            .isMultiple(of: 2)
                        c = checker ? (230, 40, 30) : (250, 220, 20)
                    } else {
                        // Ruhiger Hintergrund mit leichtem Verlauf.
                        let g = UInt8(90 + 40 * v)
                        c = (g / 2, g, UInt8(140 - 30 * u))
                    }
                    row[4 * x] = c.2
                    row[4 * x + 1] = c.1
                    row[4 * x + 2] = c.0
                    row[4 * x + 3] = 255
                }
            }
            return CameraFrame(
                pixelBuffer: PixelBufferRef(buffer), timestamp: time, orientation: .up,
                zoomFactor: 1)
        }

        static func box(cx: Double, cy: Double, size: Double = 0.18) -> NormRect {
            NormRect(
                center: NormPoint(x: cx, y: cy), width: size,
                height: size * Double(width) / Double(height))
        }

        /// Rahmen bleibt auf dem Motiv: Abweichung der Mitte < 5 % je Bild.
        func testFollowsMovingSubject() async throws {
            let tracker = VisionSceneTracker()
            await tracker.start(generation: 3, rect: Self.box(cx: 0.3, cy: 0.4))
            var maxDeviation = 0.0
            for step in 0..<40 {
                let cx = 0.3 + 0.01 * Double(step)
                let cy = 0.4 + 0.004 * Double(step)
                let frame = try Self.frame(cx: cx, cy: cy, time: Double(step) / 30)
                let sample = await tracker.track(frame)
                let result = try XCTUnwrap(sample)
                XCTAssertEqual(result.generation, 3)
                let rect = try XCTUnwrap(result.rect, "Bild \(step)")
                maxDeviation = max(
                    maxDeviation, rect.center.distance(to: NormPoint(x: cx, y: cy)))
            }
            print("Größte Abweichung der Rahmenmitte: \(maxDeviation)")
            XCTAssertLessThan(maxDeviation, 0.05)
        }

        /// Läuft das Motiv aus dem Bild, meldet das Tracking den Verlust.
        func testSubjectLeavingFrameIsLost() async throws {
            let tracker = VisionSceneTracker()
            await tracker.start(generation: 1, rect: Self.box(cx: 0.7, cy: 0.5))
            var lost = false
            for step in 0..<40 {
                let cx = 0.7 + 0.02 * Double(step)
                let frame = try Self.frame(cx: cx, cy: 0.5, time: Double(step) / 30)
                let result = await tracker.track(frame)
                let sample = try XCTUnwrap(result)
                if sample.isLost(GuideConfiguration()) {
                    lost = true
                    XCTAssertGreaterThan(cx, 0.85, "zu früh verloren")
                    break
                }
            }
            XCTAssertTrue(lost)
        }

        func testStopEndsResults() async throws {
            let tracker = VisionSceneTracker()
            await tracker.start(generation: 1, rect: Self.box(cx: 0.5, cy: 0.5))
            await tracker.stop()
            let frame = try Self.frame(cx: 0.5, cy: 0.5, time: 0)
            let sample = await tracker.track(frame)
            XCTAssertNil(sample)
        }
    }
#endif
