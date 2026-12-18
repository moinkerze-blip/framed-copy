import Foundation
import Motion
import XCTest

final class LevelMeterTests: XCTestCase {
    private func gravity(_ degrees: Double) -> (x: Double, y: Double) {
        let r = degrees * .pi / 180
        return (sin(r), -cos(r))
    }

    func testRollFromGravity() {
        XCTAssertEqual(LevelMeter.rollDegrees(gravityX: 0, gravityY: -1), 0, accuracy: 1e-9)
        // Oberkante nach rechts (im Uhrzeigersinn) → Schwerkraft zeigt zur rechten Geräteseite.
        XCTAssertEqual(LevelMeter.rollDegrees(gravityX: 1, gravityY: 0), 90, accuracy: 1e-9)
        XCTAssertEqual(LevelMeter.rollDegrees(gravityX: -1, gravityY: 0), -90, accuracy: 1e-9)
        for degrees in [-170.0, -45, -1.5, 0.7, 12, 179] {
            let g = gravity(degrees)
            XCTAssertEqual(
                LevelMeter.rollDegrees(gravityX: g.x, gravityY: g.y), degrees, accuracy: 1e-9)
        }
    }

    func testThreshold() {
        for (degrees, level) in [
            (0.0, true), (1.5, true), (-1.5, true), (1.51, false), (-4, false),
        ] {
            var meter = LevelMeter()
            let reading = meter.update(rollDegrees: degrees)
            XCTAssertEqual(reading?.isLevel, level, "\(degrees)°")
        }
    }

    func testLowPassSmoothsNoise() {
        var meter = LevelMeter()
        _ = meter.update(rollDegrees: 0)
        var maxSmoothed = 0.0
        for index in 0..<200 {
            // ±3° Zittern um 0°.
            let noisy = index.isMultiple(of: 2) ? 3.0 : -3.0
            let reading = meter.update(rollDegrees: noisy)
            maxSmoothed = max(maxSmoothed, abs(reading?.rollDegrees ?? 0))
        }
        XCTAssertLessThan(maxSmoothed, 1.5)
    }

    func testFollowsSteadyTilt() {
        var meter = LevelMeter()
        var reading: LevelReading?
        for _ in 0..<60 { reading = meter.update(rollDegrees: 10) }
        XCTAssertEqual(reading?.rollDegrees ?? 0, 10, accuracy: 0.01)
        XCTAssertEqual(reading?.isLevel, false)
    }

    func testNoJumpAcrossPlusMinus180() {
        var meter = LevelMeter(smoothing: 0.5)
        _ = meter.update(rollDegrees: 179)
        let reading = meter.update(rollDegrees: -179)
        // Mittelwert der Vektoren liegt bei ±180°, nicht bei 0°.
        XCTAssertGreaterThan(abs(reading?.rollDegrees ?? 0), 179)
    }

    func testHapticOnceWhenSnappingToLevel() {
        var meter = LevelMeter(smoothing: 1)
        let sequence: [Double] = [5, 4, 2, 1.4, 1.0, 1.6, 1.2, 0.5, 2.5, 1.0, 4, 1.0]
        var snapIndices: [Int] = []
        for (index, degrees) in sequence.enumerated() {
            if meter.update(rollDegrees: degrees)?.didSnapToLevel == true {
                snapIndices.append(index)
            }
        }
        // Einrasten bei 1,4°; Schwanken um 1,5° und bis 2,5° löst nichts aus; nach 4° wieder.
        XCTAssertEqual(snapIndices, [3, 11])
    }

    func testNoHapticWhenStartingLevel() {
        var meter = LevelMeter(smoothing: 1)
        XCTAssertEqual(meter.update(rollDegrees: 0)?.didSnapToLevel, false)
    }

    func testFlatPhoneKeepsLastReading() {
        var meter = LevelMeter(smoothing: 1)
        XCTAssertNil(meter.update(gravityX: 0.01, gravityY: -0.01))
        let reading = meter.update(rollDegrees: 8)
        XCTAssertEqual(meter.update(gravityX: 0.05, gravityY: 0.0), reading)
    }

    /// Weg über den Provider: Schwerkraft → `LevelMeter.sample` → Strom → `update(rollDegrees:)`.
    /// Liegt das Handy danach flach, darf weder ein neuer Wert noch Haptik entstehen.
    func testProviderPathSkipsFlatPhone() async {
        let tilt = 8 * Double.pi / 180
        let gravity: [(x: Double, y: Double)] = [
            (sin(tilt), -cos(tilt)),  // gültige Schräglage, 8°
            (0.01, -0.02),  // flach
            (0.0, 0.0),  // flach
            (-0.03, 0.01),  // flach
        ]
        let samples = gravity.enumerated().compactMap { index, g in
            LevelMeter.sample(gravityX: g.x, gravityY: g.y, timestamp: Double(index))
        }
        XCTAssertEqual(samples.count, 1)
        XCTAssertEqual(samples.first?.rollDegrees ?? 0, 8, accuracy: 1e-9)

        var meter = LevelMeter(smoothing: 1)
        var readings: [LevelReading] = []
        for await sample in FakeMotionProvider(samples: samples).makeRollStream() {
            if let reading = meter.update(rollDegrees: sample.rollDegrees) {
                readings.append(reading)
            }
        }
        XCTAssertEqual(readings.count, 1)
        XCTAssertEqual(meter.last?.rollDegrees ?? 0, 8, accuracy: 1e-9)
        XCTAssertEqual(meter.last?.isLevel, false)
        XCTAssertFalse(readings.contains { $0.didSnapToLevel })
    }

    func testSampleThresholdMatchesMeter() {
        XCTAssertNil(LevelMeter.sample(gravityX: 0.1, gravityY: -0.1, timestamp: 0))
        XCTAssertNotNil(LevelMeter.sample(gravityX: 0, gravityY: -0.2, timestamp: 0))
        XCTAssertEqual(
            LevelMeter().minimumInPlaneGravity, LevelMeter.defaultMinimumInPlaneGravity)
    }
}
