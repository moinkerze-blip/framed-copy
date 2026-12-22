#if canImport(Vision) && canImport(CoreImage) && canImport(CoreVideo)
    import CameraKit
    import CoreImage
    import CoreVideo
    import Foundation
    import ImageIO
    import Vision

    /// Liest `SceneFeatures` mit Vision und Core Image (C1).
    ///
    /// Rechnet synchron im Aufrufer-Kontext. Weil `features(of:)` `async` und nicht an einen
    /// Actor gebunden ist, läuft das nie auf dem Main-Thread.
    ///
    /// `@unchecked Sendable`: Einziger Zustand ist ein `CIContext`, den Apple als threadsicher
    /// dokumentiert. Vision-Anfragen werden je Aufruf neu angelegt.
    public final class VisionFeatureExtractor: SceneFeatureExtracting, @unchecked Sendable {
        private let context: CIContext
        /// Nicht positive Werte deaktivieren die Klassifikation beim Scan.
        public let maximumLabels: Int
        /// Breite / Höhe des Suchers (DECISIONS.md: 3:4). Analysiert wird nur der mittige
        /// Sucherausschnitt, alle Ergebnisse liegen im Sucherraum (wie bei `VisionSceneTracker`).
        public let viewfinderAspect: Double

        public init(maximumLabels: Int = 10, viewfinderAspect: Double = 0.75) {
            self.maximumLabels = max(0, maximumLabels)
            self.viewfinderAspect = viewfinderAspect
            context = CIContext(options: [.cacheIntermediates: false])
        }

        /// Lädt die Vision-Modelle einmal je Prozess vor (E4, CHAT.md 2026-12-20).
        ///
        /// Der erste Scan nach dem Start war in der CI deutlich langsamer als spätere, weil
        /// Vision die Modelle erst beim ersten Aufruf lädt. Der Aufrufer startet das im
        /// Hintergrund (nie auf dem Main-Thread). Weitere Aufrufe kehren sofort zurück; ein
        /// Scan, der währenddessen startet, wartet nicht darauf.
        public static func prewarm() {
            _ = warmed
        }

        private static let warmed: Bool = {
            let side = 64
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                let context = CGContext(
                    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            // Himmel und Boden mit einem Motiv, damit alle Anfragen etwas zu rechnen haben.
            context.setFillColor(red: 0.55, green: 0.7, blue: 0.9, alpha: 1)
            context.fill(CGRect(x: 0, y: side / 2, width: side, height: side / 2))
            context.setFillColor(red: 0.35, green: 0.45, blue: 0.3, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: side, height: side / 2))
            context.setFillColor(red: 0.9, green: 0.15, blue: 0.1, alpha: 1)
            context.fillEllipse(in: CGRect(x: 24, y: 24, width: 16, height: 16))
            guard let image = context.makeImage() else { return false }
            let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
            do {
                try handler.perform([
                    VNGenerateAttentionBasedSaliencyImageRequest(),
                    VNGenerateObjectnessBasedSaliencyImageRequest(),
                    VNDetectFaceRectanglesRequest(),
                    VisionFeatureExtractor.peopleRequest(),
                    VNDetectHorizonRequest(),
                    VNClassifyImageRequest(),
                ])
                #if os(iOS) && !targetEnvironment(simulator)
                if #available(iOS 18, *) {
                    // Einmal im bestehenden Hintergrund-Warmup, damit der erste Scan
                    // auf dem iPhone möglichst nicht auf das Laden des Modells wartet.
                    let aesthetics = VNCalculateImageAestheticsScoresRequest()
                    try? handler.perform([aesthetics])
                }
                #endif
                return true
            } catch {
                return false
            }
        }()

        public func features(of frame: CameraFrame) async throws -> SceneFeatures {
            try Task.checkCancellation()
            return try extract(frame)
        }

        public func labels(of frame: CameraFrame, in rect: NormRect) async -> [ClassificationLabel]? {
            classify(frame, in: rect)
        }

        public var supportsAestheticRanking: Bool {
            // Das zusätzliche Modell ist für die physische iPhone-Kamera gedacht.
            // Mac und Simulator behalten die schnelle Kandidatensuche ohne das Modell.
            #if os(iOS) && !targetEnvironment(simulator)
            if #available(iOS 18, *) { return true }
            #endif
            return false
        }

        public func aestheticRatings(of frame: CameraFrame, in rects: [NormRect]) async -> [ShotRating]? {
            guard #available(iOS 18, macOS 15, *), rects.count == 2,
                  let orientation = CGImagePropertyOrientation(rawValue: frame.orientation.rawValue) else { return nil }
            let full = CIImage(cvPixelBuffer: frame.pixelBuffer.buffer).oriented(orientation)
            let upright = Self.viewfinderImage(full, viewfinderAspect: viewfinderAspect)
            let started = ContinuousClock.now
            var ratings: [ShotRating] = []
            for rect in rects {
                guard !Task.isCancelled, started.duration(to: .now) < .milliseconds(500) else { return nil }
                let crop = rect.clampedToUnit().bottomLeftPixelRect(in: upright.extent)
                guard !crop.isEmpty else { return nil }
                let part = upright.cropped(to: crop).transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
                let scale = min(1, 512 / max(part.extent.width, part.extent.height, 1))
                let scaled = part.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                guard let small = context.createCGImage(scaled, from: scaled.extent.integral, format: .RGBA8,
                                                       colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else { return nil }
                guard !Task.isCancelled else { return nil }
                let request = VNCalculateImageAestheticsScoresRequest()
                do { try VNImageRequestHandler(cgImage: small, orientation: .up, options: [:]).perform([request]) }
                catch { return nil }
                guard let observation = request.results?.first else { return nil }
                ratings.append(ShotRating(score: Double(observation.overallScore), isUtility: observation.isUtility))
            }
            return ratings
        }

        /// Klassifiziert nur den Ausschnitt `rect` des Sucherbilds (F7–F11).
        func classify(_ frame: CameraFrame, in rect: NormRect) -> [ClassificationLabel]? {
            guard !Task.isCancelled else { return nil }
            guard maximumLabels > 0 else { return rect.clampedToUnit().area > 0 ? [] : nil }
            guard let image = regionImage(frame, in: rect) else { return nil }
            return classifyRegion(image)
        }

        func regionImage(_ frame: CameraFrame, in requested: NormRect) -> CGImage? {
            let rect = requested.clampedToUnit()
            guard rect.width > 0, rect.height > 0,
                let orientation = CGImagePropertyOrientation(rawValue: frame.orientation.rawValue)
            else { return nil }
            let full = CIImage(cvPixelBuffer: frame.pixelBuffer.buffer).oriented(orientation)
            let upright = Self.viewfinderImage(full, viewfinderAspect: viewfinderAspect)
            let crop = rect.bottomLeftPixelRect(in: upright.extent)
            guard !crop.isEmpty else { return nil }
            let part = upright.cropped(to: crop)
                .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
            let scale = min(1, 512 / max(part.extent.width, part.extent.height, 1))
            let scaled = part.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            return context.createCGImage(
                    scaled, from: scaled.extent.integral, format: .RGBA8,
                    colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        }

        func classifyRegion(_ small: CGImage) -> [ClassificationLabel]? {
            guard !Task.isCancelled else { return nil }
            let classify = VNClassifyImageRequest()
            do {
                try VNImageRequestHandler(cgImage: small, orientation: .up, options: [:])
                    .perform([classify])
            } catch {
                return nil
            }
            guard !Task.isCancelled else { return nil }
            return (classify.results ?? [])
                .filter { $0.confidence > 0.05 }
                .sorted { $0.confidence > $1.confidence }
                .prefix(maximumLabels)
                .map { ClassificationLabel($0.identifier, Double($0.confidence)) }
        }

        func extract(_ frame: CameraFrame) throws -> SceneFeatures {
            let buffer = frame.pixelBuffer.buffer
            guard let orientation = CGImagePropertyOrientation(rawValue: frame.orientation.rawValue)
            else { throw SceneAnalysisError.failed("Unbekannte Ausrichtung") }

            // Analyse auf verkleinertem, bereits aufgerichtetem Bild (ARCHITECTURE.md §5:
            // höchstens 512 px). Normierte Ergebnisse hängen nicht von der Größe ab.
            // Der Aufrufer liefert das ganze Kamerabild mit Ausrichtung. Analysiert wird nur,
            // was der Sucher zeigt: der mittige Ausschnitt nach `ViewfinderCrop`.
            let full = CIImage(cvPixelBuffer: buffer).oriented(orientation)
            let upright = Self.viewfinderImage(full, viewfinderAspect: viewfinderAspect)
            let scale = min(1, 512 / max(upright.extent.width, upright.extent.height, 1))
            let scaled = upright.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            // Einmal rendern: Mit einem `CIImage` würde Vision die Verkleinerung je Anfrage
            // neu berechnen, und die Lichtmessung noch zweimal.
            guard
                let small = context.createCGImage(
                    scaled, from: scaled.extent.integral, format: .RGBA8,
                    colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            else { throw SceneAnalysisError.failed("Bild nicht lesbar") }
            let image = CIImage(cgImage: small)
            let handler = VNImageRequestHandler(cgImage: small, orientation: .up, options: [:])

            // Alle Anfragen in einem Aufruf, damit Vision die Bildaufbereitung teilt.
            // Die Wichtigkeitskarte ist Pflicht, alle anderen Anfragen sind Zusatz:
            // Scheitert eine (z. B. im Simulator), läuft die Analyse ohne sie weiter.
            let attention = VNGenerateAttentionBasedSaliencyImageRequest()
            let objectness = VNGenerateObjectnessBasedSaliencyImageRequest()
            let faces = VNDetectFaceRectanglesRequest()
            let people = Self.peopleRequest()
            let horizon = VNDetectHorizonRequest()
            let classify = VNClassifyImageRequest()
            try Task.checkCancellation()
            var requests: [VNRequest] = [attention, objectness, faces, people, horizon]
            if maximumLabels > 0 { requests.append(classify) }
            try? handler.perform(requests)
            try Task.checkCancellation()
            if attention.results?.first == nil {
                do {
                    try handler.perform([attention])
                } catch {
                    throw SceneAnalysisError.failed("Saliency: \(error.localizedDescription)")
                }
            }
            guard let heatmap = attention.results?.first?.pixelBuffer,
                let saliency = Self.saliencyMap(from: heatmap)
            else { throw SceneAnalysisError.failed("Saliency ohne Ergebnis") }

            let objects = (objectness.results?.first?.salientObjects ?? []).map {
                DetectedRegion(rect: Self.rect($0.boundingBox), confidence: Double($0.confidence))
            }
            let faceRegions = (faces.results ?? []).map {
                DetectedRegion(rect: Self.rect($0.boundingBox), confidence: Double($0.confidence))
            }
            let peopleRegions = (people.results ?? []).map {
                DetectedRegion(rect: Self.rect($0.boundingBox), confidence: Double($0.confidence))
            }
            // Vision liefert nur die Neigung; die Höhe schätzt `HorizonLocator` aus dem Bild.
            let angle = horizon.results?.first.map { Double($0.angle) * 180 / .pi }
            let horizonY = Self.horizonGrid(of: small).flatMap { HorizonLocator.y(grid: $0) }
            let horizonEstimate: HorizonEstimate? =
                angle == nil && horizonY == nil
                ? nil : HorizonEstimate(angleDegrees: angle ?? 0, y: horizonY)
            let labels = (classify.results ?? [])
                .filter { $0.confidence > 0.05 }
                .sorted { $0.confidence > $1.confidence }
                .prefix(maximumLabels)
                .map { ClassificationLabel($0.identifier, Double($0.confidence)) }

            let light = measureLight(image)

            let width = Double(image.extent.width)
            let height = Double(image.extent.height)
            return SceneFeatures(
                imageAspect: height > 0 ? width / height : 0.75,
                saliency: saliency,
                objects: objects,
                faces: faceRegions,
                people: peopleRegions,
                horizon: horizonEstimate,
                labels: Array(labels),
                light: light,
                aestheticGrid: Self.horizonGrid(of: small, columns: 32, rows: 48).flatMap(AestheticGrid.init(grid:))
            )
        }

        /// Ganzer Körper statt nur Oberkörper: findet Menschen von hinten und klein im Bild.
        static func peopleRequest() -> VNDetectHumanRectanglesRequest {
            let request = VNDetectHumanRectanglesRequest()
            request.upperBodyOnly = false
            return request
        }

        // MARK: - Umrechnung

        /// Schneidet den Sucherausschnitt aus und legt ihn auf den Ursprung.
        static func viewfinderImage(_ image: CIImage, viewfinderAspect: Double) -> CIImage {
            let extent = image.extent
            guard extent.width > 0, extent.height > 0 else { return image }
            let crop = ViewfinderCrop(
                imageAspect: Double(extent.width / extent.height),
                viewfinderAspect: viewfinderAspect)
            guard crop != .identity else { return image }
            let r = crop.rect
            // `ViewfinderCrop` misst von oben, Core Image von unten.
            let rect = CGRect(
                x: extent.minX + r.x * extent.width,
                y: extent.minY + (1 - r.y - r.height) * extent.height,
                width: r.width * extent.width, height: r.height * extent.height
            ).integral
            return image.cropped(to: rect)
                .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        }

        /// Grobes Farbraster für `HorizonLocator`, Zeile 0 = oben (Bitmap-Speicher von
        /// `CGContext` beginnt mit der oberen Bildzeile).
        static func horizonGrid(of image: CGImage, columns: Int = 8, rows: Int = 64)
            -> [[HorizonLocator.Color]]?
        {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            let bytesPerRow = columns * 4
            var pixels = [UInt8](repeating: 0, count: rows * bytesPerRow)
            let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
                guard
                    let context = CGContext(
                        data: buffer.baseAddress, width: columns, height: rows,
                        bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return false }
                context.interpolationQuality = .high
                context.draw(image, in: CGRect(x: 0, y: 0, width: columns, height: rows))
                return true
            }
            guard drawn else { return nil }
            return (0..<rows).map { row in
                (0..<columns).map { column in
                    let index = row * bytesPerRow + column * 4
                    return HorizonLocator.Color(
                        Double(pixels[index]), Double(pixels[index + 1]), Double(pixels[index + 2])
                    ) / 255
                }
            }
        }

        /// Vision-Rechteck (Ursprung unten links) → Bildraum der App (oben links).
        private static func rect(_ box: CGRect) -> NormRect {
            CoordinateMapper.fromVision(
                x: Double(box.origin.x), y: Double(box.origin.y),
                width: Double(box.width), height: Double(box.height))
        }

        /// Liest die Float-Karte. Zeile 0 des Puffers ist die **obere** Bildzeile.
        private static func saliencyMap(from buffer: CVPixelBuffer) -> SaliencyMap? {
            guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float
            else { return nil }
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
            let columns = CVPixelBufferGetWidth(buffer)
            let rows = CVPixelBufferGetHeight(buffer)
            let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
            guard columns > 0, rows > 0 else { return nil }
            var values = [Double]()
            values.reserveCapacity(columns * rows)
            for row in 0..<rows {
                let pointer = base.advanced(by: row * rowBytes).assumingMemoryBound(
                    to: Float32.self)
                for column in 0..<columns {
                    values.append(Double(pointer[column]))
                }
            }
            return SaliencyMap(columns: columns, rows: rows, values: values)
        }

        // MARK: - Licht

        private func measureLight(_ image: CIImage) -> LightMeasurement {
            let extent = image.extent
            // Auf höchstens 256 px verkleinern; für Mittelwerte reicht das.
            let scale = min(1, 256 / max(extent.width, extent.height, 1))
            let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let whole = small.extent
            let center = whole.insetBy(dx: whole.width / 4, dy: whole.height / 4)
            let all = average(small, in: whole) ?? (0.5, 0.5, 0.5)
            let middle = average(small, in: center) ?? all
            let sum = all.r + all.b
            return LightMeasurement(
                meanLuminance: Self.luminance(all),
                centerLuminance: Self.luminance(middle),
                warmth: sum > 0 ? (all.r - all.b) / sum : 0)
        }

        private func average(_ image: CIImage, in rect: CGRect) -> (
            r: Double, g: Double, b: Double
        )? {
            guard
                let filter = CIFilter(
                    name: "CIAreaAverage",
                    parameters: [
                        kCIInputImageKey: image, kCIInputExtentKey: CIVector(cgRect: rect),
                    ]),
                let output = filter.outputImage
            else { return nil }
            // Werte in sRGB (gammakodiert), damit die Schwellen der Lichtregeln wie Bildwerte
            // lesbar sind.
            let sRGB = CGColorSpace(name: CGColorSpace.sRGB)
            var pixel = [Float](repeating: 0, count: 4)
            context.render(
                output, toBitmap: &pixel, rowBytes: 4 * MemoryLayout<Float>.size,
                bounds: CGRect(x: output.extent.minX, y: output.extent.minY, width: 1, height: 1),
                format: .RGBAf, colorSpace: sRGB)
            return (Double(pixel[0]), Double(pixel[1]), Double(pixel[2]))
        }

        private static func luminance(_ c: (r: Double, g: Double, b: Double)) -> Double {
            0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
        }
    }

    extension RuleBasedSceneAnalyzer {
        /// Analyse mit Vision auf dem Gerät.
        public static func onDevice(
            recommendedLooks: [LightKind: String] = LightKind.recommendedLooks
        )
            -> RuleBasedSceneAnalyzer
        {
            RuleBasedSceneAnalyzer(
                extractor: VisionFeatureExtractor(), recommendedLooks: recommendedLooks)
        }
    }
#endif
