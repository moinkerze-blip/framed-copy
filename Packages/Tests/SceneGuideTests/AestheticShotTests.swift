import CameraKit
import XCTest
@testable import SceneGuide

final class AestheticShotTests: XCTestCase {
    // Compare both crops in the same normalized source image, independent of labels.
    private func compareCrops(_ original: NormRect, _ alternative: NormRect, subject: NormRect)
        throws -> (iou: Double, originalCoverage: Double, alternativeCoverage: Double) {
        let shared = original.intersection(alternative).area
        let union = original.area + alternative.area - shared
        guard union > 0, subject.area > 0 else { throw ComparisonError.emptyRegion }
        return (shared / union, subject.intersection(original).area / subject.area,
                subject.intersection(alternative).area / subject.area)
    }

    private enum ComparisonError: Error { case emptyRegion }

    func testCropComparisonMeasuresOverlapAndSubjectRetention() throws {
        let left = NormRect(x: 0, y: 0, width: 0.5, height: 1)
        let right = NormRect(x: 0.25, y: 0, width: 0.5, height: 1)
        let subject = NormRect(x: 0.375, y: 0.25, width: 0.25, height: 0.5)
        let result = try compareCrops(left, right, subject: subject)
        XCTAssertEqual(result.iou, 1.0 / 3.0, accuracy: 1e-9)
        XCTAssertEqual(result.originalCoverage, 0.5)
        XCTAssertEqual(result.alternativeCoverage, 1)
        XCTAssertThrowsError(try compareCrops(left, right, subject: NormRect(x: 0, y: 0, width: 0, height: 1)))
    }

    private typealias Color = SIMD3<Double>
    private struct Extractor: SceneFeatureExtracting {
        let scene: SceneFeatures
        func features(of frame: CameraFrame) async throws -> SceneFeatures { scene }
    }

    private let neutral = LightMeasurement(meanLuminance: 0.5, centerLuminance: 0.5, warmth: 0)

    private func grid(_ pixel: (Double, Double) -> Color) throws -> AestheticGrid {
        try XCTUnwrap(AestheticGrid(grid: (0..<48).map { row in
            (0..<32).map { col in pixel((Double(col) + 0.5) / 32, (Double(row) + 0.5) / 48) }
        }))
    }

    private func features(_ grid: AestheticGrid, subject: NormRect?, horizon: Double? = nil,
                          labels: [ClassificationLabel] = []) -> SceneFeatures {
        let map = subject.map { SaliencyMap.fromRegions([DetectedRegion(rect: $0, confidence: 1)]) }
            ?? SaliencyMap(columns: 32, rows: 48, values: Array(repeating: 1, count: 32 * 48))
        return SceneFeatures(imageAspect: 0.75, saliency: map,
                             horizon: horizon.map { HorizonEstimate(angleDegrees: 0, y: $0) },
                             labels: labels, light: neutral, aestheticGrid: grid)
    }

    func testPairedLeadingLinesRatherThanSingleSlantedEdge() throws {
        let path = try grid { x, y in
            let halfWidth = max(0.03, (y - 0.25) * 0.45)
            if y < 0.25 { return Color(0.25, 0.5, 0.8) }
            return abs(x - 0.5) < halfWidth ? Color(0.75, 0.65, 0.45) : Color(0.15, 0.25, 0.15)
        }
        let oneEdge = try grid { x, y in
            x < 0.5 + (y - 0.25) * 0.45 ? Color(0.75, 0.65, 0.45) : Color(0.15, 0.25, 0.15)
        }
        XCTAssertGreaterThan(AestheticScoring(path).leadingLineScore(.unit),
                             AestheticScoring(oneEdge).leadingLineScore(.unit) + 0.2)
    }

