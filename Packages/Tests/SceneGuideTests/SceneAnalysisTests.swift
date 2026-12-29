import CameraKit
import Foundation
import XCTest

@testable import SceneGuide

// MARK: - Testszenen

/// Wichtigkeitskarte mit Gauß-Flecken (Mitte, Breite σ, Gewicht) auf leichtem Grundrauschen.
private func map(
    _ blobs: [(x: Double, y: Double, sigma: Double, weight: Double)],
    columns: Int = 68, rows: Int = 68, floor: Double = 0.01
) -> SaliencyMap {
    var values = [Double](repeating: floor, count: columns * rows)
    for row in 0..<rows {
        let y = (Double(row) + 0.5) / Double(rows)
        for column in 0..<columns {
            let x = (Double(column) + 0.5) / Double(columns)
            for blob in blobs {
                let d2 = (x - blob.x) * (x - blob.x) + (y - blob.y) * (y - blob.y)
                values[row * columns + column] +=
                    blob.weight * exp(-d2 / (2 * blob.sigma * blob.sigma))
            }
        }
    }
    return SaliencyMap(columns: columns, rows: rows, values: values)
}

private let neutralLight = LightMeasurement(meanLuminance: 0.5, centerLuminance: 0.5, warmth: 0)

private func features(
    _ saliency: SaliencyMap,
    objects: [DetectedRegion] = [],
    faces: [DetectedRegion] = [],
    horizon: HorizonEstimate? = nil,
    labels: [ClassificationLabel] = [],
    light: LightMeasurement = neutralLight,
    imageAspect: Double = 0.75
) -> SceneFeatures {
    SceneFeatures(
        imageAspect: imageAspect, saliency: saliency, objects: objects, faces: faces,
        horizon: horizon, labels: labels, light: light)
}

/// 20 Szenen: einzelne Motive an verschiedenen Stellen und Größen, zwei Motive,
/// Motiv am Rand, großes Motiv. Name für die Ergebnis-Tabelle.
private let scenes: [(name: String, map: SaliencyMap)] = {
    var list: [(String, SaliencyMap)] = []
    let spots: [(Double, Double)] = [
        (0.5, 0.5), (0.3, 0.3), (0.7, 0.3), (0.3, 0.7), (0.7, 0.7), (0.15, 0.5), (0.85, 0.5),
        (0.5, 0.12), (0.5, 0.9), (0.1, 0.1),
    ]
    for (index, spot) in spots.enumerated() {
        let sigma = [0.04, 0.06, 0.08][index % 3]
        list.append(("Fleck \(spot.0)/\(spot.1) σ\(sigma)", map([(spot.0, spot.1, sigma, 1)])))
    }
    let pairs: [((Double, Double), (Double, Double))] = [
        ((0.3, 0.4), (0.6, 0.5)), ((0.2, 0.2), (0.8, 0.8)), ((0.4, 0.6), (0.55, 0.65)),
        ((0.25, 0.75), (0.75, 0.25)), ((0.5, 0.3), (0.5, 0.7)),
    ]
    for (a, b) in pairs {
        list.append(("Zwei Flecken", map([(a.0, a.1, 0.05, 1), (b.0, b.1, 0.05, 0.7)])))
    }
    list.append(("Großes Motiv", map([(0.5, 0.55, 0.18, 1)])))
    list.append(
        ("Breites Band", map([(0.3, 0.6, 0.06, 1), (0.5, 0.6, 0.06, 1), (0.7, 0.6, 0.06, 1)])))
    list.append(("Kleines Motiv", map([(0.62, 0.4, 0.02, 1)])))
    list.append(("Rand unten rechts", map([(0.95, 0.95, 0.05, 1)])))
    list.append(("Starkes + schwaches", map([(0.35, 0.45, 0.04, 1), (0.8, 0.2, 0.03, 0.2)])))
    return list
}()

// MARK: - Ausschnittsuche

final class CropPlannerTests: XCTestCase {
    let planner = CropPlanner()

    func testTwentyScenesGiveValidCrops() throws {
        XCTAssertEqual(scenes.count, 20)
        var table = [
            "| Szene | Ausschnitt (x, y, b, h) | Vergrößerung | Inhalt im Ausschnitt | ms |"
        ]
        table.append("|---|---|---|---|---|")
        for scene in scenes {
            let start = Date()
            let plan = try XCTUnwrap(
                planner.plan(features(scene.map), photoAspect: 0.75, maximumMagnification: 8),
                scene.name)
            let ms = Date().timeIntervalSince(start) * 1000
            let r = plan.rect

            // Innerhalb des Bildes.
            XCTAssertGreaterThanOrEqual(r.minX, -1e-9, scene.name)
            XCTAssertGreaterThanOrEqual(r.minY, -1e-9, scene.name)
            XCTAssertLessThanOrEqual(r.maxX, 1 + 1e-9, scene.name)
            XCTAssertLessThanOrEqual(r.maxY, 1 + 1e-9, scene.name)
            // Seitenverhältnis 3:4 im Bild mit 3:4.
            XCTAssertEqual(r.width * 0.75 / r.height, 0.75, accuracy: 1e-9, scene.name)
            // Echter Ausschnitt, und der Großteil des Motivs bleibt drin.
            XCTAssertGreaterThan(plan.magnification, 1, scene.name)
            let coverage = SummedSaliency(scene.map).sum(r) / scene.map.total
            XCTAssertGreaterThan(coverage, 0.3, scene.name)
            XCTAssertLessThan(ms, 300, scene.name)

            table.append(
                String(
                    format: "| %@ | %.2f, %.2f, %.2f, %.2f | %.2f× | %.0f %% | %.1f |",
                    scene.name, r.x, r.y, r.width, r.height, plan.magnification, coverage * 100,
                    ms))
        }
        print(table.joined(separator: "\n"))
    }

