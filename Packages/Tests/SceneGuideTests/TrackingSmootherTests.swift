import CameraKit
import SceneGuide
import XCTest

final class TrackingSmootherTests: XCTestCase {
    func testFirstValueIsTakenAsIs() {
        var smoother = TrackingSmoother()
        let rect = NormRect(x: 0.2, y: 0.3, width: 0.2, height: 0.2)
        XCTAssertEqual(smoother.add(rect), rect)
    }

    func testJitterIsReduced() {
        var smoother = TrackingSmoother()
        smoother.reset(to: NormRect(center: .center, width: 0.3, height: 0.3))
        var generator = SeededGenerator(seed: 3)
        var maxRaw = 0.0
        var maxSmoothed = 0.0
        for _ in 0..<300 {
            let dx = Double.random(in: -0.02...0.02, using: &generator)
            let dy = Double.random(in: -0.02...0.02, using: &generator)
            let raw = NormRect(
                center: NormPoint(x: 0.5 + dx, y: 0.5 + dy), width: 0.3, height: 0.3)
            let smoothed = smoother.add(raw)
            maxRaw = max(maxRaw, raw.center.distance(to: .center))
            maxSmoothed = max(maxSmoothed, smoothed.center.distance(to: .center))
        }
        XCTAssertLessThan(maxSmoothed, maxRaw * 0.8)
    }

    func testFollowsSteadyMovementClosely() {
        var smoother = TrackingSmoother()
        smoother.reset(to: NormRect(center: NormPoint(x: 0.3, y: 0.5), width: 0.2, height: 0.2))
        var last = NormRect.unit
        for step in 1...30 {
            let x = 0.3 + Double(step) * 0.01
            last = smoother.add(
                NormRect(center: NormPoint(x: x, y: 0.5), width: 0.2, height: 0.2))
        }
        // Rückstand bei 0,01 je Bild und Gewicht 0,5: höchstens ~0,01.
        XCTAssertEqual(last.center.x, 0.6, accuracy: 0.015)
        XCTAssertEqual(last.width, 0.2, accuracy: 1e-9)
    }

    func testZoomReprojectsHistoryBeforeSmoothing() {
        var smoother = TrackingSmoother()
        let original = NormRect(center: NormPoint(x: 0.6, y: 0.45), width: 0.2, height: 0.2)
        smoother.reset(to: original)
        smoother.reproject(by: 2)
        let expected = original.scaledAroundViewfinderCenter(by: 2)
        let result = smoother.add(expected)
        XCTAssertEqual(result.center.x, expected.center.x, accuracy: 1e-9)
        XCTAssertEqual(result.center.y, expected.center.y, accuracy: 1e-9)
        XCTAssertEqual(result.width, expected.width, accuracy: 1e-9)
        XCTAssertEqual(result.height, expected.height, accuracy: 1e-9)
    }

    func testInvalidZoomDoesNotChangeHistory() {
        var smoother = TrackingSmoother()
        smoother.reset(to: .unit)
        smoother.reproject(by: .nan)
        smoother.reproject(by: 0)
        XCTAssertEqual(smoother.current, .unit)
    }

    func testSizeIsSmoothedMoreThanPosition() {
        var smoother = TrackingSmoother()
        smoother.reset(to: NormRect(center: .center, width: 0.2, height: 0.2))
        let result = smoother.add(
            NormRect(center: NormPoint(x: 0.6, y: 0.5), width: 0.3, height: 0.3))
        XCTAssertEqual(result.center.x, 0.55, accuracy: 1e-9)
        XCTAssertEqual(result.width, 0.225, accuracy: 1e-9)
    }

    func testRectLeavingRightEdgeIsExtendedAndBecomesLost() {
        var smoother = TrackingSmoother(positionWeight: 1, sizeWeight: 1)
        smoother.reset(to: NormRect(x: 0.6, y: 0.4, width: 0.3, height: 0.2))
        // Vision meldet nur noch den sichtbaren Teil am rechten Rand.
        var result = NormRect.unit
        for visibleWidth in [0.25, 0.2, 0.15, 0.12] {
            result = smoother.add(
                NormRect(x: 1 - visibleWidth, y: 0.4, width: visibleWidth, height: 0.2))
        }
        XCTAssertEqual(result.width, 0.3, accuracy: 1e-9)
        XCTAssertEqual(result.minX, 0.88, accuracy: 1e-9)
        XCTAssertEqual(result.visibleFraction, 0.4, accuracy: 1e-9)
        let sample = TrackingSample(generation: 1, rect: result, confidence: 0.9, timestamp: 0)
        XCTAssertTrue(sample.isLost(GuideConfiguration()))
    }

    func testRectLeavingTopEdgeIsExtendedUpward() {
        var smoother = TrackingSmoother(positionWeight: 1, sizeWeight: 1)
        smoother.reset(to: NormRect(x: 0.4, y: 0.05, width: 0.2, height: 0.3))
        let result = smoother.add(NormRect(x: 0.4, y: 0, width: 0.2, height: 0.1))
        XCTAssertEqual(result.height, 0.3, accuracy: 1e-9)
        XCTAssertEqual(result.maxY, 0.1, accuracy: 1e-9)
        XCTAssertLessThan(result.minY, 0)
    }

    func testRectTouchingEdgeWithoutShrinkingIsKept() {
        var smoother = TrackingSmoother(positionWeight: 1, sizeWeight: 1)
        smoother.reset(to: NormRect(x: 0.75, y: 0.4, width: 0.25, height: 0.2))
        let rect = NormRect(x: 0.76, y: 0.4, width: 0.24, height: 0.2)
        XCTAssertEqual(smoother.add(rect), rect)
    }

    func testObjectFillingWholeWidthIsNotExtended() {
        var smoother = TrackingSmoother(positionWeight: 1, sizeWeight: 1)
        smoother.reset(to: NormRect(x: 0, y: 0.3, width: 1, height: 0.4))
        let rect = NormRect(x: 0, y: 0.3, width: 1, height: 0.4)
        XCTAssertEqual(smoother.add(rect), rect)
    }

    func testReset() {
        var smoother = TrackingSmoother()
        _ = smoother.add(NormRect(x: 0, y: 0, width: 0.1, height: 0.1))
        smoother.reset(to: nil)
        XCTAssertNil(smoother.current)
        let rect = NormRect(x: 0.5, y: 0.5, width: 0.2, height: 0.2)
        XCTAssertEqual(smoother.add(rect), rect)
    }
}

/// Reproduzierbarer Zufall für Rauschtests (auch in AutoZoomTests).
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