    func testDistinctSmallVisualTargetsDoNotProduceSameLargeFrame() throws {
        let planner = CropPlanner()
        let positions = [NormPoint(x: 0.23, y: 0.3), NormPoint(x: 0.76, y: 0.7)]
        var crops: [NormRect] = []
        for center in positions {
            let rgb = try grid { x, y in
                let distance = hypot(x - center.x, y - center.y)
                return distance < 0.08 ? Color(0.9, 0.3, 0.12) : Color(0.35, 0.48, 0.6)
            }
            // A diffuse attention floor is typical in a busy wide view. The
            // local peak should drive the crop even though the entire view has mass.
            let values = (0..<48).flatMap { row in
                (0..<32).map { col in
                    let dx = (Double(col) + 0.5) / 32 - center.x
                    let dy = (Double(row) + 0.5) / 48 - center.y
                    return 0.35 + 0.65 * exp(-(dx * dx + dy * dy) / 0.012)
                }
            }
            let scene = SceneFeatures(imageAspect: 0.75,
                saliency: SaliencyMap(columns: 32, rows: 48, values: values),
                light: neutral, aestheticGrid: rgb)
            let plan = try XCTUnwrap(planner.plan(scene, photoAspect: 0.75, maximumMagnification: 4))
            XCTAssertGreaterThan(plan.magnification, 1.75, "localized detail should not always produce the largest crop")
            XCTAssertTrue(plan.rect.minX <= center.x && plan.rect.maxX >= center.x)
            XCTAssertTrue(plan.rect.minY <= center.y && plan.rect.maxY >= center.y)
            crops.append(plan.rect)
        }
        XCTAssertGreaterThan(crops[0].center.distance(to: crops[1].center), 0.35)
    }