    func testSingleSubjectStaysInsideAndAwayFromEdge() throws {
        for (x, y) in [(0.3, 0.3), (0.7, 0.6), (0.5, 0.5), (0.2, 0.75)] {
            let plan = try XCTUnwrap(
                planner.plan(
                    features(map([(x, y, 0.04, 1)])), photoAspect: 0.75, maximumMagnification: 8))
            let r = plan.rect
            let relX = (x - r.x) / r.width
            let relY = (y - r.y) / r.height
            XCTAssertTrue((0.15...0.85).contains(relX), "x \(x): \(relX)")
            XCTAssertTrue((0.15...0.85).contains(relY), "y \(y): \(relY)")
        }
    }

    func testSmallSubjectLandsNearThirds() throws {
        let plan = try XCTUnwrap(
            planner.plan(
                features(map([(0.5, 0.5, 0.03, 1)])), photoAspect: 0.75, maximumMagnification: 8))
        let r = plan.rect
        let relative = NormPoint(x: (0.5 - r.x) / r.width, y: (0.5 - r.y) / r.height)
        XCTAssertGreaterThan(planner.thirdsScore(relative), 0.5, "\(relative)")
    }

    func testSmallerSubjectGetsMoreZoom() throws {
        let small = try XCTUnwrap(
            planner.plan(
                features(map([(0.5, 0.5, 0.03, 1)])), photoAspect: 0.75, maximumMagnification: 8))
        let large = try XCTUnwrap(
            planner.plan(
                features(map([(0.5, 0.5, 0.15, 1)])), photoAspect: 0.75, maximumMagnification: 8))
        XCTAssertGreaterThan(small.magnification, large.magnification)
    }

    func testMaximumMagnificationIsRespected() throws {
        let scene = features(map([(0.5, 0.5, 0.02, 1)]))
        let limited = try XCTUnwrap(
            planner.plan(scene, photoAspect: 0.75, maximumMagnification: 1.6))
        XCTAssertLessThanOrEqual(limited.magnification, 1.6)

        let none = try XCTUnwrap(planner.plan(scene, photoAspect: 0.75, maximumMagnification: 1))
        XCTAssertEqual(none.magnification, 1)
        XCTAssertEqual(none.rect, NormRect(x: 0, y: 0, width: 1, height: 1))
    }

    /// Ohne Personen bleibt der bisherige Plan erhalten; Personen sind optional.
    func testPeopleDefaultsToEmpty() {
        XCTAssertEqual(features(map([(0.6, 0.4, 0.08, 1)])).people, [])
    }

