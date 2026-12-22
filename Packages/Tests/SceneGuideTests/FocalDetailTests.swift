import CameraKit
import Foundation
import XCTest

@testable import SceneGuide

/// Kleines Motiv neben einem großen Gegenstand (F7–F11).
final class FocalDetailTests: XCTestCase {
    private struct Extractor: SceneFeatureExtracting {
        let scene: SceneFeatures
        func features(of frame: CameraFrame) async throws -> SceneFeatures { scene }
    }

    private let large = NormRect(x: 0.58, y: 0.52, width: 0.35, height: 0.38)
    private let small = NormRect(x: 0.225, y: 0.28, width: 0.05, height: 0.04)

    /// Großer Gegenstand (Gipfel 0,5) und kleines Motiv mit einstellbarer Auffälligkeit.
    private func scene(smallPeak: Double, spread: Double = 0.025, people: [DetectedRegion] = [],
                       labels: [ClassificationLabel] = []) -> SceneFeatures {
        let side = 68
        var values = [Double](repeating: 0.15, count: side * side)
        for index in values.indices {
            let x = (Double(index % side) + 0.5) / Double(side)
            let y = (Double(index / side) + 0.5) / Double(side)
            func bump(_ center: NormPoint, _ sigma: Double) -> Double {
                exp(-(pow(x - center.x, 2) + pow(y - center.y, 2)) / (2 * sigma * sigma))
            }
            values[index] += 0.5 * bump(large.center, 0.13) + smallPeak * bump(small.center, spread)
        }
        // Grobes Farbraster wie im echten Scan: ruhiger Grund, dunkler Gegenstand, farbiges Detail.
        let colors = (0..<48).map { row in
            (0..<32).map { column -> SIMD3<Double> in
                let point = NormPoint(x: (Double(column) + 0.5) / 32, y: (Double(row) + 0.5) / 48)
                func inside(_ rect: NormRect) -> Bool {
                    point.x > rect.minX && point.x < rect.maxX && point.y > rect.minY && point.y < rect.maxY
                }
                if inside(small) { return SIMD3(0.85, 0.3, 0.15) }
                if inside(large) { return SIMD3(0.35, 0.30, 0.28) }
                return SIMD3(repeating: 0.45 + Double((row * 31 + column * 17) % 7) * 0.004)
            }
        }
        return SceneFeatures(
            imageAspect: 0.75, saliency: SaliencyMap(columns: side, rows: side, values: values),
            objects: [DetectedRegion(rect: large, confidence: 0.8), DetectedRegion(rect: small, confidence: 0.6)],
            faces: [], people: people, horizon: nil, labels: labels,
            light: LightMeasurement(meanLuminance: 0.5, centerLuminance: 0.5, warmth: 0),
            aestheticGrid: AestheticGrid(grid: colors))
    }

    private func rect(for scene: SceneFeatures) throws -> NormRect {
        try RuleBasedSceneAnalyzer(extractor: Extractor(scene: scene)).suggestion(
            for: scene, analysisZoom: 1, context: AnalysisContext(zoomRange: 1...8)).rect
    }

    private func visible(_ object: NormRect, in crop: NormRect) -> Double {
        object.intersection(crop).area / object.area
    }

    func testClearlyStrongerSmallSubjectBeatsLargeObject() throws {
        let crop = try rect(for: scene(smallPeak: 0.8))
        XCTAssertGreaterThan(visible(small, in: crop), 0.98)
        let x = (small.center.x - crop.x) / crop.width
        let y = (small.center.y - crop.y) / crop.height
        XCTAssertTrue((0.12...0.88).contains(x) && (0.12...0.88).contains(y), "\(x), \(y)")
        XCTAssertGreaterThan(small.width / crop.width, 0.1, "das kleine Motiv soll größer ins Bild")
    }

    func testWeakerSmallSubjectKeepsLargeObject() throws {
        let crop = try rect(for: scene(smallPeak: 0.35))
        XCTAssertGreaterThan(visible(large, in: crop), 0.98)
        XCTAssertLessThan(visible(small, in: crop), 0.02)
    }

    func testWidePeakIsNotTreatedAsDetail() {
        XCTAssertNil(CropPlanner().focalDetail(
            missedBy: large, features: scene(smallPeak: 0.8, spread: 0.2), photoAspect: 0.75, maximumMagnification: 8))
    }

    func testDetailInsideChosenCropChangesNothing() {
        XCTAssertNil(CropPlanner().focalDetail(
            missedBy: .unit, features: scene(smallPeak: 0.8), photoAspect: 0.75, maximumMagnification: 8))
    }

    /// Eine Person im gewählten Rahmen hat Vorrang vor einem auffälligen Detail.
    func testPersonInCropIsKept() {
        let person = DetectedRegion(rect: large, confidence: 0.9)
        XCTAssertNil(CropPlanner().focalDetail(
            missedBy: large, features: scene(smallPeak: 0.8, people: [person]), photoAspect: 0.75, maximumMagnification: 8))
    }
}
