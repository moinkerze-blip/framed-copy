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

    // MARK: Landschaft

    /// Strand: heller Himmel über dunklem Sand, Horizont bei 0,45, ein kleiner Gegenstand oder die Sonne.
    private func beach(object: NormRect, color: SIMD3<Double>, saliency: Double = 0.7,
                       peak: NormPoint? = nil) -> SceneFeatures {
        let peak = peak ?? object.center
        let side = 68
        let values = (0..<side * side).map { index -> Double in
            let x = (Double(index % side) + 0.5) / Double(side) - peak.x
            let y = (Double(index / side) + 0.5) / Double(side) - peak.y
            return 0.15 + saliency * exp(-(x * x + y * y) / (2 * 0.03 * 0.03))
        }
        let colors = (0..<48).map { row in
            (0..<32).map { column -> SIMD3<Double> in
                let x = (Double(column) + 0.5) / 32, y = (Double(row) + 0.5) / 48
                if x > object.minX, x < object.maxX, y > object.minY, y < object.maxY { return color }
                return y < 0.45 ? SIMD3(0.45, 0.6, 0.82) : SIMD3(0.4, 0.34, 0.28)
            }
        }
        return SceneFeatures(
            imageAspect: 0.75, saliency: SaliencyMap(columns: side, rows: side, values: values),
            objects: saliency > 0 ? [DetectedRegion(rect: object, confidence: 0.6)] : [],
            faces: [], people: [], horizon: HorizonEstimate(angleDegrees: 0, y: 0.45),
            labels: [ClassificationLabel("beach", 0.8)],
            light: LightMeasurement(meanLuminance: 0.5, centerLuminance: 0.5, warmth: 0),
            aestheticGrid: AestheticGrid(grid: colors))
    }

    private func landscape(_ scene: SceneFeatures, zoom: Double) throws -> SceneSuggestion {
        try RuleBasedSceneAnalyzer(extractor: Extractor(scene: scene)).suggestion(
            for: scene, analysisZoom: zoom, context: AnalysisContext(zoomRange: 0.5...8))
    }

    func testSmallObjectOnBeachIsBroughtCloserWithSurroundings() throws {
        for x in [0.2, 0.3, 0.5, 0.7] {
            for zoom in [0.5, 1.0] {
                let boat = NormRect(x: x, y: 0.55, width: 0.12, height: 0.05)
                let result = try landscape(beach(object: boat, color: SIMD3(0.75, 0.15, 0.12)), zoom: zoom)
                let share = max(boat.width / result.rect.width, boat.height / result.rect.height)
                XCTAssertGreaterThan(visible(boat, in: result.rect), 0.98, "\(x), \(zoom)")
                XCTAssertGreaterThan(share, 0.35, "\(x), \(zoom)")
                XCTAssertLessThanOrEqual(share, 0.65 + 1e-9, "\(x), \(zoom)")
            }
        }
    }

    /// Auch ein sehr kleiner Gegenstand wird aus dem Ultraweitwinkel deutlich näher geholt.
    func testTinyObjectOnBeachIsBroughtCloser() throws {
        for width in [0.05, 0.08] {
            let boat = NormRect(x: 0.3, y: 0.55, width: width, height: width * 0.45)
            let result = try landscape(beach(object: boat, color: SIMD3(0.75, 0.15, 0.12)), zoom: 0.5)
            XCTAssertGreaterThan(visible(boat, in: result.rect), 0.98, "\(width)")
            XCTAssertGreaterThanOrEqual(result.desiredZoom, 1.5, "\(width)")
            XCTAssertLessThan(result.rect.width, 0.34, "\(width)")
        }
    }

    /// Längliche Gegenstände mit der Aufmerksamkeitsspitze an einem Ende bleiben ganz im Rahmen.
    func testElongatedObjectWithPeakAtItsEndIsNotCut() throws {
        let objects = [
            NormRect(x: 0.35, y: 0.55, width: 0.25, height: 0.03), NormRect(x: 0.02, y: 0.6, width: 0.25, height: 0.03),
            NormRect(x: 0.73, y: 0.6, width: 0.25, height: 0.03), NormRect(x: 0.5, y: 0.4, width: 0.03, height: 0.25),
            NormRect(x: 0.5, y: 0.73, width: 0.03, height: 0.25),
        ]
        for object in objects {
            for end in [0.03, 0.97] {
                let peak = NormPoint(x: object.x + object.width * end, y: object.y + object.height * end)
                let scene = beach(object: object, color: SIMD3(0.75, 0.15, 0.12), peak: peak)
                let label = "\(object), \(end)"
                let detail = try XCTUnwrap(CropPlanner().landscapeDetail(
                    tooSmallIn: .unit, features: scene, photoAspect: 0.75, maximumMagnification: 16), label)
                XCTAssertGreaterThan(visible(object, in: detail.rect), 0.998, label)
                XCTAssertTrue(detail.rect.minX >= -1e-9 && detail.rect.maxX <= 1 + 1e-9, label)
                XCTAssertTrue(detail.rect.minY >= -1e-9 && detail.rect.maxY <= 1 + 1e-9, label)
                XCTAssertGreaterThan(visible(object, in: try landscape(scene, zoom: 0.5).rect), 0.998, label)
            }
        }
    }

    /// Ungültige Werte der öffentlichen Konfiguration schalten die Regeln ab, ohne abzustürzen.
    func testInvalidConfigurationDisablesDetailRules() {
        let boat = beach(object: NormRect(x: 0.3, y: 0.55, width: 0.12, height: 0.05), color: SIMD3(0.75, 0.15, 0.12))
        for value in [Double.nan, .infinity, -.infinity, -0.1, 1.5] {
            var planner = CropPlanner()
            planner.configuration.focalDetailMaximumArea = value
            XCTAssertNil(planner.focalDetail(
                missedBy: large, features: scene(smallPeak: 0.8), photoAspect: 0.75, maximumMagnification: 8), "\(value)")
            planner = CropPlanner()
            planner.configuration.landscapeDetailShare = value
            XCTAssertNil(planner.landscapeDetail(
                tooSmallIn: .unit, features: boat, photoAspect: 0.75, maximumMagnification: 8), "\(value)")
        }
    }

    /// Die Sonne ist der hellste Punkt, aber kein Motiv zum Heranzoomen.
    func testSunInLandscapeKeepsContext() throws {
        let sun = NormRect(x: 0.45, y: 0.3, width: 0.08, height: 0.06)
        let result = try landscape(beach(object: sun, color: SIMD3(1, 0.97, 0.85)), zoom: 1)
        XCTAssertLessThanOrEqual(result.desiredZoom, 1.5 + 1e-9)
        XCTAssertNil(CropPlanner().landscapeDetail(
            tooSmallIn: .unit, features: beach(object: sun, color: SIMD3(1, 0.97, 0.85)), photoAspect: 0.75, maximumMagnification: 8))
    }

    /// Aus dem Ultraweitwinkel darf eine Landschaft bis 1,5× der Hauptkamera, ab 1× wie bisher.
    func testLandscapeLimitStartsAtMainCamera() {
        let analyzer = RuleBasedSceneAnalyzer(extractor: Extractor(scene: scene(smallPeak: 0.8)))
        XCTAssertEqual(analyzer.landscapeLimit(analysisZoom: 0.5) * 0.5, 1.5, accuracy: 1e-9)
        XCTAssertEqual(analyzer.landscapeLimit(analysisZoom: 1), 1.5, accuracy: 1e-9)
        XCTAssertEqual(analyzer.landscapeLimit(analysisZoom: 2), 1.5, accuracy: 1e-9)
    }
}
