#if canImport(Vision) && canImport(CoreVideo)
    import CameraKit
    import CoreVideo
    import Foundation
    @testable import SceneGuide
    import Vision
    import XCTest

    /// Prüft die Vision-Analyse auf 20 erzeugten Szenen (C1).
    ///
    /// Die Bilder werden im Test gezeichnet (Himmel, Boden, Horizont, farbige Motive). So gibt es
    /// keine Lizenzfragen und keine großen Dateien. Echte Fotos ergänzen wir, sobald das Team
    /// eigene Aufnahmen liefert. Läuft nur auf Apple-Plattformen (`swift test` auf dem Mac).
    final class VisionAnalyzerTests: XCTestCase {
        struct Disc {
            var x: Double
            var y: Double
            var radius: Double
            var color: (r: Double, g: Double, b: Double)
        }

        struct Scene {
            var name: String
            var horizon: Double = 0.55
            var sky: (r: Double, g: Double, b: Double) = (0.55, 0.7, 0.9)
            var ground: (r: Double, g: Double, b: Double) = (0.35, 0.45, 0.3)
            var discs: [Disc]
        }

        static let red = (r: 0.9, g: 0.15, b: 0.1)
        static let yellow = (r: 0.95, g: 0.85, b: 0.1)
        static let dark = (r: 0.08, g: 0.08, b: 0.1)
        static let white = (r: 0.97, g: 0.97, b: 0.97)

        static let scenes: [Scene] = {
            var list: [Scene] = []
            let spots: [(Double, Double)] = [
                (0.5, 0.5), (0.3, 0.35), (0.7, 0.35), (0.3, 0.7), (0.7, 0.7), (0.2, 0.5),
                (0.8, 0.5), (0.5, 0.25), (0.5, 0.8), (0.25, 0.2),
            ]
            for (index, spot) in spots.enumerated() {
                list.append(
                    Scene(
                        name: "Motiv \(spot.0)/\(spot.1)",
                        discs: [
                            Disc(
                                x: spot.0, y: spot.1, radius: [0.06, 0.09, 0.12][index % 3],
                                color: index.isMultiple(of: 2) ? red : yellow)
                        ]))
            }
            // Abendlicht, Gegenlicht, dunkel, hell.
            list.append(
                Scene(
                    name: "Abendlicht", horizon: 0.6, sky: (0.95, 0.6, 0.3),
                    ground: (0.4, 0.25, 0.15),
                    discs: [Disc(x: 0.65, y: 0.45, radius: 0.08, color: yellow)]))
            list.append(
                Scene(
                    // Heller Himmel über beschattetem Boden; ganz weiße Szenen sind Schnee.
                    name: "Gegenlicht", horizon: 0.55, sky: (0.95, 0.92, 0.85),
                    ground: (0.3, 0.28, 0.25),
                    discs: [Disc(x: 0.5, y: 0.5, radius: 0.22, color: dark)]))
            list.append(
                Scene(
                    name: "Dunkel", horizon: 0.5, sky: (0.06, 0.06, 0.1),
                    ground: (0.03, 0.03, 0.03),
                    discs: [Disc(x: 0.4, y: 0.4, radius: 0.05, color: white)]))
            list.append(
                Scene(
                    name: "Hell", horizon: 0.5, sky: (0.92, 0.94, 0.97), ground: (0.85, 0.85, 0.8),
                    discs: [Disc(x: 0.6, y: 0.6, radius: 0.07, color: red)]))
            // Zwei Motive, Horizont tief und hoch, Motiv am Rand, kleines Motiv, großes Motiv.
            list.append(
                Scene(
                    name: "Zwei Motive",
                    discs: [
                        Disc(x: 0.3, y: 0.4, radius: 0.07, color: red),
                        Disc(x: 0.7, y: 0.6, radius: 0.05, color: yellow),
                    ]))
            list.append(
                Scene(
                    name: "Horizont tief", horizon: 0.8,
                    discs: [Disc(x: 0.6, y: 0.4, radius: 0.08, color: red)]))
            list.append(
                Scene(
                    name: "Horizont hoch", horizon: 0.3,
                    discs: [Disc(x: 0.4, y: 0.6, radius: 0.08, color: yellow)]))
            list.append(
                Scene(name: "Rand", discs: [Disc(x: 0.9, y: 0.85, radius: 0.07, color: red)]))
            list.append(
                Scene(name: "Klein", discs: [Disc(x: 0.62, y: 0.42, radius: 0.03, color: red)]))
            list.append(
                Scene(name: "Groß", discs: [Disc(x: 0.5, y: 0.55, radius: 0.3, color: yellow)]))
            return list
        }()

        /// Farbe des aufrechten Bildes an (u, v), beide 0…1, Ursprung oben links.
        static func color(of scene: Scene, u: Double, v: Double, aspect: Double) -> (
            r: Double, g: Double, b: Double
        ) {
            for disc in scene.discs {
                let dx = (u - disc.x) * aspect
                let dy = v - disc.y
                if dx * dx + dy * dy <= disc.radius * disc.radius { return disc.color }
            }
            if v < scene.horizon {
                let t = v / scene.horizon
                return (scene.sky.r * (0.85 + 0.15 * t), scene.sky.g, scene.sky.b * (1 - 0.1 * t))
            }
            return scene.ground
        }

        /// Zeichnet die Szene in einen BGRA-Puffer. Bei `.right` wird der Puffer quer angelegt
        /// und das Bild um 90° gegen den Uhrzeigersinn gedreht gespeichert, wie beim Sensor.
        static func render(
            _ scene: Scene, orientation: ImageOrientation, width: Int = 768, height: Int = 1024
        ) throws -> CVPixelBuffer {
            let rotated = orientation == .right
            let bufferWidth = rotated ? height : width
            let bufferHeight = rotated ? width : height
            var created: CVPixelBuffer?
            CVPixelBufferCreate(
                nil, bufferWidth, bufferHeight, kCVPixelFormatType_32BGRA, nil, &created)
            let buffer = try XCTUnwrap(created)
            CVPixelBufferLockBaseAddress(buffer, [])
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            let base = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer))
            let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
            let aspect = Double(width) / Double(height)
            for y in 0..<bufferHeight {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt8.self)
                for x in 0..<bufferWidth {
                    // Pufferpunkt → aufrechter Punkt. `.right`: gespeichert x = v, y = Breite − 1 − u.
                    let u = rotated ? width - 1 - y : x
                    let v = rotated ? x : y
                    let c = color(
                        of: scene, u: (Double(u) + 0.5) / Double(width),
                        v: (Double(v) + 0.5) / Double(height), aspect: aspect)
                    row[4 * x] = UInt8(c.b * 255)
                    row[4 * x + 1] = UInt8(c.g * 255)
                    row[4 * x + 2] = UInt8(c.r * 255)
                    row[4 * x + 3] = 255
                }
            }
            return buffer
        }

        static func frame(_ buffer: CVPixelBuffer, orientation: ImageOrientation) -> CameraFrame {
            CameraFrame(
                pixelBuffer: PixelBufferRef(buffer), timestamp: 0, orientation: orientation,
                zoomFactor: 1)
        }

        let context = AnalysisContext(aspectRatio: 0.75, zoomRange: 1...10)

        /// Separate Diagnose ohne Einfluss auf die Messschleife von testTwentyScenes.
        /// Die Extraktion enthält Vision und Rasteraufbau. Kein optionales iPhone-Ranking.
        func testVisionStageDurations() async throws {
            let analyzer = RuleBasedSceneAnalyzer.onDevice()
            let extractor = try XCTUnwrap(analyzer.extractor as? VisionFeatureExtractor)
            let clock = ContinuousClock()
            func milliseconds(_ duration: Duration) -> Double {
                Double(duration.components.seconds) * 1000
                    + Double(duration.components.attoseconds) / 1e15
            }
            let warmup = Self.frame(try Self.render(Self.scenes[0], orientation: .up), orientation: .up)
            _ = try await analyzer.analyze(warmup, context: context)

            var rows = ["Szene | Merkmale inkl. Raster (ms) | Planung (ms) | Region rendern (ms) | Vision inkl. Auswertung (ms)"]
            for scene in Self.scenes {
                let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
                let start = clock.now
                let features = try await analyzer.extractor.features(of: frame)
                let extracted = clock.now
                let plan = try analyzer.suggestion(
                    for: features, analysisZoom: frame.zoomFactor, context: context)
                let planned = clock.now
                var region = "– | –"
                if plan.rect.area <= analyzer.regionLabelMaximumArea {
                    let image = try XCTUnwrap(extractor.regionImage(frame, in: plan.rect))
                    let rendered = clock.now
                    let labels = extractor.classifyRegion(image)
                    let classified = clock.now
                    XCTAssertNotNil(labels, scene.name)
                    region = String(format: "%.2f | %.2f", milliseconds(rendered - planned),
                                    milliseconds(classified - rendered))
                }
                XCTAssertGreaterThan(plan.rect.area, 0, scene.name)
                XCTAssertTrue(context.zoomRange.contains(plan.desiredZoom), scene.name)
                let times = String(format: "%.2f | %.2f", milliseconds(extracted - start),
                                   milliseconds(planned - extracted))
                rows.append("\(scene.name) | \(times) | \(region)")
            }
            print(rows.joined(separator: "\n"))
        }

        private struct ImageBox: @unchecked Sendable { let image: CGImage }

        private enum Probe: String, CaseIterable, Sendable {
            case attention, objectness, faces, people, horizon, classify

            func request() -> VNRequest {
                switch self {
                case .attention: VNGenerateAttentionBasedSaliencyImageRequest()
                case .objectness: VNGenerateObjectnessBasedSaliencyImageRequest()
                case .faces: VNDetectFaceRectanglesRequest()
                case .people: VisionFeatureExtractor.peopleRequest()
                case .horizon: VNDetectHorizonRequest()
                case .classify: VNClassifyImageRequest()
                }
            }
        }

        private static func perform(_ probes: [Probe], on box: ImageBox) throws {
            // Einzelne Anfragen dürfen in virtuellen Umgebungen scheitern, wie im Extraktor.
            try VNImageRequestHandler(cgImage: box.image, orientation: .up, options: [:])
                .perform(probes.map { $0.request() })
        }

        private static func probeMedian(_ samples: [Double]) -> Double? {
            let sorted = samples.filter { $0.isFinite && $0 >= 0 }.sorted()
            guard sorted.count == 6 else { return nil }
            return (sorted[2] + sorted[3]) / 2
        }

        func testProbeMedianRequiresSixSuccessfulScenes() {
            XCTAssertEqual(Self.probeMedian([6, 1, 4, 2, 5, 3]), 3.5)
            XCTAssertNil(Self.probeMedian([1, 2, 3, 4, 5, .infinity]))
            XCTAssertNil(Self.probeMedian([]))
        }

        private static func measureProbe(_ work: () async throws -> Void) async throws -> (Double, Int) {
            let clock = ContinuousClock()
            var best = Double.infinity
            var failures = 0
            for _ in 0..<2 {
                try Task.checkCancellation()
                let start = clock.now
                do {
                    try await work()
                } catch let cancellation as CancellationError {
                    throw cancellation
                } catch {
                    try Task.checkCancellation()
                    failures += 1
                    continue
                }
                let d = (clock.now - start).components
                try Task.checkCancellation()
                best = min(best, Double(d.seconds) * 1000 + Double(d.attoseconds) / 1e15)
            }
            return (best, failures)
        }

        func testProbeFailuresAndCancellation() async throws {
            enum ProbeError: Error { case unavailable }
            var attempts = 0
            let retry = try await Self.measureProbe {
                attempts += 1
                if attempts == 1 { throw ProbeError.unavailable }
            }
            XCTAssertEqual(attempts, 2)
            XCTAssertTrue(retry.0.isFinite)
            XCTAssertEqual(retry.1, 1)

            let failed = try await Self.measureProbe { throw ProbeError.unavailable }
            XCTAssertEqual(failed.0, Double.infinity)
            XCTAssertEqual(failed.1, 2)

            do {
                _ = try await Self.measureProbe { throw CancellationError() }
                XCTFail("Cancellation must not be counted as a failed request")
            } catch is CancellationError {}
        }

        /// Nur Diagnose, ohne Zeitgrenze: Was kostet jede Vision-Anfrage, einzelne und gemeinsam?
        func testVisionRequestDurations() async throws {
            let extractor = VisionFeatureExtractor()
            var samples: [String: [Double]] = [:]
            var failures: [String: Int] = [:]
            var order: [String] = []
            func measure(_ name: String, _ work: () async throws -> Void) async throws {
                let (best, failed) = try await Self.measureProbe(work)
                failures[name, default: 0] += failed
                if samples[name] == nil { order.append(name) }
                samples[name, default: []].append(best)
            }
            let all = Probe.allCases
            for (index, scene) in Self.scenes.prefix(6).enumerated() {
                let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
                let whole = ImageBox(image: try XCTUnwrap(
                    extractor.regionImage(frame, in: NormRect(x: 0, y: 0, width: 1, height: 1))))
                let region = ImageBox(image: try XCTUnwrap(
                    extractor.regionImage(frame, in: NormRect(x: 0.2, y: 0.2, width: 0.5, height: 0.5))))
                if index == 0 { try? Self.perform(all, on: whole) }
                for probe in all {
                    try await measure("nur \(probe.rawValue)") { try Self.perform([probe], on: whole) }
                }
                try await measure("alle zusammen") { try Self.perform(all, on: whole) }
                for probe in all {
                    try await measure("alle ohne \(probe.rawValue)") {
                        try Self.perform(all.filter { $0 != probe }, on: whole)
                    }
                }
                try await measure("zwei Gruppen gleichzeitig") {
                    async let first: Void = try Self.perform([.attention, .objectness, .classify], on: whole)
                    async let second: Void = try Self.perform([.faces, .people, .horizon], on: whole)
                    _ = try await (first, second)
                }
                try await measure("Region klassifizieren") { try Self.perform([.classify], on: region) }
                try await measure("alle + Region nacheinander") {
                    try Self.perform(all, on: whole)
                    try Self.perform([.classify], on: region)
                }
            }
            var lines = ["Anfrage | Median der schnelleren von zwei Läufen (ms), 6 Szenen"]
            for name in order {
                let values = samples[name] ?? []
                XCTAssertEqual(values.count, 6, name)
                let valid = values.filter { $0.isFinite }.count
                let median = Self.probeMedian(values).map { String(format: "%.1f", $0) } ?? "n/a"
                lines.append("PROBE \(name) | \(median) | \(valid)/6 Szenen, \(failures[name, default: 0]) Fehlversuche")
            }
            print(lines.joined(separator: "\n"))
        }

        func testTwentyScenes() async throws {
            XCTAssertEqual(Self.scenes.count, 20)
            let analyzer = RuleBasedSceneAnalyzer.onDevice()

            // Erster Lauf lädt die Modelle; er zählt nicht zur Laufzeit.
            _ = try? await analyzer.analyze(
                Self.frame(try Self.render(Self.scenes[0], orientation: .up), orientation: .up),
                context: context)

            var table = [
                "| Szene | Motiv | Licht | Ausschnitt (x, y, b, h) | Zoom | ms 1. | ms 2. |",
                "|---|---|---|---|---|---|---|",
            ]
            let clock = ContinuousClock()
            var fastest: [Double] = []
            for scene in Self.scenes {
                let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
                // Zwei Messungen, die schnellere zählt (DECISIONS.md 2026-12-18 und 2026-12-19).
                // Geprüft wird der Median über alle Szenen; der geteilte CI-Runner verursacht
                // einzelne Ausreißer. Das ist ein CI-Vergleichswert, keine Gerätelatenz.
                // Die Ergebnisse beider Messungen werden geprüft.
                var runs: [(suggestion: SceneSuggestion, ms: Double)] = []
                for _ in 0..<2 {
                    let start = clock.now
                    let suggestion = try await analyzer.analyze(frame, context: context)
                    let duration = clock.now - start
                    let ms =
                        Double(duration.components.seconds) * 1000
                        + Double(duration.components.attoseconds) / 1e15
                    runs.append((suggestion, ms))
                }
                for (index, run) in runs.enumerated() {
                    let label = "\(scene.name), Lauf \(index + 1)"
                    let r = run.suggestion.rect
                    XCTAssertGreaterThan(r.width, 0, label)
                    XCTAssertGreaterThan(r.height, 0, label)
                    XCTAssertTrue(context.zoomRange.contains(run.suggestion.desiredZoom), label)
                    XCTAssertGreaterThanOrEqual(r.minX, -1e-9, label)
                    XCTAssertGreaterThanOrEqual(r.minY, -1e-9, label)
                    XCTAssertLessThanOrEqual(r.maxX, 1 + 1e-9, label)
                    XCTAssertLessThanOrEqual(r.maxY, 1 + 1e-9, label)
                    XCTAssertEqual(r.width, r.height, accuracy: 1e-9, "3:4 im 3:4-Bild: \(label)")
                    XCTAssertTrue(
                        (2...4).contains(run.suggestion.subject.split(separator: " ").count), label)
                }
                let best = min(runs[0].ms, runs[1].ms)
                fastest.append(best)
                // Obergrenze je Szene: fängt eine einzelne Szene ab, die stark langsamer wird.
                // Zeitgrenzen gelten nur im Release-Build (eigener CI-Schritt, DECISIONS.md 2026-12-23).
                #if !DEBUG
                    XCTAssertLessThan(best, 1000, scene.name)
                #endif

                let suggestion = runs[1].suggestion
                let r = suggestion.rect
                table.append(
                    String(
                        format: "| %@ | %@ | %@ | %.2f, %.2f, %.2f, %.2f | %.2f× | %.0f | %.0f |",
                        scene.name, suggestion.subject, suggestion.lightHintKey, r.x, r.y, r.width,
                        r.height, suggestion.desiredZoom, runs[0].ms, runs[1].ms))
            }
            // Der Median ist nur über alle 20 Szenen aussagekräftig.
            guard fastest.count == 20 else {
                XCTFail("Median braucht 20 Szenen, gemessen: \(fastest.count)")
                return
            }
            let sorted = fastest.sorted()
            let median = (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
            #if DEBUG
                let build = "Debug, ohne Zeitgrenze"
            #else
                let build = "Release"
            #endif
            table.append(String(format: "\nMedian der schnelleren Messungen (%@): %.0f ms", build, median))
            print(table.joined(separator: "\n"))
            #if !DEBUG
                XCTAssertLessThan(median, 300, "Median über alle Szenen")
            #endif
        }

        func testLocalAestheticRatingsUseTwoActualCrops() async throws {
            let extractor = VisionFeatureExtractor()
            guard #available(iOS 18, macOS 15, *) else { throw XCTSkip("Image aesthetics requires iOS 18/macOS 15") }
            #if os(macOS) || targetEnvironment(simulator)
            XCTAssertFalse(extractor.supportsAestheticRanking, "Production ranking is for the physical iPhone")
            #endif
            let scene = try XCTUnwrap(Self.scenes.first)
            let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
            let crops = [NormRect(x: 0.1, y: 0.1, width: 0.7, height: 0.7),
                         NormRect(x: 0.3, y: 0.3, width: 0.5, height: 0.5)]
            // Warm model once; a timing budget intentionally falls back on a cold model.
            _ = await extractor.aestheticRatings(of: frame, in: crops)
            let ratings = await extractor.aestheticRatings(of: frame, in: crops)
            let measured = try XCTUnwrap(ratings)
            XCTAssertEqual(measured.count, 2)
            XCTAssertTrue(measured.allSatisfy { (-1...1).contains($0.score) })
        }

        /// Menschen ohne Gesicht: Die Anfrage sucht ganze Körper. Gezeichnete Szenen ohne Menschen
        /// ergeben keine Treffer, und Gesichter/Objekte bleiben wie bisher.
        func testPeopleRequestFindsNoPeopleInEmptyScenes() async throws {
            XCTAssertFalse(VisionFeatureExtractor.peopleRequest().upperBodyOnly)
            let extractor = VisionFeatureExtractor()
            for scene in Self.scenes.prefix(6) {
                let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
                let features = try await extractor.features(of: frame)
                XCTAssertEqual(features.people, [], scene.name)
                XCTAssertTrue(features.people.allSatisfy { $0.rect.width > 0 && $0.rect.height > 0 })
            }
        }

        /// Das aufrechte Testbild hat 768 × 1024 Pixel. Kleine Regionen bleiben unskaliert.
        func testRegionImageBoundsAndScale() throws {
            let scene = try XCTUnwrap(Self.scenes.first)
            let extractor = VisionFeatureExtractor()
            for orientation in [ImageOrientation.up, .right] {
                let frame = Self.frame(try Self.render(scene, orientation: orientation), orientation: orientation)
                let full = try XCTUnwrap(extractor.regionImage(frame, in: .unit))
                XCTAssertEqual(full.width, 384)
                XCTAssertEqual(full.height, 512)

                let corner = NormRect(x: 0.75, y: 0.75, width: 0.5, height: 0.5)
                let clipped = try XCTUnwrap(extractor.regionImage(frame, in: corner))
                XCTAssertEqual(clipped.width, 192)
                XCTAssertEqual(clipped.height, 256)

                let outside = NormRect(x: 1.25, y: 0, width: 0.25, height: 0.5)
                XCTAssertNil(extractor.regionImage(frame, in: outside))
            }
        }

        func testNonPositiveLabelLimitKeepsSceneAnalysisAvailable() async throws {
            let scene = try XCTUnwrap(Self.scenes.first)
            let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
            for limit in [-1, 0] {
                let extractor = VisionFeatureExtractor(maximumLabels: limit)
                XCTAssertEqual(extractor.maximumLabels, 0)
                let features = try await extractor.features(of: frame)
                XCTAssertTrue(features.labels.isEmpty)
                let labels = await extractor.labels(of: frame, in: .unit)
                XCTAssertTrue(try XCTUnwrap(labels).isEmpty)
                let empty = await extractor.labels(of: frame, in: NormRect(x: 0, y: 0, width: 0, height: 1))
                XCTAssertNil(empty)
            }
        }

        func testCancelledVisionWorkSkipsClassification() async throws {
            let scene = try XCTUnwrap(Self.scenes.first)
            let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
            let extractor = VisionFeatureExtractor()
            let scan = Task {
                let image = try XCTUnwrap(extractor.regionImage(frame, in: .unit))
                withUnsafeCurrentTask { $0?.cancel() }
                XCTAssertNil(extractor.classifyRegion(image))
                let labels = await extractor.labels(of: frame, in: .unit)
                XCTAssertNil(labels)
                do {
                    _ = try await extractor.features(of: frame)
                    XCTFail("Abgebrochene Extraktion lieferte Merkmale")
                } catch is CancellationError {
                    XCTAssertTrue(Task.isCancelled)
                }
            }
            try await scan.value
        }

        /// F7–F11: Ausschnitt-Klassifikation läuft auf dem Sucherbild und lehnt leere Rahmen ab.
        func testRegionLabels() async throws {
            let scene = try XCTUnwrap(Self.scenes.first { $0.name == "Motiv 0.5/0.5" })
            let extractor = VisionFeatureExtractor()
            for orientation in [ImageOrientation.up, .right] {
                let frame = Self.frame(try Self.render(scene, orientation: orientation), orientation: orientation)
                let labels = await extractor.labels(
                    of: frame, in: NormRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4))
                XCTAssertNotNil(labels, "\(orientation)")
                let crop = NormRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4)
                let image = try XCTUnwrap(extractor.regionImage(frame, in: crop))
                let measured = try XCTUnwrap(extractor.classifyRegion(image))
                XCTAssertEqual(measured.first?.identifier, labels?.first?.identifier, "\(orientation)")
                XCTAssertTrue((labels ?? []).allSatisfy { (0...1).contains($0.confidence) })
                let empty = await extractor.labels(
                    of: frame, in: NormRect(x: 0.3, y: 0.3, width: 0, height: 0.4))
                XCTAssertNil(empty)
            }
        }

        /// Vorwärmen (E4) ist wiederholbar und lässt die Analyse unverändert.
        func testPrewarmKeepsAnalysisUnchanged() async throws {
            let scene = try XCTUnwrap(Self.scenes.first { $0.name == "Motiv 0.5/0.5" })
            let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
            let extractor = VisionFeatureExtractor()
            let before = try await extractor.features(of: frame)
            VisionFeatureExtractor.prewarm()
            let start = Date()
            VisionFeatureExtractor.prewarm()
            XCTAssertLessThan(Date().timeIntervalSince(start), 0.05, "Zweiter Aufruf rechnet nicht neu")
            let after = try await extractor.features(of: frame)
            XCTAssertEqual(after.horizon?.y ?? -1, before.horizon?.y ?? -1, accuracy: 0.001)
            XCTAssertEqual(after.objects.count, before.objects.count)
        }

        /// Die Horizonthöhe kommt im Sucherraum an, auch bei gedrehtem Sensorbild. Prüft zugleich,
        /// dass das Raster nicht kopfüber gelesen wird (hoch und tief würden sonst vertauscht).
        func testHorizonHeightIsMeasured() async throws {
            let extractor = VisionFeatureExtractor()
            for name in ["Horizont hoch", "Horizont tief", "Motiv 0.5/0.5"] {
                let scene = try XCTUnwrap(Self.scenes.first { $0.name == name })
                for orientation in [ImageOrientation.up, .right] {
                    let frame = Self.frame(
                        try Self.render(scene, orientation: orientation), orientation: orientation)
                    let features = try await extractor.features(of: frame)
                    let y = try XCTUnwrap(features.horizon?.y, "\(name) \(orientation)")
                    XCTAssertEqual(y, scene.horizon, accuracy: 0.03, "\(name) \(orientation)")
                }
            }
            let dark = try XCTUnwrap(Self.scenes.first { $0.name == "Dunkel" })
            let features = try await extractor.features(
                of: Self.frame(try Self.render(dark, orientation: .up), orientation: .up))
            XCTAssertNil(features.horizon?.y, "Dunkel: kein klarer Horizont")
        }

        /// Ein einzelnes Motiv muss im Ausschnitt liegen. Prüft zugleich, dass die
        /// Wichtigkeitskarte richtig herum gelesen wird (Zeile 0 = oben).
        func testSingleSubjectIsInsideCrop() async throws {
            let analyzer = RuleBasedSceneAnalyzer.onDevice()
            for scene in Self.scenes.prefix(10) {
                let disc = try XCTUnwrap(scene.discs.first)
                let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
                let r = try await analyzer.analyze(frame, context: context).rect
                XCTAssertTrue(
                    r.minX <= disc.x && disc.x <= r.maxX && r.minY <= disc.y && disc.y <= r.maxY,
                    "\(scene.name): \(r)")
            }
        }

        /// Ganzes 9:16-Bild, 3:4-Sucher in der Mitte (y 0,125…0,875). Das Motiv liegt nahe der
        /// Sucher-Oberkante; der Ausschnitt muss es im **Sucherraum** enthalten, auch bei `.right`.
        func testFullNineBySixteenFrameGivesViewfinderSpace() async throws {
            let analyzer = RuleBasedSceneAnalyzer.onDevice()
            let imageY = 0.25
            // Ein größeres, kräftiges Lockmotiv liegt ganz unten außerhalb des Suchers (y > 0,875).
            // Es darf die Motivwahl nicht bestimmen.
            let scene = Scene(
                name: "9:16 oben", horizon: 0.7,
                discs: [
                    Disc(x: 0.5, y: imageY, radius: 0.06, color: Self.red),
                    Disc(x: 0.75, y: 0.95, radius: 0.045, color: Self.yellow),
                ])
            // Bildraum → Sucherraum von Hand, unabhängig von `ViewfinderCrop`.
            let viewfinderY = (imageY - 0.125) / 0.75
            for orientation in [ImageOrientation.up, .right] {
                let buffer = try Self.render(
                    scene, orientation: orientation, width: 576, height: 1024)
                let r = try await analyzer.analyze(
                    Self.frame(buffer, orientation: orientation), context: context
                ).rect
                XCTAssertTrue(
                    r.minX <= 0.5 && 0.5 <= r.maxX && r.minY <= viewfinderY
                        && viewfinderY <= r.maxY,
                    "\(orientation): \(r)")
                XCTAssertGreaterThanOrEqual(r.minY, -1e-9, "\(orientation)")
                XCTAssertLessThanOrEqual(r.maxY, 1 + 1e-9, "\(orientation)")
            }
        }

        /// Analyse und Tracking rechnen im selben Sucherraum: Startet das Tracking mit dem
        /// Analyse-Ausschnitt auf demselben 9:16-Bild, bleibt der Rahmen an derselben Stelle.
        func testAnalysisAndTrackingAgreeOnNineBySixteenFrame() async throws {
            let scene = Scene(
                name: "9:16 gemeinsam", horizon: 0.7,
                discs: [Disc(x: 0.4, y: 0.2, radius: 0.07, color: Self.red)])
            let buffer = try Self.render(scene, orientation: .up, width: 576, height: 1024)
            let suggestion = try await RuleBasedSceneAnalyzer.onDevice().analyze(
                Self.frame(buffer, orientation: .up), context: context)

            let tracker = VisionSceneTracker()
            await tracker.start(generation: 1, rect: suggestion.rect)
            for step in 0..<5 {
                let frame = CameraFrame(
                    pixelBuffer: PixelBufferRef(buffer), timestamp: Double(step) / 30,
                    orientation: .up, zoomFactor: 1)
                let sample = await tracker.track(frame)
                let tracked = try XCTUnwrap(sample?.rect, "Bild \(step)")
                XCTAssertLessThan(
                    tracked.center.distance(to: suggestion.rect.center), 0.02, "Bild \(step)")
            }
        }

        /// Gleiche Szene, einmal aufrecht und einmal quer wie vom Sensor (`.right`).
        func testSensorOrientationGivesSameCrop() async throws {
            let analyzer = RuleBasedSceneAnalyzer.onDevice()
            for scene in [Self.scenes[1], Self.scenes[4], Self.scenes[9]] {
                let upright = try await analyzer.analyze(
                    Self.frame(try Self.render(scene, orientation: .up), orientation: .up),
                    context: context)
                let sensor = try await analyzer.analyze(
                    Self.frame(try Self.render(scene, orientation: .right), orientation: .right),
                    context: context)
                XCTAssertEqual(
                    upright.rect.center.x, sensor.rect.center.x, accuracy: 0.1, scene.name)
                XCTAssertEqual(
                    upright.rect.center.y, sensor.rect.center.y, accuracy: 0.1, scene.name)
            }
        }

        func testLightKinds() async throws {
            let analyzer = RuleBasedSceneAnalyzer.onDevice()
            let expected = [
                "Abendlicht": "guide.light.golden", "Gegenlicht": "guide.light.backlit",
                "Dunkel": "guide.light.low", "Hell": "guide.light.bright",
            ]
            for scene in Self.scenes where expected[scene.name] != nil {
                let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
                let suggestion = try await analyzer.analyze(frame, context: context)
                XCTAssertEqual(suggestion.lightHintKey, expected[scene.name], scene.name)
            }
        }

        /// Skijacke vor Schnee und blauem Himmel: sehr hell, nicht Gegenlicht.
        func testDarkSubjectInSnowIsBright() async throws {
            let analyzer = RuleBasedSceneAnalyzer.onDevice()
            let snow = (r: 0.93, g: 0.95, b: 0.98)
            let sky = (r: 0.55, g: 0.72, b: 0.95)
            let scenes = [
                Scene(name: "Schnee nah", horizon: 0.35, sky: sky, ground: snow,
                      discs: [Disc(x: 0.5, y: 0.55, radius: 0.2, color: (0.15, 0.2, 0.35))]),
                Scene(name: "Schnee weit", horizon: 0.35, sky: sky, ground: snow,
                      discs: [Disc(x: 0.55, y: 0.6, radius: 0.07, color: Self.red)]),
            ]
            for scene in scenes {
                let frame = Self.frame(try Self.render(scene, orientation: .up), orientation: .up)
                let suggestion = try await analyzer.analyze(frame, context: context)
                XCTAssertEqual(suggestion.lightHintKey, "guide.light.bright", scene.name)
                XCTAssertEqual(suggestion.recommendedLookID, "frisch", scene.name)
            }
        }

        /// Jeder deutsche Motivname braucht ein Etikett, das Vision wirklich liefert (C1).
        /// Sonst bleibt der Eintrag tot, z. B. ein Fernseher heißt weiter „motiv“.
        func testNounKeysExistInVisionTaxonomy() throws {
            let supported = Set(try VNClassifyImageRequest().supportedIdentifiers())
            XCTAssertGreaterThan(supported.count, 100)
            let keywords = ["tv", "television", "monitor", "screen", "display", "computer", "laptop",
                            "car", "vehicle", "truck", "house", "home", "building", "person", "people",
                            "adult", "door", "gate", "chair", "stool", "seat", "sofa", "couch",
                            "mountain", "snow", "ski", "sled", "tree", "christmas", "conifer",
                            "pine", "fir", "spruce", "evergreen", "church", "chapel", "cathedral",
                            "field", "meadow", "sea", "ocean", "portrait", "selfie", "face", "fence",
                            "entrance", "hut", "cabin", "chalet", "glacier", "slope", "ice", "lift",
                            "sunset", "sun", "cloud", "lake", "rock", "cliff", "palm", "guitar",
                            "music", "reflection", "glass", "skyscraper", "city", "boat", "water"]
            for keyword in keywords {
                let matches = supported.filter { $0.contains(keyword) }.sorted()
                print("Vision-Etiketten mit „\(keyword)“: \(matches.joined(separator: ", "))")
            }
            let missing = Set(SubjectNamer.nouns.keys).subtracting(supported).sorted()
            XCTAssertEqual(missing, [], "Nicht in der Vision-Taxonomie: \(missing.joined(separator: ", "))")
            let missingLandscape = SubjectNamer.landscapeIdentifiers.subtracting(supported).sorted()
            XCTAssertEqual(missingLandscape, [], "Landschaft: \(missingLandscape.joined(separator: ", "))")
            let missingGeneric = SubjectNamer.genericIdentifiers.subtracting(supported).sorted()
            XCTAssertEqual(missingGeneric, [], "Allgemein: \(missingGeneric.joined(separator: ", "))")
        }
    }
#endif