    func testInterestingSceneCanBeatObviousHighAttentionObject() throws {
        // Left: a high-attention neutral rectangular object. Right: small dark
        // subject, bright warm background, and coherent surrounding shapes.
        let rgb = try grid { x, y in
            if x < 0.48 {
                return (0.10...0.34).contains(x) && (0.15...0.85).contains(y)
                    ? Color(repeating: 0.58) : Color(repeating: 0.40)
            }
            if y > 0.66 { return Color(0.12, 0.18, 0.22) }
            if (0.73...0.79).contains(x) && (0.43...0.70).contains(y) { return Color(0.06, 0.08, 0.10) }
            return Color(0.93 - 0.4 * y, 0.48 + 0.15 * y, 0.25 + 0.35 * (1 - y))
        }
        let highAttention = NormRect(x: 0.10, y: 0.15, width: 0.24, height: 0.70)
        let subtle = NormRect(x: 0.73, y: 0.43, width: 0.06, height: 0.24)
        let saliency = SaliencyMap.fromRegions([.init(rect: highAttention, confidence: 1), .init(rect: subtle, confidence: 0.15)])
        let scene = SceneFeatures(imageAspect: 0.75, saliency: saliency,
                                  objects: [.init(rect: highAttention, confidence: 0.9)],
                                  people: [.init(rect: subtle, confidence: 0.8)],
                                  light: neutral, aestheticGrid: rgb)
        let planner = CropPlanner()
        let baseline = try XCTUnwrap(planner.plan(scene, photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertLessThan(baseline.rect.center.x, 0.5)
        let opportunity = try XCTUnwrap(planner.visualOpportunity(to: baseline.rect, features: scene,
                                                                 photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertGreaterThan(opportunity.rect.center.x, 0.5)
        let gridX = opportunity.rect.x / (1 - opportunity.rect.width) * 6
        let gridY = opportunity.rect.y / (1 - opportunity.rect.height) * 6
        XCTAssertGreaterThan(max(abs(gridX - gridX.rounded()), abs(gridY - gridY.rounded())), 0.01,
                             "the independent composition should refine beyond the coarse grid")

        let permissive = try XCTUnwrap(planner.visualOpportunity(to: baseline.rect, features: scene,
            photoAspect: 0.75, maximumMagnification: 4, minimumGain: 0))
        XCTAssertEqual(permissive, opportunity, "the threshold must not change the winning composition")
        XCTAssertNil(planner.visualOpportunity(to: baseline.rect, features: scene,
            photoAspect: 0.75, maximumMagnification: 4, minimumGain: 2),
            "refinement must not bypass the minimum photographic gain")

        XCTAssertGreaterThan(subtle.intersection(opportunity.rect).area / subtle.area, 0.98)
        let comparison = try compareCrops(baseline.rect, opportunity.rect, subject: subtle)
        XCTAssertLessThan(comparison.iou, 0.70)
        print("Visual opportunity IoU=\(comparison.iou) coverage=\(comparison.originalCoverage) -> \(comparison.alternativeCoverage)")
        let selected = try RuleBasedSceneAnalyzer(extractor: Extractor(scene: scene)).suggestion(
            for: scene, analysisZoom: 1, context: AnalysisContext(zoomRange: 1...4))
        XCTAssertGreaterThan(selected.rect.center.x, 0.5)

        // The gain threshold gates acceptance without changing the winning composition.
        let relaxed = try XCTUnwrap(planner.visualOpportunity(
            to: baseline.rect, features: scene, photoAspect: 0.75,
            maximumMagnification: 4, minimumGain: 0))
        XCTAssertEqual(relaxed.rect, opportunity.rect)
        XCTAssertEqual(relaxed.score, opportunity.score, accuracy: 1e-9)
        XCTAssertNil(planner.visualOpportunity(
            to: baseline.rect, features: scene, photoAspect: 0.75,
            maximumMagnification: 4, minimumGain: 100))
    }

    func testChangingObjectNameDoesNotChooseDifferentVisualRegion() throws {
        let rgb = try grid { x, y in
            if x > 0.55 && y > 0.35 && y < 0.65 { return Color(0.78, 0.24, 0.12) }
            return Color(0.35, 0.5, 0.62)
        }
        var scene = features(rgb, subject: NormRect(x: 0.55, y: 0.35, width: 0.35, height: 0.3))
        let context = AnalysisContext(zoomRange: 1...4)
        let analyzer = RuleBasedSceneAnalyzer(extractor: Extractor(scene: scene))
        scene.labels = [.init("door", 0.9)]
        let door = try analyzer.suggestion(for: scene, analysisZoom: 1, context: context)
        scene.labels = [.init("plant", 0.9)]
        let plant = try analyzer.suggestion(for: scene, analysisZoom: 1, context: context)
        XCTAssertEqual(door.rect, plant.rect)
        XCTAssertEqual(door.desiredZoom, plant.desiredZoom)
    }

    /// Die Tabellen werden einmal pro Raster gebaut und geteilt; die Werte
    /// müssen mit einer frisch gebauten Bewertung übereinstimmen.
    func testSharedScoringMatchesFreshTables() throws {
        let rgb = try grid { x, y in Color(0.2 + 0.7 * x, 0.3 + 0.5 * y, 0.6 - 0.4 * x * y) }
        let fresh = AestheticScoring(columns: rgb.columns, rows: rgb.rows, colors: rgb.colors)
        let shared = AestheticScoring(rgb)
        for rect in [NormRect.unit, NormRect(x: 0.1, y: 0.2, width: 0.5, height: 0.4),
                     NormRect(x: 0.6, y: 0.55, width: 0.3, height: 0.3)] {
            XCTAssertEqual(shared.score(rect), fresh.score(rect), accuracy: 1e-12)
            XCTAssertEqual(shared.leadingLineScore(rect), fresh.leadingLineScore(rect), accuracy: 1e-12)
        }
        XCTAssertEqual(shared.visualInterest, fresh.visualInterest)
    }

    func testBlankWallDoesNotInventPhotoOpportunity() throws {
        let wall = try grid { _, _ in Color(repeating: 0.5) }
        XCTAssertNil(CropPlanner().plan(features(wall, subject: nil), photoAspect: 0.75, maximumMagnification: 4))
    }

    func testSmallPhotoOpportunityDespiteFlatGlobalSaliency() throws {
        let scene = try grid { x, y in
            guard (0.65...0.90).contains(x), (0.30...0.55).contains(y) else {
                return Color(repeating: 0.5)
            }
            if y > 0.44 { return Color(0.08, 0.16, 0.24) }
            if (0.74...0.78).contains(x), y > 0.37 { return Color(repeating: 0.05) }
            return Color(0.90, 0.43, 0.22)
        }
        let plan = try XCTUnwrap(CropPlanner().plan(features(scene, subject: nil), photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertGreaterThan(plan.rect.center.x, 0.6)
        XCTAssertGreaterThan(plan.magnification, 1.5)
    }

    func testRandomHighFrequencyTextureDoesNotInventShot() throws {
        let texture = try grid { x, y in
            let parity = (Int(x * 32) + Int(y * 48)) % 2
            return parity == 0 ? Color(repeating: 0.1) : Color(repeating: 0.9)
        }
        XCTAssertNil(CropPlanner().plan(features(texture, subject: nil), photoAspect: 0.75, maximumMagnification: 4))
    }

    func testSilhouetteAgainstWarmSkyBeatsBlankWall() throws {
        let frame = try grid { x, y in
            if x < 0.45 { return Color(repeating: 0.45) }
            if y > 0.65 { return Color(0.10, 0.16, 0.20) }
            if (0.65...0.73).contains(x), y > 0.42 { return Color(repeating: 0.10) }
            return Color(0.95 - y * 0.2, 0.45 + y * 0.2, 0.28 + (1 - y) * 0.35)
        }
        let scoring = AestheticScoring(frame)
        let blank = NormRect(x: 0.02, y: 0.2, width: 0.4, height: 0.5)
        let silhouette = NormRect(x: 0.55, y: 0.2, width: 0.4, height: 0.5)
        XCTAssertGreaterThan(scoring.score(silhouette), scoring.score(blank) + 0.25)
        let result = try XCTUnwrap(CropPlanner().plan(features(frame, subject: nil), photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertGreaterThan(result.rect.center.x, 0.5)
    }

    func testTurquoiseWaterAndSkyKeepBuildingInComposition() throws {
        let building = NormRect(x: 0.58, y: 0.39, width: 0.13, height: 0.12)
        let frame = try grid { x, y in
            if x > building.minX, x < building.maxX, y > building.minY, y < building.maxY {
                return Color(0.25, 0.16, 0.09)
            }
            return y < 0.48 ? Color(0.15, 0.35, 0.85) : Color(0.04, 0.65, 0.63)
        }
        let scene = features(frame, subject: building, horizon: 0.48, labels: [.init("ocean", 0.95)])
        let plan = try XCTUnwrap(CropPlanner().plan(scene, photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertGreaterThan(building.intersection(plan.rect).area / building.area, 0.95)
        XCTAssertLessThan(plan.rect.minY, 0.48)
        XCTAssertGreaterThan(plan.rect.maxY, 0.48)
        XCTAssertGreaterThan(plan.magnification, 1.5)
    }

    func testBroadMountainPanoramaRemainsWideWithMeasuredColors() throws {
        let panorama = try grid { x, y in
            let silhouette = 0.45 + 0.10 * cos(x * 12)
            if y < silhouette { return Color(0.27, 0.53, 0.82) }
            if y < silhouette + 0.06 { return Color(0.80, 0.83, 0.85) }
            return Color(0.24, 0.32, 0.30)
        }
        let scene = features(panorama, subject: NormRect(x: 0.15, y: 0.36, width: 0.70, height: 0.25),
                             horizon: 0.52, labels: [.init("mountain", 0.9)])
        let analyzer = RuleBasedSceneAnalyzer(extractor: Extractor(scene: scene))
        let suggestion = try analyzer.suggestion(for: scene, analysisZoom: 1, context: AnalysisContext(zoomRange: 1...8))
        XCTAssertLessThanOrEqual(suggestion.desiredZoom, 1.5)
        XCTAssertGreaterThan(suggestion.rect.width, 0.6)
    }

    func testStructuredReflectionBeatsHighFrequencyClutter() throws {
        let frame = try grid { x, y in
            if x < 0.5 {
                let parity = (Int(x * 32) + Int(y * 48)) % 2
                return parity == 0 ? Color(repeating: 0.08) : Color(repeating: 0.90)
            }
            if abs(x - 0.76) < 0.035 || (y > 0.27 && y < 0.37 && abs(x - 0.76) < 0.17) {
                return Color(0.07, 0.16, 0.13)
            }
            return Color(0.36, 0.58, 0.80)
        }
        let scoring = AestheticScoring(frame)
        let left = NormRect(x: 0.04, y: 0.2, width: 0.4, height: 0.4)
        let right = NormRect(x: 0.55, y: 0.2, width: 0.4, height: 0.4)
        XCTAssertGreaterThan(scoring.score(right), scoring.score(left))
        let map = SaliencyMap.fromRegions([
            DetectedRegion(rect: left, confidence: 1), DetectedRegion(rect: right, confidence: 1)
        ])
        let scene = SceneFeatures(imageAspect: 0.75, saliency: map, light: neutral, aestheticGrid: frame)
        let plan = try XCTUnwrap(CropPlanner().plan(scene, photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertGreaterThan(plan.rect.center.x, 0.5)
    }

    func testPeopleAndRockHaveDepthRatherThanIsolatedObject() throws {
        let people = NormRect(x: 0.4, y: 0.62, width: 0.12, height: 0.14)
        let frame = try grid { x, y in
            if y > people.minY && y < people.maxY && x > people.minX && x < people.maxX { return Color(0.75, 0.19, 0.10) }
            if y > 0.24 && y < 0.58 && abs(x - 0.55) < (y - 0.18) * 0.65 { return Color(0.14, 0.17, 0.12) }
            if y > 0.62 { return Color(0.55, 0.45, 0.32) }
            if y > 0.53 { return Color(0.50, 0.75, 0.80) }
            return Color(0.22, 0.49, 0.85)
        }
        let scoring = AestheticScoring(frame)
        let isolated = NormRect(x: 0.38, y: 0.58, width: 0.18, height: 0.18)
        let context = NormRect(x: 0.24, y: 0.17, width: 0.56, height: 0.65)
        XCTAssertGreaterThan(scoring.score(context), scoring.score(isolated))
        var scene = features(frame, subject: people, horizon: 0.58)
        scene.people = [DetectedRegion(rect: people, confidence: 0.9)]
        let plan = try XCTUnwrap(CropPlanner().plan(scene, photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertGreaterThan(people.intersection(plan.rect).area / people.area, 0.95)
        XCTAssertLessThan(plan.rect.minY, 0.53, "Preserve the background behind the people")
    }
    func testPersonWithoutFaceIsNotCutAndRetainsBackground() throws {
        let person = NormRect(x: 0.47, y: 0.55, width: 0.08, height: 0.13)
        let visual = try grid { _, y in y < 0.5 ? Color(0.25, 0.55, 0.8) : Color(0.18, 0.28, 0.14) }
        var scene = features(visual, subject: nil, horizon: 0.5)
        scene.people = [.init(rect: person, confidence: 0.9)]
        let plan = try XCTUnwrap(CropPlanner().plan(scene, photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertGreaterThan(person.intersection(plan.rect).area / person.area, 0.98)
        XCTAssertLessThan(person.height / plan.rect.height, 0.6)
        XCTAssertLessThan(plan.rect.minY, 0.55)
    }
}