    /// Eine Person, die ganz im Ausschnitt liegt, ändert ihn nicht
    /// (kein Horizont, kein zweites Objekt, also kein Kontextbonus).
    func testPersonInsidePlanKeepsPlan() throws {
        let plain = features(map([(0.6, 0.4, 0.08, 1)]))
        let before = try XCTUnwrap(planner.plan(plain, photoAspect: 0.75, maximumMagnification: 4))
        let person = NormRect(x: before.rect.center.x - before.rect.width * 0.1,
                              y: before.rect.center.y - before.rect.height * 0.1,
                              width: before.rect.width * 0.2, height: before.rect.height * 0.2)
        var withPerson = plain
        withPerson.people = [DetectedRegion(rect: person, confidence: 0.9)]
        let after = try XCTUnwrap(planner.plan(withPerson, photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertEqual(after.rect, before.rect)
    }

    /// Eine Person, die der bisherige Ausschnitt halbiert, wird nicht angeschnitten.
    func testPersonCutByPlanMovesPlan() throws {
        let plain = features(map([(0.6, 0.4, 0.08, 1)]))
        let before = try XCTUnwrap(planner.plan(plain, photoAspect: 0.75, maximumMagnification: 4))
        let person = NormRect(x: before.rect.maxX - 0.04, y: before.rect.center.y - 0.06,
                              width: 0.08, height: 0.12)
        XCTAssertGreaterThan(cutFraction(person, by: before.rect), 0.3, "Vorbedingung: Person halb angeschnitten")
        var withPerson = plain
        withPerson.people = [DetectedRegion(rect: person, confidence: 0.9)]
        let after = try XCTUnwrap(planner.plan(withPerson, photoAspect: 0.75, maximumMagnification: 4))
        XCTAssertNotEqual(after.rect, before.rect)
        XCTAssertLessThan(cutFraction(person, by: after.rect), 0.05)
    }

    private func cutFraction(_ region: NormRect, by crop: NormRect) -> Double {
        let inside = region.intersection(crop).area / region.area
        return min(inside, 1 - inside)
    }

    func testFlatMapWithoutObjectsHasNoSubject() {
        let flat = SaliencyMap(columns: 10, rows: 10, values: Array(repeating: 1, count: 100))
        XCTAssertNil(planner.plan(features(flat), photoAspect: 0.75, maximumMagnification: 8))
        let empty = SaliencyMap(columns: 10, rows: 10, values: Array(repeating: 0, count: 100))
        XCTAssertNil(planner.plan(features(empty), photoAspect: 0.75, maximumMagnification: 8))
    }

    func testFlatMapFallsBackToObjects() throws {
        let flat = SaliencyMap(columns: 10, rows: 10, values: Array(repeating: 1, count: 100))
        let object = NormRect(x: 0.6, y: 0.2, width: 0.2, height: 0.2)
        let plan = try XCTUnwrap(
            planner.plan(
                features(flat, objects: [DetectedRegion(rect: object, confidence: 0.9)]),
                photoAspect: 0.75, maximumMagnification: 8))
        XCTAssertEqual(object.intersection(plan.rect).area, object.area, accuracy: 1e-6)
    }

    func testFaceIsNotCut() throws {
        // Starkes Motiv links, Gesicht direkt daneben: der Ausschnitt nimmt es ganz oder gar nicht.
        let face = NormRect(x: 0.5, y: 0.4, width: 0.12, height: 0.12)
        let plan = try XCTUnwrap(
            planner.plan(
                features(
                    map([(0.35, 0.45, 0.04, 1)]),
                    faces: [DetectedRegion(rect: face, confidence: 1)]),
                photoAspect: 0.75, maximumMagnification: 8))
        XCTAssertEqual(planner.cutAmount(face, by: plan.rect), 0)
    }

    func testHorizonMovesTowardThirdLine() throws {
        let scene = map([(0.3, 0.5, 0.05, 1), (0.7, 0.5, 0.05, 1)])
        let plan = try XCTUnwrap(
            planner.plan(
                features(scene, horizon: HorizonEstimate(angleDegrees: 0, y: 0.5)),
                photoAspect: 0.75, maximumMagnification: 8))
        let relative = (0.5 - plan.rect.y) / plan.rect.height
        let distance = min(abs(relative - 1.0 / 3), abs(relative - 2.0 / 3))
        XCTAssertLessThan(distance, 0.1, "Horizont bei \(relative)")
    }

    func testDifferentPhotoAspect() throws {
        // Quadratisches Foto aus 3:4-Bild: b · 0,75 / h = 1.
        let plan = try XCTUnwrap(
            planner.plan(
                features(map([(0.5, 0.5, 0.05, 1)])), photoAspect: 1, maximumMagnification: 8))
        XCTAssertEqual(plan.rect.width * 0.75 / plan.rect.height, 1, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(plan.rect.maxY, 1 + 1e-9)
    }

    func testSummedSaliencyIsExactForPartialCells() {
        let m = SaliencyMap(columns: 2, rows: 2, values: [1, 2, 3, 4])
        let table = SummedSaliency(m)
        XCTAssertEqual(table.total, 10, accuracy: 1e-12)
        XCTAssertEqual(table.sum(NormRect(x: 0, y: 0, width: 0.5, height: 0.5)), 1, accuracy: 1e-12)
        XCTAssertEqual(
            table.sum(NormRect(x: 0.25, y: 0, width: 0.5, height: 0.5)), 1.5, accuracy: 1e-12)
        XCTAssertEqual(table.sum(NormRect(x: 0, y: 0, width: 1, height: 1)), 10, accuracy: 1e-12)
        // Außerhalb wird abgeschnitten.
        XCTAssertEqual(table.sum(NormRect(x: 0.5, y: 0.5, width: 1, height: 1)), 4, accuracy: 1e-12)
    }

    func testRegionMap() {
        let m = SaliencyMap.fromRegions(
            [DetectedRegion(rect: NormRect(x: 0, y: 0, width: 0.5, height: 0.5), confidence: 1)],
            columns: 4, rows: 4)
        XCTAssertEqual(m.total, 4)
        XCTAssertEqual(m.value(column: 0, row: 0), 1)
        XCTAssertEqual(m.value(column: 3, row: 3), 0)
    }
}

// MARK: - Licht

final class LightClassifierTests: XCTestCase {
    let classifier = LightClassifier()

    private func light(_ mean: Double, center: Double? = nil, warmth: Double = 0) -> LightKind {
        classifier.classify(
            LightMeasurement(meanLuminance: mean, centerLuminance: center ?? mean, warmth: warmth))
    }

    func testKinds() {
        XCTAssertEqual(light(0.1), .low)
        XCTAssertEqual(light(0.1, warmth: 0.5), .low)
        XCTAssertEqual(light(0.5, center: 0.2), .backlit)
        XCTAssertEqual(light(0.45, warmth: 0.3), .golden)
        XCTAssertEqual(light(0.85, warmth: 0.3), .bright)
        XCTAssertEqual(light(0.8), .bright)
        XCTAssertEqual(light(0.5, warmth: -0.2), .soft)
        XCTAssertEqual(light(0.5), .neutral)
    }

    /// Person in dunkler Jacke vor Schnee: heller Rand, dunklere Mitte, insgesamt sehr hell.
    /// Werte aus der Messung der synthetischen Schneeszene (sRGB, Mittelwert linear).
    func testDarkSubjectInSnowIsBrightNotBacklit() {
        XCTAssertEqual(light(0.79, center: 0.52, warmth: -0.1), .bright)
        XCTAssertEqual(light(0.81, center: 0.48), .bright)
        XCTAssertEqual(light(0.86, center: 0.87, warmth: -0.07), .bright)
        // Echtes Gegenlicht bei normaler Helligkeit bleibt erhalten.
        XCTAssertEqual(light(0.63, center: 0.36), .backlit)
        XCTAssertEqual(light(0.71, center: 0.4), .backlit)
        XCTAssertEqual(light(0.72, center: 0.4), .bright)
    }

    func testHintKeys() {
        XCTAssertEqual(LightKind.golden.hintKey, "guide.light.golden")
        XCTAssertEqual(Set(LightKind.allCases.map(\.hintKey)).count, LightKind.allCases.count)
    }

    func testBorderLuminance() {
        let m = LightMeasurement(meanLuminance: 0.5, centerLuminance: 0.2, warmth: 0)
        XCTAssertEqual(m.borderLuminance, 0.6, accuracy: 1e-12)
    }
}

// MARK: - Motivname

final class SubjectNamerTests: XCTestCase {
    let namer = SubjectNamer()

    func testNamesHaveTwoToFourLowercaseWords() {
        let labelSets: [[ClassificationLabel]] = [
            [], [ClassificationLabel("palm_tree", 0.8)], [ClassificationLabel("dog", 0.9)],
            [ClassificationLabel("unknown_thing", 0.9)],
        ]
        for labels in labelSets {
            for light in LightKind.allCases {
                let name = namer.name(labels: labels, light: light)
                let words = name.split(separator: " ")
                XCTAssertTrue((2...4).contains(words.count), name)
                XCTAssertEqual(name, name.lowercased())
            }
        }
        XCTAssertEqual(
            namer.name(labels: [ClassificationLabel("palm_tree", 0.8)], light: .golden),
            "palmen im goldenen licht")
    }

    func testEverydaySubjectsAndScenes() {
        for (identifier, noun) in [
            ("Chair", "stuhl"), ("armchair", "sessel"), ("door", "tür"),
            ("adult", "person"), ("mountain", "berge"), ("sunset_sunrise", "sonnenuntergang"),
            ("backpack", "rucksack"), ("umbrella", "regenschirm")
        ] {
            XCTAssertEqual(namer.name(labels: [ClassificationLabel(identifier, 0.8)], light: .neutral),
                           noun + " im fokus", identifier)
        }
    }

    /// Gerätetest 2026-12-21: Ein Weihnachtsbaum mit „plant“ daneben heißt nicht „pflanze“.
    func testWinterSubjects() {
        let tree = [ClassificationLabel("plant", 0.6), ClassificationLabel("christmas_tree", 0.5)]
        XCTAssertEqual(namer.noun(for: tree), "weihnachtsbaum")
        XCTAssertEqual(namer.noun(for: [ClassificationLabel("skiing", 0.7)]), "ski")
        XCTAssertEqual(namer.noun(for: [ClassificationLabel("snowman", 0.7)]), "schneemann")
    }

    func testEntranceAndSeatingLabels() {
        for (key, noun) in [
            ("swivel_chair", "bürostuhl"), ("Folding_Chair", "klappstuhl"), ("high_chair", "hochstuhl"),
            ("stool", "hocker"), ("wheelchair", "rollstuhl"),
        ] {
            let labels = [ClassificationLabel("building", 0.8), ClassificationLabel(key, 0.7)]
            XCTAssertEqual(namer.name(labels: labels, light: .neutral), "\(noun) im fokus", key)
            XCTAssertFalse(namer.isLandscape(labels), key)
            XCTAssertEqual(namer.noun(for: [ClassificationLabel(key, 0.1)]), SubjectNamer.fallbackNoun, key)
        }
    }

    /// Etiketten, die Vision wirklich liefert (CI-Abgleich 2026-12-21): Fernseher, Monitor,
    /// Haus, Fahrzeuge und Wintersport statt toter Schlüssel wie „house“ oder „ski“.
    func testVisionLabelsForEverydayAndWinterSubjects() {
        for (key, noun) in [
            ("television", "fernseher"), ("computer_monitor", "monitor"), ("laptop", "laptop"),
            ("house_single", "haus"), ("lighthouse", "leuchtturm"), ("sportscar", "sportwagen"),
            ("truck", "lastwagen"), ("chairlift", "sessellift"), ("ski_equipment", "ski"),
            ("sledding", "schlitten"), ("christmas_decoration", "weihnachtsschmuck"),
        ] {
            let labels = [ClassificationLabel("building", 0.8), ClassificationLabel(key, 0.6)]
            XCTAssertEqual(namer.noun(for: labels), noun, key)
        }
        for dead in ["house", "person", "couch", "gate", "ski", "conifer", "sea", "field"] {
            XCTAssertNil(SubjectNamer.nouns[dead], dead)
        }
    }

    func testWeakFurnitureLabelDoesNotReplaceKnownSubject() {
        let labels = [ClassificationLabel("chair", 0.1), ClassificationLabel("door", 0.7)]
        XCTAssertEqual(namer.noun(for: labels), "tür")
        XCTAssertEqual(namer.noun(for: [labels[0]]), SubjectNamer.fallbackNoun)
    }

    func testEveryNounIsOneLowercaseWord() {
        for (key, noun) in SubjectNamer.nouns {
            XCTAssertEqual(noun.split(separator: " ").count, 1, key)
            XCTAssertEqual(noun, noun.lowercased(), key)
        }
    }

    func testSpecificBeatsGeneric() {
        let labels = [ClassificationLabel("sky", 0.9), ClassificationLabel("palm_tree", 0.6)]
        XCTAssertEqual(namer.noun(for: labels), "palmen")
        // Allgemein gewinnt nur, wenn es deutlich sicherer ist.
        let strongGeneric = [ClassificationLabel("sky", 0.95), ClassificationLabel("dog", 0.3)]
        XCTAssertEqual(namer.noun(for: strongGeneric), "himmel")
    }

    func testLowConfidenceAndUnknownFallBack() {
        XCTAssertEqual(namer.noun(for: [ClassificationLabel("dog", 0.1)]), "motiv")
        XCTAssertEqual(namer.noun(for: [ClassificationLabel("xyz", 0.9)]), "motiv")
        XCTAssertEqual(namer.noun(for: [ClassificationLabel("DOG", 0.9)]), "hund")
    }
}

// MARK: - Analyse von Merkmalen bis Vorschlag

private struct FakeExtractor: SceneFeatureExtracting {
    var result: SceneFeatures
    var forbidExtraction = false
    var cancelDuringFeatures = false
    var cancelDuringLabels = false
    var regionLabels: [ClassificationLabel]?
    var ratings: [ShotRating]?
    var supportsAestheticRanking: Bool { ratings != nil }

    init(result: SceneFeatures, regionLabels: [ClassificationLabel]? = nil, ratings: [ShotRating]? = nil) {
        self.result = result
        self.regionLabels = regionLabels
        self.ratings = ratings
    }

    func aestheticRatings(of frame: CameraFrame, in rects: [NormRect]) async -> [ShotRating]? { ratings }

    func features(of frame: CameraFrame) async throws -> SceneFeatures {
        if forbidExtraction { XCTFail("Unexpected feature extraction") }
        if cancelDuringFeatures { withUnsafeCurrentTask { $0?.cancel() } }
        return result
    }
    func labels(of frame: CameraFrame, in rect: NormRect) async -> [ClassificationLabel]? {
        if cancelDuringLabels { withUnsafeCurrentTask { $0?.cancel() } }
        return regionLabels
    }
}

private func frame(zoom: Double) -> CameraFrame {
    #if canImport(CoreVideo)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 4, 4, kCVPixelFormatType_32BGRA, nil, &buffer)
        let ref = PixelBufferRef(buffer!)
    #else
        let ref = PixelBufferRef(width: 4, height: 4)
    #endif
    return CameraFrame(pixelBuffer: ref, timestamp: 0, orientation: .up, zoomFactor: zoom)
}

final class RuleBasedSceneAnalyzerTests: XCTestCase {
    private let scene = features(
        map([(0.6, 0.4, 0.04, 1)]),
        labels: [ClassificationLabel("palm_tree", 0.8)],
        light: LightMeasurement(meanLuminance: 0.45, centerLuminance: 0.45, warmth: 0.3))

    func testModelChoosesDifferentCandidateOnlyForClearGain() async throws {
        var input = features(map([(0.25, 0.5, 0.05, 1), (0.75, 0.5, 0.05, 1)]))
        input.aestheticGrid = AestheticGrid(grid: Array(repeating: Array(repeating: SIMD3<Double>(0.4, 0.5, 0.6), count: 8), count: 8))
        let context = AnalysisContext(zoomRange: 1...4)
        let baseline = try await RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: input)).analyze(frame(zoom: 1), context: context)
        let alternate = try XCTUnwrap(CropPlanner().alternative(to: baseline.rect, features: input, photoAspect: 0.75, maximumMagnification: 4))
        let analyzer = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: input, ratings: [.init(score: 0, isUtility: false), .init(score: 0.5, isUtility: false)]))
        let selected = try await analyzer.analyze(frame(zoom: 1), context: context)
        XCTAssertEqual(selected.rect, alternate.rect)
        XCTAssertNotEqual(selected.rect, baseline.rect)
        XCTAssertEqual(selected.desiredZoom, alternate.magnification)
        let weak = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: input, ratings: [.init(score: 0, isUtility: false), .init(score: 0.05, isUtility: false)]))
        let unchanged = try await weak.analyze(frame(zoom: 1), context: context)
        XCTAssertEqual(unchanged, baseline)
    }

    func testSuggestionFromFeatures() async throws {
        let analyzer = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: scene, regionLabels: [ClassificationLabel("palm_tree", 0.8)]))
        let suggestion = try await analyzer.analyze(
            frame(zoom: 1), context: AnalysisContext(zoomRange: 0.5...8))
        XCTAssertEqual(suggestion.subject, "palmen im goldenen licht")
        XCTAssertEqual(suggestion.lightHintKey, "guide.light.golden")
        XCTAssertEqual(suggestion.analysisZoom, 1)
        XCTAssertGreaterThan(suggestion.desiredZoom, 1)
        XCTAssertEqual(suggestion.recommendedLookID, "sommer")
        XCTAssertTrue((0...1).contains(suggestion.confidence))
        let r = suggestion.rect
        XCTAssertEqual(r.clampedToUnit(), r)
    }

    func testInvalidZoomSkipsExtractionAndRejectsDirectPlanning() async throws {
        var extractor = FakeExtractor(result: scene)
        extractor.forbidExtraction = true
        let analyzer = RuleBasedSceneAnalyzer(extractor: extractor)
        let context = AnalysisContext(zoomRange: 1...4)
        for zoom in [0.0, -1, .nan, .infinity] {
            do {
                _ = try await analyzer.analyze(frame(zoom: zoom), context: context)
                XCTFail("Invalid frame accepted")
            } catch SceneAnalysisError.failed { }
            XCTAssertThrowsError(try analyzer.suggestion(for: scene, analysisZoom: zoom, context: context))
        }
    }

    func testZoomLimitAndAnalysisZoom() throws {
        let analyzer = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: scene))
        let suggestion = try analyzer.suggestion(
            for: scene, analysisZoom: 2, context: AnalysisContext(zoomRange: 1...3))
        XCTAssertLessThanOrEqual(suggestion.desiredZoom, 3)
        XCTAssertGreaterThan(suggestion.desiredZoom, 2)
        XCTAssertEqual(suggestion.analysisZoom, 2)
    }

    func testRecommendedLookFromTable() throws {
        let analyzer = RuleBasedSceneAnalyzer(
            extractor: FakeExtractor(result: scene), recommendedLooks: [.golden: "abend"])
        let suggestion = try analyzer.suggestion(
            for: scene, analysisZoom: 1, context: AnalysisContext(zoomRange: 1...8))
        XCTAssertEqual(suggestion.recommendedLookID, "abend")
    }

    func testApprovedLightToLookTable() {
        XCTAssertEqual(
            LightKind.recommendedLooks,
            [
                .golden: "sommer", .bright: "frisch", .neutral: "frisch", .soft: "matt",
                .low: "kuehl", .backlit: "analog",
            ])
    }

    func testEmptyTableRecommendsNothing() throws {
        let analyzer = RuleBasedSceneAnalyzer(
            extractor: FakeExtractor(result: scene), recommendedLooks: [:])
        let suggestion = try analyzer.suggestion(
            for: scene, analysisZoom: 1, context: AnalysisContext(zoomRange: 1...8))
        XCTAssertNil(suggestion.recommendedLookID)
    }

    /// Ein Abbruch während der Extraktion hat Vorrang vor einem fehlenden Motiv.
    func testCancellationDuringExtractionPrecedesNoSubject() async throws {
        let flat = features(
            SaliencyMap(columns: 4, rows: 4, values: Array(repeating: 1, count: 16)))
        var extractor = FakeExtractor(result: flat)
        extractor.cancelDuringFeatures = true
        let analyzer = RuleBasedSceneAnalyzer(extractor: extractor)
        let scan = Task {
            try await analyzer.analyze(frame(zoom: 1), context: AnalysisContext(zoomRange: 1...8))
        }
        do {
            _ = try await scan.value
            XCTFail("Abgebrochener Scan lieferte einen Vorschlag")
        } catch is CancellationError {
            XCTAssertTrue(scan.isCancelled)
        }
    }

    func testCancellationDuringRegionLabelsDiscardsSuggestion() async throws {
        var extractor = FakeExtractor(result: scene, regionLabels: [ClassificationLabel("door", 0.9)])
        extractor.cancelDuringLabels = true
        var configured = RuleBasedSceneAnalyzer(extractor: extractor)
        configured.regionLabelMaximumArea = 1
        let analyzer = configured
        let scan = Task {
            try await analyzer.analyze(frame(zoom: 1), context: AnalysisContext(zoomRange: 0.5...8))
        }
        do {
            _ = try await scan.value
            XCTFail("Abgebrochener Scan lieferte einen Vorschlag")
        } catch is CancellationError {
            XCTAssertTrue(scan.isCancelled)
        }
    }

    /// F7–F11: Der Name beschreibt den Ausschnitt, nicht das ganze Bild.
    func testSubjectComesFromProposedFrame() async throws {
        let wide = features(
            map([(0.6, 0.4, 0.04, 1)]),
            labels: [ClassificationLabel("building", 0.9)],
            light: LightMeasurement(meanLuminance: 0.45, centerLuminance: 0.45, warmth: 0.3))
        let analyzer = RuleBasedSceneAnalyzer(
            extractor: FakeExtractor(result: wide, regionLabels: [ClassificationLabel("door", 0.7)]))
        let suggestion = try await analyzer.analyze(
            frame(zoom: 1), context: AnalysisContext(zoomRange: 0.5...8))
        XCTAssertEqual(suggestion.subject, "tür im goldenen licht")
    }

    /// Ausschnitt oben links im Sucher liegt bei Core Image oben links, also bei großem y.
    func testRegionRectFlipsToBottomLeftOrigin() {
        let extent = CGRect(x: 0, y: 0, width: 300, height: 400)
        let topLeft = NormRect(x: 0, y: 0, width: 0.5, height: 0.25)
        XCTAssertEqual(topLeft.bottomLeftPixelRect(in: extent), CGRect(x: 0, y: 300, width: 150, height: 100))
        let bottomRight = NormRect(x: 0.5, y: 0.75, width: 0.5, height: 0.25)
        XCTAssertEqual(bottomRight.bottomLeftPixelRect(in: extent), CGRect(x: 150, y: 0, width: 150, height: 100))
        let outside = NormRect(x: 0.9, y: -0.1, width: 0.2, height: 0.2)
        XCTAssertEqual(outside.bottomLeftPixelRect(in: extent), CGRect(x: 270, y: 360, width: 30, height: 40))
    }

    /// Berge und Sonnenuntergang: Horizont auf einer Drittellinie, und der Ausschnitt bleibt weiter
    /// als mit den Gewichten für Objekte (Sonne knapp über dem Horizont).
    func testLandscapePutsHorizonOnThirdAndStaysWide() throws {
        let light = LightMeasurement(meanLuminance: 0.45, centerLuminance: 0.45, warmth: 0.3)
        let sun = map([(0.5, 0.55, 0.04, 1)])
        let horizon = HorizonEstimate(angleDegrees: 0, y: 0.6)
        let context = AnalysisContext(zoomRange: 1...8)
        var plain = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: scene))
        plain.landscapeAreaWeightFactor = 1
        plain.landscapeHorizonWeight = 0
        let analyzer = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: scene))
        for label in ["mountain", "sunset_sunrise"] {
            let input = features(sun, horizon: horizon, labels: [ClassificationLabel(label, 0.8)], light: light)
            let landscape = try analyzer.suggestion(for: input, analysisZoom: 1, context: context)
            let narrow = try plain.suggestion(for: input, analysisZoom: 1, context: context)
            let relative = (0.6 - landscape.rect.y) / landscape.rect.height
            let distance = min(abs(relative - 1.0 / 3), abs(relative - 2.0 / 3))
            XCTAssertLessThan(distance, 0.03, "\(label): Horizont bei \(relative)")
            XCTAssertGreaterThan(landscape.rect.area, narrow.rect.area + 0.1, label)
            XCTAssertLessThan(landscape.desiredZoom, narrow.desiredZoom, label)
        }
    }

    /// Ein Teilausschnitt wird nur nach seinen eigenen sicheren Etiketten benannt. Ohne solche, auch bei
    /// fehlender Klassifikation, bleibt „motiv“: kein Name aus einer anderen Bildregion.
    func testPartialCropNamesOnlyWhatTheCropContains() async throws {
        let cases: [([ClassificationLabel]?, String)] = [
            ([ClassificationLabel("Palm_Tree", 0.3)], "palmen im goldenen licht"),
            ([ClassificationLabel("unknown_thing", 0.9), ClassificationLabel("door", 0.25)], "tür im goldenen licht"),
            (nil, "motiv im goldenen licht"),
            ([], "motiv im goldenen licht"),
            ([ClassificationLabel("unknown_thing", 0.9)], "motiv im goldenen licht"),
            ([ClassificationLabel("palm_tree", 0.1)], "motiv im goldenen licht"),
        ]
        for (region, expected) in cases {
            let analyzer = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: scene, regionLabels: region))
            let suggestion = try await analyzer.analyze(frame(zoom: 1), context: AnalysisContext(zoomRange: 0.5...8))
            XCTAssertLessThanOrEqual(suggestion.rect.area, analyzer.regionLabelMaximumArea)
            XCTAssertEqual(suggestion.subject, expected, "\(String(describing: region))")
        }
    }

    func testRegionNamingHonorsConfiguredConfidenceAndAreaBoundaries() async throws {
        let context = AnalysisContext(zoomRange: 0.5...8)
        let extractor = FakeExtractor(result: scene, regionLabels: [ClassificationLabel("door", 0.5)])
        var analyzer = RuleBasedSceneAnalyzer(extractor: extractor, namer: SubjectNamer(minimumConfidence: 0.5))
        let first = try await analyzer.analyze(frame(zoom: 1), context: context)
        XCTAssertGreaterThan(first.rect.area, 0)
        XCTAssertLessThanOrEqual(first.rect.area, analyzer.regionLabelMaximumArea)

        // Both thresholds are inclusive. Move one at a time by one representable step.
        analyzer.regionLabelMaximumArea = first.rect.area
        let exact = try await analyzer.analyze(frame(zoom: 1), context: context)
        XCTAssertEqual(exact.subject, "tür im goldenen licht")

        analyzer.namer.minimumConfidence = Double(0.5).nextUp
        let uncertain = try await analyzer.analyze(frame(zoom: 1), context: context)
        XCTAssertEqual(uncertain.subject, "motiv im goldenen licht")

        analyzer.namer.minimumConfidence = 0.5
        analyzer.regionLabelMaximumArea = first.rect.area.nextDown
        let large = try await analyzer.analyze(frame(zoom: 1), context: context)
        XCTAssertEqual(large.subject, "palmen im goldenen licht")
    }

    /// Große Ausschnitte (über `regionLabelMaximumArea`) behalten den Namen aus dem ganzen Bild.
    func testLargeCropKeepsWholeImageName() async throws {
        var analyzer = RuleBasedSceneAnalyzer(
            extractor: FakeExtractor(result: scene, regionLabels: [ClassificationLabel("door", 0.9)]))
        analyzer.regionLabelMaximumArea = 0
        let suggestion = try await analyzer.analyze(frame(zoom: 1), context: AnalysisContext(zoomRange: 0.5...8))
        XCTAssertEqual(suggestion.subject, "palmen im goldenen licht")
    }

    /// Landschaften ohne Gesichter bleiben weit, Objekte dürfen eng werden.
    func testLandscapeKeepsContext() throws {
        let light = LightMeasurement(meanLuminance: 0.45, centerLuminance: 0.45, warmth: 0.3)
        let blob = map([(0.6, 0.4, 0.04, 1)])
        let analyzer = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: scene))
        let context = AnalysisContext(zoomRange: 1...8)

        let object = try analyzer.suggestion(
            for: features(blob, labels: [ClassificationLabel("door", 0.8)], light: light),
            analysisZoom: 1, context: context)
        XCTAssertGreaterThan(object.desiredZoom, 1.5)

        for label in ["mountain", "snow", "sunset_sunrise", "beach"] {
            let landscape = try analyzer.suggestion(
                for: features(blob, labels: [ClassificationLabel(label, 0.8)], light: light),
                analysisZoom: 2, context: context)
            XCTAssertLessThanOrEqual(landscape.desiredZoom, 3 + 1e-9, label)
            XCTAssertGreaterThanOrEqual(landscape.rect.area, 1 / (1.5 * 1.5) * 0.99, label)
        }

        // Mit Gesicht gilt die Grenze nicht: Porträt vor Bergen darf eng werden.
        var portrait = features(blob, labels: [ClassificationLabel("mountain", 0.8)], light: light)
        portrait.faces = [DetectedRegion(rect: NormRect(x: 0.55, y: 0.35, width: 0.1, height: 0.1), confidence: 0.9)]
        let close = try analyzer.suggestion(for: portrait, analysisZoom: 1, context: context)
        XCTAssertGreaterThan(close.desiredZoom, 1.5)
    }

    func testNoSubject() {
        let flat = features(
            SaliencyMap(columns: 4, rows: 4, values: Array(repeating: 1, count: 16)))
        let analyzer = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: flat))
        XCTAssertThrowsError(
            try analyzer.suggestion(
                for: flat, analysisZoom: 1, context: AnalysisContext(zoomRange: 1...8))
        ) { error in
            XCTAssertEqual(error as? SceneAnalysisError, .noSubject)
        }
    }

    /// Von der Analyse bis „bereit“: Vorschlag → Führung → zentrieren → Auto-Zoom → bereit.
    func testSuggestionDrivesGuidanceToReady() throws {
        // Motiv oben rechts: der Ausschnitt liegt außerhalb der Mitte, also erst schwenken.
        let corner = features(
            map([(0.85, 0.15, 0.04, 1)]),
            light: LightMeasurement(meanLuminance: 0.45, centerLuminance: 0.45, warmth: 0.3))
        let analyzer = RuleBasedSceneAnalyzer(extractor: FakeExtractor(result: corner))
        let suggestion = try analyzer.suggestion(
            for: corner, analysisZoom: 1, context: AnalysisContext(zoomRange: 1...8))
        XCTAssertEqual(GuideDirection.toward(suggestion.rect.center, deadZone: 0.02), .upRight)

        var machine = GuideStateMachine(zoom: 1)
        machine.send(.scanTapped)
        machine.send(.analysisFinished(generation: 1, suggestion))
        XCTAssertEqual(machine.viewState.hintKey, .move)

        // Die Person schwenkt: das Tracking meldet den Rahmen in der Mitte.
        let centered = NormRect(
            center: .center, width: suggestion.rect.width, height: suggestion.rect.height)
        let effects = machine.send(
            .tracking(TrackingSample(generation: 1, rect: centered, confidence: 0.9, timestamp: 1)))
        XCTAssertEqual(effects, [.setZoom(suggestion.desiredZoom, animated: true)])

        // Die Kamera fährt den Zoom an.
        machine.send(.zoomChanged(suggestion.desiredZoom))
        XCTAssertEqual(machine.viewState.showsReadyPill, true)
        XCTAssertEqual(machine.viewState.textKey, "guide.light.golden")
    }
}
