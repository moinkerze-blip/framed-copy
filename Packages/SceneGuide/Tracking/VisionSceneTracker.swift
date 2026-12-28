#if canImport(Vision) && canImport(CoreVideo)
    import CameraKit
    import CoreVideo
    import Foundation
    import ImageIO
    import Vision

    /// Verfolgt den Zielrahmen über den Videostrom mit `VNTrackObjectRequest` (C3).
    ///
    /// - Vertrag zum Bildraum: Der Aufrufer liefert **ganze, nicht zugeschnittene** Kamerabilder
    ///   mit ihrer `orientation`. Start- und Ergebnisrahmen liegen im **Sucherraum**, also im
    ///   mittigen Ausschnitt mit `viewfinderAspect` (aufrecht, oben links). Die Umrechnung
    ///   macht `ViewfinderCrop`. Liefert der Aufrufer schon zugeschnittene 3:4-Bilder, ist die
    ///   Umrechnung die Identität.
    /// - Ergebnisse sind geglättet und nicht begrenzt (siehe `TrackingSmoother`).
    /// - Fällt die Sicherheit unter `minimumConfidence`, wird einmal mit dem letzten guten
    ///   Rahmen neu gestartet. Den Zustand „verloren“ und die Frist von 1 s regelt die Führung (A2).
    /// - Läuft als Actor, also nie auf dem Main-Thread. Bilder werden nur gelesen.
    public actor VisionSceneTracker: SceneTracking {
        public let minimumConfidence: Double
        /// Breite / Höhe des Suchers (DECISIONS.md: 3:4).
        public let viewfinderAspect: Double
        private let trackingLevel: VNRequestTrackingLevel

        private var generation: Int?
        private var handler = VNSequenceRequestHandler()
        private var request: VNTrackObjectRequest?
        /// Startrahmen im Sucherraum. Die Anfrage entsteht erst mit dem ersten Bild, weil das
        /// Seitenverhältnis des Bildes vorher nicht bekannt ist.
        private var pendingStart: NormRect?
        private var crop = ViewfinderCrop.identity
        private var smoother = TrackingSmoother()
        private var lastGood: NormRect?
        private var lastFrameZoom: Double?
        private var restartedSinceLastGood = false

        public init(
            minimumConfidence: Double = 0.3, accurate: Bool = true, viewfinderAspect: Double = 0.75
        ) {
            self.minimumConfidence = minimumConfidence
            self.viewfinderAspect = viewfinderAspect
            trackingLevel = accurate ? .accurate : .fast
        }

        public func start(generation: Int, rect: NormRect) async {
            self.generation = generation
            handler = VNSequenceRequestHandler()
            smoother.reset(to: rect)
            lastGood = rect
            lastFrameZoom = nil
            restartedSinceLastGood = false
            request = nil
            // Ein Rahmen ganz außerhalb des Suchers lässt sich nicht verfolgen.
            pendingStart = rect.isValidTrackingRect && !rect.clampedToUnit().isEmpty ? rect : nil
        }

        public func stop() async {
            generation = nil
            request = nil
            pendingStart = nil
            smoother.reset(to: nil)
            lastGood = nil
            lastFrameZoom = nil
        }

        public func track(_ frame: CameraFrame) async -> TrackingSample? {
            guard let generation,
                let orientation = CGImagePropertyOrientation(rawValue: frame.orientation.rawValue)
            else { return nil }
            crop = ViewfinderCrop(
                imageAspect: Self.uprightAspect(frame.pixelBuffer.buffer, orientation),
                viewfinderAspect: viewfinderAspect)
            // The camera zoom changes the coordinate system between frames.
            // Reproject the smoothing history before blending the new measurement.
            if let previousZoom = lastFrameZoom, previousZoom > 0,
               frame.zoomFactor > 0, frame.zoomFactor.isFinite {
                let factor = frame.zoomFactor / previousZoom
                smoother.reproject(by: factor)
                lastGood = lastGood?.scaledAroundViewfinderCenter(by: factor)
            }
            if frame.zoomFactor > 0, frame.zoomFactor.isFinite {
                lastFrameZoom = frame.zoomFactor
            }
            if request == nil, let start = pendingStart {
                request = makeRequest(for: start)
                pendingStart = nil
            }
            guard let request else { return nil }

            do {
                try handler.perform(
                    [request], on: frame.pixelBuffer.buffer, orientation: orientation)
            } catch {
                return lost(generation: generation, at: frame.timestamp)
            }
            guard let observation = request.results?.first as? VNDetectedObjectObservation else {
                return lost(generation: generation, at: frame.timestamp)
            }
            let confidence = Double(observation.confidence)
            let box = observation.boundingBox
            let measured = crop.toViewfinder(
                CoordinateMapper.fromVision(
                    x: Double(box.origin.x), y: Double(box.origin.y),
                    width: Double(box.width), height: Double(box.height)))
            // Ungültige Messungen dürfen weder die nächste Vision-Anfrage noch den Glätter prägen.
            guard confidence.isFinite, measured.isValidTrackingRect else {
                return lost(generation: generation, at: frame.timestamp)
            }
            request.inputObservation = observation
            guard confidence >= minimumConfidence else {
                return lost(generation: generation, at: frame.timestamp)
            }
            let rect = smoother.add(measured)
            lastGood = rect
            restartedSinceLastGood = false
            return TrackingSample(
                generation: generation, rect: rect, confidence: confidence,
                timestamp: frame.timestamp)
        }

        /// Meldet den Verlust und startet einmal neu mit dem letzten guten Rahmen.
        private func lost(generation: Int, at timestamp: TimeInterval) -> TrackingSample {
            if !restartedSinceLastGood, let lastGood, !lastGood.clampedToUnit().isEmpty {
                restartedSinceLastGood = true
                handler = VNSequenceRequestHandler()
                request = makeRequest(for: lastGood.clampedToUnit())
            }
            return TrackingSample(
                generation: generation, rect: nil, confidence: 0, timestamp: timestamp)
        }

        /// `rect` im Sucherraum.
        private func makeRequest(for rect: NormRect) -> VNTrackObjectRequest {
            let v = CoordinateMapper.toVision(crop.toImage(rect.clampedToUnit()))
            let observation = VNDetectedObjectObservation(
                boundingBox: CGRect(x: v.x, y: v.y, width: v.width, height: v.height))
            let request = VNTrackObjectRequest(detectedObjectObservation: observation)
            request.trackingLevel = trackingLevel
            return request
        }

        /// Breite / Höhe des Bildes nach dem Aufrichten (EXIF 5…8 sind um 90° gedreht).
        private static func uprightAspect(
            _ buffer: CVPixelBuffer, _ orientation: CGImagePropertyOrientation
        ) -> Double {
            let width = Double(CVPixelBufferGetWidth(buffer))
            let height = Double(CVPixelBufferGetHeight(buffer))
            guard width > 0, height > 0 else { return 0 }
            return (5...8).contains(orientation.rawValue) ? height / width : width / height
        }
    }
#endif
